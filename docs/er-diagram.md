# Triagely: ER Diagram and Schema Design

| | |
|---|---|
| **Status** | Draft v1 (Week 1, Session 1.4) |
| **Based on** | product-brief.md, user-stories.md |
| **Database** | MySQL 8.0 (InnoDB, utf8mb4), schema owned by Flyway |
| **Next** | Architecture + API list (1.5). Real migrations are written in Week 2 (`V1__init.sql`) and later weeks. |

---

## 1. Decisions made

| # | Decision | Reason |
|---|---|---|
| D1 | **Shared database, shared schema, `tenant_id` on every tenant-owned table** | Simplest to build, test and deploy. Cost: every query must be tenant-scoped (enforced in code, session 2.5, and tested, session 11.1). Becomes ADR-0001. |
| D2 | **Categories, priorities, statuses, sentiments are fixed lists**, stored as `VARCHAR` and validated by Java enums | Lists are fixed in the MVP, so lookup tables add joins with no benefit. |
| D3 | **Ticket number is a per-tenant sequence** (`ACME-1042`): `tenants.ticket_prefix` plus `tickets.ticket_number` | Looks professional and customers can quote it. Numbers come from `ticket_counters`, incremented in the same transaction as the ticket insert. |
| D4 | **Agents can see every ticket in their tenant** | Simple rule. Team queues are out of scope. |
| D5 | **One tenant and one role per user** (`users.role`) | Matches the stories. A user in several tenants is out of scope. |
| D6 | **Internal primary keys are `BIGINT` auto-increment.** The public identifier is the ticket number. | Fast joins and small indexes. Authorisation checks, not hidden IDs, protect data. |
| D7 | **All timestamps are UTC, `DATETIME(6)`** | Avoids time-zone bugs. The frontend converts to local time. |
| D8 | **MySQL is the source of truth. Qdrant stores only vectors** (keyed by `kb_chunks.qdrant_point_id` and by ticket id) | Vectors can always be rebuilt from MySQL. No ticket-embedding table is needed. |
| D9 | **Tenant-safe foreign keys on ticket tables** (see 2.1) | The database itself refuses a cross-tenant link, as a safety net behind the service checks. |
| D10 | **AI history survives re-indexing**: citations store a snapshot of the quoted text | Old drafts must stay explainable after an article is edited or re-chunked. |
| D11 | **Soft state, not hard deletes** for users and articles (`active`, `status = ARCHIVED`) | History (audit, citations, tickets) must never point to a vanished row. |
| D12 | **Audit log is append-only** and has no foreign keys on its target | It must outlive and describe any entity, including deleted ones. |

---

## 2. Design patterns used

### 2.1 Tenant-safe foreign keys
A normal foreign key only proves the target row exists. It does not prove the target belongs to the same tenant. To close that gap:

1. Give the parent a unique key on `(id, tenant_id)`.
2. Make the child reference both columns.

```sql
-- users
UNIQUE KEY uq_users_id_tenant (id, tenant_id)

-- tickets
CONSTRAINT fk_tickets_assignee
  FOREIGN KEY (assignee_id, tenant_id) REFERENCES users (id, tenant_id)
```

Now assigning a ticket to a user from another tenant fails **in the database**, even if a bug slips through the Java code. This is the schema-level counterpart of US-TKT-05 and US-AUTH-06. The same pattern is applied to every table that hangs off a ticket (comments, history, attachments).

### 2.2 Enum columns
Stored as `VARCHAR` with a `CHECK` where practical. This keeps migrations simple (adding a value needs no `ALTER` of an enum type) and the Java enum remains the authority.

### 2.3 Optimistic locking
`tickets.version` is a counter that JPA (`@Version`) increments on every update. If two agents save the same ticket at once, the second one fails instead of silently overwriting the first.

---

## 3. ER diagram

Only keys and the most important columns are shown here. Full column definitions are in Section 4.

```mermaid
erDiagram
    tenants ||--o{ users : "has"
    tenants ||--o{ tickets : "owns"
    tenants ||--|| ticket_counters : "numbers tickets with"
    tenants ||--o{ sla_policies : "defines"
    tenants ||--o{ kb_articles : "owns"
    tenants ||--o{ audit_log : "records"

    users ||--o{ refresh_tokens : "holds"
    users ||--o{ tickets : "raises (customer)"
    users |o--o{ tickets : "assigned to (assignee)"
    users ||--o{ ticket_comments : "writes"

    tickets ||--o{ ticket_comments : "has"
    tickets ||--o{ ticket_status_history : "tracks"
    tickets ||--o{ attachments : "has"
    tickets ||--o{ ai_triage_results : "triaged by"
    tickets ||--o{ ai_drafts : "gets"
    tickets ||--o{ duplicate_suggestions : "flagged in"
    tickets ||--o{ ticket_links : "duplicate or main in"

    ticket_comments |o--o{ attachments : "may carry"
    ai_triage_results ||--o{ ai_feedback : "judged by"
    ai_drafts |o--o| ticket_comments : "sent as"

    kb_articles ||--o{ kb_chunks : "split into"
    kb_articles ||--o{ ai_draft_citations : "cited in"
    kb_chunks |o--o{ ai_draft_citations : "quoted in"
    ai_drafts ||--o{ ai_draft_citations : "cites"

    tenants {
        bigint id PK
        varchar slug UK
        varchar ticket_prefix UK
        varchar name
        boolean ai_triage_enabled
    }
    users {
        bigint id PK
        bigint tenant_id FK
        varchar email
        varchar role
        boolean active
    }
    refresh_tokens {
        bigint id PK
        bigint user_id FK
        char token_hash UK
        datetime expires_at
        datetime revoked_at
    }
    ticket_counters {
        bigint tenant_id PK
        bigint last_number
    }
    tickets {
        bigint id PK
        bigint tenant_id FK
        bigint ticket_number
        varchar subject
        varchar status
        varchar priority
        varchar category
        bigint customer_id FK
        bigint assignee_id FK
        datetime resolution_due_at
        varchar sla_status
        int version
    }
    ticket_comments {
        bigint id PK
        bigint tenant_id FK
        bigint ticket_id FK
        bigint author_id FK
        varchar visibility
        text body
    }
    ticket_status_history {
        bigint id PK
        bigint ticket_id FK
        varchar from_status
        varchar to_status
        bigint changed_by FK
    }
    ticket_links {
        bigint id PK
        bigint duplicate_ticket_id FK
        bigint main_ticket_id FK
    }
    attachments {
        bigint id PK
        bigint ticket_id FK
        bigint comment_id FK
        varchar stored_filename
        bigint size_bytes
    }
    sla_policies {
        bigint id PK
        bigint tenant_id FK
        varchar priority
        int first_response_minutes
        int resolution_minutes
    }
    ai_triage_results {
        bigint id PK
        bigint ticket_id FK
        varchar status
        varchar suggested_category
        varchar suggested_priority
        varchar suggested_sentiment
    }
    ai_feedback {
        bigint id PK
        bigint triage_result_id FK
        varchar field_name
        varchar suggested_value
        varchar final_value
        boolean accepted
    }
    kb_articles {
        bigint id PK
        bigint tenant_id FK
        varchar title
        varchar status
        int version
    }
    kb_chunks {
        bigint id PK
        bigint article_id FK
        int chunk_index
        text content
        char qdrant_point_id UK
    }
    ai_drafts {
        bigint id PK
        bigint ticket_id FK
        varchar status
        text draft_text
        text final_text
        bigint sent_comment_id FK
    }
    ai_draft_citations {
        bigint id PK
        bigint draft_id FK
        bigint article_id FK
        bigint chunk_id FK
        text snippet
        decimal relevance_score
    }
    duplicate_suggestions {
        bigint id PK
        bigint ticket_id FK
        bigint candidate_ticket_id FK
        decimal similarity_score
        varchar status
    }
    audit_log {
        bigint id PK
        bigint tenant_id FK
        varchar actor_type
        bigint actor_id
        varchar action
        varchar entity_type
        bigint entity_id
        json old_value
        json new_value
    }
```

---

## 4. Table definitions

Conventions: `NN` = NOT NULL, `UK` = unique, `FK` = foreign key. Every table also has `created_at DATETIME(6) NN`. Tables marked **(U)** also have `updated_at DATETIME(6) NN`.

### 4.1 Tenancy and auth

#### `tenants` (U)
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| slug | VARCHAR(50) NN UK | Used in portal URLs: `/c/acme` |
| name | VARCHAR(150) NN | |
| ticket_prefix | VARCHAR(10) NN UK | `ACME`, used in `ACME-1042` |
| ai_triage_enabled | BOOLEAN NN default true | US-TRI-05 |
| status | VARCHAR(20) NN default 'ACTIVE' | `ACTIVE`, `SUSPENDED` |

#### `users` (U)
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN FK → tenants | |
| email | VARCHAR(255) NN | Stored lower-case |
| password_hash | VARCHAR(100) NN | BCrypt, never the plain password |
| full_name | VARCHAR(120) NN | |
| role | VARCHAR(20) NN | `ADMIN`, `AGENT`, `CUSTOMER` |
| active | BOOLEAN NN default true | US-ADM-03 |
| failed_login_count | INT NN default 0 | US-AUTH-02 |
| locked_until | DATETIME(6) NULL | Temporary block |
| last_login_at | DATETIME(6) NULL | |

Constraints: `UNIQUE (tenant_id, email)`, `UNIQUE (id, tenant_id)` (for tenant-safe FKs).
Indexes: `(tenant_id, role, active)` for listing agents.

#### `refresh_tokens`
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| user_id | BIGINT NN FK → users | |
| token_hash | CHAR(64) NN UK | SHA-256 of the token. The raw token is never stored. |
| expires_at | DATETIME(6) NN | |
| revoked_at | DATETIME(6) NULL | Set on logout, rotation or deactivation |
| replaced_by_id | BIGINT NULL FK → refresh_tokens | Rotation chain, to detect token reuse |

Indexes: `(user_id)`, `(expires_at)` for cleanup jobs.

### 4.2 Tickets

#### `ticket_counters`
| Column | Type | Notes |
|---|---|---|
| tenant_id | BIGINT PK FK → tenants | One row per tenant |
| last_number | BIGINT NN default 0 | Incremented inside the ticket-create transaction (row lock prevents duplicate numbers) |

#### `tickets` (U)
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN FK → tenants | |
| ticket_number | BIGINT NN | Display: `{prefix}-{number}` |
| subject | VARCHAR(150) NN | US-TKT-01 |
| description | TEXT NN | |
| status | VARCHAR(20) NN default 'NEW' | `NEW`, `OPEN`, `PENDING_CUSTOMER`, `RESOLVED`, `CLOSED` |
| priority | VARCHAR(10) NN default 'MEDIUM' | `LOW`, `MEDIUM`, `HIGH`, `URGENT` |
| category | VARCHAR(20) NULL | `BILLING`, `TECHNICAL`, `ACCOUNT`, `GENERAL`. NULL until set by agent or AI |
| sentiment | VARCHAR(10) NULL | `POSITIVE`, `NEUTRAL`, `NEGATIVE` |
| customer_id | BIGINT NN | Tenant-safe FK → users |
| assignee_id | BIGINT NULL | Tenant-safe FK → users |
| first_response_due_at | DATETIME(6) NULL | |
| first_responded_at | DATETIME(6) NULL | Stops the first-response timer |
| resolution_due_at | DATETIME(6) NULL | Extended while paused |
| resolved_at | DATETIME(6) NULL | |
| closed_at | DATETIME(6) NULL | |
| sla_paused_at | DATETIME(6) NULL | Set when entering `PENDING_CUSTOMER` |
| sla_status | VARCHAR(10) NN default 'ON_TRACK' | `ON_TRACK`, `AT_RISK`, `BREACHED`, `MET` |
| version | INT NN default 0 | Optimistic locking |

Constraints: `UNIQUE (tenant_id, ticket_number)`, `UNIQUE (id, tenant_id)`, `CHECK (status IN (...))`, `CHECK (priority IN (...))`.

Indexes (each tied to a real query):
| Index | Speeds up |
|---|---|
| `(tenant_id, status, priority, created_at)` | Agent queue with filters (US-TKT-04) |
| `(tenant_id, customer_id, created_at)` | "My Tickets" (US-TKT-02) |
| `(tenant_id, assignee_id, status)` | "Assigned to me" |
| `(sla_status, resolution_due_at)` | SLA scheduler scan across tenants (US-SLA-04) |
| `(tenant_id, created_at)` | Recent tickets for duplicate candidates |

#### `ticket_comments`
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN | |
| ticket_id | BIGINT NN | Tenant-safe FK → tickets |
| author_id | BIGINT NULL | Tenant-safe FK → users. NULL for system messages |
| visibility | VARCHAR(10) NN default 'PUBLIC' | `PUBLIC`, `INTERNAL` (US-COM-02) |
| body | TEXT NN | |

Indexes: `(ticket_id, created_at)` for the conversation thread.

#### `ticket_status_history`
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN | |
| ticket_id | BIGINT NN | Tenant-safe FK → tickets |
| from_status | VARCHAR(20) NULL | NULL for the first entry |
| to_status | VARCHAR(20) NN | |
| changed_by | BIGINT NULL | NULL = system |

Indexes: `(ticket_id, created_at)`. Serves the customer-visible history (US-TKT-02). The audit log keeps the full detail.

#### `ticket_links`
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN | |
| duplicate_ticket_id | BIGINT NN | Tenant-safe FK → tickets |
| main_ticket_id | BIGINT NN | Tenant-safe FK → tickets |
| linked_by | BIGINT NN | FK → users |

Constraints: `UNIQUE (duplicate_ticket_id)` (a ticket is a duplicate of at most one main ticket), `CHECK (duplicate_ticket_id <> main_ticket_id)`.

#### `attachments`
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN | |
| ticket_id | BIGINT NN | Tenant-safe FK → tickets |
| comment_id | BIGINT NULL | FK → ticket_comments |
| uploaded_by | BIGINT NN | FK → users |
| original_filename | VARCHAR(255) NN | Shown to users, never used as a path |
| stored_filename | VARCHAR(100) NN UK | Random UUID on disk, prevents path tricks and name clashes |
| content_type | VARCHAR(100) NN | |
| size_bytes | BIGINT NN | |

Indexes: `(ticket_id)`.

### 4.3 SLA

#### `sla_policies` (U)
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN FK → tenants | |
| priority | VARCHAR(10) NN | |
| first_response_minutes | INT NN | |
| resolution_minutes | INT NN | |

Constraints: `UNIQUE (tenant_id, priority)`. Default rows are seeded when a tenant is created.

### 4.4 AI triage and evaluation

#### `ai_triage_results`
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN | |
| ticket_id | BIGINT NN | Tenant-safe FK → tickets |
| status | VARCHAR(15) NN | `PENDING`, `COMPLETED`, `FAILED` |
| suggested_category | VARCHAR(20) NULL | |
| suggested_priority | VARCHAR(10) NULL | |
| suggested_sentiment | VARCHAR(10) NULL | |
| category_confidence | DECIMAL(4,3) NULL | 0.000 to 1.000 |
| priority_confidence | DECIMAL(4,3) NULL | |
| sentiment_confidence | DECIMAL(4,3) NULL | |
| model_name | VARCHAR(60) NULL | Which model produced it |
| prompt_version | VARCHAR(20) NULL | Needed to compare prompt versions fairly |
| latency_ms | INT NULL | |
| error_message | VARCHAR(500) NULL | |

Multiple rows per ticket are allowed (re-triage). The latest `COMPLETED` row is the current one.
Indexes: `(ticket_id, created_at)`, `(tenant_id, status)`.

#### `ai_feedback`
One row per field the agent decides on. This table **is** the raw data for triage accuracy metrics.
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN | |
| triage_result_id | BIGINT NN FK → ai_triage_results | |
| field_name | VARCHAR(15) NN | `CATEGORY`, `PRIORITY`, `SENTIMENT` |
| suggested_value | VARCHAR(20) NN | |
| final_value | VARCHAR(20) NN | |
| accepted | BOOLEAN NN | `suggested_value = final_value` |
| decided_by | BIGINT NN FK → users | |

Indexes: `(tenant_id, field_name, created_at)` for dashboard aggregation.

### 4.5 Knowledge base and RAG

#### `kb_articles` (U)
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN FK → tenants | |
| title | VARCHAR(200) NN | |
| body | MEDIUMTEXT NN | Markdown or plain text |
| status | VARCHAR(10) NN default 'DRAFT' | `DRAFT`, `PUBLISHED`, `ARCHIVED` |
| version | INT NN default 1 | Incremented on each edit; triggers re-indexing |
| published_at | DATETIME(6) NULL | |
| created_by | BIGINT NN FK → users | |
| updated_by | BIGINT NN FK → users | |

Indexes: `(tenant_id, status)`.

#### `kb_chunks`
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN | Also stored as Qdrant payload for filtering |
| article_id | BIGINT NN FK → kb_articles (ON DELETE CASCADE) | |
| article_version | INT NN | Which version this chunk came from |
| chunk_index | INT NN | Position in the article |
| content | TEXT NN | The exact text that was embedded |
| token_count | INT NULL | |
| content_hash | CHAR(64) NN | Skip re-embedding unchanged chunks |
| qdrant_point_id | CHAR(36) NN UK | UUID of the vector in Qdrant |

Constraints: `UNIQUE (article_id, chunk_index)`.

#### `ai_drafts`
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN | |
| ticket_id | BIGINT NN | Tenant-safe FK → tickets |
| requested_by | BIGINT NN FK → users | |
| status | VARCHAR(15) NN | `GENERATING`, `READY`, `NO_ANSWER`, `FAILED`, `SENT`, `DISCARDED` |
| draft_text | TEXT NULL | What the AI wrote |
| final_text | TEXT NULL | What the agent actually sent |
| edit_ratio | DECIMAL(5,4) NULL | 0 = sent unchanged, 1 = fully rewritten. Powers acceptance and edit rate |
| top_relevance_score | DECIMAL(5,4) NULL | Best retrieval score (explains `NO_ANSWER`) |
| model_name | VARCHAR(60) NULL | |
| prompt_version | VARCHAR(20) NULL | |
| sent_comment_id | BIGINT NULL FK → ticket_comments | The public reply created from this draft |
| completed_at | DATETIME(6) NULL | |
| sent_at | DATETIME(6) NULL | |

Indexes: `(ticket_id, created_at)`, `(tenant_id, status, created_at)`.

#### `ai_draft_citations`
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN | |
| draft_id | BIGINT NN FK → ai_drafts (ON DELETE CASCADE) | |
| article_id | BIGINT NN FK → kb_articles | Articles are archived, not deleted (D11) |
| chunk_id | BIGINT NULL FK → kb_chunks (ON DELETE SET NULL) | Becomes NULL if the article is re-chunked |
| snippet | TEXT NN | **Snapshot** of the quoted text (D10) |
| relevance_score | DECIMAL(5,4) NN | |
| position | INT NN | Order shown in the draft |

### 4.6 Duplicates

#### `duplicate_suggestions`
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN | |
| ticket_id | BIGINT NN | Tenant-safe FK → tickets (the new ticket) |
| candidate_ticket_id | BIGINT NN | Tenant-safe FK → tickets (the possible original) |
| similarity_score | DECIMAL(5,4) NN | |
| status | VARCHAR(10) NN default 'SUGGESTED' | `SUGGESTED`, `LINKED`, `DISMISSED` |
| decided_by | BIGINT NULL FK → users | |
| decided_at | DATETIME(6) NULL | |

Constraints: `UNIQUE (ticket_id, candidate_ticket_id)`.
Precision metric = `LINKED / (LINKED + DISMISSED)`.

### 4.7 Audit

#### `audit_log` (append-only, no `updated_at`)
| Column | Type | Notes |
|---|---|---|
| id | BIGINT PK AI | |
| tenant_id | BIGINT NN FK → tenants | |
| actor_type | VARCHAR(10) NN | `USER`, `SYSTEM`, `AI` |
| actor_id | BIGINT NULL | User id. No FK, so the log survives user changes |
| action | VARCHAR(60) NN | `TICKET_STATUS_CHANGED`, `TICKET_ASSIGNED`, `USER_ROLE_CHANGED`, ... |
| entity_type | VARCHAR(30) NN | `TICKET`, `USER`, `KB_ARTICLE`, ... |
| entity_id | BIGINT NULL | No FK (it can point at any table) |
| old_value | JSON NULL | |
| new_value | JSON NULL | |
| request_id | VARCHAR(40) NULL | Ties an entry to one HTTP request in the logs |

Indexes: `(tenant_id, created_at)`, `(tenant_id, entity_type, entity_id)`, `(tenant_id, actor_id, created_at)`. These match the filters in US-ADM-02.
Optional hardening: grant the application database user only `INSERT` and `SELECT` on this table.

---

## 5. Story coverage check

| Epic | Tables that support it |
|---|---|
| AUTH | `tenants`, `users`, `refresh_tokens` |
| TKT | `tickets`, `ticket_counters`, `ticket_status_history`, `ticket_links` |
| COM | `ticket_comments`, `attachments` |
| SLA | `sla_policies`, SLA columns on `tickets` |
| TRI | `ai_triage_results`, `tenants.ai_triage_enabled` |
| KB | `kb_articles`, `kb_chunks` (+ Qdrant) |
| RAG | `ai_drafts`, `ai_draft_citations` |
| DUP | `duplicate_suggestions`, `ticket_links` (+ Qdrant) |
| EVAL | `ai_feedback`, `ai_drafts.edit_ratio`, `duplicate_suggestions.status` |
| ADM | `audit_log`, `users.active` |
| NOT | None needed yet (add `notification_outbox` if built) |

## 6. Open items for later sessions

1. **Migration order** (Week 2 onward): `V1` tenants/users/refresh_tokens, `V2` tickets and children, `V3` SLA, `V4` AI triage/feedback, `V5` KB, `V6` drafts/citations/duplicates, `V7` audit. Audit may move earlier (Week 4).
2. **Full-text search** on tickets: not in the MVP. If added, use a MySQL `FULLTEXT` index on `subject, description`.
3. **Retention:** old audit and AI rows can grow fast. Archiving is out of scope for the MVP.
4. **Outbox pattern:** to guarantee "ticket saved means AI job queued", we may add an `outbox_events` table in Week 6. Decide in the async ADR.
