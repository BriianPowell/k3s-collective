# Hostname Migration Plan: Functional URLs

## Goal

Replace app-branded subdomains (e.g. `radarr.powell.place`) with subdomains that
describe what the service actually does (e.g. `movies.powell.place`). This
covers **all** apps, including infra/admin tools, per decision on 2026-09-23.

DNS and TLS are already domain-agnostic (wildcard `*.powell.place` cert in
`infrastructure/configs/certificate.yaml`, and presumably a wildcard rewrite in
AdGuard — **needs verification**, see Phase 0), so most renames are just an
`IngressRoute` host swap. The risk is entirely in the handful of apps that
have the old hostname hardcoded somewhere *other* than their own
`ingress.yaml`, or that are integrated with Keycloak SSO / external clients.

## Final naming table

| Category | App | Current host | New host | In-repo ingress file |
| --- | --- | --- | --- | --- |
| Media | Radarr | `radarr` | `movies` | `apps/media/radarr/ingress.yaml` |
| Media | Sonarr (TV) | `sonarr-tv` | `tv` | `apps/media/sonarr-tv/ingress.yaml` |
| Media | Sonarr (Anime) | `sonarr-anime` | `anime` | `apps/media/sonarr-anime/ingress.yaml` |
| Media | Lidarr | `lidarr` | `music` | `apps/media/lidarr/ingress.yaml` |
| Media | LazyLibrarian | *(deployed as `library` from the start)* | `library` | `apps/media/lazylibrarian/ingress.yaml` |
| Media | Kapowarr | `kapowarr` | `comics` | `apps/media/kapowarr/ingress.yaml` |
| Media | Bazarr | `bazarr` | `subtitles` | `apps/media/bazarr/ingress.yaml` |
| Media | Bazarr (Anime) | `bazarr-anime` | `subtitles-anime` | `apps/media/bazarr-anime/ingress.yaml` |
| Media | Prowlarr | `prowlarr` | `indexers` | `apps/media/prowlarr/ingress.yaml` |
| Media | Plex | `plex` | `watch` (also `ADVERTISE_IP` in `apps/media/plex/helm-release.yaml`, which publishes the remote-access address to plex.tv) | `apps/media/plex/ingress.yaml` |
| Media | Kavita | `kavita` | `books` | `apps/media/kavita/ingress.yaml` |
| Media | Tautulli | `tautulli` | `watch-stats` | `apps/media/tautulli/ingress.yaml` |
| Media | Deluge | `deluge` | `downloads` | `apps/media/deluge/ingress.yaml` |
| Media | FlareSolverr | `flaresolverr` | *(no public route; nothing to rename)* | *(none: `apps/media/flaresolverr/` has no `ingress.yaml`)* |
| Media | Seerr | `requests` | *(already renamed, no change)* | `apps/media/seerr/ingress.yaml` |
| Infra | Grafana | `grafana` | `dashboards` | `apps/monitoring/grafana/ingress.yaml` |
| Infra | Prometheus | `prometheus` | Done, old host removed | `apps/monitoring/prometheus/ingress.yaml` |
| Infra | Alertmanager | `alertmanager` | Done, old host removed | `apps/monitoring/alert-manager/ingress.yaml` |
| Infra | Traefik dashboard | `traefik` | Done, old host removed | `apps/base/traefik/ingress.yaml` |
| Infra | AdGuard Home | `guard` | Done, old host removed | `apps/base/adguard/ingress.yaml` |
| Infra | Keycloak | `auth` | *(already renamed to `auth`; keep, no further change)* | `apps/base/keycloak/ingress.yaml` |
| Infra | Alloy | `alloy` | Done, old host removed | `apps/monitoring/alloy/ingress.yaml` |
| Infra | Atuin | `atuin` | `shell` | `apps/utilities/atuin/ingress.yaml` |
| Infra | ntfy | `ntfy` | *(no rename; decided 2026-12-05)* | `apps/utilities/ntfy/ingress.yaml` |
| Infra | Nextcloud | `nextcloud` | `storage` | `apps/base/nextcloud/ingress.yaml` |
| Infra | Home Assistant | `hass` | *(no rename: `home` is reserved for a future homepage dashboard)* | `apps/base/homeassistant/ingress.yaml` |
| Infra | oauth2-proxy | `oauth-media`, `oauth-cluster` | *(callback hosts; do not rename, see below)* | `apps/base/oauth2-proxy/ingress.yaml` |

**Note on FlareSolverr:** it's a CAPTCHA-solving proxy consumed internally by
Prowlarr, not something a human visits. It has no authentication and fetches any
URL it is given, so it deliberately has no `IngressRoute`; Prowlarr calls
`http://flaresolverr.media.svc:8191/`. Decided 2026-12-05: nothing to do.

## Cross-file / cross-repo dependencies discovered

These are places where the *old* hostname is hardcoded outside the app's own
`ingress.yaml`. Every one of these needs to be updated **in the same change**
as its ingress, or the app will break even though DNS/TLS still resolve.

| Old hostname | File | What breaks if missed |
| --- | --- | --- |
| `prometheus.powell.place` | `infrastructure/controllers/kube-prometheus-stack/helm-release.yaml:166` (`externalUrl`) | Alert links / UI links point to dead host |
| `alertmanager.powell.place` | `apps/monitoring/alert-manager/deployment.yaml:11` (`externalUrl`) | Same as above, for Alertmanager |
| `ntfy.powell.place` | `apps/utilities/ntfy/deployment.yaml:71` | ntfy's `NTFY_BASE_URL` — push links/QR codes break |
| `grafana.powell.place` | `apps/monitoring/grafana/helm-release.yaml:220` (`root_url`) | OAuth callback + asset URLs break |
| `auth.powell.place` | `apps/monitoring/grafana/helm-release.yaml` (`signout_redirect_url`) | Already `auth` (Keycloak was renamed earlier); nothing to change |
| `nextcloud.powell.place` | `apps/base/nextcloud/deployment.yaml:123` (`OVERWRITEHOST`) | Nextcloud generates broken absolute URLs (shares, previews, CalDAV/CardDAV) |
| `oauth-media.powell.place`, `oauth-cluster.powell.place` | `apps/base/oauth2-proxy/deployment*.yaml` (`--redirect-url`) and the Keycloak client's redirect URIs | oauth2-proxy's OAuth callback breaks — **this would lock everyone out of every SSO-protected app**. Keep these hosts. |
| `auth.powell.place` | `apps/base/oauth2-proxy/deployment*.yaml` (`--oidc-issuer-url`) | oauth2-proxy can't reach the OIDC issuer, SSO login breaks cluster-wide |
| `*.powell.place` (cookie domain) | `apps/base/oauth2-proxy/deployment*.yaml` (`--cookie-domain`, `--whitelist-domain`) | The session cookie must cover every protected host; keep it apex-wide |
| Servarr `AllowedHosts` | `<APP>__SERVER__ALLOWEDHOSTS` env in each arr app's `deployment.yaml` (Radarr, Sonarr x2, Lidarr, Prowlarr) | The renamed public host is rejected by the app itself; add the new name to the list in the same change as the ingress |
| `kavita.powell.place` | `apps/base/keycloak/operator/clients/kavita.yaml` (`webUrl`, `adminUrl`, redirect URIs, post-logout URI) | Kavita OIDC login breaks. These clients are in git, unlike the note below suggests; add the new host alongside the old one |
| `atuin.powell.place` | `nix-config/home/atuin/README.md:7`, `nix-config/home/modules/atuin.nix:45` (`sync_address`) | Shell history sync breaks on **every machine** until each is rebuilt with the new config |

**Not found in git (config lives outside this repo / in a running service's own DB — must be changed by hand):**

- **Keycloak realm client redirect URIs.** Any client (Grafana, oauth2-proxy,
  anything else using `auth.generic_oauth`) has a "Valid Redirect URIs" list
  configured live in the Keycloak admin console for realm `inferno`. Renaming
  `grafana` → `dashboards`, `auth` → *(unchanged)*, or `keycloak` → `identity`
  requires updating these by hand in the Keycloak UI, in the same
  maintenance window as the code change. There is no realm-import file in
  git to grep, so this has to be checked live, per client.
- **Grafana OAuth env vars** (`auth_url`, `token_url`, `user_info_url`,
  `logout_url` in `apps/monitoring/grafana/helm-release.yaml`) are populated
  from a secret (likely 1Password-synced) that isn't in git. If Keycloak's
  hostname changes, that secret's values need updating too.
- **Nextcloud `NEXTCLOUD_TRUSTED_DOMAINS`** comes from a secret
  (`nextcloud` secret, key `trusted_domains`), not a plain env value. Adding
  the new hostname there (and removing the old one once cut over) has to
  happen out-of-band, or Nextcloud will show "Access through untrusted
  domain" for the new URL.
- **AdGuard Home DNS rewrites.** Need to confirm whether local DNS resolution
  for `*.powell.place` is one wildcard rewrite (nothing to do) or individual
  per-host rewrites (each renamed host needs a new rewrite entry, since
  that config lives in AdGuard's own database, not git).
- **Client-side configuration on every device:** Nextcloud desktop/mobile
  sync clients, Plex mobile/TV apps (server discovery may still work via
  Plex.tv relay, but manual "custom server" entries won't), any bookmarks,
  home screen shortcuts, and HomeKit/HomeAssistant companion apps.

## Risk tiers / suggested rollout order

**Tier 1 — Low risk, no external references found.** Safe to batch together:
Radarr, Sonarr (TV + Anime), Lidarr, LazyLibrarian, Kapowarr, Bazarr (+ anime),
Prowlarr, Kavita, Deluge. (Home Assistant is not renamed; Kavita has a Keycloak client in git, see below.)

**Tier 2 — Low-medium risk, one extra file to update, no live/manual config:**
Plex → `watch` (also update `ADVERTISE_IP`, keeping both names during the cool-down; remote clients
use that address), Tautulli → `watch-stats`. ntfy stays `ntfy`.

**Tier 3 — Medium risk, has a live out-of-band dependency:**
Nextcloud → `storage` (update `OVERWRITEHOST` **and** the `trusted_domains`
secret in the same window; warn household members their sync clients will
need re-pointing).

**Tier 4 — High risk, SSO-linked, requires coordinated multi-system change.**
Do these last, one at a time, with a rollback plan (see below):

- Grafana → `dashboards` (update `root_url` + Keycloak client redirect URI)
- Traefik dashboard → `proxy`, Alertmanager → `alerts`, Prometheus → `metrics`,
  Alloy → `telemetry` (all behind `oauth2-proxy-cluster`; its cookie domain is
  apex-wide, so these need no oauth2-proxy change — only their own
  `externalUrl`/ingress)
- AdGuard → `dns` (verify this isn't also how you access router-adjacent
  admin during an incident — keep the old host as a fallback longer here)
- Atuin → `shell` (update ingress **and** `nix-config`, then rebuild/switch
  every machine before removing the old host)
- Keycloak is already `auth` and stays, and oauth2-proxy keeps the `oauth-*` hosts. The
  originally planned `identity` rename (with an `--oidc-issuer-url` change) is dropped.

## Progress

Each rename first keeps the old host as a second `Host()` match during a cool-down, then
a follow-up removes the old match (and the old name in `ALLOWEDHOSTS`).

| App | New host | State |
| --- | --- | --- |
| Kapowarr | `comics` | Done, old host removed |
| Bazarr | `subtitles` | Done, old host removed |
| Bazarr (Anime) | `subtitles-anime` | Done, old host removed |
| Deluge | `downloads` | Done, old host removed |
| Prowlarr | `indexers` | Done, old host removed |
| Sonarr (Anime) | `anime` | Done, old host removed |
| Sonarr (TV) | `tv` | Done, old host removed |
| Radarr | `movies` | Done, old host removed |
| Lidarr | `music` | Done, old host removed |
| Plex | `watch` | Done, old host removed (route and `ADVERTISE_IP`) |
| Tautulli | `watch-stats` | Done, old host removed |
| Prometheus | `metrics` | Done, old host removed |
| Alertmanager | `alerts` | Done, old host removed |
| Alloy | `telemetry` | Done, old host removed |
| Traefik dashboard | `proxy` | Done, old host removed |
| AdGuard Home | `dns` | Done, old host removed |
| Grafana | `dashboards` | Done, old host and redirect removed |
| Kavita | `books` | Done, old host and old Keycloak URIs removed |
| Atuin | `shell` | Done, old host removed; `sync_address` in `nix-config` rebuilt on every machine |
| Nextcloud | `storage` | Done in git (route and Keycloak URIs). Live `trusted_domains` entry for `nextcloud` also removed with `occ` |

## Rollback safety net

For Tier 3/4 apps, keep the **old** `IngressRoute` (old hostname) alive
alongside the new one for a cool-down period (recommend 1–2 weeks) instead of
a hard cutover — i.e. add the new `Host()` match rather than replacing it,
then remove the old one in a follow-up commit once nothing is hitting it
(check Traefik access logs / Prometheus `traefik_service_requests_total` by
host for the old hostname before removing).

## Open questions before implementation

1. Confirm AdGuard's DNS rewrite is a single wildcard vs. per-host entries.
2. ~~Confirm whether Tautulli has Plex's URL hardcoded~~ — checked
   `apps/media/tautulli/*.yaml`, no `plex.powell.place` reference found (it
   talks to Plex over the internal service address). No extra change needed.
3. ~~Decide on FlareSolverr~~ — it has no public ingress; nothing to do.
4. Confirm timing for the Atuin rename, since it requires a `nixos-rebuild`/
   `darwin-rebuild` on every machine to avoid a sync outage.
