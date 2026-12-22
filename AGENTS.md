# OneTicket documentation

## Doc map

- [docs/constraints/README.md](docs/constraints/README.md) — tag legend, team/scope/actors, architectural constraints, required ADRs, mandated infrastructure. Read first.
  - [business-rules.md](docs/constraints/business-rules.md) — seat, order, payment, ticket-validation rules. Read for domain/feature work.
  - [service-design.md](docs/constraints/service-design.md) — layering, domain model, ports/adapters, transactions. Read when implementing service internals.
  - [http-api.md](docs/constraints/http-api.md) — URIs, methods/status codes, idempotency, caching, pagination, headers, request parsing. Read when designing/implementing endpoints.
  - [operations.md](docs/constraints/operations.md) — resilience, performance & capacity, observability (logs, traces, metrics, probes, SLOs), packaging, CI/CD & release, configuration. Read for NFR/infra/deployment work.
  - [security.md](docs/constraints/security.md) — authentication, authorisation, identity across services, OWASP API Top 10, hardening. Read for auth/security work.
  - [messaging.md](docs/constraints/messaging.md) — async integration, RabbitMQ, job table, outbox, idempotent consumers, projections. Read for anything after payment or any background job.
  - [caching.md](docs/constraints/caching.md) — caching, Redis, seat holds, waiting room, rate limiting. Read for caching/Redis/admission work.
  - [consistency.md](docs/constraints/consistency.md) — consistency per use case, sagas, PSP operations, webhooks, reconciliation. Read for purchase-flow/payment work.
  - [code-style.md](docs/constraints/code-style.md) — Kotlin/Spring and Rust/Axum conventions, testing & CI. Read when writing, reviewing or testing code.
- [local-development.md](docs/local-development.md) — local setup, running services from sibling repositories or submodules, and common development commands. Read when working on local development.
- [docs/deployment.md](docs/deployment.md) — `docker compose` setup, infra config, releasing service images to GHCR. Read for deployment/release work.
- [docs/glossary.md](docs/glossary.md) — domain terms.
- [docs/milestones/milestone1/milestone1.md](docs/milestones/milestone1/milestone1.md) — Milestone 1: domain scope, actors, user stories, service decomposition.
- [docs/milestones/milestone2/data_ownership.md](docs/milestones/milestone2/data_ownership.md) — Milestone 2: which service owns which data.
- [docs/milestones/milestone2/purchase_flow.md](docs/milestones/milestone2/purchase_flow.md) — Milestone 2: ticket purchase flow (sequence diagram).
- [docs/adr/](docs/adr/) — architecture decision records.
  - [0001-seat-inventory-placement.md](docs/adr/0001-seat-inventory-placement.md) — seats, holds and orders in Inventory & Orders; Catalogue keeps events and venues.
  - [0002-public-seat-map.md](docs/adr/0002-public-seat-map.md) — seat maps and catalogue event/venue reads readable without authentication (deviation from [SEC-02]).
  - [0003-psp-webhook-authentication.md](docs/adr/0003-psp-webhook-authentication.md) — PSP webhooks authenticated by PSP signature instead of a Keycloak token (deviation from [SEC-02]).

## Rules for agents

- Precedence: `docs/constraints/` is binding. Milestone docs record decisions and history; a later milestone supersedes an earlier one. Constraints win over milestone docs; report any conflict instead of resolving it silently.
- **TODO** rules are open points: never invent an answer for them. Flag the gap, or propose an ADR.
- Cite rules by ID (e.g. `[API-07]`) in code comments, reviews and ADRs. IDs are stable; see [docs/constraints/README.md](docs/constraints/README.md) for the scheme.

## Service repositories

Each service lives in its own repository; links are listed in [README.md](README.md#service-repositories).
