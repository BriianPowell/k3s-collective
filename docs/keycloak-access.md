# Keycloak access model

Who can reach what, and where each piece is defined. Group membership (who is in which group) is not
in git: it is set in the Keycloak admin console.

## Layers

```mermaid
flowchart LR
  user[User] -->|member of| group[Group]
  group -->|grants| role[Role]
  role -->|checked by| app[App or SSO gate]
```

| Layer | Defined in | Managed by |
| ----- | ---------- | ---------- |
| Realm settings (login options, tokens, sessions, events, password policy, theme) | `apps/base/keycloak/operator/realm-inferno.yaml` | operator |
| Clients (one per app) | `apps/base/keycloak/operator/clients/` | operator |
| Realm roles | `apps/base/keycloak/operator/roles.yaml` | operator |
| Client scopes (client roles into the `groups` claim) | `apps/base/keycloak/operator/scopes.yaml` | operator |
| Groups and the roles each grants | `apps/base/keycloak/operator/groups.yaml` | operator |
| Users, group membership, passwords and passkeys | Keycloak admin console | by hand |

The operator keeps its resources in sync with Keycloak, so a change made in the console to something in
the table above is overwritten. Edit the file instead. Each client's generated secret is a Kubernetes
Secret (`keycloak-client-<name>-secret`); apps that keep their secret in their own config file (Kavita,
Nextcloud) need it copied over once, see the header of each client file.

## Groups and what they grant

| Group | Realm roles | Client roles |
| ----- | ----------- | ------------ |
| `messiah` | `cluster-admin`, `media-admin` | grafana `admin`, nextcloud `admin` |
| `apostles` | `cluster-admin` | grafana `dev` |
| `prophets` | `media-admin` | grafana `dev` |
| `diwis` | none | nextcloud `diwis` |
| `disciples` | none | nextcloud `disciples` |

Roles are granted to groups, never to individual users, and groups stay top-level (a subgroup inherits
its parent's roles). `diwis` and `disciples` are read by name in Nextcloud, and `messiah` and `diwis`
by Home Assistant, so do not rename them.

## What reads what

| Consumer | Reads | Effect |
| -------- | ----- | ------ |
| `oauth2-proxy-cluster` (Traefik dashboard, Prometheus, Alertmanager, Alloy, Keycloak `/admin`) | realm role `cluster-admin` | in or out |
| `oauth2-proxy-media` (the *arr apps, Deluge, Tautulli) | realm role `media-admin` | in or out |
| Grafana | client roles in the `groups` claim (`grafanaRoles` scope) | `admin` is Admin, `dev` is Editor, anyone else is Viewer |
| Nextcloud | client roles in the `groups` claim (`nextcloudRoles` scope) | `admin`, `diwis` or `disciples` lets you in |
| Home Assistant | group names in the `groups` claim | `messiah` is administrator, `diwis` is user; set at first login only |

## Admin accounts

Use a dedicated administrator account, separate from a personal one, that is in `messiah` and used only
for administration. Personal accounts get the app groups they need and not `messiah`. Roles are read at
login, so removing someone from a group takes effect at their next sign-in.

## Changing it

- **Who has access:** change group membership in the console. No commit needed.
- **What a group or role allows:** edit `groups.yaml` or `roles.yaml` and push.
- **A new app:** add a client file under `clients/`, then the roles and scope it needs, and list them in
  `apps/base/keycloak/kustomization.yaml`.
