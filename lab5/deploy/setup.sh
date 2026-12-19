#!/usr/bin/env bash
set -euo pipefail
if [[ -n "${GHCR_CONFIG:-}" && "$GHCR_CONFIG" != /* ]]; then
  GHCR_CONFIG="$PWD/$GHCR_CONFIG"
fi
cd "$(dirname "${BASH_SOURCE[0]}")/.."
minikube start --driver=docker --cpus="${CPUS:-4}" --memory="${MEMORY:-6g}" --addons=metrics-server
[[ "$(kubectl config current-context)" == minikube ]] || { echo "Expected the minikube context" >&2; exit 1; }
bash deploy/metrics.sh
kubectl get nodes                                                                          # STATUS should be Ready
# Gateway API with Envoy Gateway (the modern replacement for Ingress)
helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm --version v1.9.2 -n envoy-gateway-system --create-namespace --wait --timeout 12m

# Prometheus and Grafana settings live in monitoring/values.yaml.
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
# Keep the distributed values file intact. Never deploy its public classroom password.
tmp=$(mktemp -d)
trap 'rm -f "$tmp/key" "$tmp/cert" "$tmp/grafana"; rmdir "$tmp"' EXIT
if kubectl -n monitoring get secret monitoring-grafana >/dev/null 2>&1; then
  kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 -d >"$tmp/grafana"
  test -s "$tmp/grafana"
else
  openssl rand -hex 24 | tr -d '\n' >"$tmp/grafana"
fi
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack --version 96.2.1 \
  -n monitoring --create-namespace -f monitoring/values.yaml \
  --set-file grafana.adminPassword="$tmp/grafana" \
  --set grafana.sidecar.datasources.uid=prometheus \
  --set grafana.sidecar.dashboards.searchNamespace=monitoring \
  --set prometheus.prometheusSpec.serviceMonitorSelectorNilUsesHelmValues=true \
  --set prometheus.prometheusSpec.ruleSelectorNilUsesHelmValues=true \
  --set-json 'prometheus.prometheusSpec.serviceMonitorNamespaceSelector={"matchExpressions":[{"key":"kubernetes.io/metadata.name","operator":"In","values":["monitoring","churn"]}]}' \
  --set-json 'prometheus.prometheusSpec.ruleNamespaceSelector={"matchExpressions":[{"key":"kubernetes.io/metadata.name","operator":"In","values":["monitoring","churn"]}]}' \
  --wait --timeout 12m

# Argo CD
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -n argocd --server-side --force-conflicts -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.5.4/manifests/install.yaml
kubectl -n argocd rollout status deploy/argocd-server --timeout=300s
# Envoy's chart normally installs these CRDs. Verify discovery before continuing.
for crd in gatewayclasses gateways httproutes; do
  kubectl wait --for=condition=Established "crd/$crd.gateway.networking.k8s.io" --timeout=120s
done
kubectl apply -f deploy/platform/gatewayclass.yaml
kubectl apply -f deploy/base/namespace.yaml
if [[ -n "${GHCR_CONFIG:-}" ]]; then
  kubectl -n churn create secret generic ghcr-pull --type=kubernetes.io/dockerconfigjson \
    --from-file=".dockerconfigjson=$GHCR_CONFIG" --dry-run=client -o yaml | kubectl apply --server-side -f -
  kubectl -n churn patch serviceaccount default --type strategic -p '{"imagePullSecrets":[{"name":"ghcr-pull"}]}'
fi
if ! kubectl -n churn get secret churn-tls >/dev/null 2>&1; then
  openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj /CN=localhost \
    -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' -keyout "$tmp/key" -out "$tmp/cert"
  kubectl -n churn create secret tls churn-tls --key="$tmp/key" --cert="$tmp/cert"
fi
kubectl apply -f deploy/argocd/project.yaml
if [[ -n "${VERIFY_REVISION:-}" ]]; then
  # Only disposable verification clusters pin a revision. The local lab follows main.
  revision=$VERIFY_REVISION
  [[ "$revision" =~ ^[0-9a-f]{40}$ && "$revision" == "$(git rev-parse HEAD)" ]] || exit 1
  sed "s/targetRevision: main/targetRevision: $revision/" deploy/argocd/application.yaml | kubectl apply -f -
else
  revision=$(git ls-remote --exit-code https://github.com/Ranee60m/ai381-portfolio.git refs/heads/main | cut -f1)
  kubectl apply -f deploy/argocd/application.yaml
fi
kubectl -n argocd annotate application churn-api argocd.argoproj.io/refresh=hard --overwrite
kubectl -n argocd wait application/churn-api --for=jsonpath='{.status.sync.revision}'="$revision" --timeout=6m
kubectl -n argocd wait application/churn-api --for=jsonpath='{.status.sync.status}'=Synced --timeout=6m
kubectl -n churn rollout status deployment/churn-api --timeout=5m
kubectl apply -f monitoring/slo-rules.yaml
kubectl -n monitoring create configmap churn-dashboard --from-file=monitoring/dashboard.json --dry-run=client -o yaml |
  kubectl label --local -f - grafana_dashboard=1 -o yaml | kubectl apply -f -
kubectl -n churn get pods,hpa,gateway,httproute
kubectl -n argocd get applications
