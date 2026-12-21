#!/usr/bin/env bash
# Read-only checks against the running API and this directory's local state.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/infra-local"
api=$(terraform output -raw container_name)
url=$(terraform output -raw app_url)
image=$(terraform output -raw image)

docker inspect "$api" --format '{{.Name}} {{.State.Health.Status}} {{json .Config.Labels}}'
test "$(docker inspect "$api" --format '{{.State.Health.Status}}')" = healthy
test "$(docker inspect "$api" --format '{{.Image}}')" = "$(docker image inspect "$image" --format '{{.Id}}')"

python3 - "$url" "${image##*:}" <<'PY'
import json
import sys
import urllib.request
from pathlib import Path

url, version = sys.argv[1:]
champion = json.loads(Path("../../lab3/artifacts/champion.json").read_text())
with urllib.request.urlopen(url + "/health", timeout=5) as response:
    health = json.load(response)
print("/health", health["status"], health["model_version"], health["mlflow_run_id"])
if health["status"] != "ok" or health["model_version"] != version:
    sys.exit("Unexpected API status or build version")
for key in ("mlflow_run_id", "data_sha256"):
    if health[key] != champion[key]:
        sys.exit(f"Lab 3 champion mismatch for {key}")

customer = {
    "tenure_months": 12, "monthly_charges": 89.9, "support_calls": 3,
    "contract": "month-to-month", "internet_service": "fiber",
}
request = urllib.request.Request(
    url + "/predict", data=json.dumps(customer).encode(),
    headers={"Content-Type": "application/json"},
)
with urllib.request.urlopen(request, timeout=5) as response:
    prediction = json.load(response)
print("/predict", prediction)
if prediction["model_version"] != version or not 0 <= prediction["churn_probability"] <= 1:
    sys.exit("Unexpected prediction")
PY

# Nonzero on either a planning error (1) or pending changes (2).
terraform plan -detailed-exitcode -input=false -no-color
