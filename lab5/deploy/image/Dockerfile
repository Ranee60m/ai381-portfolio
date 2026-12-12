# Extend the tracked Lab 3 runtime without triggering training for serving changes.
FROM churn-champion:local
USER root
RUN apt-get update && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*
COPY --chmod=644 main.py /app/src/app/main.py
USER 10001
