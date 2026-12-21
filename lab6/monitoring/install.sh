#!/usr/bin/env bash
# Extend an existing Lab 5 stack without resetting the admin password or selectors.
set -euo pipefail
cd "$(dirname "$0")"
helm upgrade monitoring prometheus-community/kube-prometheus-stack --version 96.2.1 \
  --kube-context minikube -n monitoring --reuse-values -f values-llm.yaml --wait --timeout 12m
kubectl --context minikube -n monitoring create configmap churn-llm-dashboard \
  --from-file=churn-llm.json=dashboard.json --dry-run=client -o yaml |
  kubectl label --local -f - grafana_dashboard=1 -o yaml |
  kubectl --context minikube -n monitoring apply -f -
