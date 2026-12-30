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

The following steps remain incomplete:

- Arc Kubernetes resource onboarding.
- IoT Operations initialization and instance deployment.
- Schema registry and Device Registry namespace creation.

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

## Resume deployment

1. Confirm the K3s node remains `Ready`.
2. Arc-enable the K3s cluster in `home-iot-stack`.
3. Configure the cluster for Azure Arc workload identity and custom locations.
4. Run `az iot ops init` for the connected cluster.
5. Create or select the schema registry and Device Registry namespace.
6. Run `az iot ops create` using the stable runtime.
7. Run `az iot ops check` and verify a healthy instance.
8. Record the connected-cluster, custom-location, schema-registry, namespace, and IoT Operations instance names in the local ignored `resources.yml`.

For production workloads, configure the required secure settings and certificate trust before deploying the instance. Review the current Azure IoT Operations supported Kubernetes environments and licensing before proceeding.
