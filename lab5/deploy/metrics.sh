#!/usr/bin/env bash
# Use a 15-second sampling window on the lab's minikube metrics-server.
set -euo pipefail
[[ "$(kubectl config current-context)" == minikube ]] || exit 1
kubectl -n kube-system wait --for=create deployment/metrics-server --timeout=120s
args=$(kubectl -n kube-system get deployment metrics-server -o json |
  python3 -c 'import json,sys
container = json.load(sys.stdin)["spec"]["template"]["spec"]["containers"][0]
args = [a for a in container.get("args", []) if not a.startswith("--metric-resolution=")]
args.append("--metric-resolution=15s")
print(json.dumps([{"op":"add","path":"/spec/template/spec/containers/0/args","value":args}]))')
kubectl -n kube-system patch deployment metrics-server --type=json -p "$args"
kubectl -n kube-system rollout status deployment/metrics-server --timeout=180s
