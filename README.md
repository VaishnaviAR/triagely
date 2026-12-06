# Triagely

Multi-tenant helpdesk with AI-assisted support: smart ticket triage, SLA tracking,
duplicate detection, and reply drafts grounded in a knowledge base with cited sources.

> **Status:** Week 1 of 12. Design is complete (product brief, user stories, schema,
> architecture, API, ADRs). Implementation of the core helpdesk starts in Week 2.
> Track progress on the [project board](https://github.com/users/VaishnaviAR/projects/1).

## What it will do

- **Core helpdesk:** tickets, public and internal comments, assignment, status lifecycle,
  attachments, audit trail, SLA timers with breach detection
- **AI triage:** suggests category, priority and sentiment with confidence; the agent accepts or overrides
- **RAG draft replies:** drafts from the company's knowledge base, with citations validated
  on the server; says "not enough information" instead of guessing
- **Duplicate detection:** suggests related tickets; the agent decides whether to link
- **Quality metrics:** triage accuracy, draft acceptance and edit rate, measured on a labelled dataset

## Key design decisions

- **Multi-tenancy:** shared schema with `tenant_id`; isolation enforced in layers
  (JWT tenant, filtered repositories, tenant-safe foreign keys, vector filter, prefixed cache keys)
- **Auth:** short-lived access JWT held in memory, rotating single-use refresh token in an
  `HttpOnly` cookie; reuse of an old token revokes the chain
- **Async AI:** ticket creation never waits for AI; jobs run through RabbitMQ with retries and a dead-letter queue
- **Vector search:** Qdrant stores vectors only; MySQL stays the source of truth, so the index can be rebuilt
- **Human in control:** AI never sends a reply on its own

## Tech stack

| Layer | Technology |
|---|---|
| Backend | Java 21, Spring Boot, Spring Security (JWT), Flyway |
| Data | MySQL 8, Redis, Qdrant |
| Messaging | RabbitMQ |
| Frontend | Angular |

Modular monolith, package `com.triagely.backend`.

## Documentation

| Doc | Purpose |
|---|---|
| [Product brief](docs/product-brief.md) | Problem, scope, success metrics |
| [User stories](docs/user-stories.md) | 47 stories with acceptance criteria |
| [ER diagram](docs/er-diagram.md) | Schema and tenant modelling |
| [Architecture](docs/architecture.md) | Modules and system design |
| [API list](docs/api-list.md) | REST endpoints, roles, errors |
| [ADRs](docs/adr/) | Tenancy, auth, async AI, vector store |
| [Roadmap](docs/roadmap.md) | 12-week plan |

## Running locally

Setup instructions arrive with Docker Compose (Week 6) and the one-command demo (Week 12).