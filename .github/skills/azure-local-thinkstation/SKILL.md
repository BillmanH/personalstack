---
name: azure-local-thinkstation
description: Inspect and connect to the Lenovo ThinkStation that hosts this repository's Azure Local instance. Use for Azure Arc status checks, Azure CLI discovery, and SSH access to the Azure Linux machine.
---

# Azure Local ThinkStation access

Use [resources.yml](./resources.yml) as the source of truth for the tenant, subscription, resource group, Arc machine, and current connection metadata. Do not copy Azure tokens, passwords, private keys, certificate material, or command output containing those values into this repository.

When a task requires Python, prefer `uv` (`uv run`, `uv sync`, `uv add`, or `uv tool run`) over direct `pip`, `venv`, or globally installed Python tooling.

## Set local variables

Fresh clones do not include the gitignored [resources.yml](./resources.yml). If it is missing, stop before running any Azure or SSH commands. Tell the user to copy [resources.example.yml](./resources.example.yml) to `resources.yml` in the same directory and replace the placeholders with their own values. From the repository root, the PowerShell command to run **only if the local file is missing** is:

```powershell
Copy-Item .github\skills\azure-local-thinkstation\resources.example.yml .github\skills\azure-local-thinkstation\resources.yml
```

Do not guess missing values or run commands with placeholders. If a value required by the requested operation is blank or still a placeholder, tell the user which YAML key to fill in before continuing. The SSH key path, SSH alias, and LAN IP are optional unless the chosen connection method uses them.

Set these variables in your local shell from `resources.yml`. Never commit the real values:

```powershell
$TENANT_ID          = "<azure.tenant_id>"
$SUBSCRIPTION_ID    = "<azure.subscription.id>"
$ARC_RESOURCE_GROUP = "<arc.resource_group>"
$ARC_MACHINE_NAME   = "<arc.machine.name>"
$LOCAL_USER         = "<connectivity.ssh.local_user>"
$SSH_KEY_PATH       = "<connectivity.ssh.key_path>"
$SSH_ALIAS          = "<connectivity.ssh.alias>"
$LAN_IPV4           = "<connectivity.lan.ipv4>"
```

## Before connecting

Confirm the Azure CLI is installed and authenticated to the tenant and subscription from the YAML inventory:

```powershell
az login --tenant $TENANT_ID
az account set --subscription $SUBSCRIPTION_ID
az account show --query "{subscription:name, subscriptionId:id, tenantId:tenantId, user:user.name}" --output table
```

Do not assume the current default subscription is correct. Check `Connected` and the provisioning state before trying SSH:

```powershell
az resource show `
  --subscription $SUBSCRIPTION_ID `
  --resource-group $ARC_RESOURCE_GROUP `
  --resource-type Microsoft.HybridCompute/machines `
  --name $ARC_MACHINE_NAME `
  --query "{name:name,status:properties.status,provisioningState:properties.provisioningState,os:properties.osSku,agentVersion:properties.agentVersion,lastStatusChange:properties.lastStatusChange}" `
  --output table
```

Refresh connection facts when a DHCP address or Azure resource has changed. Never use stale IP or status information without checking ARM:

```powershell
az resource show `
  --subscription $SUBSCRIPTION_ID `
  --resource-group $ARC_RESOURCE_GROUP `
  --resource-type Microsoft.HybridCompute/machines `
  --name $ARC_MACHINE_NAME `
  --query "properties.networkProfile.networkInterfaces[].ipAddresses[].address" `
  --output table
```

## Connect with Azure Arc SSH

Prefer Azure Arc SSH. It uses the Arc relay and does not require exposing port 22 to the internet. Ensure the Azure CLI SSH extension is installed and at least version 2.0.4:

```powershell
az extension add --name ssh --upgrade
az extension show --name ssh --query version --output tsv
```

For Microsoft Entra authentication, ensure the Arc machine has the `AADSSHLoginForLinux` extension and the connecting user has either `Virtual Machine User Login` or `Virtual Machine Administrator Login` at the machine scope or above:

```powershell
az connectedmachine extension show `
  --subscription $SUBSCRIPTION_ID `
  --resource-group $ARC_RESOURCE_GROUP `
  --machine-name $ARC_MACHINE_NAME `
  --name AADSSHLoginForLinux

az ssh arc `
  --subscription $SUBSCRIPTION_ID `
  --resource-group $ARC_RESOURCE_GROUP `
  --name $ARC_MACHINE_NAME `
  -- -o BatchMode=yes hostname
```

`Virtual Machine Local User Login` does not grant Entra certificate login. Entra authentication uses the `Microsoft.HybridCompute/machines/login/action` data action from `Virtual Machine User Login` or `Virtual Machine Administrator Login`.

Grant access by adding users to the `home-iot-stack-operators` Entra group, which holds `Virtual Machine Administrator Login` at subscription scope. Role assignments on the Arc machine or its `AzLocal-ManagedResources-*` resource group fail with `DenyAssignmentAuthorizationFailed`, even for Owners, because Azure Local manages that group. See [the IoT Operations permissions guide](../../../docs/iot-operations-permissions.md).

If the extension is missing, an authorized resource operator can install it:

```powershell
az connectedmachine extension create `
  --subscription $SUBSCRIPTION_ID `
  --resource-group $ARC_RESOURCE_GROUP `
  --machine-name $ARC_MACHINE_NAME `
  --name AADSSHLoginForLinux `
  --publisher Microsoft.Azure.ActiveDirectory `
  --type AADSSHLoginForLinux `
  --location eastus `
  --enable-automatic-upgrade true `
  --auto-upgrade-minor-version true
```

For an interactive session with the existing local account:

```powershell
az ssh arc `
  --subscription $SUBSCRIPTION_ID `
  --resource-group $ARC_RESOURCE_GROUP `
  --name $ARC_MACHINE_NAME `
  --local-user $LOCAL_USER
```

This command prompts for the local account password when it is configured for password authentication. Never place that password in a command, environment file, skill, commit, or shell history.

After the public key has been authorized on the host, use batch-safe key authentication:

```powershell
az ssh arc `
  --subscription $SUBSCRIPTION_ID `
  --resource-group $ARC_RESOURCE_GROUP `
  --name $ARC_MACHINE_NAME `
  --local-user $LOCAL_USER `
  --private-key-file $SSH_KEY_PATH `
  -- -o IdentitiesOnly=yes -o BatchMode=yes hostname
```

The private key must remain on the operator's workstation. It must never be copied into the repository or included in a skill.

If a fresh machine reports that port 22 is not allowed in its Arc endpoint, configure it only after confirming the target resource:

```powershell
az ssh arc --yes `
  --subscription $SUBSCRIPTION_ID `
  --resource-group $ARC_RESOURCE_GROUP `
  --name $ARC_MACHINE_NAME `
  --local-user $LOCAL_USER
```

This changes the Arc service configuration to permit SSH relay traffic to port 22. Port 22 is still not exposed through a public firewall rule.

## Direct LAN SSH fallback

Direct SSH is only a fallback while on the same trusted network:

```powershell
ssh "$LOCAL_USER@$LAN_IPV4"
```

The address is private, assigned by DHCP, and may change. Refresh it from the Arc network profile before relying on it. If the SSH alias exists locally, use:

```powershell
ssh $SSH_ALIAS
```

Keep the local SSH configuration and keys outside the repository.

## Verified state and known limitations

- The Arc machine was `Connected`, provisioning had succeeded, and the agent reported Microsoft Azure Linux 3.0.
- `az ssh arc` reached the SSH daemon through the Azure relay after its port 22 service configuration was enabled.
- The machine's `AADSSHLoginForLinux` extension was installed at version 1.0.3600.2 and reported `Succeeded`.
- On 2026-12-29, Entra SSH with sudo succeeded through the Arc relay after the user was added to `home-iot-stack-operators`. Before that, it was blocked because the identity had only `Virtual Machine Local User Login`.
- The K3s 1.35.4 single node is `Ready` and Arc-enabled as `MZ00QNHP` in `home-iot-stack`. OIDC/workload identity and custom locations are enabled.
- Azure IoT Operations Essentials instance `mz00qnhp-aio` (version 1.5.87) is deployed to `MZ00QNHP` using the stable runtime. Its custom location is `mz00qnhp-aio-cl`.
- The dedicated Device Registry namespace is `mz00qnhp-aio-ns`; the schema registry is `mz00qnhp-aio-schema`, backed by HNS storage account `mz00qnhpaio`.
- `az iot ops check --as-object` reported the post-deployment service summary successful. OPC UA is not part of the Essentials SKU; no assets, devices, or dataflows have been configured yet.
- On 2027-01-01, connector templates `onvif-connector` (ONVIF 1.6.9) and `rest-http-connector` (REST/HTTP 1.4.4) were added to `mz00qnhp-aio`. Both report `Succeeded` and have synced to the cluster as `connectortemplates.akri.iotoperations.azure.com`. Connector pods start only after a device uses a `Microsoft.Onvif` or `Microsoft.Http` inbound endpoint.
- Other AIO instances in the subscription are separate deployments and were not modified.
- The existing key at `$SSH_KEY_PATH` was rejected by the machine, so key authentication is not currently usable.
- Direct SSH to the LAN address on port 22 timed out from the verifying workstation. Use the Arc relay unless LAN SSH is specifically required and its firewall/service state has been checked.

The Azure CLI SSH extension may exit successfully after printing an SSH failure. Treat a real shell command such as `hostname` as the connection test:

```powershell
az ssh arc `
  --subscription $SUBSCRIPTION_ID `
  --resource-group $ARC_RESOURCE_GROUP `
  --name $ARC_MACHINE_NAME `
  -- -o BatchMode=yes hostname
```

Do not claim that access succeeded until the command returns output from the remote host.
