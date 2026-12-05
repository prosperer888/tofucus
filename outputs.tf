output "containers" {
  description = "Container name and its IP address."
  value       = module.instance.containers
}

output "reminder" {
  value = "SSH: ssh ${var.username}@<ip-from-containers-output>"
}
