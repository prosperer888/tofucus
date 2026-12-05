variable "namespace" {
  type        = string
  description = "Unique prefix for all resources in this project directory."
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.namespace))
    error_message = "namespace must be 2-31 characters, start with a lowercase letter, and contain only lowercase letters, numbers, and hyphens."
  }
}

variable "incus_storage_pool" {
  type        = string
  description = "Incus storage pool for the container root disk. Storage pool must already exist, it does not create one"
  default     = "default"
  validation {
    condition     = length(trimspace(var.incus_storage_pool)) > 0
    error_message = "incus_storage_pool must not be empty."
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

variable "username" {
  type        = string
  default     = "incus"
  description = "Non root username created inside the container. This user will have passwordless sudo access."
  validation {
    condition     = length(trimspace(var.username)) > 0
    error_message = "Username must not be empty."
  }
}

variable "ssh_public_key" {
  type        = string
  description = "The content of the SSH public key file (e.g. contents of $HOME/.ssh/id_ed25519.pub). This key will be added to the containers non root user."
  sensitive   = true
  validation {
    condition     = length(trimspace(var.ssh_public_key)) > 0
    error_message = "ssh_public_key must not be empty."
  }
}

variable "timezone" {
  type        = string
  default     = "UTC"
  description = "System timezone for the container (e.g. 'Asia/Kuala_Lumpur', 'Europe/Rome'). Defaults to 'UTC'."
  validation {
    condition     = length(trimspace(var.timezone)) > 0
    error_message = "timezone must not be empty."
  }
}

variable "enable_nesting" {
  type        = bool
  description = "true if any instance in the directory enables nesting"
}

variable "enable_profiles" {
  type        = bool
  description = "Whether to create the incus profiles."
  default     = true
}
