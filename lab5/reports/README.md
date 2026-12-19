# Lab 5 verification

- [Docker smoke output](docker-smoke.txt) comes from the Lab 3 build with the default local version label. The test used UID 10001, a read-only root, no Linux capabilities and a writable tmpfs at /tmp. Health, prediction and metrics returned 200.
- [Evidently HTML](drift_report.html) compares 500 seeded synthetic requests with the five input columns of [the Lab 3 data](../../lab3/data/churn_v1.csv). The report uses a separate virtual environment because Evidently 0.7.23 imports a pandas API unavailable in pandas 3.
- Kustomize rendered seven resources. Kubeconform validated those plus GatewayClass, Application and PrometheusRule with strict Kubernetes and CRDs-catalog schemas (10 valid, none skipped). Helm rendered kube-prometheus-stack 96.2.1 with datasource UID prometheus and release selectors matching monitoring. All eight dashboard and rule expressions parsed with promql-parser. Actionlint 1.7.9 checked the three new workflows.

## Kubernetes checks

- [Git revert drill](https://github.com/Ranee60m/ai381-portfolio/actions/workflows/lab5-rollback.yml) runs in its own minikube cluster. The run summary links the missing-image commit and its revert on a dedicated branch. Check the log for Argo revisions, the old version still serving, Degraded and the return to Healthy. The core test below independently checks Kubernetes recovery using kubectl.
- [Image publication](https://github.com/Ranee60m/ai381-portfolio/actions/workflows/ci.yml) and [release commits](https://github.com/Ranee60m/ai381-portfolio/actions/workflows/gitops-bump.yml) are separate steps. Use the main deployment run after the release PR merge to match the served version with the source SHA.

- [GitOps verification](https://github.com/Ranee60m/ai381-portfolio/actions/workflows/lab5-platform.yml) checks the published image, Argo CD, HTTPS, Grafana and Prometheus in a temporary cluster.
- [Core cluster test](https://github.com/Ranee60m/ai381-portfolio/actions/workflows/lab5-cluster.yml) verifies recovery from a missing image, runs [k6](../loadtest/k6.js) and records HPA scaling.
- Before the move, the [main verification run](https://github.com/Ranee60m/ai381-portfolio/actions/runs/49005543733) reached Synced and Healthy with two running pods. The [load test](https://github.com/Ranee60m/ai381-portfolio/actions/runs/49004619268) recorded 49,844 successful requests and a p95 of 65.76 ms.

## Single-container load test

[k6 1.2.3 output](docker-k6.txt) against one local Docker replica using [loadtest/k6.js](../loadtest/k6.js) for three minutes, without Kubernetes resource limits. All 18,671 checks returned 200 (103.68 requests/s). Client p95 was 422.08 ms, above 300 ms, so k6 exited 99. Compare with the in-cluster result to see whether distributing requests across replicas improves tail latency. This three-minute client measurement cannot establish that the five-minute server-side alert fired.
