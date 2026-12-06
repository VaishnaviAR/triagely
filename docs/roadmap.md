# Triagely: Master Roadmap (12 Weeks, One Session per Task)

Legend: ✅ done · ⬜ to do · 🧠 key concept you will learn · 📦 deliverable

---

## How every session works (build + learn together)

Each session follows the same six steps, so you always know *what* you wrote and *why*:

1. **Why:** the problem this task solves, in plain words.
2. **Concept:** a short explanation of the idea (with a small analogy or diagram if useful).
3. **Build:** we write the code in small steps. Before each chunk I explain what it does; you type or paste it yourself.
4. **Verify:** run it, test it, see it work (curl/Postman, DBeaver, browser, unit tests).
5. **Recap:** 3 to 5 questions to check you can explain it back, as you would in an interview.
6. **Commit:** a clear commit message, and a note of what to say about it in an interview.

**Rule:** if you can't explain a line, we stop and go through it before moving on.

### Paste this at the start of every new session

(New sessions do not remember earlier ones, so give the context each time.)

```
Project: Triagely, multi-tenant AI helpdesk (portfolio, Java Full Stack, 1-2 yrs exp).
You are my Senior Architect / Tech Lead / AI Engineer and my teacher.
Stack: Spring Boot 4.1.2, Java 21, Maven, MySQL 8 (Flyway), Spring Security + JWT,
RabbitMQ, Redis, Qdrant, Angular 22. Modular monolith, package com.triagely.backend.
Env: Windows 11, IntelliJ, VS Code, DBeaver. Repo: github.com/VaishnaviAR/triagely
Docs so far: docs/product-brief.md (and others as completed).
Today's task: <paste task name from roadmap.md>
Teach me as we build: explain why before code, keep steps small, quiz me at the end.
Attached: <relevant docs / current code files>
```

Tip: at the end of each session, ask me for a **"session summary"** (what we built, decisions made, what the next session needs). Save it in `docs/session-notes/` and attach it to the next session.

---

## WEEK 1: Design docs

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ✅ 1.1 | Environment + project skeleton | Spring Boot structure, Flyway, Actuator | Repo, `/actuator/health` UP |
| ✅ 1.2 | Product brief | Problem framing, MVP scope, success metrics | `docs/product-brief.md` |
| ⬜ 1.3 | User stories | Epics, INVEST stories, acceptance criteria (Given/When/Then) | `docs/user-stories.md` |
| ⬜ 1.4 | ER diagram + schema design | Normalisation, keys, indexes, multi-tenant modelling | `docs/er-diagram.md` (Mermaid) + table definitions |
| ⬜ 1.5 | Architecture diagram + API list | Modular monolith, module boundaries, REST design | `docs/architecture.md`, `docs/api-list.md` |
| ⬜ 1.6 | ADRs (3 to 4) | Recording decisions and trade-offs | `docs/adr/0001...0004` (tenancy, JWT, async AI, vector DB) |
| ⬜ 1.7 | GitHub issues + project board + README polish | Backlog management, milestones | Issues per week, board, README |

## WEEK 2: Foundation (database, entities, API basics)

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ⬜ 2.1 | Flyway V1: tenants, users, roles | Migrations, constraints, why Flyway owns the schema | `V1__init.sql`, app starts with `validate` |
| ⬜ 2.2 | JPA entities + repositories | Entity mapping, lazy vs eager, `open-in-view=false` | Entities + repository tests |
| ⬜ 2.3 | Layered structure + DTOs + MapStruct (or manual mappers) | Controller / service / repository, why DTOs | First CRUD endpoint (tenants/users) |
| ⬜ 2.4 | Validation + global exception handling + standard error format | `@Valid`, `@RestControllerAdvice`, ProblemDetail | Consistent error responses |
| ⬜ 2.5 | Tenant context (how every query becomes tenant-safe) | ThreadLocal context, filters, repository scoping | `TenantContext` + tests |
| ⬜ 2.6 | Angular foundation: structure, routing, layout, API service | Standalone components, services, environments | App shell + health-check page |

## WEEK 3: Authentication and authorization

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ⬜ 3.1 | Password hashing + registration/login endpoints | BCrypt, why never store plain passwords | `/auth/register`, `/auth/login` |
| ⬜ 3.2 | JWT access tokens + security filter chain | Stateless auth, claims, filter order | JWT filter, protected endpoints |
| ⬜ 3.3 | Refresh tokens (rotation, revoke, logout) | Token lifecycle, theft mitigation | `/auth/refresh`, `/auth/logout` |
| ⬜ 3.4 | Role-based access (Admin / Agent / Customer) | `@PreAuthorize`, method security | Role rules + security tests |
| ⬜ 3.5 | Angular auth: login page, interceptor, guards, token refresh | HTTP interceptors, route guards | Working login flow in the UI |

## WEEK 4: Ticket core

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ⬜ 4.1 | Ticket schema + create/get ticket API | Aggregate design, ownership checks | `V2` migration + endpoints |
| ⬜ 4.2 | Comments (public/internal) + assignment | Visibility rules per role | Comment and assign APIs |
| ⬜ 4.3 | Status lifecycle (state machine) | Valid transitions, domain rules in services | Transition validation + tests |
| ⬜ 4.4 | List with filters, sorting, pagination | Spring Data paging, Specifications, N+1 problem | `/tickets?status=...&page=...` |
| ⬜ 4.5 | Audit trail | Why audit logs, how to capture changes cleanly | `audit_log` table + recording service |
| ⬜ 4.6 | Angular: ticket list, detail, create form | Reactive forms, tables, state handling | Customer + agent ticket screens |

## WEEK 5: SLA, attachments, polish

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ⬜ 5.1 | SLA policies (per priority) + due-date calculation | Time handling, `Instant` vs local time | SLA tables + calculator |
| ⬜ 5.2 | SLA timers: pause/resume + breach detection scheduler | `@Scheduled`, idempotent jobs | At-risk / breached flags |
| ⬜ 5.3 | Attachments upload/download | Multipart, validation, safe file handling | Attachment APIs |
| ⬜ 5.4 | Angular: SLA badges, agent queue, attachments UI | Component reuse, UX for urgency | Agent workspace v1 |
| ⬜ 5.5 | Week 1 to 5 review: tests, cleanup, demo run | Test pyramid, refactoring | Tagged release `v0.1` (core helpdesk works) |

## WEEK 6: Infrastructure for async + AI groundwork

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ⬜ 6.1 | Docker Compose: MySQL, Redis, RabbitMQ (Qdrant added in 8.1) | Containers, volumes, networking | `docker-compose.yml` |
| ⬜ 6.2 | RabbitMQ basics in Spring: exchange, queue, producer, consumer | Messaging concepts, ack/nack | Test message end to end |
| ⬜ 6.3 | Retries, dead-letter queue, idempotent consumers | Failure handling in async systems | Retry + DLQ working |
| ⬜ 6.4 | Redis: caching + rate limiting | Cache-aside, TTL, token bucket | Cached lookups, rate-limited API |
| ⬜ 6.5 | Spring AI / LangChain4j compatibility check + `LlmClient` interface + mock provider | Ports and adapters, testing AI without paying | Decision note (ADR) + mock client |

## WEEK 7: AI triage + evaluation dataset

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ⬜ 7.1 | Build the labelled dataset (about 200 tickets) | Why evaluation data comes first | `docs/eval/dataset.csv` + notes |
| ⬜ 7.2 | Triage prompt design + structured JSON output | Prompt engineering, schema-constrained output | Prompt v1 + parser |
| ⬜ 7.3 | Triage job: publish on ticket create, consume, store suggestion | Async flow, never block ticket creation | End-to-end triage |
| ⬜ 7.4 | Accept/override flow + store human decision | Capturing feedback for metrics | `ai_suggestion` + decision tables |
| ⬜ 7.5 | Run baseline evaluation on triage | Accuracy, confusion matrix | First metrics report |
| ⬜ 7.6 | Angular: suggestion chips with confidence + override UI | Presenting AI output responsibly | Triage UI |

## WEEK 8: Knowledge base + vector search

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ⬜ 8.1 | Add Qdrant to Compose + Qdrant client basics | Vectors, embeddings, similarity, collections | Qdrant running, test insert/search |
| ⬜ 8.2 | KB article CRUD (schema + APIs + UI) | Content management, versioning basics | Article management |
| ⬜ 8.3 | Chunking strategy | Chunk size and overlap trade-offs | Chunker + unit tests |
| ⬜ 8.4 | Embedding + indexing pipeline (async) | Batch embedding, re-indexing, MySQL as source of truth | Articles searchable |
| ⬜ 8.5 | Tenant-filtered semantic search endpoint | Metadata filters, isolation in vector DBs | `/kb/search` + isolation test |

## WEEK 9: RAG draft replies with citations

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ⬜ 9.1 | Retrieval step: query building, top-k, score threshold | Why retrieval quality decides answer quality | Retriever service |
| ⬜ 9.2 | Generation prompt with grounded answer + citation format | Grounding, hallucination control | Draft generator |
| ⬜ 9.3 | Server-side citation validation + "not enough information" path | Never trusting model output blindly | Validator + negative tests |
| ⬜ 9.4 | Draft API (async or on-demand) + store drafts | Latency design, storing prompts and versions | Draft endpoints |
| ⬜ 9.5 | Angular: draft panel, citations, edit then send | Human-in-the-loop UX | Agent draft workflow |
| ⬜ 9.6 | RAG evaluation: groundedness, citation validity, no-answer set | Evaluating generative output | RAG metrics report |

## WEEK 10: Duplicate detection + metrics dashboard

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ⬜ 10.1 | Ticket embeddings + similarity search for duplicates | Threshold tuning, precision vs recall | Duplicate candidates API |
| ⬜ 10.2 | Link/merge suggestions + UI | Suggest, don't auto-merge | Duplicate banner + link action |
| ⬜ 10.3 | Metrics aggregation (accuracy, acceptance, edit rate) | SQL aggregation, scheduled rollups | Metrics service |
| ⬜ 10.4 | Admin dashboard (charts) | Data visualisation in Angular | Admin AI-quality dashboard |

## WEEK 11: Quality, security, hardening

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ⬜ 11.1 | Tenant isolation test suite (MySQL + Qdrant + cache) | Security testing mindset | Automated isolation tests |
| ⬜ 11.2 | Integration tests with Testcontainers | Realistic tests, flaky-test avoidance | Green integration suite |
| ⬜ 11.3 | CI with GitHub Actions | Pipelines, caching, fail-fast | CI badge on README |
| ⬜ 11.4 | Security review (OWASP basics, secrets, logging PII, CORS, headers) | Practical hardening | Checklist + fixes |
| ⬜ 11.5 | OpenAPI/Swagger docs + observability basics (metrics, structured logs) | Documenting and monitoring APIs | Swagger UI, health/metrics |

## WEEK 12: Ship and present

| Session | Task | 🧠 You will learn | 📦 Deliverable |
|---|---|---|---|
| ⬜ 12.1 | Seed/demo data + one-command local run | Reproducible setup | `docker compose up` + seed script |
| ⬜ 12.2 | Deployment (free-tier option) | Env config, secrets, build artefacts | Live demo URL (or documented local demo) |
| ⬜ 12.3 | README, architecture write-up, demo video (3 to 5 min) | Communicating your work | Polished repo + video |
| ⬜ 12.4 | Interview prep: explain every design decision | Turning the project into stories | Q&A sheet (STAR + technical deep dives) |
| ⬜ 12.5 | Resume bullets + LinkedIn/GitHub profile | Positioning | Final bullets |

---

## Milestones

| Milestone | After | What works |
|---|---|---|
| **M1: Designed** | Week 1 | All docs, issues, ADRs |
| **M2: Secure core** | Week 3 | Login, roles, tenant-safe API |
| **M3: Working helpdesk** | Week 5 | Tickets, SLA, attachments, UI (`v0.1`) |
| **M4: AI triage** | Week 7 | Async triage with measured accuracy |
| **M5: RAG** | Week 9 | Cited draft replies with metrics |
| **M6: Complete MVP** | Week 10 | Duplicates + dashboard |
| **M7: Production-ready** | Week 12 | Tested, CI, deployed, documented |

## Flex rules

- If a week runs over, drop "should have" items first (see product brief Section 3.4), never the tests or the evaluation work.
- If a session is too big, split it. If it finishes early, start the next one.
- Keep sessions to about 60 to 120 minutes of focused work.
