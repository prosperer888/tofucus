// Network configurations
resource "incus_profile" "bridge_network" {
  count       = var.enable_profiles ? 1 : 0
  name        = "${local.prefix}-network"
  description = "Connect to ${var.incus_network}"

  device {
    // 'eth0' are interface name that will exists in incus containers,
    // not on local machine or incus servers.
    name = "eth0"
    type = "nic"

    // 'properties' block below will choose the network configuration based on the
    // network type we choose in tfvars file.
    //
    // - 'managed' = value for 'incus_network_type' from 'variables.tf' file
    // - 'network' = used when connecting to incus managed network
    // - 'nictype' = network device type, see incus documentations
    // - 'parent' = existing linux bridge (e.g: br0)
    properties = var.incus_network_type == "managed" ? {
      network = var.incus_network
      } : {
      nictype = "bridged"
      parent  = var.incus_network
    }
  }
}
