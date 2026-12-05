output "base" {
  description = "Name of the base configuration profile."
  value       = try(incus_profile.base_config[0].name, null)
}

output "network" {
  description = "Name of the network profile."
  value       = try(incus_profile.bridge_network[0].name, null)
}

output "provision" {
  description = "Name of the provision profile."
  value       = try(incus_profile.provision[0].name, null)
}

output "nesting" {
  description = "Name of the nesting profile, if created."
  value       = try(incus_profile.nesting[0].name, null)
}
