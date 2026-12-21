# Option B. Bake in the weights and CPU backend, leaving out GPU libraries
# and the key pair that Ollama creates in the builder's home directory.
FROM ollama/ollama:0.40.21 AS builder
ARG MODEL=qwen2.5:3b
ENV OLLAMA_MODELS=/models
RUN set -eu; \
    mkdir /cpu; \
    find /usr/lib/ollama -maxdepth 1 ! -type d -exec cp -a {} /cpu/ \;; \
    ollama serve >/tmp/ollama.log 2>&1 & pid=$!; \
    trap 'kill "$pid" || true' EXIT; \
    sleep 3; \
    for delay in 5 10 20; do ollama pull "$MODEL" >/tmp/pull.log 2>&1 && break; sleep "$delay"; done; \
    ollama show "$MODEL" || { tail -c 1500 /tmp/pull.log; exit 1; }

FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates libopenblas0 libgomp1 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /usr/bin/ollama /usr/bin/ollama
COPY --from=builder /cpu/ /usr/lib/ollama/
COPY --from=builder --chown=ubuntu:ubuntu /models/ /models/
ENV OLLAMA_MODELS=/models OLLAMA_HOST=0.0.0.0:11434 OLLAMA_KEEP_ALIVE=-1 \
    OLLAMA_NUM_PARALLEL=2 OLLAMA_CONTEXT_LENGTH=4096
USER ubuntu
EXPOSE 11434
ENTRYPOINT ["/usr/bin/ollama"]
CMD ["serve"]
