# Optional Tailscale DNS Forwarding for Azure

This document records the optional CoreDNS configuration that forwarded Azure DNS queries from the `home-nuc-1` k3s cluster to another computer over Tailscale.

## Previous Configuration

The k3s cluster had a ConfigMap named `coredns-custom` in the `kube-system` namespace. It forwarded these DNS zones:

- `azure.com`
- `management.azure.com`
- `login.microsoftonline.com`

The upstream DNS server was:

```text
100.88.6.31
```

That address belongs to the Tailscale device named `office-thinker`.

When `office-thinker` was offline, CoreDNS continued sending Azure DNS requests to it. This prevented Azure Arc agents from resolving endpoints such as:

```text
gbl.his.arc.azure.com
login.microsoftonline.com
```

The k3s cluster continued running, but Azure Arc identity renewal and configuration synchronization became unhealthy.

## Backup

Before removing the ConfigMap, a clean Kubernetes YAML backup was created in the Ubuntu user's home directory:

```text
~/coredns-custom-backup-YYYYMMDD-HHMMSS.yaml
```

List available backups:

```bash
ls -lt ~/coredns-custom-backup-*.yaml
```

Inspect a backup:

```bash
cat ~/coredns-custom-backup-YYYYMMDD-HHMMSS.yaml
```

The backup contains only the ConfigMap definition. It does not contain Kubernetes credentials or private keys.

## Before Restoring the Tailscale DNS Forwarder

Do not restore the ConfigMap merely because `office-thinker` is powered on. Confirm that it is reachable and is serving DNS.

### 1. Confirm Tailscale Connectivity

On the NUC:

```bash
tailscale status
tailscale ping 100.88.6.31
```

Confirm that `100.88.6.31` is still assigned to `office-thinker`.

### 2. Confirm DNS Is Listening

The DNS service and firewall on `office-thinker` must accept both UDP and TCP traffic on port 53 from the Tailscale network.

Test from the NUC:

```bash
dig @100.88.6.31 gbl.his.arc.azure.com A
dig @100.88.6.31 login.microsoftonline.com A
```

Both commands must return DNS records without a timeout.

### 3. Confirm the Forwarder Is Still Needed

Public Azure endpoints resolve successfully through the NUC's normal Xfinity DNS servers. Restore the Tailscale forwarder only if `office-thinker` provides something the normal resolver cannot, such as:

- Private DNS zones
- Private Link records
- Development overrides
- Internal hostnames

## Restore the Backup

Choose the desired backup and apply it:

```bash
kubectl apply -f ~/coredns-custom-backup-YYYYMMDD-HHMMSS.yaml
```

Restart CoreDNS so it loads the restored configuration:

```bash
kubectl rollout restart deployment/coredns -n kube-system
kubectl rollout status deployment/coredns -n kube-system --timeout=120s
```

## Verify the Restored Configuration

Confirm the custom ConfigMap:

```bash
kubectl get configmap coredns-custom -n kube-system -o yaml
```

Check CoreDNS for upstream timeouts:

```bash
kubectl logs deployment/coredns -n kube-system --since=5m
```

Check Azure Arc agents:

```bash
kubectl get pods -n azure-arc
```

All containers should eventually report ready.

## Remove the Forwarder Again

If `office-thinker` becomes unavailable or Azure lookups time out:

```bash
kubectl delete configmap coredns-custom -n kube-system
kubectl rollout restart deployment/coredns -n kube-system
kubectl rollout status deployment/coredns -n kube-system --timeout=120s
```

Without `coredns-custom`, CoreDNS uses the NUC's normal upstream resolvers.

## Recommended Future Design

For a server, avoid making Azure Arc depend on a workstation that may be powered off.

If the Tailscale DNS server is needed, configure fallback upstreams:

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: coredns-custom
  namespace: kube-system
data:
  azure.server: |
    azure.com:53 {
      errors
      cache 30
      forward . 100.88.6.31 75.75.75.75 75.75.76.76 {
        policy sequential
        health_check 5s
      }
    }
    management.azure.com:53 {
      errors
      cache 30
      forward . 100.88.6.31 75.75.75.75 75.75.76.76 {
        policy sequential
        health_check 5s
      }
    }
    login.microsoftonline.com:53 {
      errors
      cache 30
      forward . 100.88.6.31 75.75.75.75 75.75.76.76 {
        policy sequential
        health_check 5s
      }
    }
```

This prefers `office-thinker` but permits public Azure DNS resolution when it is offline. Do not use public fallback resolvers for private-only zones.
