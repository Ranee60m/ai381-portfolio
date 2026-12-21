# Lab 4 verification

**Rebuild time was 16.779 seconds** on Linux amd64 with Terraform 1.17.3, Docker Engine 29.9.2 and `kreuzwerker/docker` 4.7.0. The local Docker daemon ran in a cloud development workspace. Timings include the wait for a healthy container and exclude a fresh image download. The screenshots capture Bash commands and their output in an xterm.js terminal. Some commands filter the output to the relevant lines.

## Plan and apply

| Change | GitHub Actions | Local Docker |
| --- | --- | --- |
| [Initial deployment #14](https://github.com/Ranee60m/ai381-portfolio/pull/14) | [Checks](https://github.com/Ranee60m/ai381-portfolio/actions/runs/50823164956) · [Plan](https://github.com/Ranee60m/ai381-portfolio/pull/14#issuecomment-7915590774) | [Three creates, healthy API and a clean second plan](apply-main.png) |
| [Memory change #15](https://github.com/Ranee60m/ai381-portfolio/pull/15) | [Checks](https://github.com/Ranee60m/ai381-portfolio/actions/runs/50823927078) · [Plan](https://github.com/Ranee60m/ai381-portfolio/pull/15#issuecomment-7915705435) | [Plan before merge](memory-plan.png) · [Apply after merge](memory-apply.png) |

Both CI plans showed three creates because each runner started with empty state. The local plan compared against the running deployment and changed only the container. Docker recorded 805,306,368 bytes (768 MiB) for memory and for the combined memory and swap limit. The [provider converts MiB to bytes](https://github.com/kreuzwerker/terraform-provider-docker/blob/v4.7.0/internal/provider/resource_docker_container_funcs.go#L1110-L1146).

## Drift and recovery

The rootless Docker daemon reported no live cgroup memory controls. The experiment verifies the configuration Docker stores. It does not measure kernel enforcement. To change memory on this host, stop the container, update it and start it again. For recovery, save the plan while the API is running, stop it briefly, apply that saved plan and start it again.

1. A manual update lowered memory and combined memory plus swap to **300 MiB**. Terraform read Docker and proposed a single in-place correction to **768 MiB**.
2. After apply, the container ID was still `d81f87a7a6f2`. The health check returned `ok` and a fresh plan found no changes.
3. In a separate [container deletion test](missing-container.png) on the initial deployment, Terraform recreated only the missing container. The bridge and image remained intact.

![Docker configuration changed to 300 MiB and Terraform planning an in-place correction](drift-768.png)

![Terraform restoring 768 MiB, a successful health response and a clean plan](restore-768.png)

## Destroy and rebuild

At [commit 7ea9006](https://github.com/Ranee60m/ai381-portfolio/commit/7ea9006593a35657a8caefe0fa90ef83201e6651), destroy removed all three resources from state in **5.356 seconds**. Docker kept the image in its cache. One apply recreated the stack in **16.779 seconds**. The rebuilt API returned version `0e74037`, the [Lab 3 champion](../../lab3/artifacts/champion.json) run ID and a churn probability of **0.781** for the [test customer](../verify.sh).

![Timed destroy and apply followed by the model identity, prediction and clean plan](rebuild.png)
