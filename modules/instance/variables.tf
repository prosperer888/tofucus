variable "namespace" {
  type        = string
  description = "Unique prefix for all resources in this project directory."
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.namespace))
    error_message = "namespace must be 2-31 characters, start with a lowercase letter, and contain only lowercase letters, numbers, and hyphens."
  }
}

variable "incus_instances" {
  type = map(object({
    ip             = optional(string, null)
    subnet         = optional(number, 24) # e.g. 16 or 24. variables is construct in template file and will become ip/subnet
    cpu            = number
    memory         = string
    nesting        = optional(bool, false)
    fuse_overlayfs = optional(bool, false)
    bind_mounts = optional(list(object({
      host_path  = string
      mount_path = string
      readonly   = optional(bool, false)
      shift      = optional(bool, true)
    })), [])
    extra_config = optional(map(string), {})
  }))

  // CPU validation
  validation {
    condition = alltrue([
      for inst in var.incus_instances : inst.cpu > 0
    ])
    error_message = "CPU must be greater than 0."
  }

  // Memory validation
  validation {
    condition = alltrue([
      for inst in var.incus_instances :
      can(regex("^[1-9][0-9]*(MiB|GiB)$", inst.memory))
    ])
    error_message = "Memory must use a positive value with MiB or GiB, e.g. 512MiB or 2GiB."
  }

  // Subnet validation
  validation {
    condition = alltrue([
      for inst in var.incus_instances :
      inst.subnet >= 1 &&
      inst.subnet <= 32 &&
      floor(inst.subnet) == inst.subnet
    ])
    error_message = "Subnet must be a whole number between 1 and 32."
  }

  // Host and mount path validation
  validation {
    condition = alltrue([
      for inst in var.incus_instances :
      alltrue([
        for mount in inst.bind_mounts :
        can(regex("^/", mount.host_path)) &&
        can(regex("^/", mount.mount_path))
      ])
    ])
    error_message = "Bind mount host_path and mount_path must be absolute paths (start with /)."
  }

  // IP validation
  validation {
    condition = alltrue([
      for inst in var.incus_instances :
      inst.ip == null || can(cidrnetmask("${inst.ip}/32"))
    ])
    error_message = "IP must be a valid IPv4 address or null when using DHCP."
  }

  // Duplicate IP validation
  validation {
    condition = length(distinct([
      for inst in var.incus_instances : inst.ip
      if inst.ip != null
      ])) == length([
      for inst in var.incus_instances : inst.ip
      if inst.ip != null
    ])
    error_message = "Duplicate IP addresses are not allowed."
  }

  // Static IP gateway validation for bridged networking
  validation {
    condition = var.incus_network_type != "bridged" || alltrue([
      for inst in var.incus_instances :
      inst.ip == null || var.incus_gateway != null
    ])
    error_message = "incus_gateway is required when using bridged networking with a static IP."
  }

  // Gateway subnet validation
  validation {
    condition = alltrue([
      for inst in var.incus_instances :
      var.incus_network_type != "bridged" ||
      inst.ip == null ||
      var.incus_gateway == null ||
      (
        can(cidrhost("${inst.ip}/${inst.subnet}", 0)) &&
        can(cidrhost("${var.incus_gateway}/${inst.subnet}", 0)) &&
        cidrhost("${inst.ip}/${inst.subnet}", 0) ==
        cidrhost("${var.incus_gateway}/${inst.subnet}", 0)
      )
    ])
    error_message = "The gateway must belong to the same subnet as the instance static IP."
  }
}

variable "incus_image" {
  type        = string
  description = "Incus image name. Must include cloud-init support (usually images with '/cloud' in the name, e.g. 'debian/12/cloud', 'ubuntu/22.04/cloud')."
  validation {
    condition     = can(regex("/cloud$", var.incus_image))
    error_message = "Image must be a cloud image (end with /cloud)."
  }
}

variable "incus_network" {
  type        = string
  description = "Incus managed network (e.g. incusbr0) or existing linux bridge (e.g. br0)."
  default     = "incusbr0"
  validation {
    condition     = length(trimspace(var.incus_network)) > 0
    error_message = "incus_network must not be empty."
  }
}

variable "incus_network_type" {
  type        = string
  description = "Network type: managed or bridged."
  default     = "managed"
  validation {
    condition     = contains(["managed", "bridged"], var.incus_network_type)
    error_message = "Network type must be either managed or bridged."
  }
}

variable "incus_gateway" {
  type        = string
  description = "Default gateway for static network configuration. (e.g. 192.168.0.1 or 10.161.30.1)"
  default     = null
  validation {
    condition = var.incus_gateway == null || can(
      cidrnetmask("${var.incus_gateway}/32")
    )
    error_message = "incus_gateway must be a valid IPv4 address or null."
  }
}

variable "incus_nameservers" {
  type        = list(string)
  description = "DNS servers for network configuration."
  default     = ["1.1.1.1", "1.0.0.1"]
  validation {
    condition = alltrue([
      for dns in var.incus_nameservers :
      can(cidrnetmask("${dns}/32"))
    ])
    error_message = "All DNS servers must be valid IPv4 addresses."
  }
}

variable "profiles" {
  type = object({
    base      = string
    network   = string
    provision = string
    nesting   = optional(string, null)
  })
  description = "Name of the profiles"
  validation {
    condition = (
      length(trimspace(var.profiles.base)) > 0 &&
      length(trimspace(var.profiles.network)) > 0 &&
      length(trimspace(var.profiles.provision)) > 0
    )
    error_message = "Base, network, and provision profile names must not be empty."
  }
}
