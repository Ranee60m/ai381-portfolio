#!/usr/bin/env bash
# Run on a Docker host that supports CPU and memory limits.
set -euo pipefail
cd "$(dirname "$0")"
: "${IMAGE:?Set IMAGE to the GHCR tag or digest in the llm-image summary}"
if [[ $(docker info --format '{{.CgroupDriver}}') == none ]]; then
  echo "This Docker daemon cannot enforce resource limits." >&2
  exit 1
fi
docker pull "$IMAGE"
start=$(python3 -c 'import time; print(time.monotonic_ns())')
docker run -d --name ai381-llm --cpus 2 --memory 4g --memory-swap 4g \
  -p 127.0.0.1:8003:11434 "$IMAGE"
url=http://127.0.0.1:8003/v1
for i in {1..90}; do
  if curl -fsS "$url/models" -o /dev/null 2>/dev/null; then break; fi
  sleep 1
done
curl -fsS "$url/models" | grep 'qwen2.5:3b'
ready=$(python3 -c 'import time; print(time.monotonic_ns())')
curl -fsS --max-time 300 "$url/chat/completions" -H 'Content-Type: application/json' \
  -d '{"model":"qwen2.5:3b","messages":[{"role":"user","content":"Say hello."}],"max_tokens":8,"temperature":0}' \
  | python3 -c 'import sys,json; s=json.load(sys.stdin)["choices"][0]["message"]["content"]; assert s.strip(); print(s)'
end=$(python3 -c 'import time; print(time.monotonic_ns())')
echo "Ready after $(( (ready-start)/1000000 )) ms. First answer after $(( (end-start)/1000000 )) ms."
docker inspect ai381-llm --format 'NanoCPUs={{.HostConfig.NanoCpus}} Memory={{.HostConfig.Memory}} Image={{.Image}}'
python3 -m llm.benchmark --base-url "$url" --model qwen2.5:3b --cost-per-hour 0.216
