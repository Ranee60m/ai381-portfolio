#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
docker build --build-arg GIT_SHA="${GITHUB_SHA:-$(git rev-parse HEAD)}" -t churn-champion:local ../lab3
docker build -t "${1:-churn:test}" deploy/image
