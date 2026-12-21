# AI381 Portfolio

## Lab 6 — LLM serving, tracing and evaluation

[Run the bilingual agent](lab6/README.md) · [Benchmarks and cost](lab6/COST.md) · [MLflow trace](lab6/reports/trace-agent.png) · [Evaluation](lab6/reports/llm_eval.json) · [Dashboard](lab6/reports/dashboard.png)

The agent uses Qwen with Ollama and calls the Lab 5 churn API. The Option B workflow publishes the model image to GHCR and measures it at 2 vCPU and 4 GiB.

## Lab 5 — Kubernetes, GitOps and observability

Start in [lab5/](lab5/README.md) for setup, deployment, rollback and monitoring. The service uses the model from [Lab 3](lab3/README.md).

[Dashboard](lab5/monitoring/dashboard.json) · [Drift report](lab5/reports/drift_report.html) · [Cost estimate](lab5/COST.md) · [Verification](lab5/reports/README.md)

```bash
cd lab5
bash deploy/setup.sh
```

## Lab 4 — Your Cloud as Code (Terraform)

[Run the Lab 3 champion with Terraform and Docker](lab4/README.md) · [Infrastructure](lab4/infra-local/) · [Pull request checks](.github/workflows/terraform-local.yml)

## Lab 3 — Tracked, Gated and Shipped (local Docker)

The completed Lab 3 lives in [lab3/](lab3/README.md). Lab 2 remains in its existing folder.

```bash
cd lab3
bash scripts/run_local.sh
```

See [model selection](lab3/MODEL_SELECTION.md), [execution evidence](lab3/evidence/README.md). The Lab 3 training workflow compares to `lab3/artifacts/champion.json` on the PR base branch, and only builds its champion image after a successful gate.

---

# AI381 Portfolio — Lab 2: Container & CI

[![Lab 2 CI](https://github.com/Ranee60m/ai381-portfolio/actions/workflows/lab2-ci.yml/badge.svg?branch=main)](https://github.com/Ranee60m/ai381-portfolio/actions/workflows/lab2-ci.yml)

## Project Overview

This project implements a Customer Churn Prediction API using Python, scikit-learn, and FastAPI.

The model is packaged as a Docker container and automatically tested, scanned, and published through GitHub Actions.

## Technologies

- Python 3.13
- FastAPI and Pydantic
- scikit-learn
- pytest and Ruff
- Docker
- GitHub Actions
- Trivy Security Scanner
- GitHub Container Registry (GHCR)

## Run the Service with One Command

From the repository root, with Docker running:

```bash
docker build -t ai381-churn ./lab2 && docker run --rm -p 8000:8000 ai381-churn
```

The API will be available at:

http://localhost:8000

Interactive API documentation:

http://localhost:8000/docs

## API Endpoints

### GET /health

Checks whether the API is running.

Expected response:

```json
{
  "status": "ok"
}
```

### POST /predict

Predicts customer churn probability.

Example request:

```json
{
  "tenure_months": 12,
  "monthly_charges": 89.9,
  "support_calls": 3,
  "contract": "month-to-month",
  "internet_service": "fiber"
}
```

The response includes `churn_probability`, a value between 0 and 1.

## Automated Tests

The project includes pytest tests covering:

- Health endpoint response
- Model loading
- Invalid input validation
- Valid prediction response
- Prediction probability range

Run tests locally from the `lab2` directory:

```bash
python -m pytest tests/ -v
```

## Continuous Integration

GitHub Actions runs the following pipeline:

**Pull Requests to main**
- Run Ruff lint checks
- Run pytest tests

**Pushes to main**
- Build the Docker image
- Scan the image with Trivy
- Push the image to GHCR using the commit SHA as its tag
- Display the published image digest

## Docker Security

The Dockerfile uses a multi-stage build, runs the application as a non-root user, and includes a HEALTHCHECK.

Trivy scans for HIGH and CRITICAL vulnerabilities using the configured CI security policy.

## Repository Structure

```text
ai381-portfolio/
├── .github/workflows/lab2-ci.yml
├── lab2/
│   ├── Dockerfile
│   ├── requirements.txt
│   ├── model.joblib
│   ├── data/
│   ├── src/
│   │   ├── app/main.py
│   │   └── train/train.py
│   └── tests/test_api.py
└── README.md
```

## Branch Protection

The `main` branch requires pull requests and successful `Lint and pytest` status checks before merging.

## Course

AI381 — Machine Learning Operations

Lab 2 — Bring Your Own Model: Container + CI
