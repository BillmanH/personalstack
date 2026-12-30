# Permissions needed to deploy Azure IoT Operations

The ThinkStation preparation is partially complete, but deployment is paused because the current Entra identity does not have the login and role-assignment permissions required to finish onboarding.

## Current state

Completed:

- The Arc-enabled server is `Connected`.
- The Arc SSH relay is configured for port 22.
- The `AADSSHLoginForLinux` extension is installed and reports `Succeeded`.
- K3s 1.35.4 is installed, enabled, and running.
- The local K3s node is `Ready`.
- The K3s state is stored on the OS image's persistent encrypted mounts.
- Azure CLI is installed on the machine.
- Required Azure resource providers and the local Azure IoT Operations CLI extension are available.

Not completed:

- Arc Kubernetes resource onboarding.
- IoT Operations initialization.
- IoT Operations instance deployment.
- Schema registry and Device Registry namespace creation.

## Required access

Use the narrowest scope that contains the resources being created. For this environment, the minimum scopes are:

- Arc machine:
  `/subscriptions/5c043aac-3d88-43d5-aec8-cd02ee6c914a/resourceGroups/AzLocal-ManagedResources-home-iot-stack-e106/providers/Microsoft.HybridCompute/machines/c64f6fce-1312-4f9e-b413-fe6a3de093d2-1`
- Deployment resource group:
  `/subscriptions/5c043aac-3d88-43d5-aec8-cd02ee6c914a/resourceGroups/home-iot-stack`

### 1. Passwordless Entra SSH login

Assign one of these built-in roles to the user at the Arc machine scope:

- `Virtual Machine User Login` for standard shell access.
- `Virtual Machine Administrator Login` if sudo access is required.

`Virtual Machine Local User Login` is not sufficient for an Entra identity login. The extension resolves a Microsoft Entra user through the Arc metadata service and requires the `Microsoft.HybridCompute/machines/login/action` data action.

The assigned identity currently has `Virtual Machine Local User Login` at subscription scope. It does not have either required Entra SSH role.

### 2. Deploy and manage Arc Kubernetes

The deployment identity needs:

- `Contributor` on the `home-iot-stack` resource group, or the narrower `Kubernetes Cluster - Azure Arc Onboarding` role for creating the connected cluster and extensions.
- `Azure Arc Enabled Kubernetes Cluster User Role` if Azure credentials will be used to obtain cluster access after onboarding.

If a machine managed identity is used for onboarding, assign `Kubernetes Cluster - Azure Arc Onboarding` to that identity. Assigning this role requires permission to create role assignments.

### 3. Deploy Azure IoT Operations

Assign `Azure IoT Operations Onboarding` on the `home-iot-stack` resource group during initial installation. Its relevant permissions include:

- `Microsoft.IoTOperations/*`
- Device Registry schema registry access.
- Deployment creation.
- `Microsoft.Authorization/roleAssignments/write`

The role-assignment permission is required because IoT Operations creation assigns its extension managed identity access to the schema registry. This operation must not be replaced by broadly granting Owner.

After installation, `Azure IoT Operations Administrator` is sufficient for ongoing instance and resource management.

### 4. Create the required role assignments

An administrator who already has `Owner`, `Role Based Access Control Administrator`, or `User Access Administrator` at the applicable scope must assign these roles. The current identity has subscription `Contributor`, but Contributor cannot perform `Microsoft.Authorization/roleAssignments/write`.

If PIM is used, activate or approve only the minimum roles:

- `Virtual Machine User Login` or `Virtual Machine Administrator Login`.
- `Azure IoT Operations Onboarding`.
- `Role Based Access Control Administrator` only for the time required to grant the machine or workload identities their narrowly scoped assignments.

## Suggested administrator command

Run this only with an identity authorized to create role assignments. Replace the object ID if a different user is being enabled:

```powershell
$userObjectId = '1dba5699-bdd4-44ea-b987-46bc645e61b1'
$subscriptionId = '5c043aac-3d88-43d5-aec8-cd02ee6c914a'
$deploymentGroup = 'home-iot-stack'
$arcGroup = 'AzLocal-ManagedResources-home-iot-stack-e106'
$arcMachine = 'c64f6fce-1312-4f9e-b413-fe6a3de093d2-1'

$arcMachineId = "/subscriptions/$subscriptionId/resourceGroups/$arcGroup/providers/Microsoft.HybridCompute/machines/$arcMachine"
$deploymentScope = "/subscriptions/$subscriptionId/resourceGroups/$deploymentGroup"

az role assignment create `
  --assignee-object-id $userObjectId `
  --assignee-principal-type User `
  --role 'Virtual Machine User Login' `
  --scope $arcMachineId

az role assignment create `
  --assignee-object-id $userObjectId `
  --assignee-principal-type User `
  --role 'Azure IoT Operations Onboarding' `
  --scope $deploymentScope
```

Use `Virtual Machine Administrator Login` in the first command instead if privileged shell access is approved.

## Verification

After assignment propagation, verify passwordless access from an authorized workstation:

```powershell
az ssh arc `
  --subscription 5c043aac-3d88-43d5-aec8-cd02ee6c914a `
  --resource-group AzLocal-ManagedResources-home-iot-stack-e106 `
  --name c64f6fce-1312-4f9e-b413-fe6a3de093d2-1 `
  -- -o BatchMode=yes hostname
```

Success means the remote command returns the machine hostname without asking for a local account password. Do not treat an `az ssh arc` exit code alone as proof; inspect the actual remote output.

## Resume checklist

Once the roles are active:

1. Verify Entra Arc SSH returns `MZ00QNHP`.
2. Confirm the K3s node remains `Ready`.
3. Onboard the K3s cluster as an Arc-enabled Kubernetes resource in `home-iot-stack`.
4. Run `az iot ops init` for the connected cluster.
5. Create the schema registry and Device Registry namespace.
6. Run `az iot ops create`.
7. Run `az iot ops check` and verify a healthy instance.
8. Record the resulting connected-cluster, custom-location, schema-registry, namespace, and IoT Operations instance identifiers in the local ignored `resources.yml`.

