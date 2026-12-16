locals {
  prefix = var.namespace

  network_config = {
    for name, instance in var.incus_instances : name => templatefile(
      "${path.module}/templates/network-config-cloudinit.yaml.tftpl",
      {
        instance     = instance
        network_type = var.incus_network_type
        gateway      = var.incus_gateway
        nameservers  = var.incus_nameservers
      }
    )
  }
}

// Incus instance
resource "incus_instance" "container" {
  for_each = var.incus_instances
  name     = "${local.prefix}-${each.key}"
  image    = "images:${var.incus_image}"
  type     = "container"
  running  = true

  // wait until eth0 has an IPv4 address.
  // https://registry.terraform.io/providers/lxc/incus/latest/docs/resources/instance#example-of-waiting-for-the-ipv4-network-to-be-ready
  // check the same url above also for wait for IPv6 and cloud-init to finished
  wait_for {
    type = "ipv4"
    nic  = "eth0"
  }

  // wait until cloud-init finished setup the containers.
  wait_for {
    type = "cloud-init"
  }

  // merge configs (order)
  config = merge(
    {
      "limits.cpu"                = each.value.cpu
      "limits.memory"             = each.value.memory
      "cloud-init.network-config" = local.network_config[each.key]
    },
    each.value.extra_config,
  )

  profiles = concat(
    [
      "default",
      var.profiles.base,
      var.profiles.network,
      var.profiles.provision,
    ],
    each.value.nesting && var.profiles.nesting != null ? [var.profiles.nesting] : []
  )

  // device for creating bind-mount from host into the instance
  // https://linuxcontainers.org/incus/docs/main/reference/devices_disk/#type-disk
  dynamic "device" {
    for_each = { for m in each.value.bind_mounts : "${m.host_path}:${m.mount_path}" => m }
    content {
      name = "bind-${substr(sha256(device.key), 0, 8)}"
      type = "disk"

      properties = {
        source   = device.value.host_path
        path     = device.value.mount_path
        readonly = device.value.readonly ? "true" : "false"
        shift    = device.value.shift ? "true" : "false"
      }
    }
  }

  // NOTE:
  // Incus does NOT merge devices with the same name, the instance level
  // device (dynamic device block below) replaces the 'resource profile device block' from modules/profiles/network.tf.
  //
  // This means the profile's eth0 device from modules/profiles/network.tf is overridden by this one.
  // If we add more properties to the profile's eth0 later in modules/profiles/network.tf (e.g. mtu or vlan),
  // copy it here too. Otherwise containers with a static IP on a "managed" network silently
  // will lose that property (e.g. mtu or vlan), and we won't get any error.
  dynamic "device" {
    // Only create this device when:
    // - The "incus_network_type" variable is "managed".
    // - A static IP address is provided in tfvars file.
    //
    // If both conditions are true, create one device using the provided IP.
    // Otherwise, return an empty list and create no additional device.
    for_each = (
      var.incus_network_type == "managed" && each.value.ip != null
      ? [each.value.ip]
      : []
    )

    content {
      name = "eth0"
      type = "nic"

      properties = {
        network        = var.incus_network
        "ipv4.address" = device.value
      }
    }
  }

  // Install fuse-overlayfs when enabled for the instance.
  exec = each.value.fuse_overlayfs ? {
    "20-install-fuse-overlayfs" = {
      command = [
        "bash",
        "-c",
        templatefile("${path.module}/templates/install-fuse-overlayfs.sh", {})
      ]
      timeout = "5m"
      trigger = "once"
    }
  } : {}
}
