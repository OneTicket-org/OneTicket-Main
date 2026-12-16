# Constraints: distributed consistency, sagas & payments

Tags (**MUST**, **SHOULD**, **DOMAIN**, **INFO**, **TODO**): see [README.md](README.md).

## Consistency

- **SHOULD** [CON-01] No atomic-commit protocol (2PC/XA) across services or with the PSP: it blocks in-doubt participants holding locks and is not offered by HTTP APIs or PSPs
- **SHOULD** [CON-02] The consistency guarantee is chosen per data item, explicitly, with a bound and a measure: the seat sale is linearizable (one PostgreSQL in Inventory & Orders, [ADR-0001](../adr/0001-seat-inventory-placement.md)); the event pipeline is causal (`order.paid` before `ticket.issued`, via the ordering key [MSG-03]); a customer reads their own purchases (read-your-writes); the organiser dashboard is eventually consistent, with its lag measured, alerted on as a staleness SLO and shown in the UI
- **SHOULD** [CON-03] Distributed transactions are avoided by placing boundaries: consistency boundaries are service boundaries, and whatever remains distributed (PSP, ticket-issuance fan-out) has a named pattern and a monitor
- **SHOULD** [CON-04] The standard equipment of every boundary without a shared transaction: idempotency keys on every PSP call and every consumer ([API-23], [MSG-19]), an inbox on every receiving side, optimistic concurrency (the caller sends the version it read, the callee answers 409 on mismatch), and one reconciliation job per eventually consistent boundary

## Sagas

- **MUST** [CON-05] Milestone 5: the purchase saga, the webhook receiver and reconciliation are required; the final demonstration includes a deliberately injected failure handled live
- **SHOULD** [CON-06] The purchase saga is orchestrated by a persisted state machine stored with the order (saga state is business data); short reactive fan-outs (`order.paid` → ticket issuance) are choreographed through the outbox
- **SHOULD** [CON-07] Every saga transition is committed together with its outgoing command in one local transaction ([MSG-16]); a restarted orchestrator resumes from the last recorded state and re-issues the pending command idempotently; every waiting state has a deadline, after which the step is retried or compensation starts
- **SHOULD** [CON-08] Compensations are new forward actions (refund, release, void), never deletions of history ([BIZ-07]); they are idempotent and retried; completed steps are compensated in reverse order
- **SHOULD** [CON-09] The pivot is the payment capture: before it, steps are cheap and reversible; after it, no validation or business veto may run, and the remaining steps (ticket issuance) are retried until they succeed or are escalated to an operator
- **DOMAIN** [CON-10] Course purchase saga: hold seat (compensation: release, or TTL expiry) → create order (cancel) → authorise at the PSP with an idempotency key (void) → confirm order (cancel) → capture (pivot, no compensation) → issue ticket via the outbox (retried until done); tickets are authorised at checkout and captured at issuance, so every failure before issuance is compensated by a free void, not a refund
- **TODO** [CON-11] Reconcile the order lifecycle ([BIZ-11]–[BIZ-14]: PENDING/PAID/CANCELLED/REFUNDED, PAID on a successful PSP report) with the course saga (separate authorise and capture, saga states created, pending-payment, confirmed, compensating, completed, failed), and the resulting compensation (void vs refund)
- **SHOULD** [CON-12] Sagas are observable: the correlation id spans every step and PSP call, one gauge per saga state, an alert on the age of the oldest non-terminal saga; recovery of stuck sagas (retry or compensate) is a planned operation on the persisted state

## Payments

- **MUST** [CON-13] Card data never reach the platform: the PSP sandbox is integrated with hosted fields or a redirect, and the platform handles only the opaque payment-method token; storing a card number, even temporarily, fails the review
- **DOMAIN** [CON-14] PSP operations: authorise (amount reserved, no money moves, expires after days), capture (money moves), void (cancels an authorisation before capture, free and immediate), refund (returns captured money: a new transaction with fees and settlement delay)
- **DOMAIN** [CON-15] With 3-D Secure / SCA (PSD2), authorisation may return `requires_action`: the customer completes the challenge in the browser, the saga waits in pending-payment, and the outcome arrives later as a webhook
- **SHOULD** [CON-17] Each service has one documented, tested rounding policy (e.g. half to even); a property-based test checks that line totals add up exactly to the order total ([STY-95])

## Webhooks & reconciliation

- **SHOULD** [CON-18] Every webhook delivery goes through, in order: verify (HMAC over the raw received bytes, never re-serialised JSON, compared in constant time; signed timestamp outside a few-minutes window rejected) → record (inbox row, duplicate event ids ignored, [BIZ-18]) → respond 200 within seconds with no business work → process asynchronously, idempotently, guarded by the state machine; an event not fitting the current state (captured before authorised) is parked and retried ([ADR-0003](../adr/0003-psp-webhook-authentication.md))
- **SHOULD** [CON-19] A scheduled reconciliation job compares local records with the PSP API and repairs disagreements: captured but not recorded locally → complete the order; authorised but neither captured nor voided → decide before it expires; disputes not yet seen → report to the back office; for money, the PSP records are authoritative
