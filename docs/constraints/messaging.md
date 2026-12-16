# Constraints: messaging & event-driven patterns

Tags (**MUST**, **SHOULD**, **DOMAIN**, **INFO**, **TODO**): see [README.md](README.md).

## Asynchronous integration

### Interaction styles & delivery

- **SHOULD** [MSG-01] Asynchrony is a consistency decision taken per interaction: request/response when the caller cannot proceed without the result (e.g. reading the seat map); fire-and-forget, publish/subscribe (fan-out), competing consumers, request/reply over messaging or an orchestrated workflow otherwise; the project-wide split is [ARCH-16]
- **SHOULD** [MSG-02] Delivery is at-least-once: the consumer acknowledges only after processing; at-most-once (ack before processing) only for loss-tolerable data (metrics, presence), never money or inventory; exactly-once transport does not exist, so every consumer tolerates duplicates ([MSG-19])
- **SHOULD** [MSG-03] Ordering is guaranteed per key only, never system-wide: the key is chosen by what must stay ordered (the session id: holds, sales, releases of one session stay ordered); consumers never assume order across keys; hot keys (one big on-sale) are a known bottleneck
- **SHOULD** [MSG-04] Durability is requested explicitly: durable queues and persistent messages, quorum queues on RabbitMQ
- **SHOULD** [MSG-05] Every consumer has the same failure escalation: retry N times with backoff → retry queue (delayed re-entry) → dead-letter queue plus alert; dead-lettered messages are triaged, fixed and replayed with their original envelope; a message is never silently dropped, and production state is never edited by hand to catch up

### Messages as contracts

- **SHOULD** [MSG-07] Every payload travels in a standard envelope: `message_id` (deduplication), `type` and `version` (meaning and schema revision), `occurred_at` (when the fact happened in the producer), `correlation_id` (originating user action) and `causation_id` (message that caused it), the ordering key, the trace context ([OPS-32]) and `payload`
- **SHOULD** [MSG-08] A message schema is an API: only additive changes (new optional fields); consumers are tolerant readers ignoring unknown fields (unlike HTTP requests, [API-51]); a field's meaning never changes silently; a breaking change is a new `version` published alongside the old one until every consumer migrated; producers and consumers verify messages against the schema in CI ([STY-94])
- **SHOULD** [MSG-09] Messages are notifications of kilobytes, not data transfers: large content goes to object storage and the message carries a reference (claim check, e.g. "ticket issued" carries the ticket id and the PDF storage key, [ARCH-19])
- **SHOULD** [MSG-10] Commands (imperative, one addressee who may reject, fail loudly if unhandled) and events (past-tense facts, any number of listeners) are kept distinct; project defaults: events as notification to trigger actions (`order.paid` → ticket issuance), events carrying state to build read models, commands through a queue when one addressee must work ("send this e-mail"); the thin/fat choice per integration is recorded in an ADR
- **SHOULD** [MSG-11] Event sourcing is recognised but not adopted: the project keeps state in mutable rows

## Transactional outbox

- **MUST** [MSG-15] Milestone 5: ticket issuance uses the transactional outbox and an idempotent consumer
- **SHOULD** [MSG-16] No dual writes: a state change and the event announcing it are committed in one local transaction, the event as an outbox row (`id` ULID, `type`, `version`, `key`, `correlation_id`, serialised payload); the broker is never contacted inside the transaction; commit-then-publish and publish-then-commit are both forbidden
- **SHOULD** [MSG-17] The relay polls unpublished rows (`ORDER BY id … FOR UPDATE SKIP LOCKED`) on any replica, publishes the batch, waits for the broker confirm, then sets `published_at`; a crash in between re-publishes (at-least-once, never loss); published rows are retained so past events can be re-published; a polling relay is enough for the project (no CDC/Debezium)
- **SHOULD** [MSG-18] The domain stays independent of the broker ([SVC-13]): the service emits a plain domain event (`OrderPaid(orderId, seat, total)`) through a port, and the outbox adapter maps it to the envelope; broker, client library and wire format never appear in a use case

## Idempotent consumers

- **SHOULD** [MSG-19] Consumers prefer natural idempotency (upsert `ON CONFLICT DO UPDATE`, absolute assignments, state-machine guards); otherwise an inbox table with a unique `message_id` is inserted in the same transaction as the effect, and a duplicate skips the effect and is acknowledged; deduplication is per consumer and bounded by inbox retention
- **SHOULD** [MSG-20] An event that does not fit the current state (e.g. `ticket.issued` before `order.paid`) is parked or buffered and retried, never applied blindly

## Projections & read models

- **SHOULD** [MSG-21] Query-heavy views (organiser sales dashboard) are read models maintained by a projection (one row per session, e.g. `session_sales`), never aggregates over the transactional tables on the purchase path; the read model is never a source of truth
- **SHOULD** [MSG-22] A projection converges: deterministic, upserts, absolute values replayable freely, increments only behind the inbox guard, deduplication and change in one transaction, the position checkpointed after the apply; a poison message goes to the DLQ so the stream keeps flowing
- **SHOULD** [MSG-23] Rebuilding a projection is rehearsed: replay (re-publish from the outbox) into a fresh table, verify, switch readers atomically; the UI states the projection lag ("updated 5 s ago", [CON-02])

## Operating messaging

- **SHOULD** [MSG-24] Every broker-facing service dashboards and alerts, with thresholds set before the first on-sale: consumer lag (pages), queue depth and age of the oldest message, redelivery rate, dead-letter queue depth above zero
- **SHOULD** [MSG-25] Missing events are monitored at flow level: a flow SLI (e.g. "99.9 % of paid orders have a ticket within 60 s") and a reconciliation sweep (paid orders without a ticket older than 60 s) alerting on each row
- **SHOULD** [MSG-26] Consumer parallelism (queues, consumers, partitions) is planned for the on-sale spike; replay is rehearsed before an incident requires it
- **INFO** [MSG-27] Toolkit: Spring AMQP (`RabbitTemplate`, `@RabbitListener` with concurrency and error handlers), Spring for Kafka; in Rust `lapin`/`rdkafka`, the consume loop is a long-lived Tokio task next to the HTTP server that the code must restart after a panic; graceful consumer shutdown via `spring.lifecycle.timeout-per-shutdown-phase` or `CancellationToken` + `select!` ([OPS-49])
