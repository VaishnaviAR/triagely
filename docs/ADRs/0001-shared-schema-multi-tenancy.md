# ADR-0001: Shared-schema multi-tenancy with `tenant_id`

| | |
|---|---|
| **Status** | Accepted |
| **Date** | 2026-12-06 |
| **Deciders** | Vaishnavi (project owner) |
| **Related** | er-diagram.md (D1, D9), architecture.md (Sections 4, 6) |

## Context

Triagely serves many companies (tenants) from one running system. Each company's tickets, users and knowledge base must be completely invisible to every other company. A single leak would be a serious failure.

Constraints that shape the choice:

- One developer and 12 weeks, so operations must stay simple.
- One MySQL 8 instance, with the schema owned by Flyway.
- Tenants are small (support teams), so there are many tenants with little data each, not a few huge ones.
- Qdrant and Redis also hold per-tenant data, so the approach must work there too.

## Decision

We use **one database and one schema shared by all tenants**. Every tenant-owned table has a `tenant_id` column.

Isolation is enforced in layers, so no single bug can leak data:

1. **Identity:** the tenant id comes only from the verified JWT, never from request parameters.
2. **Application:** every repository query filters on `tenant_id` (enforced in session 2.5, tested in session 11.1).
3. **Database:** ticket-related tables use tenant-safe foreign keys, `UNIQUE (id, tenant_id)` on the parent and a two-column FK on the child, so the database rejects a cross-tenant link.
4. **Other stores:** every Qdrant point carries `tenant_id` in its payload and every search applies a tenant filter. Redis keys are prefixed with the tenant id.

Child tables that are reachable only through a tenant-owned parent (for example `refresh_tokens`, via `user_id`) inherit the tenant from that parent and do not repeat the column.

## Alternatives considered

| Option | Why not |
|---|---|
| **Database per tenant** | Strongest isolation, but needs a new database, migrations run and connection pool per tenant. Far too heavy for one developer and many small tenants. |
| **Schema per tenant** | Good isolation, but Flyway must migrate every schema, and connection routing is complex. Operational cost grows with each new tenant. |
| **Shared schema (chosen)** | One migration path, one connection pool, simple tests and deployment. The cost is that isolation depends on discipline, which we reduce with the layers above. |

## Consequences

**Positive**
- One Flyway history and one deployment. Adding a tenant is just inserting a row.
- Easy to test locally and in Testcontainers.
- Cross-tenant admin queries (for example the SLA scheduler scanning all tenants) are straightforward.

**Negative and mitigations**
- **One forgotten `WHERE tenant_id = ?` leaks data.** Mitigation: layered checks, a dedicated tenant-isolation test suite, and tenant-safe foreign keys as a database safety net.
- **Noisy neighbour:** one busy tenant can slow others. Mitigation: per-tenant rate limits in Redis; acceptable at MVP scale.
- **Per-tenant backup or restore is harder** than with separate databases. Accepted for the MVP.
- **Indexes must start with `tenant_id`** (for example `(tenant_id, status, priority, created_at)`), otherwise queries scan across tenants.

## When to revisit

If a customer requires contractual data isolation, or one tenant grows large enough to hurt the others, move that tenant to its own database. Because all access goes through a tenant context, this change can be made behind the repository layer without rewriting business logic.
