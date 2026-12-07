# Remote Incus Connection

[Terraform Provider For Incus](https://search.opentofu.org/provider/lxc/incus/latest#description)

> [!IMPORTANT]
>
> In this guide, `homelab` and `192.168.1.100` is just an **EXAMPLE**. `homelab` can be anything we
> want, but the IP address need to be replace with what our Incus server IP address is.

By default, opentofu connects to the local incus daemon through the Unix socket:

```hcl
provider "incus" {
  default_remote = "local"

  remote {
    name    = "local"
    address = "unix://"
  }
}
```

> [!NOTE]
>
> **No** trust token is required when using the local Unix socket.

For remote incus servers (for example CI/CD runners, management hosts, or workstations), configure a
remote HTTPS endpoint instead.

> [!NOTE]
>
> For a remote incus server, there is no need to install incus on the control machine. The opentofu
> provider communicates directly with the remote incus API. Alternatively we can install
> `incus-client`, it will provides the Incus CLI without the full Incus container/VM daemon. It is
> useful for managing containers and VMs on a remote Incus server.

## 1. Enable The Incus API

> [!NOTE]
>
> During `incus init`, incus normally configures the HTTPS API to listen on port `8443`.

On the **incus server**, verify the API is listening:

```bash
incus config show
```

Look for:

```shell
core.https_address: '[::]:8443'
```

If not configured:

```bash
incus config set core.https_address :8443
```

Reference:

- [incus config set](https://linuxcontainers.org/incus/docs/main/reference/manpages/incus/config/set)

### Open The Firewall On The Incus Server

We need to allow incoming TCP traffic on port `8443` on incus server/host.

**If using `ufw` (Ubuntu/Debian default):**

```bash
sudo ufw allow 8443/tcp
sudo ufw reload
```

**If using `firewalld` (Fedora/RHEL):**

```bash
sudo firewall-cmd --permanent --add-port=8443/tcp
sudo firewall-cmd --reload
```

### Verify That The Port Is Reachable

After opening the firewall, test from the client machine (where OpenTofu runs and Incus is not
installed):

```shell
nc -vz <incus-server-ip> 8443
```

---

## 2. Generate A Trust Token

On the **incus server:**

```bash
incus config trust add homelab
```

Save the generated token.

> [!NOTE]
>
> `homelab` can be any name we want, above example use `homelab` for simplicity

Reference:

- [incus config trust add](https://linuxcontainers.org/incus/docs/main/reference/manpages/incus/config/trust/add/#incus-config-trust-add-md)

## 3. Configure OpenTofu Incus Provider

Example:

> [!WARNING]
>
> Setting `accept_remote_certificate = true` automatically accepts the server's TLS certificate
> without verification. For production, consider using a trusted CA. Check
> [PKI Support](https://search.opentofu.org/provider/lxc/incus/latest#pki-support)

```hcl
provider "incus" {
  generate_client_certificates = true
  accept_remote_certificate    = true
  # 'homelab' are from when we run 'incus config trust add homelab' in step 2 above
  default_remote               = "homelab"

  remote {
    name    = "homelab"
    address = "https://192.168.1.100:8443"
    token   = "<generated-token>"
  }
}
```

After we edit our `provider.tf` file, we can test it with `tofu` command below:

```bash
tofu init
tofu plan

# Make sure we already set our terraform.tfvars file correctly before run tofu apply
tofu apply
```

## 4. Register the remote

If we has `incus-client` installed, we can run command below so that we can managed remote Incus
from local machine (machine that run OpenTofu).

```bash
incus remote add homelab https://192.168.1.100:8443
```

Command above will make that we can run incus commands from local machine to control remote Incus
server. For example when we run `incus list homelab:` it will show instances that we deploy with
this OpenTofu module on Incus remote server. If we don't want to install `incus-client`, we can just
SSH into our remote Incus server and managed it from there.

---

## Alternative: Configure Remote Using Incus CLI

Instead of defining the remote connection directly inside `provider.tf` like above, we can configure
it using the Incus CLI.

This method is useful when OpenTofu runs on a machine that already has the Incus CLI installed.
Alternatively, we can install the incus-client package without installing the full Incus server.

For Debian-based distributions, check whether the package is available:

> [!NOTE]
>
> Since **Debian 13** and **Ubuntu 24.04**, Incus is packaged in the official repositories. The
> version is **pinned** by the distribution, often an older LTS. Use
> [Zabbly Incus repository](https://github.com/zabbly/incus) if want latest version.

```bash
sudo apt update && sudo apt search incus-client
```

If available, install it:

```bash
sudo apt install incus-client
```

For other distributions, check the [Zabbly Incus repository](https://github.com/zabbly/incus).

> [!NOTE]
>
> `incus-client` provides the Incus CLI without the full Incus container/VM daemon. It is useful for
> managing containers and VMs on a remote Incus server.

### 1. Register the remote

Run this command on the machine where OpenTofu will run:

```bash
incus remote add homelab https://192.168.1.100:8443
```

Replace the IP address and port with our Incus server address.

The command will ask we to:

1.1. Verify the Incus server certificate fingerprint.

```txt
Certificate fingerprint: ...
ok (y/n/[fingerprint])?
```

If we don't want just randomly accept the fingerprint, we can verify the fingerprint on the Incus
server with command below:

```bash
incus info
```

And find `certificate_fingerprint: ...` and compare it with the fingerprint displayed by
`incus remote add` command above just now. If both fingerprints match, enter `y` to accept the
certificate.

1.2. Provide the trust token generated on the Incus server.

On Incus server (**NOT** on machine that has OpenTofu installed), run command below to generate
trust token

```bash
incus config trust add homelab
```

Copy the generated token and paste it into the prompt on the machine running OpenTofu. After
successful registration, Incus will display:

```txt
Client certificate now trusted by server: homelab
```

Incus will save the remote configuration and client certificate inside:

```text
~/.config/incus/
```

### 2. Verify the remote connection

```bash
incus list homelab:
```

If the connection is successful, this command will display the instances on the remote Incus server.

### 3. Configure provider.tf

Instead of defining the remote connection using the `remote {}` block, use `default_remote` to
reference the remote configured through the Incus CLI.

```hcl
provider "incus" {
  default_remote = var.incus_remote_name
}
```

> [!NOTE]
>
> If we leave it as it's, OpenTofu will not complaint or error out. So just leave it.

### 4. Configure terraform.tfvars

```hcl
incus_remote_name = "homelab"
```

OpenTofu will reuse the remote configuration and client certificate created by the Incus CLI.

**Important:** The machine running OpenTofu must have access to the Incus CLI configuration and its
client certificate. If we run OpenTofu as another user or inside a CI runner, that environment needs
its own Incus client configuration.

> [!NOTE]
>
> For CI/CD we can use
> [Environment Variable](https://search.opentofu.org/provider/lxc/incus/latest#environment-variable-remote)
>
> Provide the **trust token** through environment variables, and set the value in **Actions
> Secrets** section in our git hosting service (Forgejo, Gitea or Github)
>
> ```bash
> export INCUS_REMOTE="homelab"
> export INCUS_ADDR="https://192.168.1.100:8443"
> export INCUS_TOKEN="${{ secrets.INCUS_TOKEN }}"
> ```
>
> Environment variables override values defined in the provider configuration, useful for CI/CD
> pipelines.

**For this repository, the `provider.tf` file look like below:**

```hcl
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
```

The variables can be set at `terraform.tfvars` file

> [!TIP]
>
> For CI/CD, avoid storing tokens in `terraform.tfvars`. Use CI secrets and environment variables
> instead.

## 4. Apply

Run opentofu normally:

```bash
tofu init
tofu plan
tofu apply
```

The provider will automatically:

- Trust the remote server certificate.
- Generate client certificates if needed.
- Register the client with the incus server using the trust token.

---

## Resetting/Testing from Scratch

When in **development stage**, we can **reset/remove** trusted list like below. Incus
**token/certificates** located at `~/.config/incus`

### On the Incus Server

```bash
# check incus trusted list
incus config trust list

# Remove trusted list
incus config trust remove <fingerprint>
```

### On Local Machine

```bash
# If we have the 'incus client' installed (optional but convenient)
# (Optional) List remote configuration
incus remote list

# (Optional) Remove incus remote configuration from local machine
incus remote remove <remote-name>

# Remove local client certificates and config
rm -rf ~/.config/incus

# Clean opentofu artifacts
rm -rf .terraform .terraform.lock.hcl terraform.tfstate
```

Then we can continue from [Step 2. Generate a Trust Token](#2-generate-a-trust-token) above.

---

## Troubleshooting

### Common Error: Connection Timeout

If OpenTofu returns an error similar to:

```shell
dial tcp 192.168.1.100:8443: i/o timeout
```

check the following:

1. Verify the Incus HTTPS API is enabled:

   ```bash
   incus config get core.https_address
   ```

2. Verify Incus is listening on port `8443`:

   ```bash
   ss -tlnp | grep 8443
   ```

3. Verify the firewall allows TCP port `8443`:

   ```bash
   sudo ufw allow 8443/tcp
   ```

4. Verify the control machine can reach the API:

   ```bash
   nc -vz 192.168.1.100 8443
   ```

A timeout error occurs before authentication and trust-token validation. It usually indicates a
networking or firewall issue.
