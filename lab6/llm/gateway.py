"""Lab 6: a small LLM gateway. It sits in front of your model server (Ollama or vLLM) and counts what goes through it.

    your agent / benchmark  ->  gateway :8001  ->  Ollama :11434 (or vLLM :8000)
                                   |
                                   +-- /metrics for Prometheus: tokens, latency, time to first token, errors

Why: model servers expose different metrics (or none). Measuring at the gateway gives you the same dashboard
whichever server and model you run, which is how LLM gateways are used in production.
Needs nothing but the Python standard library. Settings (environment variables):
  LLM_UPSTREAM   where the model server is (default http://localhost:11434)
  GATEWAY_PORT   default 8001
"""

import json
import os
import threading
import time
import urllib.error
import urllib.request
from http.client import HTTPException
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

UPSTREAM = os.getenv("LLM_UPSTREAM", "http://localhost:11434").rstrip("/")
PORT = int(os.getenv("GATEWAY_PORT", "8001"))
BUCKETS = (0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10, 30, 60, 120, float("inf"))

_lock = threading.Lock()
_counters: dict[tuple, float] = {}
_hists: dict[tuple, list] = {}


def inc(name: str, labels: dict, value: float = 1.0) -> None:
    key = (name, tuple(sorted(labels.items())))
    with _lock:
        _counters[key] = _counters.get(key, 0.0) + value


def observe(name: str, labels: dict, value: float) -> None:
    key = (name, tuple(sorted(labels.items())))
    with _lock:
        h = _hists.setdefault(key, [[0] * len(BUCKETS), 0.0, 0])
        for i, b in enumerate(BUCKETS):
            if value <= b:
                h[0][i] += 1
        h[1] += value
        h[2] += 1


def _fmt(labels) -> str:
    return ",".join(f"{k}={json.dumps(v, ensure_ascii=False)}" for k, v in labels)


def render_metrics() -> str:
    """Prometheus text format: each metric's TYPE line, then all its samples."""
    types = {
        "llm_requests_total": "counter",
        "llm_prompt_tokens_total": "counter",
        "llm_generation_tokens_total": "counter",
        "llm_request_latency_seconds": "histogram",
        "llm_time_to_first_token_seconds": "histogram",
    }
    out = []
    with _lock:
        for metric, kind in types.items():
            out.append(f"# TYPE {metric} {kind}")
            if kind == "counter":
                for (name, labels), v in sorted(_counters.items()):
                    if name == metric:
                        out.append(f"{name}{{{_fmt(labels)}}} {v}")
                continue
            for (name, labels), (counts, total, n) in sorted(_hists.items()):
                if name != metric:
                    continue
                for b, c in zip(BUCKETS, counts):
                    le = "+Inf" if b == float("inf") else str(b)
                    out.append(f"{name}_bucket{{{_fmt(labels + (('le', le),))}}} {c}")
                out.append(f"{name}_sum{{{_fmt(labels)}}} {total}")
                out.append(f"{name}_count{{{_fmt(labels)}}} {n}")
    return "\n".join(out) + "\n"


class Gateway(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"  # the body ends when the connection closes: simple, and fine for streaming

    def log_message(self, fmt, *args):  # one short line per request
        print(f"{self.command} {self.path} {args[1] if len(args) > 1 else ''}", flush=True)

    def _send(self, code: int, body: bytes, ctype: str = "application/json") -> None:
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/metrics":
            return self._send(200, render_metrics().encode(), "text/plain; version=0.0.4")
        if self.path == "/health":
            return self._send(200, b'{"status":"ok"}')
        if self.path != "/v1/models":
            return self._send(404, b'{"error":"unknown endpoint"}')
        self._proxy(None)

    def do_POST(self):
        if self.path != "/v1/chat/completions":
            return self._send(404, b'{"error":"unknown endpoint"}')
        try:
            length = int(self.headers.get("Content-Length", "0"))
            if not 0 < length <= 1_048_576:
                return self._send(413, b'{"error":"invalid request size"}')
            body = self.rfile.read(length)
            payload = json.loads(body)
            if (
                not isinstance(payload, dict)
                or not isinstance(payload.get("model"), str)
                or not isinstance(payload.get("stream_options", {}), dict)
            ):
                raise TypeError
        except (TypeError, ValueError):
            return self._send(400, b'{"error":"invalid chat request"}')
        self._proxy(body)

    def _proxy(self, body: bytes | None) -> None:
        payload, model, stream = None, "unknown", False
        if body and self.path.endswith("/chat/completions"):
            payload = json.loads(body)
            model, stream = payload.get("model", "unknown"), bool(payload.get("stream"))
            if stream:  # ask the server for token counts at the end of the stream
                payload.setdefault("stream_options", {})["include_usage"] = True
            body = json.dumps(payload).encode()
        headers = {"Content-Type": "application/json"}
        if self.headers.get("Authorization"):
            headers["Authorization"] = self.headers["Authorization"]
        req = urllib.request.Request(UPSTREAM + self.path, data=body, headers=headers, method=self.command)
        start, first, usage, status = time.perf_counter(), None, None, "ok"
        started = False
        try:
            with urllib.request.urlopen(req, timeout=900) as resp:
                content_type = resp.headers.get("Content-Type", "application/json")
                if not stream:
                    data = resp.read()
                    if payload is not None:
                        usage = json.loads(data).get("usage")
                    started = True
                    self._send(resp.status, data, content_type)
                else:
                    self.send_response(resp.status)
                    self.send_header("Content-Type", content_type)
                    started = True
                    self.end_headers()
                    complete = False
                    for raw in resp:
                        self.wfile.write(raw)
                        self.wfile.flush()
                        line = raw.decode("utf-8", "replace").strip()
                        if line.startswith("data:") and line.endswith("[DONE]"):
                            complete = True
                            break
                        if not line.startswith("data:"):
                            continue
                        chunk = json.loads(line[5:])
                        if chunk.get("usage"):
                            usage = chunk["usage"]
                        choices = chunk.get("choices") or []
                        if first is None and choices and (choices[0].get("delta") or {}).get("content"):
                            first = time.perf_counter() - start
                    if not complete:
                        status = "error"
        except urllib.error.HTTPError as e:
            status = "error"
            self._send(e.code, e.read())
        except (OSError, HTTPException, ValueError):
            status = "error"
            if not started:
                self._send(502, b'{"error":"upstream generation failed"}')
            # A partially sent stream must close without a second HTTP status.
            self.close_connection = True
        if payload is None:
            return
        # Bound label cardinality even for arbitrary model names on failed requests.
        known = {"qwen2.5:3b", "qwen3:4b-instruct", "Qwen/Qwen3-0.6B", os.getenv("LLM_MODEL")}
        labels = {"model": model if model in known else "other"}
        inc("llm_requests_total", {**labels, "status": status})
        if status == "ok":
            observe("llm_request_latency_seconds", labels, time.perf_counter() - start)
            if first is not None:
                observe("llm_time_to_first_token_seconds", labels, first)
            if usage:
                inc("llm_prompt_tokens_total", labels, usage.get("prompt_tokens", 0))
                inc("llm_generation_tokens_total", labels, usage.get("completion_tokens", 0))


if __name__ == "__main__":
    print(f"LLM gateway on :{PORT} -> {UPSTREAM}  (metrics on /metrics)", flush=True)
    ThreadingHTTPServer((os.getenv("GATEWAY_HOST", "0.0.0.0"), PORT), Gateway).serve_forever()
