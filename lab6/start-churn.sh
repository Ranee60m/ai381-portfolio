#!/usr/bin/env bash
# Serve the actual Lab 5 app and Lab 3 champion, without a Kubernetes cluster.
set -euo pipefail
cd "$(dirname "$0")"
export MODEL_DIR="$PWD/../lab3/artifacts"
export PYTHONPATH="$PWD/../lab3${PYTHONPATH:+:$PYTHONPATH}"
exec python -m uvicorn main:app --app-dir ../lab5/deploy/image --host 127.0.0.1 --port "${CHURN_PORT:-18080}"
