#!/usr/bin/env bash
# Reject stale release candidates without preventing intentional Git reverts.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
candidate=${1:?expected full image source commit}
[[ "$candidate" =~ ^[a-f0-9]{40}$ ]]
git fetch --no-tags origin refs/heads/main:refs/remotes/origin/main
main=$(git rev-parse origin/main)
git merge-base --is-ancestor "$candidate" "$main"
if ! git diff --quiet "$candidate" "$main" -- lab5/deploy/image lab3/src lab3/artifacts lab3/requirements.txt lab3/Dockerfile .github/workflows/ci.yml; then
  echo "A newer image source change supersedes $candidate" >&2
  exit 1
fi
manifest=lab5/deploy/base/kustomization.yaml
active=$(git show "$main:$manifest" | awk '/newTag:/{print $2}' | tr -d '"')
[[ "$active" =~ ^[a-f0-9]{7}$ ]]
deployed=$(git rev-parse --verify "$active^{commit}")
if [[ "$candidate" != "$deployed" ]] && git merge-base --is-ancestor "$candidate" "$deployed"; then
  echo "A newer release $active is already deployed" >&2
  exit 1
fi
