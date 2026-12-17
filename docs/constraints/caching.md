# Constraints: caching, coordination & admission control

Tags (**MUST**, **SHOULD**, **DOMAIN**, **INFO**, **TODO**): see [README.md](README.md).

## Caching

### Introducing a cache

- **SHOULD** [CCH-01] A cache is introduced only with, stated up front: layer, pattern, invalidation strategy, staleness bound (TTL), key scheme and metrics; a slow query is first checked for a missing index (a cache hides the cost, an index removes it)
- **SHOULD** [CCH-02] Cache at the highest layer that still answers correctly, starting from HTTP caching ([API-31]): the event page for minutes (CDN), the seat map until the on-sale starts and for seconds at most afterwards
- **SHOULD** [CCH-04] Cache-aside is the default: on a miss, query the database and `SET` the result with a TTL; on a write, update the database, then delete the key after the commit (never before); if the cache is down every read falls through, slower but correct; write-behind is never used where money is involved
- **SHOULD** [CCH-05] Every cached value has exactly one invalidation strategy: TTL-only (bound stated like an SLO, e.g. "seat counts at most 5 s stale"), explicit deletion after commit, versioned keys (`event:4711:v17:summary`) or tag groups; the whole cache is never flushed under load
- **SHOULD** [CCH-06] Keys follow a documented scheme `svc:entity:id:version`; every `SET` states a TTL; cached values are versioned DTOs (never JPA entities) since they outlive deployments
- **SHOULD** [CCH-07] Hit ratio, read latency and eviction rate are exported as metrics ([OPS-36])
- **SHOULD** [CCH-08] Local caches (Caffeine, moka) let replicas disagree; Redis is shared by all replicas; a two-tier design is used only where hot keys justify it

### Failure under load

- **SHOULD** [CCH-09] Stampede and herd defences: per-key rebuild lock (`SET NX`) or request coalescing (moka `get_with`), probabilistic early refresh, TTL jitter; critical keys warmed before readiness ([OPS-39]); hot keys replicated under derived keys or served from the local tier; negative caching (short TTL) or a Bloom filter against probes for absent keys; `maxmemory` as backstop against unbounded growth

### Redis

- **SHOULD** [CCH-10] Redis is fast shared memory, not a system of record: asynchronous replication and failover may lose acknowledged writes, so whatever must survive every failure lives in PostgreSQL
- **SHOULD** [CCH-11] Multi-step Redis logic is atomic only as a single command or a Lua script; pipelining does not group commands, pub/sub carries hints, never facts of record

## Coordination on scarce resources

- **SHOULD** [CCH-12] A seat hold in Redis is a keyed claim with a deadline obtained in one atomic step (`SET hold:{event}:{seat} {session} NX EX {ttl}`); hold-and-check (already sold? claim, register in the customer's holds) runs as one Lua script returning SOLD / HELD / TAKEN, mapped to API responses ([API-20]); the store holding holds uses `noeviction`, never the cache's eviction policy
- **SHOULD** [CCH-14] A distributed lock is not a transaction: the PostgreSQL unique constraint on sold seats remains the arbiter of the sale ([BIZ-01]); a write made under a lock that may have expired carries a fencing token or is decided by the database; a reconciliation job compares Redis holds with durable order state

## Admission control

- **SHOULD** [CCH-15] On-sale admission uses a virtual waiting room: a Redis sorted set scored by arrival time, a governor admitting from the head at the rate saturation signals allow ([OPS-36]), a short-lived admission JWT bound to one sale required by checkout; abuse defences ([SEC-35]) apply before the queue
- **SHOULD** [CCH-16] Distributed rate limits and per-customer caps use a token bucket in Redis updated by one atomic Lua script (read, refill by elapsed time, take, write back, expire idle buckets), keyed per sale/route (`rl:onsale:4711`) or per customer (`rl:cust:8842`); a refusal is 429 + `Retry-After` ([API-18])
- **SHOULD** [CCH-17] Past saturation, load is shed early and cheaply at the edge (429 + `Retry-After`); users are given a queue position rather than random timeouts

## Toolkit

- **INFO** [CCH-18] Spring: Spring Cache (`@Cacheable`, `@CacheEvict`; self-invocation bypasses the proxy), Caffeine local tier, Spring Data Redis `RedisCacheManager` with explicit serialisers, Lua via `RedisTemplate.execute(script)`; Rust: `redis`/`fred` with pooled connections (deadpool, bb8), moka, cache-aside as a repository decorator behind a trait, Lua via `Script::new`
