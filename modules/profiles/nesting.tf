// Nested virtualization configurations
resource "incus_profile" "nesting" {
  count       = var.enable_profiles && var.enable_nesting ? 1 : 0
  name        = "${local.prefix}-nesting"
  description = "Allow nested virtualization inside incus containers"

  config = {
    "security.nesting"                     = "true"
    "security.syscalls.intercept.mknod"    = "true"
    "security.syscalls.intercept.setxattr" = "true"
  }
}
