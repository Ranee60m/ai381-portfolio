output "app_url" {
  description = "Local URL of the churn prediction API."
  value       = "http://127.0.0.1:${var.host_port}"
}

output "container_name" {
  description = "Managed container for inspection and the drift exercise."
  value       = docker_container.api.name
}

output "image" {
  description = "GHCR image and build commit."
  value       = docker_image.api.name
}
