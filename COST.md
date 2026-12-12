# Monthly cost of serving churn predictions

East US, USD, Linux pay-as-you-go, 730 hours. These are planning estimates. The [Azure Retail Prices API](https://prices.azure.com/api/retail/prices?$filter=armRegionName%20eq%20%27eastus%27%20and%20armSkuName%20eq%20%27Standard_D2s_v5%27) returned $0.096/hour for a regular D2s v5. Other rates are assumptions to check in the [Azure calculator](https://azure.microsoft.com/en-us/pricing/calculator/). No discounts, tax, registry, egress or data processing charges included.

| Item | AKS Free tier | Container Apps Consumption |
|---|---:|---:|
| Two D2s v5 nodes, 2 × 730 × $0.096 | $140.16 | — |
| Two managed OS disks at $5 each | $10.00 | — |
| Standard load balancer, 730 × $0.025 | $18.25 | Included ingress |
| Public IPv4, 730 × $0.005 | $3.65 | Included |
| Active compute and requests after free grant | — | $0.00 |
| Log ingestion, 2 GB × $2.76 before credits | $5.52 | $5.52 |
| **Total per month** | **$177.58** | **$5.52** |

For [Container Apps](https://azure.microsoft.com/en-us/pricing/details/container-apps/), assume zero minimum replicas, 100,000 requests and 30 aggregate active replica-hours at 0.5 vCPU and 1 GiB. That uses 54,000 vCPU-seconds and 108,000 GiB-seconds, within the unused monthly grants of 180,000 and 360,000 respectively and two million requests. At zero traffic and zero logs this scenario costs $0.

Container Apps suits intermittent demos where a cold start is acceptable. AKS suits a shared platform that needs Argo CD, custom routing and predictable warm capacity. With steady traffic, recalculate active replica-hours and measure the effect of cold starts on the 300 ms target before choosing.
