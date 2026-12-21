# Constraints: security

Tags (**MUST**, **SHOULD**, **DOMAIN**, **INFO**, **TODO**): see [README.md](README.md).

## Security

### Authentication
- **MUST** [SEC-01] Keycloak provides identity (OIDC) as standard project infrastructure
- **SHOULD** [SEC-02] Every service verifies the JWT on every hop — the gateway is not a trust boundary; the edge also rejects requests without a valid token before they consume capacity
- **SHOULD** [SEC-03] Bearer JWTs issued by Keycloak are verified by signature, carrying the caller identity, with no session store on the hot path
- **SHOULD** [SEC-04] Authentication runs in application middleware (TLS terminates at the edge with certificates managed in one place)
- **SHOULD** [SEC-05] OpenAPI declares the `bearerAuth` scheme (JWT in `Authorization`) globally, overridden per operation.
- **SHOULD** [SEC-06] 401 when credentials are missing/invalid (logged at INFO and counted as a security signal); 403 when the caller is known but denied (WARN with principal)
- **SHOULD** [SEC-07] Secrets (database passwords, signing keys, PSP keys, client secrets) are never committed — not in code, `application.yml` or image layers — and are injected at deployment time per environment, via environment or secret store; Rust dev uses a `.env` (dotenvy) with only `.env.example` committed; rotation is rehearsed and a leaked secret is rotated, not just removed from history; secrets stay out of logs, problem documents and dumps; secret scanning runs in CI
- **MUST** [SEC-08] Every service accepts a JWT only if `aud` contains its own Keycloak client id (`catalogue`, `inventory-orders`, `ticketing`, `payments`, `notifications`), besides signature, `iss` and `exp`/`nbf` ([SEC-03]), the default `account` audience opens no service
- **MUST** [SEC-09] The API gateway is also the backend-for-frontend of the SPA: it is the confidential Keycloak client `gateway`, runs the authorization code flow with PKCE, keeps access and refresh tokens server-side and gives the browser only an `HttpOnly`, `Secure`, `SameSite` session cookie. Keycloak back-channel logout ends the gateway session
- **MUST** [SEC-10] For each user request routed to a service, the gateway exchanges the user's token at Keycloak (OAuth 2.0 Token Exchange, RFC 8693) for a token whose `aud` is that service only, and forwards the exchanged token; the login token is never forwarded. Notifications is not an allowed audience. The gateway is the edge, not a service: [ARCH-31] covers calls between services, [SEC-10] covers edge → service
- **MUST** [SEC-11] Service-to-service calls ([ARCH-31]) are granted per callee: the callee defines a Keycloak client role per operation group other services may call, the caller's service account is granted it, and Keycloak's Audience Resolve mapper adds the callee to `aud`. Service-only operations require the callee in `aud` ([SEC-08]), the realm role `service` and the operation's client role in `resource_access.<callee>.roles`. Callee client roles are never granted to users or realm roles. Current grants: `payments/create-payment` → `inventory-orders`
- **SHOULD** [SEC-12] Access tokens are short-lived (5–15 min); refresh tokens rotate on every exchange (reuse revokes the token family); where early revocation matters (payment routes) a narrowly scoped denylist is checked
- **SHOULD** [SEC-13] OAuth 2.1 grants only: authorization code with PKCE (S256, also for confidential clients) for anything with a user and a browser, client credentials for service work with no user; implicit and password grants are never used; `redirect_uri` registered and matched exactly, `state` and `nonce` validated
- **SHOULD** [SEC-14] The ID token is consumed only by the OAuth client to establish the login, never sent to APIs; APIs receive the access token as Bearer, its `aud` naming our services; scopes (what the client may request) and roles/claims (facts about the subject) are distinct
- **SHOULD** [SEC-15] Tokens never live in JavaScript-readable storage (`localStorage` and similar) nor in URLs; the course default for a SPA is a backend-for-frontend: a confidential OAuth client holding tokens server-side and giving the browser only an HttpOnly session cookie
- **TODO** [SEC-16] Decide whether the SPA is served through a BFF ([SEC-15]) or is a public client, and the logout semantics (RP-initiated SSO logout vs local only; no logout revokes access tokens already issued)
- **SHOULD** [SEC-17] Where cookies carry a session (BFF): `HttpOnly`, `Secure`, `SameSite=Lax` or `Strict`; the session id is rotated at login and privilege change; logout deletes the server-side session
- **SHOULD** [SEC-18] Passwords are typed only into Keycloak, never handled by our services; any credential the platform must store (password-reset or API-key material) is hashed with Argon2id tuned to a few hundred ms (per-entry salt, optional pepper in the secret store, upgrade-on-login), compared in constant time, with uniform failures that allow no account enumeration; reset tokens are single-use, expiring and hashed at rest
- **SHOULD** [SEC-19] MFA (TOTP, WebAuthn) and step-up are configured in Keycloak; a high-value action (checkout) may require a stronger ceremony, recorded in the `acr` claim and checked by the API
- **SHOULD** [SEC-20] Machine identity: client credentials between our services; API keys only for third-party inbound traffic, hashed at rest and rate-limited per key; Keycloak mappers project roles into token claims

### Authorisation
- **SHOULD** [SEC-21] Authorisation combines RBAC (the role is the ceiling), ownership/relationships and attribute policies (the data are the floor): a request succeeds only if the scope permits the call, the role grants the permission and the data agree; "is authenticated" is never an authorisation rule
- **SHOULD** [SEC-22] Enforcement happens at four rings, each deny-by-default: edge (token validity, coarse route × role), route (role or scope declared per endpoint), method (business rule with the principal as parameter, may consult state and clock), query (the `WHERE` clause carries the tenancy); the last route rule is `denyAll`, never `authenticated`, so a forgotten endpoint is closed
- **SHOULD** [SEC-23] Broken object-level authorisation (IDOR) is designed out: every query on an owned resource is scoped by the principal (`WHERE id = :id AND customer_id = :caller`), the scope is part of the repository signature (`ordersFor(caller)`) with no unscoped variant, and an absent row is 404, not 403 ([API-18]); random identifiers are not authorisation
- **DOMAIN** [SEC-24] Role grants qualified by data (course L24): a customer reads or cancels only their own orders; an organizer edits only events they organise (`organizer_id`) and reads their own sales dashboards; gate staff validate only tickets for the current session at the venue they are assigned to (a time-and-place policy); see [ARCH-03]
- **TODO** [SEC-25] Course L24 also has an `admin` role with an explicit, audited permission set, absent from [ARCH-30]: decide whether the platform has one
- **SHOULD** [SEC-26] Spring: ordered `SecurityFilterChain` beans with the most specific `securityMatcher` first; a `JwtAuthenticationConverter` mapping Keycloak `realm_access.roles` to `ROLE_*` while keeping `SCOPE_*` (otherwise every role check fails); `SessionCreationPolicy.STATELESS`; `@EnableMethodSecurity` and `@PreAuthorize` for the method ring (self-invocation and private methods bypass the proxy); `AccessDeniedException` mapped explicitly (a catch-all handler would turn it into 500); entry point and access-denied handler emit problem documents; the `Jwt` is converted into the domain principal by a `HandlerMethodArgumentResolver`
- **SHOULD** [SEC-27] Axum: JWT validation is a layer, the principal extractor (`Organiser(org)`, `CurrentUser`) is the route guard, public routes live in a separately nested `Router`
- **SHOULD** [SEC-28] Authorisation is tested: a role × endpoint matrix (anonymous 401, wrong role 403, intended role succeeds) against the real security chain, and a generated wrong-owner test per owned resource expecting 404

### Identity across services
- **SHOULD** [SEC-29] No confused deputy: at every hop it is clear which identity the next service verifies; the caller's token is never forwarded unchanged (wrong `aud`, over-privileged, lifetime coupled to the user); user-initiated internal calls use token exchange (RFC 8693) for a token with `aud` = target, minimal scopes and short lifetime; service-initiated work (hold expiry, reconciliation) uses client credentials with a minimal role set, never a stored user token
- **TODO** [SEC-30] Reconcile [ARCH-31] (every service-to-service call carries a client-credentials `service` token) with token exchange for user-initiated calls ([SEC-29])
- **SHOULD** [SEC-31] Each service authorises access to its own resources, since only the data owner can evaluate the floor; the gateway only pre-filters
- **SHOULD** [SEC-32] Spring outbound calls obtain tokens through OAuth2 client registrations and `OAuth2ClientHttpRequestInterceptor` on the `RestClient`; services never build `Authorization` headers by hand

### Attack surface
- **MUST** [SEC-33] At Milestone 4, every endpoint is reviewed against all ten entries of the OWASP API Security Top 10 (2023)
- **SHOULD** [SEC-34] Object-property authorisation and mass assignment: per-operation DTOs, never entities, so a caller cannot set fields such as `status` ([API-51])
- **SHOULD** [SEC-35] Sensitive business flows resist automation: per-customer purchase caps enforced as a domain rule inside the transaction, holds with a TTL, a waiting room at the on-sale ([CCH-15]); every flow with contested value is reviewed for the cost of running it a thousand times
- **SHOULD** [SEC-36] Injection: SQL is always parameterised; user input never reaches a shell (argument vectors only); output is encoded against CR/LF header and log injection
- **SHOULD** [SEC-37] Parsing: input is deserialised only into closed DTO types (no polymorphic type hints); file names are never accepted from clients (identifiers are mapped to paths); XML parsers have DTDs and external entities disabled
- **SHOULD** [SEC-38] SSRF: server-side fetches of client-influenced URLs go only to allow-listed targets, re-checked at every redirect; metadata and internal ranges are blocked at egress
- **SHOULD** [SEC-39] Misconfiguration and inventory: no internal details in errors, no permissive CORS, Actuator and debug endpoints unreachable from outside; superseded API versions are retired
- **SHOULD** [SEC-40] Third-party responses and webhooks (PSP) are untrusted input, validated and signature-verified ([CON-18])

### Hardening
- **SHOULD** [SEC-41] TLS terminates at the edge reverse proxy with automated certificate issuance and renewal; HSTS is deployed with care; internal hops follow the platform policy
- **MUST** [SEC-42] Security response headers are configuration reviewed at Milestone 4: `Content-Security-Policy` (`default-src 'none'` on the API), `X-Content-Type-Options: nosniff`, `frame-ancestors`, `Referrer-Policy`
- **SHOULD** [SEC-43] CSRF protection where cookies authenticate (BFF: SameSite cookies plus a synchroniser token); a pure Bearer API disables it; the choice is recorded per component
- **SHOULD** [SEC-44] CORS never uses `*`, allows credentials only where required ([API-45]), and is not a substitute for authorisation
- **SHOULD** [SEC-45] Rate limits (token bucket or sliding window) are keyed per user, IP, API key or route class (on-sale endpoints differ from the catalogue): the edge absorbs volume, the application enforces business meaning with shared counters ([CCH-16]); refusals are 429 + `Retry-After` problem documents; business quotas ("at most N tickets per customer per event") are domain rules in the transaction, not rate limits
- **SHOULD** [SEC-46] Size and complexity are capped deny-by-default: body and upload size (type checked on content), pagination, `IN` lists, JSON depth ([API-47]); timeouts bound slowloris and pathological regular expressions; exports have their own authorisation rule, rate class and audit record
- **SHOULD** [SEC-47] Supply chain: lockfiles committed ([OPS-43]), dependency and image scanners in the pipeline, an SBOM per artefact
- **SHOULD** [SEC-48] Security-relevant events (logins and failures, permission changes, exports, refunds) go to an audit log: structured, append-only, who/what/when, minimal personal data
- **SHOULD** [SEC-49] Personal data: only the minimum collected, a retention period with an implemented deletion procedure, exposure only on need; card data are out of scope by architecture ([CON-13])
