#!/usr/bin/env bash
# Run only on a dedicated minikube lab. No broken revision is pushed to main.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
[[ "$(kubectl config current-context)" == minikube ]]
[[ -z "$(git status --porcelain --untracked-files=no)" ]] || { echo "Commit tracked changes first." >&2; exit 1; }
base=$(git rev-parse HEAD)
app() { kubectl -n argocd "$@"; }
original=$(app get application churn-api -o jsonpath='{.spec.source.targetRevision}')
[[ "$original" == main || "$original" == "$base" ]]
[[ "$(app get application churn-api -o jsonpath='{.status.sync.revision}')" == "$base" ]]
[[ "$(app get application churn-api -o jsonpath='{.spec.source.path}')" == lab5/deploy/base ]]
[[ "$(app get application churn-api -o jsonpath='{.spec.source.repoURL}')" == https://github.com/Ranee60m/ai381-portfolio.git ]]
[[ "$(git remote get-url --push origin)" =~ ^(https://github.com/|git@github.com:)Ranee60m/ai381-portfolio(\.git)?$ ]]
branch="lab5-drill/${GITHUB_RUN_ID:-local}-$(openssl rand -hex 5)"
work=$(mktemp -d)
track() {
  app patch application churn-api --type merge -p "$(jq -nc --arg ref "$1" '{spec:{source:{targetRevision:$ref}}}')" || return 1
  app annotate application churn-api argocd.argoproj.io/refresh=hard --overwrite
}
restore() {
  for attempt in 1 2 3; do
    if track "$original" && [[ "$(app get application churn-api -o jsonpath='{.spec.source.targetRevision}')" == "$original" ]]; then
      changed=
      return 0
    fi
    sleep 3
  done
  echo "Could not restore Argo revision $original. Inspect the churn-api Application." >&2
  return 1
}
wait_revision() {
  app wait application/churn-api --for=jsonpath='{.status.sync.revision}'="$1" --timeout=5m
  app wait application/churn-api --for=jsonpath='{.status.sync.status}'=Synced --timeout=4m
}
show() {
  app get application churn-api -o custom-columns=REF:.spec.source.targetRevision,REVISION:.status.sync.revision,SYNC:.status.sync.status,HEALTH:.status.health.status
  kubectl -n churn get pods -l app=churn-api
}
cleanup() {
  local rc=$?
  if [[ -n "${changed:-}" ]]; then restore || rc=1; fi
  if [[ -n "${pending:-}" ]]; then
    if [[ "$(demo rev-parse HEAD)" == "$bad" ]]; then demo revert --no-edit "$bad" || true; fi
    if demo diff --quiet "$base" HEAD; then demo push origin "HEAD:refs/heads/$branch" || true; fi
  fi
  if [[ -n "${forward:-}" ]]; then kill "$forward" 2>/dev/null || true; fi
  if [[ -n "${tunnel:-}" ]]; then kill "$tunnel" 2>/dev/null || true; fi
  git worktree remove "$work/repo" 2>/dev/null || true
  rm -f "$work/forward" "$work/tunnel"
  rmdir "$work" 2>/dev/null || true
  if [[ -n "${locked:-}" ]]; then app delete configmap churn-rollback-lock --ignore-not-found || rc=1; fi
  exit "$rc"
}
trap cleanup EXIT
app create configmap churn-rollback-lock --from-literal=branch="$branch"
locked=yes
[[ "$(app get application churn-api -o jsonpath='{.spec.source.targetRevision}')" == "$original" ]]
git worktree add --detach "$work/repo" "$base"
demo() { git -C "$work/repo" "$@"; }
minikube tunnel >"$work/tunnel" 2>&1 &
tunnel=$!
app wait application/churn-api --for=jsonpath='{.status.health.status}'=Healthy --timeout=4m
show
manifest=lab5/deploy/base/kustomization.yaml
deploy=lab5/deploy/base/deployment.yaml
tag=$(awk '/newTag:/{print $2}' "$manifest" | tr -d '"')
[[ "$tag" =~ ^[0-9a-f]{7}$ ]]
sed -i 's/^    newTag:.*/    newTag: this-tag-does-not-exist/' "$work/repo/$manifest"
# Speed up the Degraded condition for this drill only.
sed -i '/^  revisionHistoryLimit:/a\  progressDeadlineSeconds: 90' "$work/repo/$deploy"
demo commit -m "Lab 5 drill: request a missing image" -- "$manifest" "$deploy"
bad=$(demo rev-parse HEAD)
demo push origin "HEAD:refs/heads/$branch"
pending=yes
changed=yes
track "$branch"
wait_revision "$bad"
kubectl -n churn wait deploy/churn-api --for=condition=Progressing=False --timeout=4m
kubectl -n churn get deploy churn-api -o json |
  jq -e '.status.conditions[] | select(.type=="Progressing" and .reason=="ProgressDeadlineExceeded")'
app wait application/churn-api --for=jsonpath='{.status.health.status}'=Degraded --timeout=4m
show
kubectl -n churn get pods -l app=churn-api -o json | jq -e 'any(.items[];
  (.spec.containers[0].image | endswith(":this-tag-does-not-exist")) and
  (.status.containerStatuses[0].state.waiting.reason | .=="ImagePullBackOff" or .=="ErrImagePull"))'
test "$(kubectl -n churn get deploy churn-api -o jsonpath='{.status.availableReplicas}')" -ge 2
kubectl -n churn port-forward svc/churn-api 18080:80 >"$work/forward" 2>&1 &
forward=$!
curl --retry 10 --retry-all-errors --retry-delay 1 -fsS http://127.0.0.1:18080/health |
  jq -e --arg tag "$tag" 'select(.status=="ok" and .model_version==$tag) | {status,model_version}'
demo revert --no-edit "$bad"
good=$(demo rev-parse HEAD)
demo diff --exit-code "$base" "$good"
demo push origin "HEAD:refs/heads/$branch"
pending=
track "$branch"
wait_revision "$good"
kubectl -n churn rollout status deploy/churn-api --timeout=4m
app wait application/churn-api --for=jsonpath='{.status.health.status}'=Healthy --timeout=4m
show
echo "Rollback branch: $branch"
demo log -2 --oneline
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  url="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/commit"
  echo "[Broken rollout]($url/$bad) → [git revert]($url/$good). Argo CD reconciled both revisions. Two replicas stayed available at failure." >> "$GITHUB_STEP_SUMMARY"
fi
restore
if [[ "$original" == main ]]; then base=$(git ls-remote --exit-code origin refs/heads/main | cut -f1); fi
wait_revision "$base"
app wait application/churn-api --for=jsonpath='{.status.health.status}'=Healthy --timeout=4m
show
