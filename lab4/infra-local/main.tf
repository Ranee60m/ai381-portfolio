locals {
  labels = {
    owner  = var.owner
    course = "AI381"
    lab    = "4"
  }
}

resource "docker_network" "lab" {
  name   = "net-${var.prefix}"
  driver = "bridge"

  dynamic "labels" {
    for_each = local.labels
    content {
      label = labels.key
      value = labels.value
    }
  }
}

resource "docker_image" "api" {
  name         = "${var.image}:${var.image_tag}"
  keep_locally = true

  # Fail before creating the container if the selected tag resolves to another build.
  lifecycle {
    postcondition {
      condition     = self.repo_digest == "${var.image}@${var.image_digest}"
      error_message = "The local image digest differs from the reviewed GHCR release."
    }
  }
}

resource "docker_container" "api" {
  name        = "api-${var.prefix}"
  image       = docker_image.api.image_id
  restart     = "unless-stopped"
  memory      = var.memory_mb
  memory_swap = var.memory_mb

  ports {
    ip       = "127.0.0.1"
    internal = var.container_port
    external = var.host_port
  }

  networks_advanced {
    name = docker_network.lab.name
  }

  # Make a successful apply include service readiness.
  wait         = true
  wait_timeout = 90

  healthcheck {
    test = [
      "CMD", "python", "-c",
      "import sys, urllib.request; urllib.request.urlopen(sys.argv[1], timeout=2).close()",
      "http://127.0.0.1:${var.container_port}${var.health_path}"
    ]
    interval     = "10s"
    timeout      = "3s"
    start_period = "5s"
    retries      = 3
  }

  dynamic "labels" {
    for_each = local.labels
    content {
      label = labels.key
      value = labels.value
    }
  }
}
