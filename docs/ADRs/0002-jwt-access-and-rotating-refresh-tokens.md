# ADR-0002: JWT access tokens with rotating refresh tokens

| | |
|---|---|
| **Status** | Accepted |
| **Date** | 2026-12-06 |
| **Deciders** | Vaishnavi (project owner) |
| **Related** | ADR-0001, er-diagram.md (`refresh_tokens`), architecture.md (Sections 4, 7, 8) |

## Context

The Angular SPA talks to a Spring Boot REST API. Every request must prove who the caller is, which tenant they belong to, and what role they have. We also need logout, forced logout when a user is deactivated, and protection if a token is stolen.

Constraints:

- The tenant id must come from a verified source, never from request parameters (ADR-0001).
- The API should stay stateless so a second app instance can be added later without sharing session memory.
- Browser storage choices matter: anything readable by JavaScript can be stolen by an XSS bug.

## Decision

**Two tokens with different jobs.**

| | Access token | Refresh token |
|---|---|---|
| Format | Signed JWT | Random opaque string (not a JWT) |
| Lifetime | About 15 minutes | About 7 days |
| Carries | `sub` (user id), `tenantId`, `role`, `exp` | Nothing, it is just a lookup key |
| Sent to | Every API call (`Authorization: Bearer`) | Only `/api/v1/auth/refresh` and `/logout` |
| Server stores | Nothing | Only its **SHA-256 hash** in `refresh_tokens` |

**Rotation.** Each refresh call revokes the old refresh token, issues a new one, and links them (`replaced_by_id`). A refresh token works exactly once.

**Reuse detection.** If a token that was already rotated or revoked is presented again, we assume it was stolen. The server returns 401 and revokes the whole **token chain**: every token descended from the same login, following `replaced_by_id`. The user must log in again on that device. Sessions on the user's other devices stay valid, because a replayed token only shows that one chain leaked. The event is written to the audit log as `REFRESH_TOKEN_REUSE_DETECTED`.

**Browser storage.**
- The access token lives **in memory** only (an Angular service). A page reload gets a new one through the refresh call.
- The refresh token is sent as an `HttpOnly; Secure; SameSite=Strict` cookie with `Path=/api/v1/auth`, so JavaScript can never read it and the browser sends it only to the auth endpoints.
- Nothing is stored in `localStorage` or `sessionStorage`.
- Because the refresh and logout endpoints are authenticated by a cookie, they also check that the `Origin` header is an allowed origin, in addition to `SameSite=Strict`.

**Signing.** HS256 with a secret from the `JWT_SECRET` environment variable (at least 256 bits, never committed). One application signs and verifies, so a shared secret is enough.

**Passwords** are stored as BCrypt hashes. Login attempts are rate limited (Redis) and a user is temporarily locked after repeated failures (`failed_login_count`, `locked_until`).

## Alternatives considered

| Option | Why not |
|---|---|
| **Server-side sessions** (for example in Redis) | Simple and instantly revocable, and a fine choice for many apps. It makes every request depend on session storage, and needs more care for a separate SPA origin. We prefer a stateless API for now. |
| **Single long-lived JWT** | Cannot be revoked, so a stolen token works until it expires. Unacceptable. |
| **Refresh token in `localStorage`** | Any XSS bug could read and steal it. The HttpOnly cookie removes that risk. |
| **Revoke all of the user's refresh tokens on reuse** | Safer if the account itself is compromised, but it signs the user out of every device when only one token chain leaked. We revoke the chain only. Deactivating a user (and later, a password reset) still revokes all of their tokens. |
| **RS256 (asymmetric keys)** | Useful when other services must verify tokens without being able to create them. We have one service, so HS256 is simpler. Revisit if we split services. |

## Consequences

**Positive**
- API requests need no database lookup to authenticate (signature check only).
- A stolen access token is useful for at most 15 minutes.
- A database leak does not expose usable refresh tokens, because only hashes are stored.
- Stolen-and-replayed refresh tokens are detected through the rotation chain.

**Negative and mitigations**
- **Access tokens cannot be revoked early.** If an admin deactivates a user or changes a role, the old access token stays valid until it expires (up to 15 minutes). Accepted for the MVP. Deactivation revokes all refresh tokens immediately, so the user cannot renew. Sensitive actions may additionally check `users.active`.
- **Cookie handling adds CSRF considerations** on the refresh and logout endpoints. `SameSite=Strict`, the narrow cookie path and the `Origin` header check cover this. Normal API calls use the Authorization header, which browsers do not attach automatically, so they are not exposed to CSRF.
- **Local development uses two ports** (Angular on 4200, API on 8080). These are the same site, so the cookie works, but CORS must allow credentials for the dev origin. In the Docker setup, nginx serves both under one origin.
- **Refresh rotation can sign a user out** if two browser tabs refresh at the same moment. The Angular interceptor must share one in-flight refresh request across tabs and requests.
- **Chain-only revocation** assumes a single leaked token, not a stolen password. A password reset or deactivation must revoke all of the user's tokens. A short grace window for the "client retried after a lost response" case may be added later; it is not part of the MVP.
- **Cleanup job needed.** A daily scheduler deletes expired refresh tokens (architecture.md, Section 5.6).

## When to revisit

If we split into several services, move to RS256 and publish a public key. If immediate revocation becomes a requirement, add a short Redis deny-list of revoked access-token ids.
