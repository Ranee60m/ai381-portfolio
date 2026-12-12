#!/usr/bin/env bash
set -euo pipefail
# Route each connection through the Service so newly ready replicas receive traffic.
pod="k6-$(openssl rand -hex 10)"
kubectl -n default run "$pod" --image=grafana/k6:1.2.3 --restart=Never \
  --env=URL=http://churn-api.churn.svc.cluster.local --command -- sleep 600
trap 'kubectl -n default delete pod "$pod" --wait=false' EXIT
kubectl -n default wait --for=condition=Ready "pod/$pod" --timeout=120s
kubectl -n default exec -i "$pod" -- k6 run --quiet - <loadtest/k6.js &
pid=$!
while kill -0 "$pid" 2>/dev/null; do
  kubectl -n churn get hpa
  sleep 15
done
wait "$pid"
