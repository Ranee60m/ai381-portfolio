import json
from collections import Counter

from llm.eval.run_eval import HERE, correct, exact, summarize

GOLDEN = [json.loads(line) for line in (HERE / "golden.jsonl").read_text(encoding="utf-8").splitlines()]


def test_golden_set():
    assert len({r["id"] for r in GOLDEN}) == len(GOLDEN) >= 20
    assert len({r["question"] for r in GOLDEN}) == len(GOLDEN)
    assert sum(r["lang"] == "ar" for r in GOLDEN) >= 5
    counts = Counter(r["type"] for r in GOLDEN)
    assert counts["rag"] >= 16 and counts["tool"] >= 2 and counts["refusal"] >= 2
    assert all(r["expected"] and all(r["expected"]) for r in GOLDEN)


def test_numeric_boundaries_and_arabic_digits():
    assert exact("السعر ٢٥ ديناراً.", ["25"])
    assert exact("٢٠ ٪", ["20%"])
    assert not exact("125, 25.5 or 0.25 [Source: 25.md]", ["25"])
    assert not exact("phone", ["phone", "card"], "all")


def test_tool_answers_require_the_correct_customer_and_prediction():
    row = next(r for r in GOLDEN if r["type"] == "tool")
    out = {"answer": row["expected"][0], "tool_calls": []}
    assert not correct(row, out)
    call = {
        "name": "predict_churn",
        "arguments": row["customer"],
        "result": {"churn_probability": float(out["answer"]), "model_version": "local"},
    }
    out["tool_calls"].append(call)
    assert correct(row, out)
    call["arguments"] = {**row["customer"], "tenure_months": 0}
    assert not correct(row, out)


def test_gate_enforces_both_metrics_and_allows_exact_only():
    rows = [{"lang": "ar", "exact": True, "judge": 0.75}]
    assert summarize(rows, 0.75, "test")["passed"]
    assert not summarize(rows, 0.80, "test")["passed"]
    rows[0].update(judge=None)
    assert summarize(rows, 0.80, "test")["passed"]
    rows[0].update(exact=False, judge=1.0)
    assert not summarize(rows, 0.80, "test")["passed"]


def test_judge_accepts_one_unambiguous_grade():
    from llm.eval.run_eval import parse_grade

    assert parse_grade("SCORE: 5") == 1
    assert parse_grade("3") == 0.5
    assert parse_grade("SCORE: 4.5") == 0
    assert parse_grade("SCORE: 5 or 1") == 0
