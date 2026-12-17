# Constraints: operations

Tags (**MUST**, **SHOULD**, **DOMAIN**, **INFO**, **TODO**): see [README.md](README.md).

## Resilience

### General

- **SHOULD** [OPS-01] Apply the five boundary patterns: timeouts, retries, circuit breakers, bulkheads, graceful degradation
- **SHOULD** [OPS-02] Circuit breaker wraps all calls to a dependency: Closed (failures counted over a sliding window) → Open when the failure rate exceeds a threshold (calls rejected with 503 for a cool-down, without reaching the dependency) → Half-open (few probe calls; success closes, failure re-opens)
- **SHOULD** [OPS-03] Bulkhead: each dependency gets its own resource pool (a slow PSP must not consume the threads serving the seat map); Spring `@ConcurrencyLimit` bounds concurrent outbound calls
- **SHOULD** [OPS-04] Never rely on an unbounded queue (the worst and default option); the only sound responses to overload are bounded queues with immediate rejection (backpressure), load shedding of optional work, and timeouts
- **TODO** [OPS-05] Define timeout, retry and circuit-breaker values, and SLO targets

## Performance and capacity

### Release-day profile

- **SHOULD** [OPS-06] Anticipate the failure sequence (pool saturates → requests queue → latency grows → clients time out and retry → retries amplify load) with bounded queues, load shedding, admission control and waiting rooms, and an idempotent purchase path; load-test this profile
- **SHOULD** [OPS-07] The database fails first (pool saturation, lock contention on hot seat rows); replicas multiply cheaply, the primary does not — so protect it: cache reads, queue deferrable writes, admit only what it can handle
- **SHOULD** [OPS-08] Each tier protects the one below: "cached at the top, queued in the middle, admitted at the bottom"; a properly configured CDN absorbs static/cacheable reads and fails last

### Latency
- **SHOULD** [OPS-09] Report latency as percentiles (p50, p95, p99), never as a mean alone; dashboards based on means are not trusted; state testable targets (e.g. "p99 below 200 ms at 5 000 req/s")
- **SHOULD** [OPS-10] Measure connection setup (DNS, TCP, TLS) before blaming application code; reuse keep-alive connections; HTTP/2 browser↔proxy, HTTP/1.1 proxy↔application
- **INFO** [OPS-11] Indicative hold-request budget: warm connection ~15–60 ms (middleware + handler ~5–15 ms, SQL + pool ~5–30 ms, serialise ~1–15 ms); on release day the pool queue feels the spike first

## Observability

### Correlation / request IDs

- **SHOULD** [OPS-12] Every request gets a correlation id (`X-Request-Id`, reusing the caller's or a new UUID) by the outermost middleware, before tracing, returned on the response, and attached to every log record and to error responses (header or `instance`)
- **SHOULD** [OPS-13] Spring: request-id filter extends `OncePerRequestFilter`, is registered early (before the security chain), puts the id in MDC and removes it in `finally` (pooled threads); coroutines need `MDCContext`
- **SHOULD** [OPS-14] Axum layer order: `SetRequestIdLayer` outermost, `TraceLayer` (one span per request carrying the id), `TimeoutLayer` inside tracing so cancelled requests stay visible, `PropagateRequestIdLayer` on the way out; for each adjacent pair it must be clear what swapping would lose

### Logs
- **SHOULD** [OPS-15] Logs go to stdout as structured JSON with correlation identifiers
- **SHOULD** [OPS-16] Log levels: DEBUG developer detail (off in production, re-enabled per logger at runtime), INFO domain events at business granularity, WARN degraded but coping, ERROR only when an operator must act (ERROR is an alerting budget); an unexpected exception yields one ERROR record, not one per layer
- **SHOULD** [OPS-17] Bugs/panics/uncaught exceptions: ERROR log with full trace and correlation id inside, only the class outside (Spring catch-all `@ExceptionHandler(Exception::class)`; Axum `CatchPanicLayer`); database causes logged with `tracing::error!` and hidden from the body

### Health endpoints
- **SHOULD** [OPS-18] Liveness answers "restart the process?" (false on deadlock/corrupt state) and never checks the database; readiness answers "send traffic?" (false while starting, draining, or a critical dependency is down) and only removes the replica from load balancing
- **SHOULD** [OPS-19] Spring: enable probes (`management.endpoint.health.probes.enabled=true` → `/actuator/health/liveness`, `/actuator/health/readiness`); the DB indicator belongs to readiness only
- **SHOULD** [OPS-20] A replica becomes ready in seconds; one still migrating is alive but not ready
- **SHOULD** [OPS-39] A startup probe covers slow JVM starts before liveness applies; readiness turns false first during shutdown to drain traffic; Axum probes are plain handlers following the same rules; degraded-but-serving is designed in (Redis down: answer from the database, readiness stays true, WARN logged, a metric records the degradation)

### Telemetry
- **SHOULD** [OPS-27] Three signals — logs (single events), traces (single requests), metrics (the population) — joined by correlation identifiers; telemetry cost grows with traffic and is controlled from day one by sampling, cardinality control and retention
- **SHOULD** [OPS-28] Log records are structured events named by a stable machine identifier per domain action (`hold_created`, `payment_authorised`) with typed fields; JSON in production, a readable layout in development, chosen by profile (Kotlin: SLF4J fluent API + logstash-logback-encoder; Rust: `tracing` with `#[instrument]`, tracing-subscriber JSON/pretty layers and `EnvFilter`)
- **MUST** [OPS-29] A never-log list, enforced by encoder filters: credentials, session and bearer tokens, personal data beyond opaque identifiers, card data, full request bodies; exception messages are subject to the same rules
- **SHOULD** [OPS-30] High-volume, low-value INFO events may be sampled; ERROR events never
- **MUST** [OPS-31] Correlation id ([OPS-12]) crosses every hop — every log record, internal call and published message (envelope `correlation_id`/`causation_id`, [MSG-07]); scheduled work generates its own id per run; third-party calls are logged before and after with it; Spring propagates the MDC across executors and coroutines (Micrometer context propagation)
- **SHOULD** [OPS-32] Distributed tracing with W3C Trace Context: `traceparent` is read and written by HTTP instrumentation, not application code, and written into message envelopes; the four doors (inbound handlers, database statements, broker publish/consume, outbound HTTP) are instrumented by library configuration, manual spans only around significant business operations
- **SHOULD** [OPS-33] Trace sampling: 100 % in development and staging, 1–10 % in production always keeping errors (tail sampling in the collector), revised before an on-sale
- **SHOULD** [OPS-34] OpenTelemetry: both stacks export OTLP to one collector (batching, redaction, tail sampling); Spring via Micrometer Tracing (`@Observed`), Axum via `tracing-opentelemetry`
- **SHOULD** [OPS-35] Metric instruments: counters, gauges, histograms (latency always a histogram, percentiles read from it; no in-process summaries); Micrometer with an injected `MeterRegistry` at `/actuator/prometheus`, the `metrics` crate with `metrics-exporter-prometheus` at `/metrics`, scraped by Prometheus
- **SHOULD** [OPS-36] Every service exposes RED per route (rate, errors, duration histogram), saturation (pool utilisation and wait time, queue depth, consumer lag), runtime health (GC pauses, Tokio metrics) and domain metrics (holds created/expired per minute, purchases per second, oversell attempts rejected, PSP authorisation latency)
- **SHOULD** [OPS-37] Metric labels take values only from bounded sets (route, method, status class, event type), never customer, seat or hold identifiers or free text; per-entity questions are answered by traces and logs
- **SHOULD** [OPS-38] Metric names are identical across stacks and are a public contract: renaming one is a migration (dashboards and alerts are consumers)

### SLOs and alerting
- **SHOULD** [OPS-40] User-visible SLIs have SLOs over a window (e.g. 99.9 % of checkouts succeed over 30 days, see [OPS-05]); the error budget decides between shipping features and reliability work
- **SHOULD** [OPS-41] Alerts fire on symptoms (fast SLO burn), never on causes such as CPU; every paging alert has an owner and a runbook; alerts nobody acts on are deleted or demoted
- **INFO** [OPS-42] Live diagnostics without a debugger: continuous profiling and flame graphs, JVM thread and heap dumps, `tokio-console`

## Packaging & delivery

### Artefacts
- **SHOULD** [OPS-43] Builds are reproducible: lockfiles committed (`gradle.lockfile`, `Cargo.lock`), toolchains pinned (Gradle wrapper, `rust-toolchain.toml`), no unpinned network fetches; only artefacts built by CI are deployed
- **SHOULD** [OPS-44] Dockerfiles are multi-stage and cache-aware: manifests copied and dependencies resolved before sources (cargo-chef in Rust, Spring Boot layered jars); the runtime stage holds only the artefact and its runtime (JRE, distroless or scratch), no compiler
- **MUST** [OPS-45] Runtime images: non-root user, read-only root filesystem, dropped capabilities, minimal base, image scanning blocking publication on findings; `HEALTHCHECK` wired to the health endpoints
- **SHOULD** [OPS-46] Images are tagged with the git SHA (never only `latest`), signed and accompanied by their SBOM; deployment records state digests
- **SHOULD** [OPS-47] Build, release and run are separate: one image is promoted from development to staging to production, only configuration differs ([OPS-25])

### Runtime shape
- **SHOULD** [OPS-48] Every container declares memory/CPU limits; the JVM sizes its heap from the container limit; Rust limits follow measured usage
- **SHOULD** [OPS-49] Graceful shutdown on SIGTERM: readiness false, in-flight requests completed within a bounded grace period, pools and broker channels closed in order, exit 0 (`server.shutdown=graceful`, `with_graceful_shutdown`); consumers stop fetching, finish and acknowledge in-flight messages, then close
- **SHOULD** [OPS-50] A reverse proxy at the edge terminates TLS, applies timeouts and buffering, speaks HTTP/2–3 outside and HTTP/1.1 to the services, and routes one public hostname to the services ([OPS-10])
- **SHOULD** [OPS-51] The Compose deployment runs promoted images (`image: …:${TAG}`, no `build:`), orders start-up with `depends_on: condition: service_healthy`, and gives each service its own database container
- **SHOULD** [OPS-53] Autoscaling follows saturation signals rather than CPU alone; capacity is pre-scaled before a known on-sale instant

### Releasing
- **MUST** [OPS-54] the CI pipeline implemented in the repository, the release ordering in the deploy script, one rehearsed rollback at the demo
- **SHOULD** [OPS-55] Migration-aware release ordering: deploy code compatible with the current schema → run expand-only, lock-safe migrations → deploy code using the new schema once no old replica remains → contract migrations later
- **SHOULD** [OPS-56] Rolling deployment (gated by readiness) is the default; blue-green or canary (gated by the SLO and error budget) when blast radius or rollback speed justify the cost
- **SHOULD** [OPS-57] Feature flags decouple deploy from release: configuration values, audited changes, retired once fully enabled
- **SHOULD** [OPS-58] After each deploy: smoke test (deep health plus one real purchase in staging), dashboards watched for one error-budget window, a post-deploy checklist (no new WARN/ERROR classes, clean migration history, normal consumer lag); rollback is prepared (previous image by digest, compatible schema, rehearsed); release notes generated from conventional commits for the operator
- **SHOULD** [OPS-59] Services deploy independently; a change needing lockstep deploys signals a wrong boundary or skipped contract discipline; the compatibility window is verified by consumer-driven contract tests in CI

## Configuration

- **SHOULD** [OPS-21] Configuration is externalised, typed, validated and fail-fast: an invalid value stops the boot naming the offending key, before the pool is created and the listener bound (e.g. a wrong hold TTL must stop the deployment, not produce anomalous holds at the peak)
- **SHOULD** [OPS-22] Spring: `@ConfigurationProperties(prefix = "tickets")` + `@Validated` with Jakarta constraints, cross-field rules in `init { require(...) }`, discovered by `@ConfigurationPropertiesScan`
- **SHOULD** [OPS-23] Rust: figment merges committed `config/default.toml` with `Env::prefixed("TICKETS_").split("__")` (`TICKETS_HOLD_TTL` → `hold_ttl`); `validate()` right after `extract()`; `TicketingConfig::load()?` in `main`
- **SHOULD** [OPS-24] Profiles (`dev`, `test`, `prod`) are activated from outside via `SPRING_PROFILES_ACTIVE`, never hard-coded; precedence: command line > env vars > profile YAML > `application.yaml`; relaxed binding lets Compose/Kubernetes `environment:` configure the app without changing the image
- **SHOULD** [OPS-25] One build artefact serves every environment; every environment-specific value comes from outside it
- **INFO** [OPS-26] Operational values such as hold TTL, per-customer hold limit, idempotency-key retention and maximum pagination `limit` are defined in configuration, not in these requirements
