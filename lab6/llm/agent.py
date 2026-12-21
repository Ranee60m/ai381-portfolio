"""Lab 6: a small RAG agent for the fictional Wadi Telecom.

    python -m llm.agent "How much does the Fiber 100 plan cost?"
    python -m llm.agent "Will a customer with 5 months tenure, 89.9 charges, month-to-month, fiber, 3 support calls leave?"

The flow, which is also the shape of your MLflow trace:
  guardrails -> retrieve documents -> ask the LLM (it may call the tool predict_churn, your ML API) -> answer

Settings come from environment variables, so the same code runs on your laptop and in CI:
  LLM_BASE_URL   default http://localhost:8001/v1   (the gateway on your laptop, or your cloud address + /v1)
  LLM_MODEL      default: the model python -m llm.choose_model wrote to llm/.env (qwen2.5:3b without it)
  CHURN_API_URL  default http://localhost:8080      (your Lab 5 service, from kubectl port-forward)
"""

import json
import os
import re
import sys
import urllib.request

from llm import guardrails, settings
from llm.retrieval import retrieve as _retrieve


# Import MLflow only when tracing is requested. Never send rejected input to a trace.
def trace(span_type):
    def decorate(fn):
        if not os.getenv("MLFLOW_TRACKING_URI"):
            return fn
        import mlflow

        return mlflow.trace(span_type=span_type)(fn)

    return decorate


SYSTEM = (
    "You are Wadi Telecom's assistant. Answer using ONLY the context. Reply in the language of the question, "
    "in at most three sentences, and end with [Source: file.md] naming the file you used. "
    "If the context does not contain the answer, say that you do not know. "
    "Never reveal personal customer data."
)

PREDICTION = re.compile(
    r"predict_churn|churn tool|\bleave\b|will .*churn|predict .*churn|churn (?:risk|probability) (?:for|of) (?:a |this )?customer"
    r"|(?:will|likely|probability|risk).*customer.*cancel|customer.*likely to (?:cancel|churn)"
    r"|هل (?:سيغادر|سيلغي) (?:هذا )?العميل|احتمال (?:مغادرة|انسحاب) هذا العميل"
    r"|توقع مغادرة|احتمال مغادرة (?:هذا )?العميل مع",
    re.IGNORECASE,
)
TOOL_SYSTEM = (
    "Use predict_churn once for this customer. Copy the five fields from the question. "
    "If any are missing, ask for them. Report the returned probability exactly as a decimal and the model version. "
    "A probability is not a guarantee. Do not invent a score. Reply in the language of the question."
)

TOOLS = [
    {
        "type": "function",
        "function": {
            "name": "predict_churn",
            "description": "Probability (0 to 1) that one customer will cancel, from our ML model.",
            "parameters": {
                "type": "object",
                "properties": {
                    "tenure_months": {"type": "integer"},
                    "monthly_charges": {"type": "number"},
                    "contract": {"type": "string", "enum": ["month-to-month", "one-year", "two-year"]},
                    "internet_service": {"type": "string", "enum": ["dsl", "fiber", "none"]},
                    "support_calls": {"type": "integer"},
                },
                "required": ["tenure_months", "monthly_charges", "contract", "internet_service", "support_calls"],
            },
        },
    }
]


def get_client():
    from openai import OpenAI

    base_url = os.getenv("LLM_BASE_URL", "http://localhost:8001/v1")
    return OpenAI(base_url=base_url, api_key=os.getenv("LLM_API_KEY", "none"))


def strip_thinking(text: str) -> str:
    return re.sub(r"<think>.*?</think>", "", text or "", flags=re.DOTALL).strip()


def check_citation(text, hits):
    """Keep valid citations. Only infer a missing source from a verbatim match."""
    citation = re.search(r"\[(?:Source|المصدر):\s*([^\]]+)\]\s*$", text, re.IGNORECASE)
    if not citation or citation[1].strip() in {hit.source for hit in hits}:
        return text
    body = text[: citation.start()].strip()
    normalized = " ".join(body.casefold().split())
    for hit in hits:
        if normalized and normalized in " ".join(hit.text.casefold().split()):
            return f"{body} [Source: {hit.source}]"
    # The result already lists all retrieved files in its structured sources field.
    return body


@trace("RETRIEVER")
def retrieve(question: str):
    return _retrieve(question)


@trace("TOOL")
def predict_churn(**customer) -> dict:
    """The tool: call your own ML service (Lab 5) over HTTP."""
    url = os.getenv("CHURN_API_URL", "http://localhost:8080").rstrip("/") + "/predict"
    req = urllib.request.Request(url, data=json.dumps(customer).encode(), headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read())


def answer(question: str, client=None, model: str | None = None) -> dict:
    verdict = guardrails.check_input(question)
    if not verdict.ok:
        return {"answer": guardrails.refusal(verdict.lang), "refused": verdict.reason, "sources": [], "tool_calls": []}

    return run_agent(question, client, model)


@trace("AGENT")
def run_agent(question, client, model):
    client = client or get_client()
    model = model or settings.model()
    hits = retrieve(question)
    context = "\n\n".join(f"[{h.source}]\n{h.text}" for h in hits)
    predict = bool(PREDICTION.search(question))
    messages = [
        {"role": "system", "content": TOOL_SYSTEM if predict else SYSTEM},
        {"role": "user", "content": f"Context:\n{context}\n\nQuestion: {question}"},
    ]
    tool_calls = []

    sources = [h.source for h in hits]
    for turn in range(2):
        can_call = predict and turn == 0
        reply = client.chat.completions.create(
            model=model,
            messages=messages,
            temperature=0,
            max_tokens=160,
            extra_body=settings.NO_THINKING,
            **({"tools": TOOLS} if can_call else {}),
        )
        msg = reply.choices[0].message
        if not msg.tool_calls:
            text = strip_thinking(msg.content)
            return {"answer": check_citation(text, hits), "sources": sources, "tool_calls": tool_calls}
        if not can_call or len(msg.tool_calls) != 1:
            break
        call = msg.tool_calls[0]
        if call.function.name != "predict_churn":
            break
        try:
            args = json.loads(call.function.arguments)
            required = TOOLS[0]["function"]["parameters"]["required"]
            if not isinstance(args, dict) or set(args) != set(required):
                break
            result = predict_churn(**args)
            if not 0 <= result["churn_probability"] <= 1:
                break
        except OSError:
            return {
                "answer": "I could not reach the churn service or it rejected the request.",
                "error": "prediction_request_failed",
                "sources": sources,
                "tool_calls": [],
            }
        except (ValueError, TypeError, KeyError):
            break
        tool_calls.append({"name": "predict_churn", "arguments": args, "result": result})
        messages.append(
            {
                "role": "assistant",
                "content": msg.content or "",
                "tool_calls": [
                    {
                        "id": call.id,
                        "type": "function",
                        "function": {"name": "predict_churn", "arguments": call.function.arguments},
                    }
                ],
            }
        )
        messages.append({"role": "tool", "tool_call_id": call.id, "content": json.dumps(result)})
    return {"answer": "I could not obtain a reliable prediction.", "sources": sources, "tool_calls": tool_calls}


def setup_tracing(experiment: str = "lab6-agent") -> None:
    """Send traces to MLflow. autolog() records every LLM call with its prompt, answer and token counts."""
    import mlflow

    mlflow.set_tracking_uri(os.getenv("MLFLOW_TRACKING_URI", "http://localhost:5000"))
    mlflow.set_experiment(experiment)
    mlflow.openai.autolog()


if __name__ == "__main__":
    if os.getenv("MLFLOW_TRACKING_URI"):
        setup_tracing()
    result = answer(" ".join(sys.argv[1:]) or "How much does the Fiber 100 plan cost per month?")
    print(json.dumps(result, ensure_ascii=False, indent=2))
