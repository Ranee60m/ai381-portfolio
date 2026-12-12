# Lab 5 · Churn API on Kubernetes

Run from the repository root on Linux or WSL2 with Docker, minikube, kubectl, Helm 3 and Git. The Lab 5 serving layer in deploy/image uses Lab 3's tracked model and metadata. The API observes exceptions as 500s, limits route labels and has a histogram boundary at the 300 ms SLO.

## First release

1. Merge the lab5 PR into main after reviewing checks. The ci workflow builds the existing champion, smoke-tests a restricted container, scans it and publishes a seven-character SHA tag on main. The disposable PR cluster tests only core Kubernetes objects with a local image. It excludes Gateway and monitoring CRDs and has no Argo CD.
2. Check Actions → ci → gitops-bump. The initial f82b05d tag identifies the source baseline and is not a published release. Wait for a **successful tag commit** before installing. The bot retries concurrent writes and skips superseded releases. If protection blocks the bot, use a repository secret GITOPS_TOKEN with Contents write and an identity allowed by branch rules, or submit the tag update by PR. Never put a token in Git.
3. Verify anonymous pull access to the GHCR package or configure a pull secret. A public repository does not guarantee a public image. Pull main locally.

```bash
git switch main
git pull --ff-only
grep newTag deploy/base/kustomization.yaml
kubectl kustomize deploy/base
bash deploy/setup.sh
```

Use a fresh local minikube profile with adequate disk space. The script selects minikube, installs Envoy Gateway, Prometheus, Grafana and Argo CD, registers the application and provisions the dashboard and SLO rules. On a smaller machine use `CPUS=2 MEMORY=4g bash deploy/setup.sh`. Check all pods and events if a wait expires.

## Healthy rollout

```bash
kubectl get pods -A
kubectl -n churn get pods,hpa,svc,gateway,httproute
kubectl -n churn describe pods -l app=churn-api
kubectl -n argocd get applications
kubectl -n churn port-forward svc/churn-api 8080:80
# another shell
curl -fsS localhost:8080/health
curl -fsS localhost:8080/predict -H 'Content-Type: application/json' -d @lab3/sample_request.json
curl -fsS localhost:8080/metrics | grep churn_prediction_probability_count
```

The startup probe allows about 60 seconds for model loading. Readiness removes an unhealthy pod from traffic. Liveness restarts a stuck container. UID 10001, dropped capabilities, seccomp and a read-only root limit damage from a compromised process. Only /tmp is mounted writable. Requests reserve scheduling capacity. CPU limits can throttle and memory limits can cause OOM kills.

## GitOps demonstration on the lab cluster

Forward svc/argocd-server in argocd with 8443:443. Open https://localhost:8443 as admin. Retrieve the initial password privately with `kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d`. Keep credentials out of recordings.

Merge a small change under deploy/image via PR. Compare the ci SHA, bot commit, Argo revision and /health model_version. Argo ignores replicas so the HPA can change them. For the controlled failure, use only a dedicated lab deployment with no other consumers of main.

```bash
git switch main && git pull --ff-only
git switch -c lab5-bad-release
sed -i 's/^    newTag:.*/    newTag: this-tag-does-not-exist/' deploy/base/kustomization.yaml
git commit -am "Lab 5 controlled missing image"
git push -u origin lab5-bad-release
# Open a PR and squash merge. Wait for Argo sync.
kubectl -n churn get pods
kubectl -n churn get events --sort-by=.lastTimestamp
curl -fsS localhost:8080/health
git switch main && git pull --ff-only
git log -3 --oneline -- deploy/base/kustomization.yaml
# Substitute the verified squash commit SHA below.
git switch -c lab5-recovery
git revert --no-edit BAD_SQUASH_SHA
git push -u origin lab5-recovery
# Merge the recovery PR. Wait for Argo to observe the revert.
kubectl -n argocd get applications
kubectl -n churn rollout status deploy/churn-api
```

A missing tag should produce ErrImagePull then ImagePullBackOff. With maxUnavailable zero and one surge slot the old pods remain available, at the cost of extra capacity. Synced can coexist with Progressing or Degraded. A direct rollout undo would conflict with Argo self-healing.

## Observe traffic

Run these in separate shells. Read the Grafana admin password privately with `kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 -d`.

```bash
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
kubectl -n churn get hpa -w
bash loadtest/run.sh
```

Open http://localhost:3000/d/churn-lab5 and http://localhost:9090/alerts. Check Prometheus targets first. The four panels show request rate, p95 seconds, 5xx fraction and cumulative probability buckets. During idle periods a missing ratio is not proof of availability. The five-minute SLO targets at least 99% non-5xx responses and p95 under 300 ms. A breach lasting two minutes triggers an alert. The lab definition counts 4xx as available, so check k6 status 200 separately.

k6 ramps to 20 then 60 users and back to zero over three minutes. It uses cluster DNS and fresh connections to distribute load. A failed threshold produces a nonzero exit. Record actual p95, failure fraction and replica count. The HPA targets 60% of 100m CPU requested per pod (60m), between two and six pods. Investigate unknown CPU with kubectl top pods -n churn. Scaling can lag bursts and cannot fix a slow downstream service.

## Drift and reflection

```bash
python3.12 -m venv .venv
.venv/bin/pip install -r requirements-mlops.txt
.venv/bin/python drift/drift_report.py
```

Download and open [the generated HTML](reports/drift_report.html) locally. Against churn_v1, 500 synthetic requests (seed 7) shifted 3 of 5 features. Normalized Wasserstein distance was 0.981 for tenure and 0.451 for charges. Contract mix also shifted (Jensen-Shannon distance 0.108). Check billing units, schema and acquisition channels first. Compare performance on newly labeled customers before retraining. Feature drift alone cannot establish accuracy loss.

Review [COST.md](COST.md). For the recording, follow the assignment's identity and timing requirements. Explain one observed failure, the evidence that diagnosed it and a trade-off in the fix. Keep personal identifiers outside this public repository.

## Local gateway and access

Install OpenSSL. The installer creates the restricted namespace separately from Argo CD, which can manage only the listed namespaced resource types. For private GHCR, supply a dedicated Docker config JSON containing only a read-only GHCR credential via `GHCR_CONFIG=/secure/path/config.json bash deploy/setup.sh`. Keep this file outside Git. Public images need no credentials.

The gateway terminates TLS with a local 30-day certificate for localhost. Only /health and /predict are routed. Prometheus scrapes /metrics internally. The extra alert covers missing or down scrape targets. With the Envoy service forwarded locally from 443 to 9443, test with:

```bash
kubectl -n churn get secret churn-tls -o jsonpath='{.data.tls\.crt}' | base64 -d > /tmp/churn-ca.crt
curl --cacert /tmp/churn-ca.crt https://localhost:9443/health
```
