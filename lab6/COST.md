# Lab 6 · Cost per million generated tokens

The lowest observed compute cost was **$4.94 per million generated tokens** at concurrency 4. A single interactive request had a much shorter wait for the first token.

| Run | Concurrent clients | Median TTFT (s) | Worst TTFT (s) | Total tokens/s | USD per 1M output tokens |
|---|---:|---:|---:|---:|---:|
| Workspace CPU through gateway | 1 | 0.15 | 0.19 | 7.801 | — |
| Workspace CPU through gateway | 4 | 20.57 | 26.99 | 8.507 | — |
| Option B, 2 vCPU and 4 GiB | 1 | 0.11 | 0.11 | 9.402 | $6.38 |
| Option B, 2 vCPU and 4 GiB | 4 | 16.52 | 16.79 | 12.155 | $4.94 |

## What was measured

Both runs used Ollama 0.40.21 on CPU, Qwen 2.5 3B (`qwen2.5:3b`), two parallel slots and a 4,096-token context. [The benchmark](llm/benchmark.py) warmed the model once, then streamed eight requests per level with the same prompt, temperature zero and at most 128 generated tokens each. TTFT runs to the first nonempty text delta. Throughput divides total completion tokens by wall time across all clients. Repeating the same prompt allows prefix caching, so a large, changing RAG context may be slower.

* **Local baseline.** The development workspace ran the Linux CPU binaries with the gateway on port 18001 because 8001 was reserved. Its parent environment had a two-core CPU quota and 8 GiB of RAM. [Local output](reports/local-benchmark.txt) and [sample completion](reports/hello.json) came from that host. No rental or electricity price was assigned to it.
* **Cloud size.** [GitHub Actions run 50875073067](https://github.com/Ranee60m/ai381-portfolio/actions/runs/50875073067/job/157031734498) built, published, pulled and ran [the image](llm/Dockerfile) tagged `71e6db2`. Docker reported 2,000,000,000 nanoCPUs and 4,294,967,296 bytes. The benchmark called the container directly at `http://localhost:8003/v1` on that runner. [Log excerpt](reports/cloud-size.txt). The runner and workspace use different hosts, so this comparison cannot isolate the effect of limiting memory or bypassing the gateway.

## Price and cold start

The course's active [Azure Container Apps consumption rate](https://azure.microsoft.com/en-us/pricing/details/container-apps/) for 2 vCPU and 4 GiB is $0.216/hour. Option B uses that rate as a price estimate. No Azure service was purchased. The estimate excludes free grants, idle capacity, networking, storage and other parts of the agent.

```text
USD per million = hourly USD × 1,000,000 / (output tokens/s × 3,600)
1 client    0.216 × 1,000,000 / ( 9.402 × 3,600) = $6.38
4 clients   0.216 × 1,000,000 / (12.155 × 3,600) = $4.94
```

With the image already pulled, the model list was available after **4.044 seconds** and the first short answer completed after **7.927 seconds**. Scaling to zero saves idle compute charges but the next user waits for startup. A cold image pull would add to that delay.

Four clients shared two inference slots. Queueing raised median TTFT from 0.11 to 16.52 seconds even as combined throughput rose about 29%. For a chat assistant, a single active request per worker gives a better first response. Batch jobs can use the higher throughput. At 10% utilization, keeping the same server running continuously raises the effective cost from $4.94 to about $49.40 per million output tokens. A hosted API is cheaper when its combined input and output charges for the same traffic fall below that amount.
