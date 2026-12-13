output "containers" {
  description = "Container name and its IP address."
  value       = module.instance.containers
}

output "reminder" {
  description = "SSH connection command with X11 forwarding for clipboard support."
  value       = "SSH: ssh -X ${var.username}@<ip-from-containers-output>"
}
