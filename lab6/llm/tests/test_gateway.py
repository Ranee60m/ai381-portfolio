"""Exercise both response formats through a real local HTTP gateway."""

import json
import threading
import urllib.request
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from llm import benchmark, gateway


@contextmanager
def serve(handler):
    with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield f"http://127.0.0.1:{server.server_port}"
        finally:
            server.shutdown()
            thread.join()


class Upstream(BaseHTTPRequestHandler):
    def do_POST(self):
        query = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        usage = {"prompt_tokens": 9, "completion_tokens": 2}
        self.send_response(200)
        stream = query.get("stream")
        self.send_header("Content-Type", "text/event-stream" if stream else "application/json")
        self.end_headers()
        if stream:
            assert query["stream_options"]["include_usage"]
            self.wfile.write(b'data: {"choices":[{"delta":{"content":"Hi!"}}]}\n\n')
            self.wfile.write(b"data: " + json.dumps({"usage": usage}).encode() + b"\n\ndata: [DONE]\n\n")
        else:
            self.wfile.write(json.dumps({"usage": usage}).encode())


def test_stream_and_plain_calls_increment_metrics_once(monkeypatch):
    monkeypatch.setattr(gateway, "_counters", {})
    monkeypatch.setattr(gateway, "_hists", {})
    with serve(Upstream) as backend, serve(gateway.Gateway) as url:
        monkeypatch.setattr(gateway, "UPSTREAM", backend)
        first, count, elapsed = benchmark.one_request(url + "/v1", "qwen2.5:3b", 8)
        assert 0 < first <= elapsed and count == 2
        with urllib.request.urlopen(
            url + "/v1/chat/completions", data=b'{"model":"qwen2.5:3b"}', timeout=5
        ) as response:
            assert json.load(response)["usage"]["completion_tokens"] == 2
        with urllib.request.urlopen(url + "/metrics", timeout=5) as response:
            metrics = response.read().decode()
    assert 'llm_generation_tokens_total{model="qwen2.5:3b"} 4.0' in metrics
    assert 'llm_prompt_tokens_total{model="qwen2.5:3b"} 18.0' in metrics
    assert 'llm_time_to_first_token_seconds_count{model="qwen2.5:3b"} 1' in metrics
    assert 'llm_request_latency_seconds_count{model="qwen2.5:3b"} 2' in metrics


def test_incomplete_stream_is_one_error_with_bounded_model_label(monkeypatch):
    class Interrupted(BaseHTTPRequestHandler):
        def do_POST(self):
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b'data: {"choices":[]}\n\n')

    monkeypatch.setattr(gateway, "_counters", {})
    monkeypatch.setattr(gateway, "_hists", {})
    with serve(Interrupted) as backend, serve(gateway.Gateway) as url:
        monkeypatch.setattr(gateway, "UPSTREAM", backend)
        with urllib.request.urlopen(
            url + "/v1/chat/completions", data=b'{"model":"random","stream":true}', timeout=5
        ) as response:
            assert response.read() == b'data: {"choices":[]}\n\n'
    assert 'llm_requests_total{model="other",status="error"} 1.0' in gateway.render_metrics()
    assert not gateway._hists
