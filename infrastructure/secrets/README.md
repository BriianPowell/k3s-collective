# Secrets Management

Cluster secrets are synced from **1Password** via the [1Password Connect Kubernetes operator](https://developer.1password.com/docs/k8s/operator). Each `OnePasswordItem` creates a `Secret` with the same name in the CR’s namespace. **Field labels in 1Password must match the Kubernetes secret keys** your manifests reference (`secretKeyRef.key`, Helm `existingSecret`, etc.).

## Operator bootstrap (once, not in git)

```sh
kubectl -n onepassword create secret generic op-credentials \
  --from-file=1password-credentials.json=/path/to/1password-credentials.json

kubectl -n onepassword create secret generic onepassword-token \
  --from-literal=token='YOUR_CONNECT_TOKEN'
```

The operator is deployed by Flux (`infrastructure/controllers/onepassword.yaml`). It polls 1Password every 10 minutes (`pollingInterval: 600`) and can restart workloads when secrets change (`autoRestart: true`).

## Where secrets live in git

| Secret | Manifest | Namespace | Flux kustomization |
| -------- | ---------- | ----------- | ------------------- |
| Cloudflare API token | `infrastructure/configs/onepassword-item.yaml` | `cert-manager` | `infra-configs` |
| Flux GitHub App | `infrastructure/configs/flux-github-app-item.yaml` | `flux-system` | `infra-configs` |
| ZeroSSL ACME EAB (Plex cert) | `infrastructure/configs/zerossl-onepassword-item.yaml` | `cert-manager`, `flux-system` | `infra-configs` |
| CrowdSec enroll key | `infrastructure/controllers/crowdsec-onepassword-item.yaml` | `crowdsec` | `infra-controllers` |
| AdGuard exporter | `apps/base/adguard/onepassword-item.yaml` | `adguard` | `base` |
| OAuth2 Proxy (OIDC) | apps/base/oauth2-proxy/onepassword-item.yaml | kube-system | base |
| Home Assistant | `apps/base/homeassistant/onepassword-item.yaml` | `homeassistant` | `base` |
| Keycloak operator login | `apps/base/keycloak/operator/operator.yaml` | `keycloak` | `base` |
| Keycloak SMTP | `apps/base/keycloak/operator/operator.yaml` | `keycloak` | `base` |
| Nextcloud + SMTP | `apps/base/nextcloud/onepassword-item.yaml` | `nextcloud` | `base` |
| Alertmanager SMTP | `apps/monitoring/alert-manager/onepassword-item.yaml` | `monitoring` | `monitoring` |
| Grafana | `apps/monitoring/grafana/onepassword-item.yaml` | `monitoring` | `monitoring` |
| Prometheus (HA token) | `apps/monitoring/prometheus/onepassword-item.yaml` | `monitoring` | `monitoring` |
| Arr stack (exportarr + Recyclarr) | `apps/media/arr-stack/onepassword-item.yaml` | `media` | `media` |
| Deluge | `apps/media/deluge/onepassword-item.yaml` | `media` | `media` |

Cloudflare DNS-01 setup is documented in [infrastructure/configs/README.md](../configs/README.md).

Adjust `spec.itemPath` in each manifest if your vault or item title differs from `vaults/Collective/items/<Title>`.

## Verify any secret

```sh
kubectl -n <namespace> get onepassworditem,secret <name>
kubectl -n <namespace> get secret <name> -o json | jq -r '.data | keys[]'
```

## Per-application fields

### Cloudflare (cert-manager)

Item **Cloudflare**, field `api-token` → `Secret/cloudflare-api-token` (key `api-token`). See [configs README](../configs/README.md).

### ZeroSSL (cert-manager)

Item **ZeroSSL**; one item feeds two Secrets named `zerossl-eab` (`cert-manager` and `flux-system`).

| Label | Used by |
|-------|---------|
| `ZEROSSL_EAB_KID` | Flux substitutes it into `ClusterIssuer/zerossl` (`keyID`); must be a valid variable name |
| `eab_hmac_key` | `ClusterIssuer/zerossl` `keySecretRef` |

ZeroSSL dashboard, Developer, ACME EAB credentials, Generate.

### CrowdSec

| Label | Used by |
|-------|---------|
| `ENROLL_KEY` | CrowdSec Console enrollment (`HelmRelease/crowdsec` LAPI) |

[CrowdSec Console](https://app.crowdsec.net/) → create instance / enroll key.

### AdGuard (exporter API)

| Label | Used by |
|-------|---------|
| `USERNAMES` | AdGuard exporter |
| `PASSWORDS` | AdGuard exporter |

AdGuard Home UI auth in `helm-release.yaml` is separate (bcrypt in values).

### OAuth2 Proxy (OIDC)

1Password item title `Oauth2 Proxy` (exact), vault `Collective`. Labels keep their underscores.

| Label | Used as |
| ------- | --------- |
| `cookie_secret` | `OAUTH2_PROXY_COOKIE_SECRET` for `oauth2-proxy-media` |
| `cluster_cookie_secret` | `OAUTH2_PROXY_COOKIE_SECRET` for `oauth2-proxy-cluster` |

The two cookie secrets must differ, or a media session could pass the cluster gate.
The client id is set in the Deployments; the client secret comes from the Keycloak operator
(`Secret/keycloak-client-oauth2-proxy-secret`, copied to `kube-system` by Reflector).

### Home Assistant

| Label | Used by |
| ------- | --------- |
| `secrets.yaml` | Multiline file mounted to `/config/secrets.yaml` |
| `token` | Also synced to `Secret/prometheus` in `monitoring` for Prometheus scrape |
| `mqtt-username` | Mosquitto broker init container |
| `mqtt-password` | Mosquitto broker init container |
| `mqtt-agent-password` (optional) | Mosquitto `on-air-agent` user (publish `on-air/+` only) |
| `mqtt-sign-password` (optional) | Mosquitto `on-air-sign` user (read `on-air/+` only) |

**Prometheus token:** Home Assistant → Profile → Security → Long-Lived Access Tokens. Same 1Password item, field `token`.

**MQTT:** Add matching `MQTT_USERNAME` and `MQTT_PASSWORD` entries to the `secrets.yaml` field content (same values as `mqtt-username` / `mqtt-password`). LAN plain MQTT: any node IP (e.g. `10.0.2.11`) on **:1883** via Traefik entryPoint `mqtt` (do not forward :1883 on WAN). Remote TLS: `mqtt.powell.place` on :8883 or :443.

### Keycloak

The Keycloak server reads no 1Password secret: `KC_HOSTNAME` is set in `deployment.yaml` and the database
login is the CNPG `Secret/keycloak-pgcluster-app`. The master admin login is kept in 1Password for people only.

**Item Keycloak - Operator** → `Secret/keycloak-operator`: the `username` and `password` of the Keycloak
operator's user in the master realm (`apps/base/keycloak/operator/keycloak.yaml`).

Client secrets for apps are generated by the Keycloak operator, not stored in 1Password: each client's
Secret `keycloak-client-<name>-secret` (key `clientSecret`) is copied to the app's namespace by Reflector
(see `apps/base/keycloak/operator/clients/`).

### Nextcloud

**Item Nextcloud** → `Secret/nextcloud`:

| Label | Used by |
| ------- | --------- |
| `username` | `NEXTCLOUD_ADMIN_USER` |
| `password` | `NEXTCLOUD_ADMIN_PASSWORD` |
| `trusted_domains` | `NEXTCLOUD_TRUSTED_DOMAINS` |
| `mail_from_address` | `MAIL_FROM_ADDRESS` |
| `token` | nextcloud-exporter `NEXTCLOUD_AUTH_TOKEN` |

**Item SMTP Secondary** → `Secret/nextcloud-smtp`:

| Label | Used by |
|-------|---------|
| `username` | `SMTP_NAME` |
| `password` | `SMTP_PASSWORD` |

Postgres: CNPG `Secret/nextcloud-pgcluster-app`.

Exporter token: `occ config:app:set serverinfo token` in Nextcloud, or use app-password env vars per [exportarr docs](https://github.com/xperimental/nextcloud-exporter).

### Alertmanager

Config (routes, receivers, SMTP host/user) lives in git: `apps/monitoring/alert-manager/alertmanager.yaml`.

| Label | Mounted at |
|-------|------------|
| `password` | iCloud app-specific SMTP password → mounted as `/etc/alertmanager/secrets/smtp_auth_password` |

Item **SMTP** (Login) in vault **Collective** → `Secret/alertmanager-smtp`. Use a **password** field (standard Login field); the deployment renames it to the path Alertmanager expects.

The same item also feeds Keycloak (`Secret/keycloak-smtp`, labels `username` and `password`, sender `auth@powell.place` set in `apps/base/keycloak/operator/realm-inferno.yaml`). Nextcloud, Kavita and any other app use the separate item **SMTP Secondary**.

### Grafana

| Label | Used by |
| ------- | --------- |
| `username` | Admin username |
| `password` | Admin password |

The Keycloak OAuth client id and endpoint URLs are set in the HelmRelease; the client secret comes from the
Keycloak operator (`Secret/keycloak-client-grafana-secret`, copied by Reflector).
Keycloak realm **inferno** well-known: `https://auth.powell.place/realms/inferno/.well-known/openid-configuration`.

### Arr stack (exportarr + Recyclarr)

Item **Arr Stack** → `Secret/arr-stack` in `media`:

| Label | Used by |
| ------- | --------- |
| `bazarr_api_key` | Bazarr exportarr |
| `bazarr_anime_api_key` | Bazarr Anime exportarr |
| `lidarr_api_key` | Lidarr exportarr |
| `prowlarr_api_key` | Prowlarr exportarr |
| `radarr_api_key` | Radarr exportarr |
| `sonarr_tv_api_key` | Sonarr TV exportarr |
| `sonarr_anime_api_key` | Sonarr Anime exportarr |
| `plex_token` | Plex exporter |
| `seerr_api_key` | Seerr exporter |
| `tautulli_api_key` | Tautulli exporter |
| `secrets.yml` | Recyclarr (multiline YAML, projected to `/config/secrets.yml`) |
| `recyclarr_api_key` | Recyclarr v9 server API key (`openssl rand -hex 32`, 32+ chars) |

Example `secrets.yml` (plain YAML in 1Password, no markdown fences):

```yaml
radarr_url: http://radarr.media.svc:7878
radarr_api_key: <api-key>
sonarr_tv_url: http://sonarr-tv.media.svc:8989
sonarr_tv_api_key: <api-key>
```

After changing keys:

```sh
kubectl -n media rollout restart deploy/recyclarr
for d in $(kubectl -n media get deploy -o name | grep exportarr); do kubectl -n media rollout restart "$d"; done
```

### Deluge

| Label | Used by |
| ------- | --------- |
| `VPN_USER` | Deluge deployment (PIA WireGuard) |
| `VPN_PASS` | Deluge deployment |
| `APP_PASS` | deluge-exporter (Web UI password) |

## Local migration files (gitignored)

Plaintext `*-secret.yaml` under this directory (if present) are for one-off migration only and must not be committed. Use them to copy values into 1Password, then delete locally.

## Uninstalling the old Sealed Secrets controller

If the cluster still runs the Bitnami controller from the previous setup, remove it after all apps use 1Password:

```sh
flux delete helmrelease sealed-secrets -n flux-system --silent
flux delete source helm sealed-secrets -n flux-system --silent
kubectl delete sealedsecrets --all-namespaces --all
```
