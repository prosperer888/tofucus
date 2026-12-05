# Module: `instance`

Creates and configures [Incus](https://linuxcontainers.org/incus/) containers with CPU/memory
limits, DHCP or static IPv4 networking, shared profiles, and optional host bind mounts.

> [!NOTE]
>
> This module expects existing Incus profiles to be provided through the `profiles` module variable.
> In this project, the `profiles` module creates those profiles.
>
> Check root [README.md](../../README.md) on how to combine `instance` and `profiles` modules
> together to create Incus container.

<!-- TOC -->

## Table of Contents

<details>
  <summary>Click to expand</summary>

<!-- toc -->

- [Requirements](#requirements)
- [Usage](#usage)
- [How It Works](#how-it-works)
- [Variables](#variables)
- [Container Configuration](#container-configuration)
- [Networking Configuration](#networking-configuration)
- [Bind Mounts](#bind-mounts)
- [Running Docker Inside an Incus Container](#running-docker-inside-an-incus-container)
- [Outputs](#outputs)
- [License](#license)

<!-- tocstop -->

</details>

<!-- REQUIREMENTS -->

## Requirements

- OpenTofu >= 1.9.1
- Provider [`lxc/incus`](https://search.opentofu.org/provider/lxc/incus/latest) >= 0.3.1
- Existing Incus profiles passed via `var.profiles` (created by
  [`modules/profiles`](../profiles/README.md)).
- Incus cloud images ending with `/cloud` (for example, `debian/12/cloud`).

<!-- USAGE -->

## Usage

```hcl
module "instance" {
  source = "./modules/instance"

  namespace          = "test"
  incus_image        = "debian/12/cloud"
  incus_network      = "incusbr0"
  incus_network_type = "managed"
  incus_gateway      = null
  incus_nameservers  = ["1.1.1.1", "1.0.0.1"]

  incus_instances = {
    "web" = {
      cpu    = 2
      memory = "2GiB"
    }
    "docker-host" = {
      cpu     = 4
      memory  = "4GiB"
      nesting = true
      bind_mounts = [
        {
          host_path  = "/srv/data"
          mount_path = "/data"
          readonly   = false
          shift      = true
        }
      ]
    }
  }

  profiles = {
    base         = module.profiles.base
    network      = module.profiles.network
    provision    = module.profiles.provision
    nesting      = module.profiles.nesting
  }
}
```

## How It Works

The instance module creates and configures Incus containers based on the entries in
`incus_instances`.

1. **Create containers** - Each entry in `incus_instances` creates one `incus_instance` resource.
   The map key is used as part of the container name with the configured namespace.

2. **Attach profiles** - The module attaches the supplied Incus profiles to each container. These
   profiles provide shared configurations such as storage, networking, and provisioning.

3. **Apply individual settings** - The module applies container specific settings, like CPU and
   memory limits, static IP addresses (when set), additional configuration, and optional host bind
   mounts.

4. **Wait for initialization** - After creating each container, the module waits for it to receive
   an IPv4 address and for cloud-init to finish running. This helps ensure the container is ready
   before the OpenTofu operation completes. (**WARNING**: the `wait_for { type = "cloud-init" }`
   will eventually timeout/failed when we try to deploy to many incus containers. Test deploy 2
   container on HDD takes 4 minutes)

<!-- VARIABLES -->

## Variables

| Variable           | Type         | Required | Description                                                                                              |
| :----------------- | :----------- | :------: | :------------------------------------------------------------------------------------------------------- |
| namespace          | string       |   Yes    | Prefix for container names (`<namespace>-<name>`). Lowercase letters, numbers, and hyphens (2–31 chars). |
| incus_instances    | map(object)  |   Yes    | Map of container definitions. See [Container Configuration](#container-configuration).                   |
| incus_image        | string       |   Yes    | Cloud image name, must end with `/cloud` (e.g. `debian/13/cloud`).                                       |
| profiles           | object       |   Yes    | Object containing `base`, `network`, `provision`, and optional `nesting` profile names.                  |
| incus_network      | string       |    No    | Incus managed network (e.g. incusbr0) or linux bridge name (e.g. br0).                                   |
| incus_network_type | string       |    No    | Network mode: `managed` or `bridged`. Default `managed`.                                                 |
| incus_gateway      | string       | Depends  | IPv4 gateway. Required when `incus_network_type = "bridged"` **and** any instance has a static `ip`.     |
| incus_nameservers  | list(string) |    No    | DNS servers. Default `["1.1.1.1", "1.0.0.1"]`.                                                           |

<!-- CONTAINER CONFIGURATION -->

## Container Configuration

`incus_instances` is a map. Each map entry will becomes one container named `<namespace>-<name>`.

```hcl
incus_instances = {
  "<name>" = {
    # Required
    cpu    = number
    memory = string   # "512MiB" or "2GiB"

    # Optional
    ip      = optional(string, null)   # null = DHCP; string = static IP
    subnet  = optional(number, 24)     # /16, /24, etc. Only used with static IP
    nesting = optional(bool, false)

    bind_mounts = optional(list(object({
      host_path  = string
      mount_path = string
      readonly   = optional(bool, false)
      shift      = optional(bool, true)
    })), [])

    extra_config = optional(map(string), {})
  }
}
```

Notes:

- `memory` accepts `MiB` or `GiB` only, positive values: `512MiB`, `2GiB`. `MB`/`GB`/`KiB` are
  rejected.
- `ip` is validated as a valid IPv4 when non-null. Duplicates across the map are rejected.
- `bind_mounts.host_path` and `mount_path` must both be absolute paths (start with `/`).
- `shift` defaults to `true` (recommended to avoid most permission issues)

<!-- NETWORKING CONFIGURATION -->

## Networking Configuration

This project support DHCP and static IP address. See
[Network Configuration](../../docs/network-configuration.md)

<!-- BIND MOUNTS -->

## Bind Mounts

Mount host directories into containers. See the
[Incus bind mount FAQ](https://linuxcontainers.org/incus/docs/main/faq/#can-i-bind-mount-my-home-directory-in-a-container).

```hcl
bind_mounts = [
  {
    host_path  = "/mnt/media"
    mount_path = "/media"
    readonly   = false
    shift      = true
  }
]
```

- `host_path` must already exist on the host (Opentofu does not create it).
- Duplicates (`host_path` + `mount_path` pairs) are silently collapsed by the module.
- Deleting files inside the container **deletes them on the host**. Use `readonly = true` when in
  doubt.
- `shift = true` (default) uses idmapped mounts to align UIDs/GIDs. Requires kernel >= 5.12.

<!-- RUNNING DOCKER INSIDE AN INCUS CONTAINER -->

## Running Docker Inside an Incus Container

Set `nesting = true` on the instance:

```hcl
incus_instances = {
  "docker-host" = { cpu = 4, memory = "4GiB", nesting = true }
}
```

What happens:

1. The `<namespace>-nesting` profile is created (once per directory) and attached to the instance,
   it sets `security.nesting`, `security.syscalls.intercept.mknod`,
   `security.syscalls.intercept.setxattr`.
2. An `exec` block runs `templates/nesting.sh` after cloud-init finishes, installing
   `fuse-overlayfs`.

Then **INSIDE** the container (**NOT** on Incus host), configure Docker to use `fuse-overlayfs`
after we install Docker inside the container:

```shell
sudo tee /etc/docker/daemon.json >/dev/null <<'EOF'
{ "storage-driver": "fuse-overlayfs" }
EOF
sudo systemctl restart docker
```

This can help avoid the `invalid argument` error with the default overlayfs storage driver on an
already nested filesystem. This setup only tested with Incus `dir` filesystem and has not yet been
tested with `btrfs` or `zfs` Incus filesystem.

The `btrfs` and `zfs` Incus filesystem still need to be tested if it need for we to add the
`/etc/docker/daemon.json` file when running Docker inside a nested Incus container.

<!-- OUTPUTS -->

## Outputs

| Output       | Type          | Description                                                                                                  |
| :----------- | :------------ | :----------------------------------------------------------------------------------------------------------- |
| `containers` | `map(object)` | Map keyed by instance name containing `name` (full Incus container name) and `ipv4` (assigned IPv4 address). |

<!-- LICENSE -->

## License

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

This is an open source project under the MIT license.
