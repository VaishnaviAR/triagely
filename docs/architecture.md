# Triagely: Architecture

| | |
|---|---|
| **Status** | Draft v1 (Week 1, Session 1.5) |
| **Based on** | product-brief.md, user-stories.md, er-diagram.md |
| **Next** | api-list.md (same session), then ADRs (1.6) |

---

## 1. Architecture in one paragraph

Triagely is a **modular monolith**: one Spring Boot application, deployed as one unit, but organised internally into **feature modules** with clear boundaries. MySQL is the source of truth. Slow or unreliable work (LLM calls, embeddings, indexing) never runs inside a user's HTTP request; it is sent through **RabbitMQ** to background consumers in the same application. **Qdrant** stores vectors for semantic search, **Redis** handles caching and rate limiting, and an **Angular** single-page app talks to the backend over REST with JWT.

**Why a monolith and not microservices?** One developer, 12 weeks, one database. Microservices would add network failures, distributed transactions and deployment overhead with no benefit at this scale. Modules with strict boundaries give most of the design discipline, and they can be split later if needed.

---

## 2. System overview

```mermaid
flowchart LR
    subgraph Client["Browser"]
        SPA["Angular SPA<br/>customer portal, agent workspace, admin console"]
    end

    subgraph App["Spring Boot modular monolith (one deployable)"]
        API["REST API<br/>Spring Security + JWT filter + tenant context"]
        MOD["Feature modules<br/>tickets, SLA, KB, AI, audit ..."]
        WRK["Background workers<br/>RabbitMQ consumers + schedulers"]
        API --> MOD
        MOD --> WRK
    end

    MYSQL[("MySQL 8<br/>source of truth")]
    REDIS[("Redis<br/>cache, rate limits")]
    MQ{{"RabbitMQ<br/>async AI jobs"}}
    QD[("Qdrant<br/>vectors")]
    LLM["LLM and embedding provider<br/>(external API)"]
    FS["File storage<br/>(local disk)"]

    SPA -- "HTTPS / JSON + Bearer JWT" --> API
    MOD --> MYSQL
    MOD --> REDIS
    MOD -- "publish jobs" --> MQ
    MQ -- "consume jobs" --> WRK
    WRK --> MYSQL
    WRK --> QD
    WRK --> LLM
    MOD --> QD
    MOD --> FS
```

**Rules of the road**
- Only the Spring Boot app talks to databases and external services. The browser never does.
- If Qdrant, RabbitMQ or the LLM is down, ticket creation and agent work **keep working**. Only the AI features degrade.
- If Qdrant is wiped, it can be rebuilt from MySQL (`kb_chunks`, tickets).

---

## 3. Modules

Each module owns its tables, business rules and API. Packages live under `com.triagely.backend`.

| Module | Package | Owns (tables) | Responsibility |
|---|---|---|---|
| **common** | `common` | none | Error handling, tenant context, security config, utilities, shared base classes |
| **tenant** | `tenant` | `tenants`, `ticket_counters` | Company settings, ticket prefix, AI toggle |
| **auth** | `auth` | `refresh_tokens` | Register, login, JWT, refresh, logout |
| **user** | `user` | `users` | Team and customer accounts, roles |
| **ticket** | `ticket` | `tickets`, `ticket_comments`, `ticket_status_history`, `ticket_links`, `attachments` | Lifecycle, comments, assignment, attachments |
| **sla** | `sla` | `sla_policies` | Policies, due-date calculation, breach scheduler |
| **kb** | `kb` | `kb_articles`, `kb_chunks` | Articles, chunking, indexing, semantic search |
| **ai** | `ai` | `ai_triage_results`, `ai_feedback`, `ai_drafts`, `ai_draft_citations`, `duplicate_suggestions` | Triage, RAG drafts, duplicate detection, LLM client |
| **eval** | `eval` | none (reads `ai_*` tables) | Metrics and dashboard queries |
| **audit** | `audit` | `audit_log` | Append-only audit recording and search |
| **notification** | `notification` | none yet | Email on ticket updates (stretch) |

### Dependency direction

```mermaid
flowchart TD
    ticket --> sla
    ticket --> audit
    ticket --> user
    ai --> ticket
    ai --> kb
    ai --> audit
    kb --> audit
    eval --> ai
    auth --> user
    user --> tenant
    ticket --> tenant
    notification -. "listens to events" .-> ticket

    common["common (used by all)"]
```

### Boundary rules (the heart of "modular")
1. **A module never touches another module's repositories or entities.** It calls that module's **service interface** (for example `TicketService`). This is what keeps the monolith splittable.
2. **Dependencies point one way** (arrows above), no cycles. If `ticket` needs to react to something in `ai`, `ai` publishes an event instead.
3. **Cross-module reactions use Spring application events** (for example `TicketCreatedEvent`), not direct calls, wherever the caller shouldn't wait for the result.
4. **Cross-module database reads** go through the owning module's service. The one exception: `eval` runs read-only aggregate queries on `ai_*` tables for the dashboard, because routing aggregates through services would be wasteful.
5. We will add an **ArchUnit** test in Week 11 that fails the build if a rule is broken.

> Spring Modulith can enforce this too, but its compatibility with Spring Boot 4.x must be checked first. ArchUnit has no such dependency.

### Layout inside each module

```
com.triagely.backend.ticket
├── web          controllers + request/response DTOs
├── service      business logic, transactions (public interface lives here)
├── domain       JPA entities, enums, domain rules
├── repository   Spring Data repositories (package-private where possible)
└── event        events this module publishes
```

Controllers call services, and services call repositories. Controllers never call repositories, and entities are never returned from controllers (DTOs only).

---

## 4. Request handling pipeline

Every authenticated request follows the same path:

```mermaid
sequenceDiagram
    participant B as Browser
    participant F as JwtAuthenticationFilter
    participant T as TenantContext
    participant C as Controller
    participant S as Service
    participant R as Repository
    participant D as MySQL

    B->>F: GET /api/v1/tickets (Authorization: Bearer JWT)
    F->>F: verify signature and expiry
    F->>T: set tenantId, userId, role (from token claims)
    F->>C: request continues
    C->>C: @PreAuthorize role check, @Valid input check
    C->>S: listTickets(filters)
    S->>R: query WHERE tenant_id = :currentTenant ...
    R->>D: SQL
    D-->>R: rows
    S-->>C: DTOs
    C-->>B: 200 JSON
    Note over F,T: Context is cleared after the request finishes
```

**Tenant safety has three layers:**
1. The tenant id comes **only from the verified JWT**, never from request parameters.
2. Every repository method filters on `tenant_id` (checked by tests).
3. The database enforces tenant-safe foreign keys on ticket tables (see er-diagram.md, D9).

**Role rules:** URL-level rules in `SecurityConfig` for the coarse cases (`/api/v1/admin/**`), and `@PreAuthorize` on service methods for fine rules ("customers see only their own tickets").

---

## 5. Asynchronous flows

### 5.1 Why async?
An LLM call takes seconds and can fail. If ticket creation waited for it, one slow API would freeze every customer. So: **save first, respond immediately, process in the background.**

### 5.2 RabbitMQ topology

| Exchange | Routing key | Queue | Consumer | Dead-letter queue |
|---|---|---|---|---|
| `triagely.ai` (direct) | `triage` | `ai.triage` | Triage worker | `ai.triage.dlq` |
| `triagely.ai` | `draft` | `ai.draft` | RAG draft worker | `ai.draft.dlq` |
| `triagely.ai` | `duplicate` | `ai.duplicate` | Duplicate worker | `ai.duplicate.dlq` |
| `triagely.kb` (direct) | `index` | `kb.index` | Indexing worker | `kb.index.dlq` |

Each queue retries with backoff (for example 3 attempts: 5 s, 30 s, 2 min), then moves the message to its dead-letter queue. Consumers are **idempotent**: processing the same message twice must not create duplicate results (checked via status columns such as `ai_triage_results.status`).

### 5.3 Flow: ticket creation with AI triage

```mermaid
sequenceDiagram
    participant C as Customer (browser)
    participant API as Ticket module
    participant DB as MySQL
    participant MQ as RabbitMQ
    participant W as Triage worker
    participant LLM as LLM provider
    participant A as Agent (browser)

    C->>API: POST /tickets
    API->>DB: insert ticket (status NEW) + history + audit
    API-->>C: 201 Created (immediately)
    API->>MQ: publish triage job (after commit)
    MQ->>W: deliver job
    W->>DB: insert ai_triage_results (PENDING)
    W->>LLM: classify subject + description
    alt success
        LLM-->>W: category, priority, sentiment, confidence
        W->>DB: save results (COMPLETED)
    else failure
        W->>MQ: retry with backoff, then DLQ
        W->>DB: mark FAILED after last attempt
    end
    A->>API: GET /tickets/{id}/triage
    API-->>A: suggestions with confidence, or "pending"
```

**"After commit"** matters: publish the job only once the ticket is committed, otherwise the worker might look for a ticket that doesn't exist yet. MVP approach: Spring's `@TransactionalEventListener(phase = AFTER_COMMIT)` publishes to RabbitMQ. Known gap: if the app crashes between commit and publish, the job is lost. The **outbox pattern** closes that gap and is a candidate ADR (session 1.6).

### 5.4 Flow: RAG draft reply

```mermaid
sequenceDiagram
    participant A as Agent
    participant API as AI module
    participant MQ as RabbitMQ
    participant W as Draft worker
    participant E as Embedding provider
    participant Q as Qdrant
    participant DB as MySQL
    participant LLM as LLM provider

    A->>API: POST /tickets/{id}/drafts
    API->>DB: insert ai_drafts (GENERATING)
    API-->>A: 202 Accepted + draftId
    API->>MQ: publish draft job
    MQ->>W: deliver
    W->>E: embed ticket conversation
    W->>Q: search top-k chunks WHERE tenant_id = X
    alt best score below threshold
        W->>DB: status NO_ANSWER
    else relevant chunks found
        W->>DB: load chunk text
        W->>LLM: prompt with ticket + chunks, require citations
        LLM-->>W: draft + cited chunk ids
        W->>W: validate every citation belongs to retrieved chunks
        W->>DB: save draft + citations (READY)
    end
    A->>API: GET /tickets/{id}/drafts/{draftId} (poll)
    API-->>A: status, text, citations
```

The frontend **polls** the draft endpoint every couple of seconds (simple, reliable). Server-Sent Events is a possible later upgrade.

### 5.5 Flow: knowledge-base indexing
Publish or edit an article → `kb.index` job → delete old chunks for that article (MySQL + Qdrant) → chunk → embed → insert `kb_chunks` rows → upsert vectors into Qdrant with payload `{tenant_id, article_id, chunk_id}`. Unpublish or archive → delete chunks and vectors.

### 5.6 Schedulers (inside the app)
| Job | Frequency | Purpose |
|---|---|---|
| SLA scan | every minute | Marks tickets AT_RISK / BREACHED, writes audit entries |
| Refresh-token cleanup | daily | Deletes expired tokens |
| Stuck-job sweeper | every 5 minutes | Marks `GENERATING`/`PENDING` AI rows older than a limit as `FAILED` |

Schedulers must be **idempotent** (running twice never double-counts), which also prepares us for running two app instances later.

---

## 6. Data stores

| Store | Holds | Notes |
|---|---|---|
| **MySQL** | All business data | Source of truth. Flyway owns the schema. |
| **Qdrant** | Vectors for KB chunks and for tickets (duplicate detection) | Payload always includes `tenant_id`. **Every search applies a tenant filter.** One shared collection per vector type with a payload index on `tenant_id` (becomes an ADR). |
| **Redis** | Login rate limits, cached SLA policies and tenant settings, per-tenant AI rate limits | Everything in Redis can be lost without harm. |
| **Disk** | Attachments | Stored under a random UUID filename, outside the web root. Swappable for object storage later behind a `FileStorage` interface. |

---

## 7. Cross-cutting concerns

| Concern | Approach |
|---|---|
| **Authentication** | JWT access token (short, about 15 min) + refresh token (longer, about 7 days, stored hashed, rotated on use). |
| **Authorisation** | Roles ADMIN, AGENT, CUSTOMER with `@PreAuthorize`. Customer access is limited to own tickets. Unauthorised access to another tenant's or customer's resource returns **404**, not 403 (don't leak existence). |
| **Validation** | Bean Validation (`@Valid`) on DTOs. Business-rule violations are explicit exceptions. |
| **Error format** | RFC 7807 `ProblemDetail` for every error: `type`, `title`, `status`, `detail`, plus `errors[]` for field problems. |
| **Transactions** | At the service layer. AI/LLM/network calls **never** run inside a database transaction. |
| **Concurrency** | Optimistic locking on `tickets` (`@Version`, 409 on conflict). Ticket numbers use a row lock on `ticket_counters`. |
| **Logging** | Structured logs with `requestId`, `tenantId`, `userId` in the MDC. No passwords, tokens or full ticket bodies in logs. |
| **Configuration** | Environment variables for secrets (`DB_PASSWORD`, `JWT_SECRET`, `LLM_API_KEY`). Nothing secret is committed. |
| **AI safety** | AI output is a suggestion. Citations are validated server-side. Out-of-knowledge questions return NO_ANSWER. Prompts and model versions are stored with results. |
| **LLM access** | Behind an `LlmClient` / `EmbeddingClient` interface with a **mock implementation** for tests and demos (decision on Spring AI vs custom client in session 6.5). |
| **Testing** | Unit tests for rules, `@DataJpaTest` and Testcontainers for repositories, MockMvc/RestAssured for APIs, dedicated tenant-isolation tests. |
| **API docs** | OpenAPI/Swagger UI generated from controllers (Week 11). |

---

## 8. Frontend architecture (Angular)

```
src/app
├── core        auth service, interceptors, guards, API client, error handling
├── shared      reusable components (status badge, SLA badge, pagination, confirm dialog)
├── features
│   ├── auth        login, register
│   ├── customer    my tickets, create ticket, ticket detail
│   ├── agent       queue, ticket workspace (triage chips, draft panel, duplicates banner)
│   └── admin       users, SLA policies, knowledge base, audit log, AI dashboard
└── app.routes.ts   lazy-loaded routes per feature, guarded by role
```

- **HTTP interceptor** adds the access token, and on a 401 calls refresh once, then retries or redirects to login.
- **Route guards** hide screens by role (UX only; the real security is in the backend).
- The **access token is kept in memory only** (not localStorage). The **refresh token lives in an HttpOnly cookie** that JavaScript cannot read, so an XSS bug cannot steal it. On startup the app calls `/auth/refresh` to restore the session. Recorded in ADR-0002.

---

## 9. Deployment view (local and demo)

```mermaid
flowchart TB
    subgraph Compose["docker compose"]
        MYSQLC[("mysql:8")]
        REDISC[("redis")]
        RMQC{{"rabbitmq (management UI)"}}
        QDC[("qdrant")]
        APPC["triagely-backend (Spring Boot)"]
        WEBC["triagely-frontend (nginx serving Angular build)"]
    end
    WEBC --> APPC
    APPC --> MYSQLC
    APPC --> REDISC
    APPC --> RMQC
    APPC --> QDC
```

During development, the backend and Angular run from the IDE (ports 8080 and 4200) while infrastructure containers run in Docker. Local MySQL (already installed) can be used until Week 6, when we move it into Compose for a one-command setup.

---

## 10. Decisions to record as ADRs (session 1.6)

| ADR | Decision | Main alternatives |
|---|---|---|
| 0001 | Shared schema multi-tenancy with `tenant_id` | Schema per tenant, database per tenant |
| 0002 | JWT access + rotating refresh tokens | Server sessions |
| 0003 | RabbitMQ async AI with retries and DLQ (+ outbox as a follow-up) | Synchronous calls, Spring `@Async` only |
| 0004 | Qdrant as the vector store | pgvector or MySQL-only similarity, Elasticsearch |

Further candidates: modular monolith over microservices (already argued in Section 1), LLM access layer (session 6.5).
