# personalstack

An Azure-based home IoT and digital twin stack.

The tools in this repository support a home office environment known as **The Command Center**. The project documents how the local devices, edge compute, data-management services, cloud services, and applications fit together.

## Goals

- Own the system and control where data is stored and sent.
- Keep the architecture extensible as new devices and workloads are added.
- Run the core data-management plane locally while retaining Azure management and cloud integration.
- Keep cloud costs predictable, with a target of approximately $20-$30 per month.
- Support a lightweight, end-to-end development model in a single repository.
- Prefer local operation where practical without making cloud connectivity a requirement for every workload.

## Architecture

The core machine is an Arc-enabled Lenovo ThinkStation small form factor system running Azure Linux. It hosts an Arc-enabled Kubernetes cluster and provides the local control and data-management plane for the home IoT environment.

Azure IoT Operations runs on that Kubernetes cluster and is responsible for connecting devices, routing operational data, and serving as the central integration point for edge data flows. Device-specific integrations send data into IoT Operations instead of connecting directly to downstream applications.

Initial data sources are Tapo cameras for images and telemetry. Additional sensors will be added later once their protocols, data shapes, and retention requirements are defined.

```mermaid
flowchart LR
    subgraph Devices["Home devices"]
        Cameras["Tapo cameras<br/>Images and telemetry"]
        Sensors["Future sensors<br/>Protocols and models TBD"]
    end

    subgraph Edge["Arc-enabled Lenovo ThinkStation SFF"]
        ArcServer["Azure Arc-enabled server<br/>Azure Linux"]
        Cluster["Arc-enabled Kubernetes"]
        AIO["Azure IoT Operations<br/>Core data-management plane"]

        ArcServer --> Cluster
        Cluster --> AIO
    end

    Devices -->|"Ingress and device protocols"| AIO
    AIO -->|"Managed and routed data"| LocalApps["Local data consumers"]
    AIO -->|"Selected cloud workloads"| Azure["Azure services"]
```

### Core infrastructure

```mermaid
flowchart TB
    AzureControl["Azure control plane<br/>Arc management and configuration"] -.-> Arc["Arc-enabled SFF host"]

    subgraph Host["Lenovo ThinkStation SFF"]
        Linux["Azure Linux"]
        K8s["Kubernetes"]
        IotOps["Azure IoT Operations"]
        Workloads["Future edge applications<br/>Pipelines, storage, and APIs"]

        Linux --> K8s
        K8s --> IotOps
        K8s --> Workloads
        IotOps --> Workloads
    end

    Arc --> Linux
```

## Initial data flow

```mermaid
sequenceDiagram
    participant Camera as Tapo camera
    participant Connector as Device connector
    participant AIO as Azure IoT Operations
    participant Pipeline as Edge processing
    participant Consumer as Local or cloud consumer

    Camera->>Connector: Image and telemetry stream
    Connector->>AIO: Publish normalized device data
    AIO->>Pipeline: Route and manage data
    Pipeline->>Consumer: Deliver selected results and events
```

The event formats, image-storage strategy, retention policy, processing pipelines, and cloud destinations are intentionally not finalized yet. The architecture keeps those choices behind IoT Operations so devices do not need to know which downstream consumers will use their data.

## Current scope

1. Use the Arc-enabled ThinkStation as the core machine.
2. Run an Arc-enabled Kubernetes cluster on the machine.
3. Install and operate Azure IoT Operations on the cluster.
4. Ingest images and telemetry from Tapo cameras.
5. Route and manage device data with IoT Operations.
6. Leave the system ready for future sensor types and downstream workloads.

## Areas to define

- Camera connection and image-ingestion protocol.
- Canonical telemetry and event schemas.
- Local image and time-series retention.
- Data filtering, transformation, and enrichment.
- Azure destinations for selected data.
- Digital twin model and identity mapping.
- Future sensors and their connectivity requirements.
- Security, certificate rotation, observability, backup, and recovery.

