# Permissions needed to deploy Azure IoT Operations

## Current access

The Entra security group `home-iot-stack-operators` provides access for the ThinkStation and Azure IoT Operations deployment. Manage access by changing group membership rather than creating per-user role assignments:

```powershell
$group = 'home-iot-stack-operators'
$userObjectId = '<user-object-id>'
az ad group member add --group $group --member-id $userObjectId
```

The group has these role assignments:

| Role | Scope |
| --- | --- |
| `Virtual Machine Administrator Login` | Subscription |
| `Azure IoT Operations Onboarding` | `home-iot-stack` resource group |
| `Azure Arc Enabled Kubernetes Cluster User Role` | `home-iot-stack` resource group |

`Virtual Machine Administrator Login` is assigned at subscription scope because Azure Local places a deny assignment on its managed resource group. That deny blocks role assignments on the managed resource group and Arc machine, even for Owners. Subscription scope is broader: group members can use Entra login on any Entra-enabled VM or Arc machine in the subscription. The role also allows privileged shell access.

The Owner account's Entra SSH access through the Arc relay, including sudo, was verified on 2026-12-29. New members may need to wait for group membership propagation and run `az login` again.

## Deployment prerequisites

The Arc-enabled server is `Connected`, the `AADSSHLoginForLinux` extension reports `Succeeded`, K3s is installed and its node is `Ready`, and the required Azure resource providers are registered.

## Deployment status

The Lenovo SFF is Arc-enabled as Kubernetes cluster `MZ00QNHP` in `home-iot-stack`. Azure IoT Operations instance `mz00qnhp-aio` is deployed there with the Essentials SKU and stable runtime (version 1.5.87). Its existing Device Registry namespace, schema registry, and schema storage in `home-iot-stack` are the designated source of truth for device and asset management and schemas. The Lenovo deployment stays as-is; other sites will adopt these resources later. See the [unified device inventory design](./unified-device-inventory.md).

The post-deployment `az iot ops check --as-object` service summary succeeded. Essentials does not include OPC UA. No assets, devices, or dataflows have been configured yet.

These connector templates are installed on the instance:

| Template | Connector | Metadata version | Device endpoint type |
| --- | --- | --- | --- |
| `onvif-connector` | ONVIF | 1.6.9 | `Microsoft.Onvif` |
| `rest-http-connector` | REST/HTTP | 1.4.4 | `Microsoft.Http` |

Connector pods are created only after a device uses a matching inbound endpoint type. The REST/HTTP connector image supports only `linux/amd64`; the Lenovo SFF node is x86_64.

```powershell
az iot ops connector template list --resource-group home-iot-stack --instance mz00qnhp-aio --output table
```

The schema storage account has hierarchical namespace enabled, requires HTTPS/TLS 1.2, disables shared-key access and anonymous blob access, and allows public network access for edge connectivity. The schema registry uses managed identity for blob access.

## Verify access

Set the subscription from the current Azure CLI context, then check the group assignments and test Entra SSH:

```powershell
$subscriptionId = az account show --query id --output tsv
$groupId = az ad group show --group home-iot-stack-operators --query id --output tsv
$arcMachineName = '<Arc machine name from local resources.yml>'

az role assignment list `
  --assignee-object-id $groupId `
  --all `
  --query "[].{role:roleDefinitionName,scope:scope}" `
  --output table

az ssh arc `
  --subscription $subscriptionId `
  --resource-group AzLocal-ManagedResources-home-iot-stack-e106 `
  --name $arcMachineName `
  -- -o BatchMode=yes hostname
```

Success means the remote command returns the machine hostname without prompting for a local account password. Do not treat an `az ssh arc` exit code alone as proof; inspect the remote output.

## Verify deployment

Use the current Azure CLI subscription context and the secure cluster kubeconfig/tunnel setup:

```powershell
$subscriptionId = az account show --query id --output tsv

az connectedk8s show `
  --subscription $subscriptionId `
  --resource-group home-iot-stack `
  --name MZ00QNHP `
  --query "{name:name,connectivityStatus:connectivityStatus,provisioningState:provisioningState,oidcIssuerEnabled:oidcIssuerProfile.enabled}" `
  --output table

az iot ops list `
  --subscription $subscriptionId `
  --resource-group home-iot-stack `
  --output table

az iot ops check --as-object
```

The verified local resource names are recorded in the gitignored [resources.yml](../.github/skills/azure-local-thinkstation/resources.yml). For production workloads, review supported Kubernetes environments and licensing, then configure production-appropriate certificates, trust, and network controls.
