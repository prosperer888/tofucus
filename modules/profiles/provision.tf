// cloud-init user-data shared across all instances in the directory
resource "incus_profile" "provision" {
  count       = var.enable_profiles ? 1 : 0
  name        = "${local.prefix}-provision"
  description = "cloud-init user-data: setup user, ssh key, timezone, base packages"

  config = {
    "cloud-init.user-data" = templatefile("${path.module}/templates/provision-cloudinit.yaml.tftpl", {
      username = var.username
      ssh_key  = var.ssh_public_key
      timezone = var.timezone
      provision_script = templatefile("${path.module}/templates/provision.sh", {
        username = var.username
      })
    })
  }
}
