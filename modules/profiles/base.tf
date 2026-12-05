// Base config for containers
resource "incus_profile" "base_config" {
  count       = var.enable_profiles ? 1 : 0
  name        = "${local.prefix}-base-config"
  description = "Base config for incus container"

  config = {
    "boot.autostart"         = "true"
    "user.tofu_project_name" = basename(abspath(path.cwd))
    "user.tofu_project_path" = abspath(path.cwd)
    "user.managed_by"        = "opentofu"
  }

  // Storage pool must already exist, device block below only selects a pool,
  // it does not create one. Check with 'incus storage list'
  //
  // If we accepted the default during 'incus admin init', the pool is
  // named "default" and the 'default' profile already points at it.
  // We override that here so instances can use any pre-existing pool.
  device {
    name = "root"
    type = "disk"

    properties = {
      path = "/"
      pool = var.incus_storage_pool
    }
  }
}
