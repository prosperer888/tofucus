# Network Configuration

> [!NOTE]
>
> Changing `ip` or add an `ip` on an existing instance updates the DHCP reservation only, it does
> **NOT** force the instance to rerequest. Restart the container to apply:
>
> ```shell
> incus restart <instance>
> ```

Network configurations support by this Opentofu project.

The behaviour depends on `incus_network_type` and whether each instance has a static `ip`.

| `incus_network_type`        | `ip`   | Who assigns the IP       | Where the IP is configured          |
| :-------------------------- | :----- | :----------------------- | :---------------------------------- |
| `managed` (e.g. `incusbr0`) | `null` | Incus DHCP               | Guest requests via DHCP             |
| `managed`                   | static | Incus DHCP (reservation) | `ipv4.address` on the instance NIC  |
| `bridged` (e.g. `br0`)      | `null` | External DHCP (router)   | Guest requests via DHCP             |
| `bridged`                   | static | Us                       | Cloud-init netplan inside the guest |

## Managed bridge + DHCP

```hcl
incus_network      = "incusbr0"
incus_network_type = "managed"
incus_gateway      = null

incus_instances = {
  "web" = { cpu = 2, memory = "2GiB" }
}
```

Incus's DHCP server assigns the address. Use `tofu output` to see it.

## Managed bridge + static IP (DHCP reservation)

```hcl
incus_instances = {
  "web" = { ip = "10.161.30.10", cpu = 2, memory = "2GiB" }
}
```

`ipv4.address` is set on the instance NIC. The bridge's DHCP server reserves that address. The
instance still receives it via DHCP. Use `incus network ls` to check network range.

## Bridged + DHCP

```hcl
incus_network      = "br0"
incus_network_type = "bridged"
incus_gateway      = null

incus_instances = {
  "web" = { cpu = 2, memory = "2GiB" }
}
```

Our external DHCP server (usually the router) assigns the IP. No need to set the `ip` variable.

## Bridged + static IP (cloud-init netplan)

```hcl
incus_network      = "br0"
incus_network_type = "bridged"
incus_gateway      = "192.168.0.1"

incus_instances = {
  "web" = { ip = "192.168.0.150", subnet = 24, cpu = 2, memory = "2GiB" }
}
```

Cloud-init writes a netplan config inside the container. Requirements:

- `incus_gateway` must be set.
- `ip` and `gateway` must be in the same subnet (validated).
- Choose the addresses **outside** our router DHCP range. For example make sure `192.168.0.150` is
  not already been used by others devices in example above.
