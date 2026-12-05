# Module: `profiles`

Creates reusable [Incus](https://linuxcontainers.org/incus/) profiles shared across containers in a
project namespace: base runtime settings, root storage pool, network attachment, `cloud-init` user
provisioning, and optional nested virtualization.

> [!NOTE]
>
> This `profiles` module will be used by `instance` module for Opentofu to create Incus container.
>
> Check root [README.md](../../README.md) on how to combine `instance` and `profiles` modules
> together to create Incus container.

<!-- TOC -->

## Table of Contents

<details>
  <summary>Click to expand</summary>

<!-- toc -->

- [Requirements](#requirements)
- [Profiles Created](#profiles-created)
- [Usage](#usage)
- [Variables](#variables)
- [Cloud-Init Provisioning](#cloud-init-provisioning)
- [Managed vs Bridged NIC](#managed-vs-bridged-nic)
- [Storage Pool](#storage-pool)
- [Outputs](#outputs)
- [License](#license)

<!-- tocstop -->

</details>

<!-- REQUIREMENTS -->

## Requirements

- OpenTofu >= 1.9.1
- Provider [`lxc/incus`](https://search.opentofu.org/provider/lxc/incus/latest) >= 0.3.1
- Pre-existing Incus storage pool (default: `default`) and network bridge (default: `incusbr0`).
  - Storage pool named `default` and network named `incusbr0` are default when we accept all the
    default options when we run `incus admin init`
  - To check Incus avaiables storage pool and network names uses command below:
    - `incus storage ls`
    - `incus network ls`

<!-- PROFILES CREATED -->

## Profiles Created

| File           | Profile Name              | Created When                                         | Purpose                                                                                                            |
| :------------- | :------------------------ | :--------------------------------------------------- | :----------------------------------------------------------------------------------------------------------------- |
| `base.tf`      | `<namespace>-base-config` | `enable_profiles = true`                             | Enables `boot.autostart`, records project metadata tags, and sets the `root` disk storage pool.                    |
| `network.tf`   | `<namespace>-network`     | `enable_profiles = true`                             | Attaches `eth0` to either a `managed` Incus network or an external `bridged` interface.                            |
| `provision.tf` | `<namespace>-provision`   | `enable_profiles = true`                             | Applies `cloud-init.user-data` to create the non-root user, add SSH keys, set timezone, and install base packages. |
| `nesting.tf`   | `<namespace>-nesting`     | `enable_profiles = true` and `enable_nesting = true` | Enables `security.nesting` and `mknod` / `setxattr` syscall interception for nested virtualization.                |

<!-- USAGE -->

## Usage

```hcl
module "profiles" {
  source = "./modules/profiles"

  namespace          = "test"
  incus_storage_pool = "default"
  incus_network      = "incusbr0"
  incus_network_type = "managed"
  username           = "incus"
  ssh_public_key     = "ssh-ed25519 AAAA... user@host"
  timezone           = "UTC"

  enable_profiles = true
  enable_nesting  = true
}
```

<!-- VARIABLES -->

## Variables

| Variable           | Type   | Required | Description                                                                                                              |
| :----------------- | :----- | :------: | :----------------------------------------------------------------------------------------------------------------------- |
| namespace          | string |   Yes    | Prefix for all resources (e.g. `test` -> `test-c1`, `test-base-config`). Lowercase letters, digits, hyphens; 2-31 chars. |
| ssh_public_key     | string |   Yes    | SSH public key injected into the non-root user. Sensitive.                                                               |
| enable_nesting     | bool   |   Yes    | `true` if any instance in the directory needs nesting.                                                                   |
| enable_profiles    | bool   |    No    | Controls whether any profiles are created.                                                                               |
| incus_storage_pool | string |    No    | Storage pool for root disks. Must already exist (`incus storage list`). Default `default`.                               |
| incus_network      | string |    No    | Bridge name. Default `incusbr0`.                                                                                         |
| incus_network_type | string |    No    | `managed` or `bridged`. Default `managed`.                                                                               |
| username           | string |    No    | Non-root sudo user. Default `incus`.                                                                                     |
| timezone           | string |    No    | Container timezone. Default `UTC`.                                                                                       |

> [!NOTE]
>
> The `enable_profiles` variable controls whether the base, network, and provisioning profiles are
> created. In the root module, this is automatically enabled when `incus_instances` contains at
> least one entry. When `incus_instances` is empty, the profiles will not created.

<!-- CLOUD-INIT PROVISIONING -->

## Cloud-Init Provisioning

The `<namespace>-provision` profile renders `templates/provision-cloudinit.yaml.tftpl` and runs
`templates/provision.sh` on first boot:

- Creates `${username}` with locked password, `/bin/bash` shell, passwordless `sudo`, and
  `${ssh_public_key}`.
- Configures the container timezone.
- Detects the OS (`ubuntu`/`debian`, `fedora`/`almalinux`/`rocky`, or `arch`), installs `curl`,
  `git`, `openssh-server`, and `python3` (for Ansible), and starts the SSH service.
- Writes completion status/marker to `/var/log/tofu-provision.log`.

<!-- NETWORK -->

## Managed vs Bridged NIC

- **Managed** (E.G. `incusbr0`): Incus controls DHCP and reservations. The instance module can add
  `ipv4.address` on the same NIC to make a static reservation.
- **Bridged** (E.G. `br0`): We provide the bridge. Incus cannot make reservations. Static IPs must
  be configured in-guest via cloud-init netplan which lives on the instance, not the profile.

<!-- STORAGE POOL -->

## Storage Pool

Incus Storage Pool Is Not Created by this Opentofu project. Storage pool must exists first, usually
when we install Incus and run `incus admin init` and choose default, storage pool will be create and
will be named as **default**

The `base_config` profile has a `root` device:

```hcl
device {
  name = "root"
  type = "disk"
  properties = { path = "/", pool = var.incus_storage_pool }
}
```

This **selects** a pool, it does not create one. If the pool doesn't exist, instance creation fails
at apply time with:

```
Failed loading storage pool: Storage pool not found
```

Verify with `incus storage list` command on the host before applying.

<!-- OUTPUTS -->

## Outputs

| Output    | Type   | Description                                                                     |
| :-------- | :----- | :------------------------------------------------------------------------------ |
| base      | string | Name of `<namespace>-base-config`, or `null` when `enable_profiles = false`.    |
| network   | string | Name of `<namespace>-network`, or `null` when `enable_profiles = false`.        |
| provision | string | Name of `<namespace>-provision`, or `null` when `enable_profiles = false`.      |
| nesting   | string | Name of `<namespace>-nesting`, or `null` when nesting or profiles are disabled. |

Callers (`modules/instance/`) treat `null` as "profile doesn't exist will be omit from list".

<!-- LICENSE -->

## License

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

This is an open source project under the MIT license.
