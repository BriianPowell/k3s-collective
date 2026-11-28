# Cluster ops runbook

Quick commands for day-two operations. Apply Git changes with Flux unless noted.

## Flux reconcile

Reconcile a kustomization and its Git source:

```bash
flux reconcile kustomization <name> -n flux-system --with-source
```

Common targets:

| Kustomization | Path |
|---------------|------|
| `infra-policies` | `./infrastructure/policies` |
| `infra-controllers` | `./infrastructure/controllers` |
| `infra-configs` | `./infrastructure/configs` |

Check status:

```bash
flux get kustomizations -A
flux get helmreleases -A
```

## CrowdSec unban

Traefik bouncer decisions live in the LAPI. List and remove by IP:

```bash
# List active bans
kubectl -n crowdsec exec deploy/crowdsec-lapi -- cscli decisions list

# Remove one IP
kubectl -n crowdsec exec deploy/crowdsec-lapi -- cscli decisions delete --ip <IP>

# Remove all decisions for an IP (alias)
kubectl -n crowdsec exec deploy/crowdsec-lapi -- cscli decisions delete --ip <IP> --all
```

If the deployment name differs, find the LAPI pod:

```bash
kubectl -n crowdsec get pods -l app.kubernetes.io/name=crowdsec-lapi
kubectl -n crowdsec exec <lapi-pod> -- cscli decisions list
```

After unban, retry the client; no Traefik restart is required.

### Prune stale agents and bouncers

Every CrowdSec pod restart registers a new machine or bouncer under its pod IP, and the old entries
stay. List, then remove the ones that stopped checking in (the durations leave live pods alone):

```bash
kubectl -n crowdsec exec deploy/crowdsec-lapi -- cscli machines list
kubectl -n crowdsec exec deploy/crowdsec-lapi -- cscli machines prune -d 5m --force
kubectl -n crowdsec exec deploy/crowdsec-lapi -- cscli bouncers prune -d 1h --force
```

### Check the agents are reading Traefik's logs

```bash
for p in $(kubectl -n crowdsec get pods -l app.kubernetes.io/name=crowdsec-agent -o name); do
  kubectl -n crowdsec exec $p -c crowdsec-agent -- cscli metrics show acquisition
done
```

Zero lines read, or an error about `/var/log/containers`, means the agent has lost its hostPath
mounts (`infrastructure/controllers/crowdsec.yaml`) and only the community blocklist is working.

## Periodic ops (not in git)

On the k3s node(s):

```bash
k3s-remove-unused-rs   # if installed; prune old ReplicaSets
crictl rmi --prune     # unused images
```

Review orphan PVCs before deleting (`kubectl get pvc -A`).
