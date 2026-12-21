variable "owner" {
  description = "GitHub login used for the owner label."
  type        = string
  default     = "Ranee60m"

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "Provide a non-empty owner."
  }
}

variable "prefix" {
  description = "Unique suffix for the local bridge and API container."
  type        = string
  default     = "ai381-ranee60m-lab4"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,47}$", var.prefix))
    error_message = "Use up to 48 lowercase letters, digits or hyphens, starting with a letter or digit."
  }
}

variable "image" {
  description = "GHCR repository containing the tracked Lab 3 model, without its tag."
  type        = string
  default     = "ghcr.io/ranee60m/ai381-portfolio"

  validation {
    condition     = can(regex("^ghcr[.]io/[a-z0-9._-]+/[a-z0-9._/-]+$", var.image))
    error_message = "Use the lowercase GHCR repository path without a tag."
  }
}

variable "image_tag" {
  description = "Short build commit of the published churn API."
  type        = string
  default     = "0e74037"

  validation {
    condition     = can(regex("^[0-9a-f]{7}$", var.image_tag))
    error_message = "Use the seven lowercase hexadecimal characters of the published build commit."
  }
}

variable "memory_mb" {
  description = "Memory limit in MiB. The combined memory and swap limit is set to the same value."
  type        = number
  default     = 512

  validation {
    condition     = var.memory_mb >= 256 && floor(var.memory_mb) == var.memory_mb
    error_message = "Set a whole number of MiB, at least 256 for this API."
  }
}

variable "host_port" {
  description = "Loopback port on this machine. Leave 8000 available for Lab 3."
  type        = number
  default     = 8084

  validation {
    condition     = var.host_port >= 1024 && var.host_port <= 65535 && floor(var.host_port) == var.host_port
    error_message = "Choose an integer host port between 1024 and 65535."
  }
}

variable "container_port" {
  description = "Port on which Uvicorn listens inside the image."
  type        = number
  default     = 8000

  validation {
    condition     = var.container_port >= 1 && var.container_port <= 65535 && floor(var.container_port) == var.container_port
    error_message = "Choose an integer container port between 1 and 65535."
  }
}

variable "health_path" {
  description = "HTTP endpoint used by the Docker health check."
  type        = string
  default     = "/health"

  validation {
    condition     = can(regex("^/[a-zA-Z0-9/_-]+$", var.health_path))
    error_message = "Use an absolute API path such as /health."
  }
}

variable "docker_host" {
  description = "Optional Docker socket override, e.g. the Windows Docker Desktop named pipe."
  type        = string
  default     = null
}
