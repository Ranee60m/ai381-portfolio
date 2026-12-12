#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
kubectl kustomize deploy/base > /tmp/rendered.yaml
bash deploy/image/build.sh churn:test
bash loadtest/smoke.sh churn:test
docker save churn:test -o /tmp/churn.tar
docker run --rm -v /tmp/churn.tar:/image.tar:ro aquasec/trivy:0.76.1 image --input /image.tar --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1
