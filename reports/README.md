# Lab 5 verification

- [Docker smoke output](docker-smoke.txt) comes from the Lab 3 build with the default local version label. The test used UID 10001, a read-only root, no Linux capabilities and a writable tmpfs at /tmp. Health, prediction and metrics returned 200.
- [Evidently HTML](drift_report.html) compares 500 seeded synthetic requests with the five input columns of lab3/data/churn_v1.csv. The report uses a separate virtual environment because Evidently 0.7.23 imports a pandas API unavailable in pandas 3.
- Kustomize rendered seven resources. Kubeconform validated those plus GatewayClass, Application and PrometheusRule with strict Kubernetes and CRDs-catalog schemas (10 valid, none skipped). Helm rendered kube-prometheus-stack 96.2.1 with datasource UID prometheus and release selectors matching monitoring. All eight dashboard and rule expressions parsed with promql-parser. Actionlint 1.7.9 checked the three new workflows.

Local Minikube startup ran out of disk space while Docker was creating the node. The disposable workflow and the full cluster walkthrough still require live verification. No Argo sync, autoscaling or rollback is inferred from a Docker run.

## Single-container load test

[k6 1.2.3 output](docker-k6.txt) against one local Docker replica using loadtest/k6.js for three minutes, without Kubernetes resource limits. All 18,671 checks returned 200 (103.68 requests/s). Client p95 was 422.08 ms, above 300 ms, so k6 exited 99. Compare with the in-cluster result to see whether distributing requests across replicas improves tail latency. This three-minute client measurement cannot establish that the five-minute server-side alert fired.
