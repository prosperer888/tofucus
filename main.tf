module "profiles" {
  source = "./modules/profiles"

  namespace          = var.namespace
  incus_storage_pool = var.incus_storage_pool
  incus_network      = var.incus_network
  incus_network_type = var.incus_network_type
  username           = var.username
  ssh_public_key     = var.ssh_public_key
  timezone           = var.timezone

  enable_profiles = length(var.incus_instances) > 0
  enable_nesting = anytrue([
    for inst in var.incus_instances : inst.nesting
  ])
}

module "instance" {
  source = "./modules/instance"

  namespace          = var.namespace
  incus_instances    = var.incus_instances
  incus_image        = var.incus_image
  incus_network      = var.incus_network
  incus_network_type = var.incus_network_type
  incus_gateway      = var.incus_gateway
  incus_nameservers  = var.incus_nameservers

  // pass the profile names from the profiles module.
  profiles = {
    base      = module.profiles.base
    network   = module.profiles.network
    provision = module.profiles.provision
    nesting   = module.profiles.nesting
  }
}
