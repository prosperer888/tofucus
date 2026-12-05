# OpenTofu Module Usage Guide

This repository is a reusable **OpenTofu** module that deploys **Incus** containers with DHCP or
static IPv4 addresses, resource limits, cloud-init provisioning, optional nesting, and optional host
bind mounts.

This guide explains how to consume the module from another project.

> [!WARNING]
>
> - Cloud images only (image name must end with `/cloud`).
> - Containers only, no Incus virtual machines.
> - An existing Incus network must be available. This can be an Incus-managed network (e.g.
>   `incusbr0`) or an existing Linux bridge (e.g. `br0`).

## Table of Contents

<details>
  <summary>Click to expand</summary>

- [Basic Idea](#basic-idea)
- [Example Project Structure](#example-project-structure)
- [Requirements](#requirements)
  - [OpenTofu](#opentofu)
  - [Incus](#incus)
- [`main.tf` File](#main-file)
  - [Use Root Module](#use-root-module)
  - [Use Child Modules](#use-child-modules)
- [`variables.tf` File](#variables-file)
- [`terraform.tfvars` File](#terraformtfvars-file)
- [`versions.tf` File](#versions-file)
- [.gitignore](#gitignore)
- [Usage](#usage)
  - [Variable precedence](#variable-precedence)
- [Destroy Resources](#destroy-resources)
- [Version Pinning](#version-pinning)
- [Notes](#notes)

</details>

## Basic Idea

This repository is a **module**, not a project. We'll call it from our own `main.tf` instead of
running it directly.

## Example Project Structure

```shell
my-project
├── .gitignore
├── infra
│   ├── main.tf
│   ├── provider.tf
│   ├── terraform.tfvars
│   ├── variables.tf
│   └── versions.tf
└── my-project-files
```

`infra/` is where we run `tofu` commands. The module state and lock file live there.

## Requirements

### OpenTofu

- OpenTofu >= 1.9.1
- Provider [`lxc/incus`](https://search.opentofu.org/provider/lxc/incus/latest) >= 0.3.1
  (automatically downloaded when running `tofu init`).

### Incus

- Incus installed and initialised (`incus admin init`).
- Incus managed network bridge (e.g. `incusbr0`) or an existing Linux bridge (e.g. `br0` unmanaged).
- An existing Incus storage pool (the default pool is usually named `default`).
- User must have permission to access the Incus socket (usually a member of the `incus-admin`
  group).
- Incus cloud images available (example: `debian/12/cloud`).

We can check our available networks and storage pools with:

```shell
incus network list
incus storage list
```

<!-- MAIN FILE -->

<a id="main-file"></a>

## `main.tf` File

The right option depends on **which version of this module we pin to**:

| Module version                | Module layout                     | Use                          |
| :---------------------------- | :-------------------------------- | :--------------------------- |
| `v2.0.0`                      | Root `.tf` files present          | **Option A - Root Module**   |
| `v3.0.0` (planned for future) | Config moves to `environments/*/` | **Option B - Child Modules** |

At `v2.0.0`, use Option A - it is one module call. Option B is documented below so we ready when
`v3.0.0` moves the root `.tf` files into `environments/` directory, at that point, the root path no
longer resolves as a module when root `.tf` files move into `environments/` directory.

### Use Root Module

> [!WARNING]
>
> Uses only when there `.tf` files in project root directory. Will not works if root `.tf` files is
> in, for example `environments/{dev, stag, prod}/` directory.

One module call. The root module internally wires profiles to instances. We only supply the high
level inputs.

```hcl
locals {
  modules_repo    = "https://github.com/prosperer888/tofucus.git"
  modules_version = "?ref=v1.5.0"   # pin to a tagged release
}

module "containers" {
  source = "git::${local.modules_repo}${local.modules_version}"

  namespace = var.namespace

  # Container definitions (map: key -> instance config)
  incus_instances = var.incus_instances

  # Image and storage
  incus_image        = var.incus_image
  incus_storage_pool = var.incus_storage_pool

  # Networking
  incus_network      = var.incus_network
  incus_network_type = var.incus_network_type
  incus_gateway      = var.incus_gateway
  incus_nameservers  = var.incus_nameservers

  # Bootstrap
  ssh_public_key = var.ssh_public_key
  username       = var.username
  timezone       = var.timezone
}

provider "incus" {
  generate_client_certificates = true
  accept_remote_certificate    = true
  default_remote               = var.incus_remote_name

  remote {
    name    = var.incus_remote_name
    address = var.incus_remote_address
    token   = var.incus_remote_token
  }
}

output "containers" {
  value = module.containers.containers
}

output "reminder" {
  value = module.containers.reminder
}
```

### Use Child Modules

> [!WARNING]
>
> Only needed once the module ships a layout where root `.tf` files are inside
> `environments/{dev,stag,prod}/` (planned for `v3.0.0`). On `v2.0.0`, Option A is simpler.

If we need to customize the composition for example, to use our own profiles, or to add extra
modules that also reference the profiles call the two child modules directly.

> [!NOTE]
>
> When using the child modules, we are responsible for wiring profile names into the instance
> module. This is the same composition the root module performs internally.

```hcl
locals {
  modules_repo    = "https://github.com/prosperer888/tofucus.git"
  modules_version = "?ref=v1.5.0"
}

module "profiles" {
  source = "git::${local.modules_repo}//modules/profiles${local.modules_version}"

  namespace          = var.namespace
  incus_storage_pool = var.incus_storage_pool
  incus_network      = var.incus_network
  incus_network_type = var.incus_network_type
  username           = var.username
  ssh_public_key     = var.ssh_public_key
  timezone           = var.timezone

  # Create profiles only if there are instances to attach them to
  enable_profiles = length(var.incus_instances) > 0

  # Create the nesting profile only if at least one instance needs it
  enable_nesting = anytrue([
    for inst in var.incus_instances : inst.nesting
  ])
}

module "instance" {
  source = "git::${local.modules_repo}//modules/instance${local.modules_version}"

  namespace          = var.namespace
  incus_instances    = var.incus_instances
  incus_image        = var.incus_image
  incus_network      = var.incus_network
  incus_network_type = var.incus_network_type
  incus_gateway      = var.incus_gateway
  incus_nameservers  = var.incus_nameservers

  profiles = {
    base      = module.profiles.base
    network   = module.profiles.network
    provision = module.profiles.provision
    nesting   = module.profiles.nesting   # null when enable_nesting = false
  }
}

# Recommended to add provider and output block below in their own '.tf' file
provider "incus" {
  generate_client_certificates = true
  accept_remote_certificate    = true
  default_remote               = var.incus_remote_name

  remote {
    name    = var.incus_remote_name
    address = var.incus_remote_address
    token   = var.incus_remote_token
  }
}

output "containers" {
  value = module.instance.containers
}

output "reminder" {
  value = "SSH: ssh ${var.username}@<ip-from-containers-output>"
}
```

<!-- VARIABLES FILE -->

<a id="variables-file"></a>

## `variables.tf` File

Only define variables we want to customize. Omit the rest and let module defaults apply.

> [!NOTE]
>
> Validation is done inside the module. We do not need to duplicate it in our own `variables.tf`,
> `tofu plan` will fail early with a clear error if an input is invalid.

```hcl
variable "namespace" {
  type        = string
  description = "Unique prefix for all resources in this project directory."
}

variable "incus_instances" {
  type = map(object({
    ip      = optional(string, null)   # null = DHCP; string = static IP
    subnet  = optional(number, 24)     # only used with static IP
    cpu     = number
    memory  = string                   # "512MiB" or "2GiB"
    nesting = optional(bool, false)

    bind_mounts = optional(list(object({
      host_path  = string
      mount_path = string
      readonly   = optional(bool, false)
      shift      = optional(bool, true)
    })), [])

    extra_config = optional(map(string), {})
  }))
}

variable "incus_image" {
  type        = string
  description = "Cloud image name; must end with /cloud."
  default     = "debian/13/cloud"
}

variable "incus_storage_pool" {
  type    = string
  default = "default"
}

variable "incus_network" {
  type    = string
  default = "incusbr0"
}

variable "incus_network_type" {
  type        = string
  description = "managed (Incus-controlled bridge) or bridged (unmanaged Linux bridge)."
  default     = "managed"
}

variable "incus_gateway" {
  type        = string
  description = "IPv4 gateway. Required when incus_network_type = bridged and any instance has a static ip."
  default     = null
}

variable "incus_nameservers" {
  type    = list(string)
  default = ["1.1.1.1", "1.0.0.1"]
}

variable "ssh_public_key" {
  type      = string
  sensitive = true
}

variable "username" {
  type    = string
  default = "incus"
}

variable "timezone" {
  type    = string
  default = "UTC"
}

variable "incus_remote_name" {
  type    = string
  default = "local"
}

variable "incus_remote_address" {
  type      = string
  default   = "unix://"
  sensitive = false
}

variable "incus_remote_token" {
  type      = string
  default   = null
  sensitive = true
}
```

<!-- TERRAFORM TFVARS FILE -->

<a id="terraformtfvars-file"></a>

## `terraform.tfvars` File

**Do NOT** commit this file to git. It may contain sensitive data (SSH key, remote token).

```hcl
# Required
namespace = "myproject"   # becomes prefix: myproject-c1, myproject-base-config, etc
# Alternatively, provide it when running:
# tofu apply -var="ssh_public_key=$(cat ~/.ssh/id_ed25519.pub)"
ssh_public_key = "ssh-ed25519 AAAA... user@host"

incus_image        = "debian/13/cloud"
incus_storage_pool = "default"

# Networking
incus_network      = "incusbr0"
incus_network_type = "managed"   # or "bridged" for an external Linux bridge
incus_gateway      = null        # only needed for bridged + static IP
incus_nameservers  = ["1.1.1.1", "1.0.0.1"]

# Containers
incus_instances = {
  "c1" = {
    # DHCP (managed bridge): omit ip or set to null
    cpu    = 2
    memory = "2GiB"
  }

  "c2" = {
    # Static IP on managed bridge (DHCP reservation)
    ip     = "10.161.30.50"
    subnet = 24
    cpu    = 1
    memory = "1GiB"
  }

  "docker-host" = {
    cpu     = 4
    memory  = "4GiB"
    nesting = true
    bind_mounts = [{
      host_path  = "/srv/data"
      mount_path = "/data"
      shift      = true
    }]
    extra_config = {
      # extra_config merges LAST, it wins on key collisions with per-instance
      # config and the base profile. e.g. setting "limits.cpu" = "8" here
      # overrides the cpu = 4 above.
      "boot.autostart.priority" = "100"
    }
  }
}

# Incus remote connection
# Local socket (default):
incus_remote_address = "unix://"
incus_remote_name    = "local"
incus_remote_token   = ""

# Or HTTPS remote:
# incus_remote_address = "https://192.168.1.100:8443"
# incus_remote_name    = "homelab"
# incus_remote_token   = "<token from 'incus config trust add'>"
```

<!-- VERSIONS FILE -->

<a id="versions-file"></a>

## `versions.tf` File

Optionally, this block can be pasted at the **top** of `main.tf`, or kept in its own `versions.tf`
file alongside `main.tf`. Either works.

```hcl
terraform {
  required_version = ">=1.9.1"
  required_providers {
    incus = {
      source  = "lxc/incus"
      version = ">=0.3.1"
    }
  }
}
```

<!-- GITIGNORE FILE -->

<a id="gitignore"></a>

## .gitignore

```txt
.terraform/
*.tfstate
*.tfstate.backup
terraform.tfvars
*.log
```

> [!NOTE]
>
> `terraform.lock.hcl` should **not** be ignored, commit it to pin the resolved provider version.

<!-- USAGE -->

## Usage

```shell
cd infra
tofu init              # or: tofu init -upgrade
tofu plan

tofu apply -var="ssh_public_key=$(cat ~/.ssh/id_ed25519.pub)"

# (optional) run provisioning scripts (e.g. Ansible)

cd ../my-project
# run whatever code 'my-project' uses
```

> [!NOTE]
>
> When using a remote Git module, run `tofu init -upgrade` after changing the module version or when
> we want to download an updated module.
>
> For local modules (e.g. `source = "./modules/instance"`), OpenTofu automatically reads the latest
> local files when running `tofu plan`.
>
> We do not need to run `tofu init` every time we edit our own `.tf` files.

<!-- VARIABLES PRECEDENCE FILE -->

### Variable Precedence

OpenTofu/Terraform loads variables in this order (later wins):

1. `terraform.tfvars` (auto)
2. `*.auto.tfvars`
3. `-var-file=*.tfvars` (manual override)
4. `-var=*` (CLI override, highest priority)

<!-- DESTROY RESOURCES -->

## Destroy Resources

```shell
cd infra
tofu destroy
```

This destroys containers first, then profiles (in reverse dependency order). Bind-mount host
directories are **not** touched, they survive on the host machines.

<!-- VERSION PINNING -->

## Version Pinning

The `?ref=` suffix in the module source pins to a Git tag:

```hcl
module "containers" {
  source = "git::https://github.com/prosperer888/tofucus.git?ref=v1.5.0"
  # ...
}
```

**Always pin to a tag** - never to a branch name, so a `tofu init -upgrade` in one project does not
accidentally pick up changes from another. Tag a release in the module repo whenever we make a
breaking change:

```shell
git tag -a v1.5.0 -m "Split into profiles + instance child modules"
git push --tags
```

<!-- NOTES -->

## Notes

- Always use cloud images (e.g. `debian/13/cloud`).
- Do **not** commit `terraform.tfvars`. Use `.gitignore`.
- `namespace` is mandatory and unique per directory, it prevents profile and instance name
  collisions when the same Incus host serves multiple project directories.
- Removing an instance from `incus_instances` destroys the container but leaves shared profiles
  intact **as long as at least one instance still uses them**. Removing the **last** instance flips
  `enable_profiles` to `false` and the profiles are destroyed, because nothing is using them.
- Pin the module to a tagged release with `?ref=vX.Y.Z`.
