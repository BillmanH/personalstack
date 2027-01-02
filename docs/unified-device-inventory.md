# Unified device inventory for Azure IoT Operations

Status: **Source of truth designated; migration deferred.** No Azure resources have been changed for this design.

## Goal

Use `home-iot-stack` as the source of truth for device and asset management and schemas across the home-to-work Azure IoT Operations (AIO) network. All participating instances will use the existing Azure Device Registry (ADR) namespace and schema registry in that resource group. Other sites still use their own registries until they migrate.

## Current state

Each instance has its own ADR namespace and schema registry:

| Instance | Site / role | Region | AIO version | ADR namespace | Devices |
| --- | --- | --- | --- | --- | --- |
| `mz00qnhp-aio` | Home Lenovo SFF (`MZ00QNHP`) | East US | 1.5.87 | `mz00qnhp-aio-ns` | 0 |
| `edge-device-se1000-azurelocal-aio` | Work SE100/SE1000 | East US | 1.4.41 | `edge-device-se1000-azurelocal-ns` | 1 |
| `bel-aio-work-cluster-aio` | Work edge | East US | 1.2.154 | `bel-aio-work-cluster-ns` | 4 |
| `iot-ops-cluster-aio` | Work ThinkStation (cluster last seen offline) | West US 2 | 1.5.45 | `work-thinkstation-ot` | 1 |
| _(none bound)_ | Legacy (resource group `IoT-Operations`) | West US 2 | — | `iot-operations-ns` | 5 (each with 1 asset) |

No instance is bound to `iot-operations-ns`, but it isn't empty. It holds enabled camera and broker devices, each with an asset:

| Device | Inbound endpoints | Asset |
| --- | --- | --- |
| `tapo-desk` | `tapo-onvif-desk` | `tapo-desk-onvif` |
| `tapo-desk-media` | `tapo-onvif-desk-jpegstream-rtsp`, `tapo-onvif-desk-jpegstream-tcp` | `onvif-desk-asset` |
| `patio-to-parking-cam` | `patio-to-parking-cam-endpoint` | `patio-to-parking-cam-onvif` |
| `patio-to-parking-cam-2` | `patio-to-parking-cam-endpoint-mainstream-rtsp` | `parking-cam-stream-asset` |
| `nuc-follower` | `nuc-follower-broker` | `mqtt-605727378395485f` |

Treat it as inventory to migrate, not an empty namespace to delete.

## Findings

- **The ADR namespace binding can't be changed in place.** The instance's `adrNamespaceRef` is set at creation. The Instance Update API (`PATCH`, 2025-10-01) accepts only `tags` and `identity`. `az iot ops update` exposes only tags, description, and features. Changing the namespace requires deleting and recreating the AIO instance.
- **Devices and assets can't be moved between namespaces.** They must be recreated in the shared namespace. `az iot ops migrate-assets` moves only legacy, non-namespaced assets into a namespace.
- **Multiple instances can share one namespace and one schema registry.** Devices and assets in a shared namespace are visible to every bound instance. Sharing the schema registry also shares its backing storage account. It doesn't connect MQTT brokers or route telemetry.
- **The AIO foundation can stay.** `az iot ops delete` without `--include-deps` removes the instance but leaves the Arc cluster, OIDC/workload identity, custom locations, and `az iot ops init` foundation in place.

## Source of truth: `home-iot-stack`

Reuse the existing East US resources. Do not create a new shared resource group or rebind `mz00qnhp-aio`.

| Purpose | Existing resource |
| --- | --- |
| Authoritative device and asset inventory | ADR namespace `mz00qnhp-aio-ns` |
| Authoritative schemas | Schema registry `mz00qnhp-aio-schema` |
| Schema registry backing storage | Storage account `mz00qnhpaio` |

Prefix device and asset names with the site, such as `home-`, `work-se1000-`, or `work-bel-`. Use an ADR attribute such as `site` to record which instance should serve each device. Manage operator access through the `home-iot-stack-operators` group rather than per-user assignments.

`mz00qnhp-aio` has the `onvif-connector` (ONVIF) and `rest-http-connector` (REST/HTTP) connector templates. It can serve migrated ONVIF cameras, such as the legacy Tapo and patio devices, when they're physically at the home site.

## Future migration plan

Leave `mz00qnhp-aio` and its dependencies unchanged. When ready, migrate the other instances one at a time:

1. **Work East US instances (`edge-device-se1000-azurelocal-aio`, `bel-aio-work-cluster-aio`):**
   - Export device and asset definitions and inventory any schemas the site uses.
   - Recreate the devices and assets in `mz00qnhp-aio-ns` with site prefixes and ensure required schemas are available in `mz00qnhp-aio-schema`.
   - Recreate each work instance during a maintenance window using `--ns-resource-id` and `--sr-resource-id` to reference the existing resources in `home-iot-stack`. Do not pass `--include-deps` when deleting the old instance.
   - Verify instance health, connector behavior, and data flow before retiring any old site dependencies.
   - Consider upgrading older runtimes, such as 1.2.x and 1.4.x, at the same time.
2. **`iot-ops-cluster-aio` (West US 2):** Bring the cluster back online first. Verify that it can use both East US registries before scheduling a migration. If cross-region binding isn't supported, keep it on its own registries until a supported migration path is available.
3. **Legacy `iot-operations-ns`:** Don't delete this namespace until each of its five devices and assets has an explicit outcome.
   - Export every device and asset definition, including endpoints, datasets/events, and attributes, to a location outside the namespace. Keep credentials and secret references out of the repository.
   - For each device, decide with the owner whether to **migrate** or **decommission** it, and record the decision and reason in the table below.
   - Recreate migrated devices and their assets in the shared namespace with a site prefix, such as `home-tapo-desk`. Bind them to the instance at the site where the camera or broker actually runs. Confirm that the connector reaches each endpoint and that the asset reports data.
   - Keep decommissioned devices only in the export so they can be restored if needed.
   - Delete `iot-operations-ns` only after every row below is either **Migrated (verified)** or **Decommissioned (approved)**. Keep the export for at least one maintenance cycle after deletion.

   | Device | Asset | Decision | Target site / new name | Status |
   | --- | --- | --- | --- | --- |
   | `tapo-desk` | `tapo-desk-onvif` | _TBD_ | _TBD_ | Not started |
   | `tapo-desk-media` | `onvif-desk-asset` | _TBD_ | _TBD_ | Not started |
   | `patio-to-parking-cam` | `patio-to-parking-cam-onvif` | _TBD_ | _TBD_ | Not started |
   | `patio-to-parking-cam-2` | `parking-cam-stream-asset` | _TBD_ | _TBD_ | Not started |
   | `nuc-follower` | `mqtt-605727378395485f` | _TBD_ | _TBD_ | Not started |

## Risks and open questions

- **Cross-region binding:** Untested for the West US 2 instance.
- **Connector scope:** Every bound cluster receives every device. Validate that connectors on one site don't try to reach devices at another site. Use site attributes or per-site connector configuration.
- **Blast radius:** Once other sites migrate, deleting `home-iot-stack` or its shared registry resources affects every participating site. Treat the registries and storage as shared infrastructure, not as Lenovo instance cleanup targets. Consider `CanNotDelete` locks on the shared resources.
- **Legacy devices with no bound instance:** The `iot-operations-ns` cameras and `nuc-follower` broker aren't served by any current instance. Confirm they're still physically present and which site owns them before choosing migrate or decommission.
- **Schema registry rebinding:** PowerShell exposes `SchemaRegistryRefResourceId` on update, but in-place rebinding is untested. Plan to recreate the instance anyway, because the namespace change already requires it.
