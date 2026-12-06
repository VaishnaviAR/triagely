# Triagely: Product Brief

| | |
|---|---|
| **Status** | Draft v1 (Week 1, Day 2) |
| **Owner** | Vaishnavi AR |
| **Repo** | github.com/VaishnaviAR/triagely |
| **Next docs** | user-stories.md (Day 3), ER diagram + schema (Day 4), architecture + API list (Day 5), ADRs (Day 6) |

---

## 1. Problem

Small and mid-sized companies handle customer support through shared inboxes, spreadsheets, or tools that are either too basic or too expensive. This causes four recurring problems:

1. **Slow, inconsistent triage.** Someone reads every ticket and manually decides the category and priority. Urgent or angry customers wait behind routine ones.
2. **Repeated answers.** Agents rewrite the same reply for the same question, even when the answer already exists in a help article or a past resolution.
3. **Duplicate work.** The same issue (for example, an outage) arrives as dozens of separate tickets, each handled independently.
4. **No visibility.** Managers cannot see which tickets are about to breach their SLA, and nobody can say whether automation is actually helping.

**Triagely** is a multi-tenant helpdesk that manages the full ticket lifecycle and uses AI to speed up the repetitive parts: classifying tickets, drafting replies grounded in the company's own knowledge base, and flagging duplicates. Agents stay in control, and AI quality is measured rather than assumed.

### Product principles

- **Human in the loop.** AI suggests; an agent reviews and sends. No AI reply is ever sent to a customer automatically in the MVP.
- **Grounded or silent.** A draft reply must cite the knowledge-base passages it used. If retrieval finds nothing relevant, Triagely says so instead of inventing an answer.
- **Measurable AI.** Every AI output (category, priority, sentiment, draft) can be compared against what the agent finally chose, which feeds the evaluation metrics.
- **Tenant isolation first.** One company's tickets, articles, and vectors must never be visible to another.
- **Auditable.** Every state change and AI action is recorded with who or what did it, and when.

---

## 2. Personas

> Role mapping: Priya = Customer, Rahul = Agent, Meera = Admin. Adjust if you intended a different mapping.

### Priya, the Customer (end user)
- **Who:** 29, product designer in Bengaluru. Orders software subscriptions and hardware online.
- **Goal:** Get her billing problem fixed without repeating herself or chasing anyone.
- **Frustrations:** No ticket number, no status updates, being asked for details she already gave, and replies that ignore what she wrote.
- **Needs from Triagely:** A simple way to raise a ticket, see its status, reply in a thread, and know roughly when to expect an answer.

### Rahul, the Support Agent
- **Who:** 26, handles around 40 tickets a day at a mid-sized SaaS company.
- **Goal:** Clear the queue quickly without sending sloppy or wrong replies.
- **Frustrations:** Hunting through old tickets and wiki pages for answers, handling the same outage ticket 15 times, and starting his day with an unsorted queue.
- **Needs from Triagely:** A prioritised queue, AI-suggested category/priority/sentiment, a draft reply with sources he can verify, a warning when a ticket looks like a duplicate, and clear SLA countdowns.

### Meera, the Admin / Support Lead
- **Who:** 34, runs a team of 8 agents and owns the company's Triagely workspace.
- **Goal:** Hit SLA targets, keep the knowledge base current, and prove to leadership that the tooling works.
- **Frustrations:** SLA breaches discovered after the fact, no data on AI usefulness, and no record of who changed what.
- **Needs from Triagely:** User and role management, SLA policy configuration, knowledge-base management, AI quality metrics, and an audit trail.

---

## 3. MVP Scope

The MVP is what must exist and work end to end for a convincing demo and a deployable portfolio project by Week 12.

### 3.1 Core helpdesk (must have)

| Area | Capabilities |
|---|---|
| **Tenancy** | Each company is a tenant. Users belong to exactly one tenant. All data is tenant-scoped (`tenant_id` on every tenant-owned table). |
| **Auth and roles** | Register/login, JWT access + refresh tokens, logout, role-based access (Admin, Agent, Customer). |
| **Tickets** | Create, view, list (filter/sort/paginate), assign, comment (public replies and internal notes), change status, close/reopen. |
| **Lifecycle** | `NEW → OPEN → PENDING_CUSTOMER → RESOLVED → CLOSED`, with validated transitions. |
| **SLA** | Per-priority first-response and resolution targets, with timers that pause in `PENDING_CUSTOMER`. Statuses: on track, at risk, breached. |
| **Audit trail** | Immutable log of ticket changes, assignment, role changes, and AI actions. |
| **Attachments** | Basic file upload on tickets (size/type limits). Local disk storage in the MVP. |

### 3.2 AI features (must have)

| Feature | Description |
|---|---|
| **AI triage** | On ticket creation, an async job suggests **category**, **priority**, and **sentiment**, each with a confidence score. The agent can accept or override. |
| **Knowledge base** | Admins and agents create and edit articles. Articles are chunked, embedded, and indexed in Qdrant, scoped by tenant. |
| **RAG draft reply** | An agent requests a draft. Triagely retrieves relevant chunks and generates a reply with **citations** pointing to specific articles. |
| **Duplicate detection** | New tickets are compared against recent open tickets by embedding similarity. Likely duplicates are suggested for linking, never auto-merged. |
| **Evaluation metrics** | Tracks AI suggestions against final human decisions: triage accuracy, draft acceptance and edit rate, citation coverage, duplicate precision. Shown in an Admin dashboard. |

### 3.3 Platform and delivery (must have)

- Angular frontend with three role-based experiences (customer portal, agent workspace, admin console).
- Async AI processing through RabbitMQ with retries and a dead-letter queue. A failed AI job must never block ticket creation.
- Redis for caching and rate limiting. MySQL remains the source of truth, and Qdrant can always be rebuilt from it.
- Flyway-managed schema, automated tests (unit + integration with Testcontainers), CI pipeline, Docker Compose for local setup, and an OpenAPI spec.

### 3.4 Should have (only if time allows)

- Email notifications for ticket updates (via a mock or SMTP sandbox)
- Canned responses / reply templates
- CSAT rating after a ticket is closed
- Simple full-text ticket search
- Dark mode

---

## 4. Out of Scope

These are deliberately excluded to keep the project finishable in 12 weeks. Listing them here is a design decision, not an oversight.

- **Inbound email-to-ticket** and other channels (WhatsApp, chat widget, social, voice)
- **Auto-sending AI replies** without agent approval, and autonomous chatbots
- **Billing, subscriptions, and payment** for tenants
- **Self-service tenant sign-up** with onboarding flows (tenants are created by seed script or a super-admin endpoint)
- **Per-tenant custom workflows**, custom fields, or a rules/automation engine
- **Multi-language support** and translation (English only)
- **Fine-tuning or hosting your own models.** Hosted LLM and embedding APIs only.
- **Enterprise SSO** (SAML/OIDC), 2FA, and fine-grained custom permissions
- **Mobile apps**
- **Real-time collaboration** (live typing, presence), though simple polling or SSE for updates is acceptable
- **Kafka, Kubernetes, and Elasticsearch** (see the project notes: RabbitMQ and MySQL are sufficient at this scale)
- **Microservices.** This stays a modular monolith.
- **Compliance certification** (SOC 2, GDPR tooling). Only sensible practices such as no secrets in the repo and PII-aware logging.

---

## 5. Success Metrics

There are no real customers, so these are **targets measured on a seeded demo dataset** (roughly 200 labelled tickets and 30 to 50 KB articles). Define the dataset in Week 7 and freeze it, so before-and-after comparisons are honest.

### 5.1 AI quality (primary)

| Metric | Target | How measured |
|---|---|---|
| Category accuracy | ≥ 85% | Suggested vs. labelled category on the test set |
| Priority accuracy | ≥ 75% (within one level ≥ 90%) | Same method; report a confusion matrix |
| Sentiment accuracy | ≥ 80% | Same method |
| Draft acceptance rate | ≥ 50% sent unchanged or lightly edited | Edit-distance between draft and sent reply |
| Citation validity | 100% of citations resolve to a real chunk in the tenant | Automated check on every draft |
| Groundedness | ≥ 90% of drafts judged supported by cited chunks | Rubric on a sampled set, optionally LLM-as-judge with manual spot-check |
| "No answer" behaviour | ≥ 90% of out-of-KB questions produce a "not enough information" response, not a fabricated answer | Dedicated negative test set |
| Duplicate detection precision | ≥ 80% at the chosen similarity threshold | Labelled duplicate pairs |

### 5.2 Product impact (simulated)

| Metric | Target |
|---|---|
| Median time to first response (seeded scenario, with vs. without AI assist) | ≥ 30% reduction |
| Tickets correctly routed on first assignment | ≥ 85% |
| SLA breach visibility | 100% of breaches flagged before or at breach time |

### 5.3 Engineering quality

| Metric | Target |
|---|---|
| Ticket creation p95 latency (excluding AI) | < 300 ms |
| AI triage job completion (queue to result) | < 15 s typical, p95 < 30 s |
| Test coverage on service layer | ≥ 70% |
| Tenant isolation | Automated tests prove a user from tenant A can never read tenant B's tickets, articles, or vectors |
| Setup from fresh clone | Running locally in ≤ 15 minutes via README |
| CI | Build and tests green on every PR to `main` |

---

## 6. Key Assumptions and Risks

| # | Risk / assumption | Mitigation |
|---|---|---|
| 1 | Spring Boot 4.x may have limited Spring AI / LangChain4j support. | Check compatibility before Week 7. Fallback: call the LLM and Qdrant through a thin custom client behind an interface. |
| 2 | LLM and embedding API cost or rate limits. | Cache embeddings, cap tokens, rate-limit per tenant in Redis, keep a mock provider for tests and demos. |
| 3 | Hallucinated or uncited replies undermine trust. | Enforce citation-required output, validate citations server-side, and add a "no answer" path. |
| 4 | Cross-tenant data leakage (including in the vector DB). | Mandatory `tenant_id` filter in repositories and in every Qdrant query, covered by isolation tests. |
| 5 | Scope creep. | Treat Section 4 as binding. New ideas go to a backlog issue, not the MVP. |
| 6 | Solo developer, 12 weeks. | Vertical slices each week, with a working demo at the end of every week. |
| 7 | No real labelled data. | Generate a synthetic but realistic dataset, label it manually, and document how it was built. |

---

## 7. Glossary

- **Tenant:** a customer company using Triagely, with its own users, tickets, and knowledge base.
- **Triage:** classifying a new ticket by category, priority, and sentiment.
- **RAG:** retrieval-augmented generation. Relevant knowledge-base chunks are fetched first, then given to the LLM so it answers from them.
- **Citation:** a reference from a draft reply to the specific article and chunk that supports a statement.
- **SLA:** the response and resolution time targets a company commits to per ticket priority.
- **Dead-letter queue (DLQ):** where messages go after repeated processing failures, so they can be inspected without blocking others.

---

## 8. Open Questions (to settle in later docs)

1. Tenant isolation strategy: shared schema with `tenant_id` (assumed) vs. schema-per-tenant. Decide in an ADR.
2. Can a customer belong to multiple tenants? The MVP assumes no.
3. Which LLM and embedding providers? Decide by Week 6 after the compatibility check.
4. How are SLA business hours modelled: 24x7 only in the MVP, or a simple working-hours calendar?
5. Chunking strategy for knowledge-base articles (size, overlap), to be tuned against the evaluation set.
