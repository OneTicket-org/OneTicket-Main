# Deployment

The whole platform starts with `docker compose up` from a clean clone of this repository ([ARCH-10]). Submodules are not needed for that.

| File | Purpose |
| --- | --- |
| `compose.yaml` | Services from pinned GHCR images, one PostgreSQL 18 container per service (`<service>-db`, own volume, no host port) ([ARCH-06], [ARCH-07]), plus Keycloak (with `keycloak-db`), RabbitMQ, Redis and RustFS |
| `compose.dev.yaml` | Override: builds services from `services/*` submodule source instead of pulling images |
| `.env.example` | Every variable `compose.yaml` reads (secrets, ports, versions) with its development default; copy to `.env` (git-ignored) to override ([SEC-07]) |
| `infra/keycloak/oneticket-realm.json` | Realm `oneticket`: roles `customer`, `organizer`, `gate-staff` ([ARCH-30]), `admin` ([ARCH-32]), `service` ([ARCH-31]); confidential client `gateway` (BFF, code flow + PKCE, standard token exchange; audience mappers for the services it may exchange for) ([SEC-09], [SEC-10]); one confidential client per service with the `service` role ([ARCH-31]); per-callee client roles granting `aud` ([SEC-11]) |

## Running

```sh
docker compose up -d                                   # whole platform
docker compose -f compose.yaml -f compose.dev.yaml up --build catalogue   # one service from source
docs/milestones/milestone3/seed.sh                     # demo venues, events and seats (Milestone 3 flow)
docker compose down -v                                 # stop and wipe all data
```

| Endpoint | Address |
| --- | --- |
| Catalogue, Payments, Notifications | `localhost:8081`, `:8082`, `:8083` |
| Inventory & Orders, Ticketing | `localhost:8084`, `:8085` |
| Demo page: list events, hold a seat (`docs/milestones/milestone3/webapp/index.html`) | <http://localhost:5173> |
| Keycloak (admin / admin) | <http://localhost:8080> |
| RabbitMQ UI (oneticket / oneticket) | <http://localhost:15672> |
| RustFS console | <http://localhost:9001> |

All credentials are development defaults written in `compose.yaml`; override any of them with environment variables or a `.env` file next to `compose.yaml` (`cp .env.example .env`; `.env` is git-ignored and never committed, [SEC-07]). Keycloak client secrets are read by both Keycloak (substituted into the realm file as `${NAME:default}` on import) and the service using that client, so one variable sets both sides. Databases have no host port: use `docker compose exec catalogue-db psql -U catalogue` (users and database names match the service, with `_` for `-`). The Keycloak realm is imported only into an empty database: after changing the realm file, run `docker compose down -v`.

## Releasing a service

Each service repository has `.github/workflows/publish-image.yml`. Pushing a tag `vX.Y.Z` on a commit that is on `main` builds the repository's `Dockerfile` and pushes:

- `ghcr.io/oneticket-org/<repository-lowercased>:X.Y.Z`, `:X.Y`, `:sha-<short>`

```sh
git switch main && git pull
git tag v0.1.0
git push origin v0.1.0
```

Then bump the version in `compose.yaml` here (e.g. `CATALOGUE_VERSION:-0.1.0`) in a PR. The pinned versions are the set of service versions tested together.

## One-time GitHub setup

1. **Organization package settings** (Organization → Settings → Packages): allow members to create public packages.
2. **Workflow permissions** (each service repository → Settings → Actions → General → Workflow permissions): if the organization restricts `GITHUB_TOKEN` to read-only, either allow "Read and write permissions" or leave it: the workflow requests `packages: write` explicitly, which works unless an organization policy blocks it.
3. **Make each package public after its first publish** (Organization → Packages → package → Package settings → Change visibility → Public). Packages are created private, and `docker compose up` cannot pull a private image without `docker login ghcr.io` ([ARCH-10]).
4. On the same page, check **Manage Actions access** lists the service repository with the Write role. The OCI source label normally links it automatically on the first push.
5. Optional: protect release tags (repository → Settings → Rules → Rulesets → Tag rule on `v*`) so only maintainers can create them.

No secrets or tokens need to be created: the workflow authenticates with the built-in `GITHUB_TOKEN`.

## Before the first release of each service

- Until a service has published the version pinned in `compose.yaml`, `docker compose up` fails pulling it; start the others by name, or build it with `compose.dev.yaml`.
