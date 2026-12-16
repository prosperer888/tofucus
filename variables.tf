variable "namespace" {
  type        = string
  description = "Unique prefix for all resources in this project directory."
}

variable "incus_instances" {
  type = map(object({
    ip             = optional(string, null)
    subnet         = optional(number, 24) # e.g. 16 or 24. variables is construct in template file and will become ip/subnet
    cpu            = number
    memory         = string
    nesting        = optional(bool, false) # Attach the Incus nesting profile.
    fuse_overlayfs = optional(bool, false) # Install fuse-overlayfs inside the container
    bind_mounts = optional(list(object({
      host_path  = string
      mount_path = string
      readonly   = optional(bool, false)
      shift      = optional(bool, true) # https://linuxcontainers.org/incus/docs/main/faq/#can-i-bind-mount-my-home-directory-in-a-container
    })), [])
    extra_config = optional(map(string), {})
  }))
}

variable "incus_network" {
  type        = string
  description = "Incus managed network (e.g. incusbr0) or existing linux bridge (e.g. br0)."
  default     = "incusbr0"
}

variable "incus_image" {
  type        = string
  description = "Incus image name. Must include cloud-init support (usually images with '/cloud' in the name, e.g. 'debian/12/cloud', 'ubuntu/22.04/cloud')."
}

variable "incus_storage_pool" {
  type        = string
  description = "Incus storage pool for the container root disk. Storage pool must already exist, it does not create one. Check with 'incus storage ls'"
  default     = "default"
}

variable "incus_network_type" {
  type        = string
  description = "Network type: managed or bridged."
  default     = "managed"
}

variable "incus_gateway" {
  type        = string
  description = "Default gateway for static network configuration. (e.g. 192.168.0.1 or 10.161.30.1)"
  default     = null
}

variable "incus_nameservers" {
  type        = list(string)
  description = "DNS servers for network configuration."
  default     = ["1.1.1.1", "1.0.0.1"]
}

variable "ssh_public_key" {
  type        = string
  description = "The content of the SSH public key file (e.g. contents of $HOME/.ssh/id_ed25519.pub). This key will be added to the containers non root user."
  sensitive   = true
}

variable "username" {
  type        = string
  default     = "incus"
  description = "Non root username created inside the container. This user will have passwordless sudo access."
}

variable "timezone" {
  type        = string
  default     = "UTC"
  description = "System timezone for the container (e.g. 'Asia/Kuala_Lumpur', 'Europe/Rome'). Defaults to 'UTC'."
}

variable "incus_remote_name" {
  type        = string
  default     = "local"
  description = "The default remote to use (default are 'local')"
}

variable "incus_remote_address" {
  type        = string
  default     = "unix://"
  sensitive   = false
  description = "Address of the incus remote (e.g., 'unix://' or 'https://192.168.1.100:8443'. Default are 'unix://')"
}

variable "incus_remote_token" {
  type        = string
  default     = null
  sensitive   = true
  description = "Trust token for the incus remote (required for HTTPS remotes (if not using 'unix://' socket))"
}
