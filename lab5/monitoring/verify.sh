#!/usr/bin/env bash
# Run after deploy/setup.sh in a fresh lab cluster.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
[[ "$(kubectl config current-context)" == minikube ]] || exit 1
tmp=$(mktemp -d)
pids=()
cleanup() {
  for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
  rm -f "$tmp"/{api,prom,grafana,tunnel,cert,health,dashboard}
  rmdir "$tmp"
}
trap cleanup EXIT
minikube tunnel >"$tmp/tunnel" 2>&1 &
pids+=("$!")
kubectl -n monitoring wait --for=condition=Ready pod -l app.kubernetes.io/name=prometheus --timeout=240s
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 19090:9090 >"$tmp/prom" 2>&1 &
pids+=("$!")
kubectl -n monitoring port-forward svc/monitoring-grafana 13000:80 >"$tmp/grafana" 2>&1 &
pids+=("$!")
kubectl -n argocd wait application/churn-api --for=jsonpath='{.status.health.status}'=Healthy --timeout=240s
kubectl -n argocd get application churn-api -o custom-columns=SYNC:.status.sync.status,REVISION:.status.sync.revision,HEALTH:.status.health.status
gateway=$(kubectl -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owning-gateway-name=churn-gateway -o jsonpath='{.items[0].metadata.name}')
kubectl -n envoy-gateway-system port-forward "svc/$gateway" 19443:443 >"$tmp/api" 2>&1 &
pids+=("$!")
kubectl -n churn get secret churn-tls -o jsonpath='{.data.tls\.crt}' | base64 -d >"$tmp/cert"
api() { local endpoint=$1; shift; curl --connect-timeout 4 --max-time 12 -fsS --cacert "$tmp/cert" "https://localhost:19443/$endpoint" "$@"; }
curl --connect-timeout 4 --max-time 12 -fsS --retry 12 --retry-all-errors --retry-delay 3 --cacert "$tmp/cert" https://localhost:19443/health >"$tmp/health"
tag=$(awk '/newTag:/{print $2}' deploy/base/kustomization.yaml | tr -d "\"'")
jq -e --arg tag "$tag" '.status=="ok" and .model_version==$tag' "$tmp/health"
echo "Serving $tag via HTTPS"
test "$(curl --connect-timeout 4 --max-time 12 -sS --cacert "$tmp/cert" -o /dev/null -w '%{http_code}' https://localhost:19443/metrics)" = 404
password=$(kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 -d)
curl --connect-timeout 4 --max-time 12 -fsS --retry 18 --retry-all-errors --retry-delay 4 -u "admin:$password" http://127.0.0.1:13000/api/dashboards/uid/churn-lab5 >"$tmp/dashboard"
unset password
jq -e '.dashboard.panels | length == 4 and any(.[];
  .title == "Prediction distribution" and .type == "heatmap" and
  .options.calculate == false and .targets[0].format == "heatmap" and
  (.targets[0].expr | contains("churn_prediction_probability_bucket{")))' "$tmp/dashboard"
jq -r '.dashboard.panels[].title' "$tmp/dashboard"
query() {
  curl --connect-timeout 4 --max-time 12 -fsSG http://127.0.0.1:19090/api/v1/query --data-urlencode "query=$1" |
    jq -e '.status=="success" and (.data.result|length)>0 and all(.data.result[]; .value[1]!="NaN")' >/dev/null
}
# Keep sending traffic while the discovery, scrape and recording intervals elapse.
for attempt in {1..36}; do
  api predict -H 'Content-Type: application/json' -d @../lab3/sample_request.json | jq -e '.churn_probability >= 0 and .churn_probability <= 1' >/dev/null
  if query 'churn:availability:ratio_5m' && query 'churn:latency_p95:5m'; then
    ready=0
    while read -r expr; do
      if query "$expr"; then ready=$((ready+1)); fi
    done < <(jq -r '.dashboard.panels[].targets[0].expr' "$tmp/dashboard")
    if [[ "$ready" == 4 ]]; then
      curl --connect-timeout 4 --max-time 12 -fsS http://127.0.0.1:19090/api/v1/rules |
        jq -e '[.data.groups[] | select(.name=="churn-api-slo") | .rules[] |
          select(.type=="alerting" and .health=="ok") | .name] | sort |
          select(. == ["ChurnApiAvailabilitySLOBreach", "ChurnApiLatencySLOBreach", "ChurnApiNoHealthyTargets"])'
      echo 'Four dashboard queries returned data and both SLO recordings are available.'
      exit 0
    fi
  fi
  sleep 5
done
echo 'Timed out waiting for live Prometheus data' >&2
exit 1
