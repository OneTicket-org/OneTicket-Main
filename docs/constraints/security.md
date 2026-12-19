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
- **SHOULD** [SEC-07] Secrets are never committed nor placed in the image; they are injected at deployment time; Rust dev uses a `.env` (dotenvy) with only `.env.example` committed
- **MUST** [SEC-08] Every service accepts a JWT only if `aud` contains its own Keycloak client id (`catalogue`, `inventory-orders`, `ticketing`, `payments`, `notifications`), besides signature, `iss` and `exp`/`nbf` ([SEC-03]), the default `account` audience opens no service
- **MUST** [SEC-09] The API gateway is also the backend-for-frontend of the SPA: it is the confidential Keycloak client `gateway`, runs the authorization code flow with PKCE, keeps access and refresh tokens server-side and gives the browser only an `HttpOnly`, `Secure`, `SameSite` session cookie. Keycloak back-channel logout ends the gateway session
- **MUST** [SEC-10] For each user request routed to a service, the gateway exchanges the user's token at Keycloak (OAuth 2.0 Token Exchange, RFC 8693) for a token whose `aud` is that service only, and forwards the exchanged token; the login token is never forwarded. Notifications is not an allowed audience. The gateway is the edge, not a service: [ARCH-31] covers calls between services, [SEC-10] covers edge → service
- **MUST** [SEC-11] Service-to-service calls ([ARCH-31]) are granted per callee: the callee defines a Keycloak client role per operation group other services may call, the caller's service account is granted it, and Keycloak's Audience Resolve mapper adds the callee to `aud`. Service-only operations require the callee in `aud` ([SEC-08]), the realm role `service` and the operation's client role in `resource_access.<callee>.roles`. Callee client roles are never granted to users or realm roles. Current grants: `payments/create-payment` → `inventory-orders`
