# Lab 4 — Your Cloud as Code

Terraform runs the [Lab 3 churn model](../lab3/artifacts/champion.json) on local Docker at **http://127.0.0.1:8084**. The [published build](https://github.com/Ranee60m/ai381-portfolio/commit/0e74037) uses the [Lab 3 Dockerfile](../lab3/Dockerfile) and [serving layer](../lab5/deploy/image/Dockerfile). Its short Git tag identifies the image build. The MLflow run ID and data hash identify the trained model.

## Start from the repository root

Use Terraform 1.9 or newer (1.x), Docker with Linux containers, Bash, curl and Python 3. The published image targets Linux amd64. On Windows use WSL with Docker Desktop integration, or uncomment the named pipe in the example for native Windows Terraform.

```bash
cd lab4/infra-local
docker version
docker pull ghcr.io/ranee60m/ai381-portfolio:0e74037
cp -n terraform.tfvars.example terraform.tfvars
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -out=tfplan
# Review the three creates before applying the saved plan.
terraform apply tfplan
curl -fsS "$(terraform output -raw app_url)/health"
bash ../verify.sh
```

The [verification script](verify.sh) checks Docker health, image identity, model lineage, a prediction and a second plan. Exit code 0 means no pending changes. If 8084 is busy, change `host_port` in your local settings, then plan and apply again.

## What Terraform manages

| File | Role |
| --- | --- |
| [versions.tf](infra-local/versions.tf) | Selects the Docker provider, local backend and optional socket override. Git tracks the provider lock file for repeatable installs. |
| [variables.tf](infra-local/variables.tf) | Defines the owner, prefix, image, short SHA, memory, ports and health path. Keep memory out of local overrides to see changes from Git. |
| [main.tf](infra-local/main.tf) | Creates a bridge and pulls the image. Both must exist before Terraform starts the container. The bridge and container carry `owner`, `course` and `lab` labels. The downloaded image keeps its upstream metadata. |
| [outputs.tf](infra-local/outputs.tf) | Exposes the URL, Docker name and tagged image for inspection. |

The container accepts connections only on loopback. It checks `/health` inside the container and Terraform waits for a healthy result. Equal memory and memory-plus-swap limits prevent extra swap on supported hosts. Docker's `unless-stopped` policy restarts an exited process, but an unhealthy process can still be alive.

## Review a change

The [workflow](../.github/workflows/terraform-local.yml) runs formatting, initialization, validation, a Trivy HIGH/CRITICAL scan and a saved plan on pull requests. Each clean runner shows **3 to add**. The plan appears in the job summary and as a comment on same-repository PRs. Forks have read-only tokens. Only the machine holding local state can show the actual delta.

After a merge, pull `main`, run `terraform plan -out=tfplan` from this directory, inspect it and run `terraform apply tfplan`. Run `bash ../verify.sh` again. A container memory change should update in place.

Terraform maps resource addresses to Docker objects in `infra-local/terraform.tfstate`. State, backups, saved plans and local settings can expose sensitive values and are [ignored](.gitignore). Keep state until cleanup. A team would share an access-controlled remote backend with locking so CI and developers see the same objects and cannot apply concurrently.

## Detect and repair drift

Run these commands from `lab4/infra-local` on a disposable lab deployment. Check the printed name and labels before changing the container.

```bash
api=$(terraform output -raw container_name)
docker inspect "$api" --format '{{.Name}} {{json .Config.Labels}}'
docker update --memory 300m --memory-swap 300m "$api"
terraform plan -out=tfplan
terraform apply tfplan
terraform plan

# Simulate losing just this container. The network and image should survive.
docker rm -f "$api"
terraform plan -out=tfplan
terraform apply tfplan
bash ../verify.sh
```

The first plan should correct the memory settings in place. The second should recreate only the missing container. If the Docker host lacks live cgroup updates, use a Docker Desktop or Linux host with memory controls for the live resize.

## Time a clean rebuild

```bash
terraform plan -destroy -out=tfplan
# Continue only if the plan lists the three Lab 4 objects.
time terraform apply tfplan
time terraform apply -auto-approve
curl -fsS "$(terraform output -raw app_url)/health"
bash ../verify.sh
terraform destroy  # confirm after reviewing the final cleanup
```

The timer includes readiness. With `keep_locally = true`, Docker caches the image across destroys. A fresh machine also pays the download cost. Rebuilding recovers the API configuration and model, but any data stored only inside the container would be lost.
