# Monthly cost of the churn API

The baseline is **$171.67 for AKS** and **$0.00 for Container Apps** with unused monthly grants. Each alternative runs the same light workload in East US. Use USD, Linux, pay as you go, 730 hours and no reservations in the [Azure Pricing Calculator](https://azure.microsoft.com/en-us/pricing/calculator/). The unit prices below come from the linked Microsoft retail meters, checked 19 December 2026.

In the calculator, the AKS nodes and disks came to $149.76, the load balancer to $18.26 and the public address to $3.65. Entering 0.066667 GB/day in Analytics Logs produced 2 GB over 30 days and a $0 charge. Container Apps also returned $0 at 0.1 million requests with zero minimum replicas. To reproduce the 30 active hours, use concurrency 1 and 1,080 ms per request as a compute budgeting assumption. The measured API latency is reported [separately](reports/).

| Meter and monthly quantity | AKS Free tier | Container Apps Consumption |
|---|---:|---:|
| Two [D2s v5 nodes][vm], 2 × 730 h × $0.096 | $140.16 | — |
| Two 64 GiB [Standard SSD E6 LRS][disk] OS disks, 2 × $4.80 | $9.60 | — |
| [Standard load balancer][lb], first rule group, 730 h × $0.025 | $18.25 | Included ingress |
| Load balancer data, 2 GB × $0.005 | $0.01 | — |
| One [Standard IPv4 address][ip], 730 h × $0.005 | $3.65 | Included |
| [Container Apps][aca] compute and requests after grants | — | $0.00 |
| [Azure Monitor Analytics Logs][logs], 2 GB within first 5 GB | $0.00 | $0.00 |
| **Total per month** | **$171.67** | **$0.00** |

For 100,000 requests, assume a minimum of zero replicas and 30 aggregate active replica-hours at 0.5 vCPU and 1 GiB. That consumes 54,000 vCPU-seconds and 108,000 GiB-seconds. The [monthly grants](https://azure.microsoft.com/en-us/pricing/details/container-apps/) cover 180,000 vCPU-seconds, 360,000 GiB-seconds and 2 million requests. With all grants already used, compute and requests would cost $1.66 ($1.296 + $0.324 + $0.04). Logs would add $4.60 to either choice at $2.30/GB. The corresponding totals would be **$176.27** and **$6.26**. Excludes tax, egress, registry, disk operations and additional telemetry.

Container Apps suits intermittent demos because idle replicas can scale to zero. Its cold starts can push p95 above the 300 ms target, so test after an idle period. AKS suits a shared platform that needs Argo CD, custom routing and warm capacity, provided the team can justify two nodes running all month.

[vm]: https://prices.azure.com/api/retail/prices?$filter=armRegionName%20eq%20%27eastus%27%20and%20armSkuName%20eq%20%27Standard_D2s_v5%27
[disk]: https://prices.azure.com/api/retail/prices?$filter=armRegionName%20eq%20%27eastus%27%20and%20meterName%20eq%20%27E6%20LRS%20Disk%27
[lb]: https://prices.azure.com/api/retail/prices?$filter=armRegionName%20eq%20%27Global%27%20and%20serviceName%20eq%20%27Load%20Balancer%27
[ip]: https://prices.azure.com/api/retail/prices?$filter=armRegionName%20eq%20%27eastus%27%20and%20serviceName%20eq%20%27Virtual%20Network%27
[aca]: https://prices.azure.com/api/retail/prices?$filter=armRegionName%20eq%20%27eastus%27%20and%20serviceName%20eq%20%27Azure%20Container%20Apps%27
[logs]: https://prices.azure.com/api/retail/prices?$filter=armRegionName%20eq%20%27eastus%27%20and%20serviceName%20eq%20%27Log%20Analytics%27
