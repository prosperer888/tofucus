# OpenTofu: Incus Containers

OpenTofu configuration for deploying [Incus](https://linuxcontainers.org/incus/) containers with
DHCP or static IPv4, CPU/memory limits, cloud-init provisioning, optional nested virtualization, and
optional host bind mounts.

Built on the [`lxc/incus`](https://search.opentofu.org/provider/lxc/incus/latest) provider.

> [!WARNING]
>
> - Cloud images only (image name must end with `/cloud`).
> - Containers only - no Incus virtual machines.
> - A storage pool and network bridge must already exist on the host.

<!-- TOC -->

## Table of Contents

<!--
<details>
  <summary>Click to expand</summary>
-->

<!-- toc -->

- [Supported Container Images](#supported-container-images)
- [Requirements](#requirements)
  - [OpenTofu](#opentofu)
  - [Incus](#incus)
- [Directory Structure](#directory-structure)
- [Modules](#modules)
- [Variables](#variables)
- [Container Configuration](#container-configuration)
- [How It Works](#how-it-works)
- [Networking Configuration](#networking-configuration)
- [Bind Mounts](#bind-mounts)
- [Nested Container Workloads](#nested-container-workloads)
  - [Enable nesting](#enable-nesting)
  - [Install fuse-overlayfs](#install-fuse-overlayfs)
  - [Use both options](#use-both-options)
- [Example `tfvars` File](#example-tfvars-file)
- [Usage](#usage)
- [Outputs](#outputs)
- [Managing Existing Instances](#managing-existing-instances)
  - [Find the OpenTofu Project](#find-the-opentofu-project)
  - [Destroy Existing Instances](#destroy-existing-instances)
- [Remote Connection](#remote-connection)
- [Troubleshooting](#troubleshooting)
  - [Cannot SSH into container](#cannot-ssh-into-container)
  - [Container has no IP](#container-has-no-ip)
  - [Bind mount permission denied](#bind-mount-permission-denied)
  - [`tofu apply` fails with `Storage pool not found`](#tofu-apply-fails-with-storage-pool-not-found)
  - [`tofu apply` hangs at `wait_for cloud-init`](#tofu-apply-hangs-at-wait_for-cloud-init)
- [TODO](#todo)
- [License](#license)

<!-- tocstop -->

<!-- </details> -->

<!-- SUPPORTED PLATFORMS -->

## Supported Container Images

- Debian/Ubuntu
- Red Hat/Fedora family
- Arch Linux

Use Incus cloud images (images ending with `/cloud`). We can search available images with:

```shell
incus image list images:
```

<!-- REQUIREMENTS -->

## Requirements

### OpenTofu

- OpenTofu >= 1.9.1
- Provider [`lxc/incus`](https://search.opentofu.org/provider/lxc/incus/latest) >= 0.3.1
  (automatically downloaded when running `tofu init`).

### Incus

- Incus installed and initialised (`incus admin init`).
- Incus managed network bridge (e.g. `incusbr0`) or an existing Linux bridge (e.g. `br0` unmanaged).
- Existing Incus storage pool (the default pool is usually named `default`).
- User must have permission to access the Incus socket (usually a member of the `incus-admin`
  group).
- Incus cloud images available (example: `debian/12/cloud`).

We can check our available networks and storage pools with:

```shell
incus network list
incus storage list
```

<!-- DIRECTORY STRUCTURE -->

## Directory Structure

<details>
  <summary>Click to expand</summary>

```shell
.
├── docs
│   ├── network-configuration.md
│   └── provider-remote-connection.md
├── LICENSE
├── main.tf
├── modules
│   ├── instance
│   │   ├── main.tf
│   │   ├── outputs.tf
│   │   ├── README.md
│   │   ├── templates
│   │   │   ├── install-fuse-overlayfs.sh
│   │   │   └── network-config-cloudinit.yaml.tftpl
│   │   ├── variables.tf
│   │   └── versions.tf
│   └── profiles
│       ├── base.tf
│       ├── main.tf
│       ├── nesting.tf
│       ├── network.tf
│       ├── outputs.tf
│       ├── provision.tf
│       ├── README.md
│       ├── templates
│       │   ├── provision-cloudinit.yaml.tftpl
│       │   └── provision.sh
│       ├── variables.tf
│       └── versions.tf
├── outputs.tf
├── provider.tf
├── README.md
├── terraform.tfvars.example
├── variables.tf
└── versions.tf
```

</details>

<!-- MODULES -->

## Modules

This project uses two local Opentofu modules:

| Module     | Description                              | Documentation                          |
| :--------- | :--------------------------------------- | :------------------------------------- |
| `instance` | Creates and configures Incus containers. | [README](./modules/instance/README.md) |
| `profiles` | Creates reusable Incus profiles.         | [README](./modules/profiles/README.md) |

<!-- VARIABLES -->

## Variables

| Variable             | Type         | Required | Description                                                                                                              |
| :------------------- | :----------- | :------: | :----------------------------------------------------------------------------------------------------------------------- |
| namespace            | string       |   Yes    | Prefix for all resources (e.g. `test` -> `test-c1`, `test-base-config`). Lowercase letters, digits, hyphens; 2-31 chars. |
| incus_instances      | map(object)  |   Yes    | Container definitions. See [Container Configuration](#container-configuration).                                          |
| incus_image          | string       |   Yes    | Cloud image name, must end with `/cloud` (e.g. `debian/13/cloud`).                                                       |
| incus_storage_pool   | string       |    No    | Storage pool for root disks. Must already exist (`incus storage list`). Default `default`.                               |
| incus_network        | string       |    No    | Bridge name. Default `incusbr0`.                                                                                         |
| incus_network_type   | string       |    No    | `managed` or `bridged`. Default `managed`.                                                                               |
| incus_gateway        | string       | Depends  | IPv4 gateway. Required when `incus_network_type = "bridged"` **and** any instance has a static `ip`.                     |
| incus_nameservers    | list(string) |    No    | DNS servers. Default `["1.1.1.1", "1.0.0.1"]`.                                                                           |
| ssh_public_key       | string       |   Yes    | SSH public key injected into the non-root user. Sensitive.                                                               |
| username             | string       |    No    | Non-root sudo user. Default `incus`.                                                                                     |
| timezone             | string       |    No    | Container timezone. Default `UTC`.                                                                                       |
| incus_remote_name    | string       |    No    | Incus remote name. Default `local`.                                                                                      |
| incus_remote_address | string       |    No    | Incus remote address. Default `unix://`.                                                                                 |
| incus_remote_token   | string       |    No    | Trust token (HTTPS remotes only). Sensitive.                                                                             |

<!-- CONTAINER CONFIGURATIONS -->

## Container Configuration

`incus_instances` is a map. Each map entry creates one container named `<namespace>-<name>`.

```hcl
incus_instances = {
  "<name>" = {
    # Required
    cpu    = number
    memory = string   # "512MiB" or "2GiB"

    # Optional
    ip      = optional(string, null)         # null = DHCP; string = static IP
    subnet  = optional(number, 24)           # /16, /24, etc. Only used with static IP
    nesting        = optional(bool, false)   # Attach the Incus nesting profile
    fuse_overlayfs = optional(bool, false)   # Install fuse-overlayfs package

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
- `nesting` and `fuse_overlayfs` are independent options. Enabling one does not automatically enable
  the other.
- `bind_mounts.host_path` and `mount_path` must both be absolute paths (start with `/`).
- `shift` defaults to `true` (recommended to avoid most permission issues)

<!-- HOW IT WORKS -->

## How It Works

The root `main.tf` connects two local OpenTofu modules:

- **`modules/profiles/`** - Creates reusable Incus profiles for common container configuration,
  networking, provisioning, and optional nested virtualization.
- **`modules/instance/`** - Creates Incus containers, attaches the shared profiles, and applies
  individual container configurations, including CPU/memory limits, static IP addresses, optional
  bind mounts, and optional `fuse-overlayfs` installation.

The shared profiles are created once per OpenTofu configuration and attached to the relevant
containers. Each container receives its own CPU, memory, networking, and optional bind mount
configuration.

The nesting profile is created only when at least one instance has `nesting = true`.

The `fuse_overlayfs` option is independent of the nesting profile. It controls whether the
`fuse-overlayfs` package is installed inside an individual container.

The `namespace` variable prefixes resource names (e.g. `test-c1`, `test-base-config`) to help
prevent naming conflicts when using multiple configurations on the same Incus server.

See the module documentation for implementation details:

- [Instance Module](./modules/instance/README.md)
- [Profiles Module](./modules/profiles/README.md)

<!-- NETWORKING CONFIGURATIONS -->

## Networking Configuration

This project supports DHCP and static IPv4 addresses. See
[Network Configuration](./docs/network-configuration.md)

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

<!-- NESTED CONTAINER WORKLOADS -->

## Nested Container Workloads

The `instance` module provides two independent options for configuring nested workloads.

### Enable nesting

Set `nesting = true` to attach the `<namespace>-nesting` profile to the container:

```hcl
incus_instances = {
  "docker-host" = {
    cpu     = 4
    memory  = "4GiB"
    nesting = true
  }
}
```

The nesting profile enables:

- `security.nesting`
- `security.syscalls.intercept.mknod`
- `security.syscalls.intercept.setxattr`

### Install fuse-overlayfs

Set `fuse_overlayfs = true` to install the `fuse-overlayfs` package inside the container:

```hcl
incus_instances = {
  "docker-host" = {
    cpu            = 4
    memory         = "4GiB"
    fuse_overlayfs = true
  }
}
```

This option installs the package after cloud-init finishes. It does not configure Docker or change
its storage driver automatically.

> [!NOTE]
>
> Setting `fuse_overlayfs = false` or omitting it does not uninstall the package if it was
> previously installed.

### Use both options

For Docker or other nested container workloads, you can enable both options:

```hcl
incus_instances = {
  "docker-host" = {
    cpu            = 4
    memory         = "4GiB"
    nesting        = true
    fuse_overlayfs = true
  }
}
```

If Docker requires `fuse-overlayfs`, configure its storage driver **INSIDE** the container after
installing Docker:

```shell
sudo tee /etc/docker/daemon.json >/dev/null <<'EOF'
{ "storage-driver": "fuse-overlayfs" }
EOF

sudo systemctl restart docker
```

**Note:** `fuse-overlayfs` may help avoid `invalid argument` errors when using Docker's default
overlay storage driver inside nested environments. Whether it is necessary depends on the host
kernel, filesystem, and container configuration.

This setup has been tested with Incus using the `dir` storage driver. Testing with `btrfs` and `zfs`
is still pending.

<!-- EXAMPLE TFVARS -->

## Example `tfvars` File

Example for our `terraform.tfvars` file.

```hcl
namespace      = "test"
ssh_public_key = "ssh-ed25519 AAAA... you@host"

incus_image        = "debian/13/cloud"
incus_storage_pool = "default"

incus_network      = "incusbr0"
incus_network_type = "managed"
incus_gateway      = null
incus_nameservers  = ["1.1.1.1", "1.0.0.1"]

incus_instances = {
  "c1" = {
    cpu    = 2
    memory = "2GiB"
  }

  "c2" = {
    cpu            = 1
    memory         = "1GiB"
    nesting        = true
    fuse_overlayfs = true

    bind_mounts = [{
      host_path  = "/srv/data"
      mount_path = "/data"
      shift      = true
    }]
  }
}
```

<!-- USAGE -->

## Usage

```shell
cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars

tofu init
tofu plan

# option 1: Set the key in terraform.tfvars
tofu apply

# option 2: Use an environment variable
export TF_VAR_ssh_public_key="$(cat ~/.ssh/id_ed25519.pub)"
tofu apply

# option 3: Pass the key directly
tofu apply -var="ssh_public_key=$(cat ~/.ssh/id_ed25519.pub)" -auto-approve

# ssh into container
ssh <username>@<ip-from-output>
```

Destroy:

```shell
tofu destroy -auto-approve
```

**Add / remove a container:** edit the `incus_instances` map in `terraform.tfvars`, run `tofu plan`
then `tofu apply`. Removing an entry destroys that container but leaves the shared profiles intact.

<!-- OUTPUTS -->

## Outputs

```hcl
containers = {
  "c1" = {
    "ipv4" = "10.161.30.186"
    "name" = "test-c1"
  }
  "c2" = {
    "ipv4" = "10.161.30.131"
    "name" = "test-c2"
  }
}
reminder = "SSH: ssh incus@<ip-from-containers-output>"
```

`ipv4` is populated on first apply, the instance resource uses `wait_for { type = "ipv4" }`, so
`tofu apply` returns only after the guest has an address.

<!-- MANAGING EXISTING INSTANCE -->

## Managing Existing Instances

Before running `tofu destroy`, make sure we are inside the correct OpenTofu project directory.
Running it from the wrong directory may result in an error or affect a different set of resources.

### Find the OpenTofu Project

If we forget in which directory we previously used to run `tofu apply`, we can check the metadata
stored on our Incus instance.

<!-- markdownlint-disable MD036 -->

**Option 1. Check Incus metadata (recommended)**

> [!NOTE]
>
> If we has `grep` alias to `ripgrep` (rg), just remove the '-E' so it became `| grep 'user\.`

```bash
incus config show <instance-name> --expanded \
  | grep -E 'user\.(managed_by|tofu_project_name|tofu_project_path)'
```

The `user.tofu_project_path` value shows the original project directory.

**Option 2. Find local OpenTofu state files**

```bash
find / -name "terraform.tfstate" 2>/dev/null
```

**Option 3. Find OpenTofu working directories**

```bash
find / -type d -name ".terraform" 2>/dev/null
```

Note that `.terraform` directories do not necessarily contain the actual state file. If the project
uses a remote backend, its state is stored remotely.

### Destroy Existing Instances

Once you have located the correct project directory:

```bash
cd /path/to/opentofu/project

# Review resources before destroying
tofu plan -destroy

# Destroy managed resources
tofu destroy
```

**Important:** Always review the destroy plan before confirming. Do not manually delete the state
file or `.terraform` directory to remove instances. OpenTofu uses its state to track the resources
it manages.

<!-- markdownlint-enable MD036 -->

<!-- REMOTE CONNECTION -->

## Remote Connection

Deploy Incus container on remote Incus server

[OpenTofu remote connection guide](/docs/provider-remote-connection.md)

<!-- TROUBLESHOOT -->

## Troubleshooting

<details>
  <summary>Click to expand</summary>

### Cannot SSH into container

```shell
# Check cloud-init status
incus exec <container> -- cloud-init status --long

# Check whether the SSH service is running
incus exec <container> -- systemctl status ssh   # or sshd

# Check the setup logs
incus exec <container> -- cat /var/log/tofu-provision.log
```

If `cloud-init status` says `error`, inspect `/var/log/cloud-init.log` and
`/var/log/cloud-init-output.log` inside the container.

### Container has no IP

```shell
incus list
incus config show <container> --expanded | grep -A3 eth0
```

- **Managed bridge:** check `incus network show incusbr0` for the DHCP range.
- **Bridged + DHCP:** check the external DHCP server/router.
- **Bridged + static:** verify `incus_gateway` is set, and `ip`/`gateway` share a subnet
  (`tofu plan` rejects mismatches).
- **Managed + static:** verify `ip` is outside the managed bridge's dynamic range, or that Incus
  accepted the reservation (`incus config show <container>` shows `ipv4.address`).

### Bind mount permission denied

- Confirm `shift = true` on the mount.
- Check kernel: `uname -r` (idmapped mounts need >= 5.12).
- Verify the host directory permissions (`ls -ld <host_path>`).

### `tofu apply` fails with `Storage pool not found`

The pool referenced by `incus_storage_pool` does not exist. Run `incus storage list` on the host and
either create the pool or change the variable to an existing one.

### `tofu apply` hangs at `wait_for cloud-init`

Cloud-init in the container is stuck. Open a second terminal and inspect:

```shell
incus exec <container> -- cloud-init status --long
incus exec <container> -- tail -50 /var/log/cloud-init-output.log
```

If we deploy too many containers at once, the `wait_for { type = "cloud-init" }` block will
eventually time out.

</details>

<!-- TODO -->

## TODO

<details>
  <summary>Click to expand</summary>

- [x] DHCP support.
- [x] Static IP assignment.
- [x] Support Incus-managed and unmanaged bridges.
- [x] Cross-distribution cloud-init script.
- [x] CPU and memory limits.
- [x] Outputs.
- [x] Use Incus profiles and attach it to Incus container.
- [ ] Use Incus Project. This will replace `namespace` variable.
- [x] Bind mounts (host directories).
- [ ] Managed storage volumes (zfs/btrfs/dir).
- [ ] Multiple networks.
- [x] Support nested virtualization.
- [x] Support adding extra configuration options from
      [Incus instance options](https://linuxcontainers.org/incus/docs/main/reference/instance_options/).
- [ ] Support adding extra storage pools.

</details>

<!-- LICENSE -->

## License

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

This is an open source project under the MIT license.
