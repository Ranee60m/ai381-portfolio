# Lab 6 · Evaluation evidence

Every run covers the same [20 questions](../llm/eval/golden.jsonl) with Qwen 2.5 3B, including the two requests to the Lab 5 prediction service. The [workflow](../../.github/workflows/llm-eval.yml) checks both exact match and the normalized 1–5 judge score. The JSON files preserve each answer, its retrieved sources and the judge's raw reply.

| Run | Exact | Arabic | English | Judge | Minimum | Result |
|---|---:|---:|---:|---:|---:|---|
| [Workspace](llm_eval.json) | 20/20 | 5/5 | 15/15 | 1.00 | 0.80 | Pass |
| [GitHub Actions](ci.json) · [job log](https://github.com/Ranee60m/ai381-portfolio/actions/runs/50920692245/job/157188560694) | 20/20 | 5/5 | 15/15 | 0.95 | 0.80 | Pass |
| [Missing privacy document](ci-regression.json) · [job log](https://github.com/Ranee60m/ai381-portfolio/actions/runs/50876053375/job/157035295248) | 18/20 | 5/5 | 13/15 | 0.90 | 0.99 | Rejected |

The two CI reports are copies of the respective `golden-report` artifacts. The [passing PR](https://github.com/Ranee60m/ai381-portfolio/pull/17) was merged. The [demonstration PR](https://github.com/Ranee60m/ai381-portfolio/pull/18) was closed without merging.

## What the scores missed

**Question 10.** In CI the answer was “The Fiber 100 plan costs 25 JOD per month.” This matches the [price list](../llm/docs/01_plans.md), but the judge returned `SCORE: 1`. The rubric maps that grade to zero, which reduced the mean by 0.05. The model did not give a reason. This is a useful case for human review before changing the agent.

**Questions 15 and 16.** The demonstration raised the gate to 0.99 and withheld the privacy file on the disposable runner. The agent said it did not know the retention period and misapplied a retention offer to a question about identifiers. Both answers failed. Changing the threshold alone would not reproduce a loss of retrieval context. The main branch retains [the privacy source](../llm/docs/05_privacy.md).

**Tool cases.** Compare the inputs, returned model version and numeric output in rows 17 and 18. The two customers had predicted probabilities of 0.824 and 0.017. The [trace](trace-agent.png) shows the first customer, and the [span export](trace.json) gives the token counts and times.

[Lab instructions](../README.md) · [Benchmark and pricing](../COST.md) · [Dashboard](dashboard.png) · [Refusals](refusals.json)
