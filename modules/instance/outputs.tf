output "containers" {
  description = "Container name and its IP address."
  value = {
    for name, inst in incus_instance.container : name => {
      name = inst.name
      ipv4 = inst.ipv4_address
    }
  }
}
