#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
id=$(docker run -d --read-only --tmpfs /tmp --cap-drop ALL --security-opt no-new-privileges -p 127.0.0.1::8000 "$1")
trap 'docker logs "$id"; docker stop "$id" >/dev/null; docker rm "$id" >/dev/null' EXIT
url="http://$(docker port "$id" 8000/tcp | head -1)"
curl -fsS --retry 25 --retry-all-errors --retry-delay 2 "$url/health"
curl -fsS -D - -o /dev/null "$url/health" | grep -i '^cache-control: no-store'
curl -fsS "$url/predict" -H 'Content-Type: application/json' -d @../lab3/sample_request.json | python -c 'import json,sys; assert 0 <= json.load(sys.stdin)["churn_probability"] <= 1'
metrics=$(curl -fsS "$url/metrics")
grep -F 'http_requests_total{path="/predict",status="200"}' <<<"$metrics"
grep '^churn_prediction_probability_count ' <<<"$metrics"
grep '^http_request_duration_seconds_bucket.*path="/predict"' <<<"$metrics"
