# ADR-0003: Asynchronous AI processing with RabbitMQ

| | |
|---|---|
| **Status** | Accepted (phase 1 now, outbox in phase 2) |
| **Date** | 2026-12-06 |
| **Deciders** | Vaishnavi (project owner) |
| **Related** | architecture.md (Section 5), er-diagram.md (AI tables) |

## Context

Triagely calls an external LLM and embedding provider for triage, draft replies, duplicate detection and knowledge-base indexing. These calls take seconds, can fail, can be rate limited, and cost money.

If they ran inside the user's HTTP request:

- A slow provider would freeze ticket creation for every customer.
- A provider outage would break core ticketing, not just AI features.
- A long call inside a database transaction would hold connections and locks.

Requirement: **ticket creation and agent work must keep working even when AI is down.**

## Decision

**Save first, respond immediately, process in the background through RabbitMQ.**

**Topology** (as in architecture.md, Section 5.2): exchanges `triagely.ai` and `triagely.kb`, one queue per job type (`ai.triage`, `ai.draft`, `ai.duplicate`, `kb.index`), each with its own dead-letter queue.

**Rules for every job**
1. **No AI or network call inside a database transaction.** Load data, close the transaction, call the provider, then save the result in a new short transaction.
2. **Messages carry ids only** (`tenantId`, `ticketId`, a job id), never ticket text. The worker reloads data from MySQL. This keeps customer text out of the broker and avoids stale payloads.
3. **Workers restore the tenant context** from the message's `tenantId` before touching data (ADR-0001).
4. **Consumers are idempotent.** Processing the same message twice must not create duplicate results. Status columns (`ai_triage_results.status`, `ai_drafts.status`) guard this.
5. **Retries with backoff** (about 3 attempts: 5 s, 30 s, 2 min), then the message goes to the dead-letter queue and the row is marked `FAILED`. The retry mechanism (Spring Retry in the listener or TTL wait queues) is chosen at implementation time. Either satisfies this ADR.
6. **Publisher confirms are enabled**, so we know the broker accepted a message.
7. **Publishing goes through an `AiJobPublisher` interface**, so the mechanism behind it can change without touching business code.

**Publishing in two phases**

| Phase | Mechanism | Guarantee |
|---|---|---|
| **1 (MVP)** | `@TransactionalEventListener(phase = AFTER_COMMIT)` publishes to RabbitMQ | The worker never sees an uncommitted ticket. **Known gap:** a crash between commit and publish loses the job. |
| **2 (planned, around Week 6)** | **Outbox pattern:** in the same transaction as the ticket insert, write a row to `outbox_events`. A relay reads unsent rows and publishes them, then marks them sent. | "Ticket saved" always means "job will be queued", at least once. Duplicates are possible, which idempotent consumers already handle. |

We build phase 1 first to get the full flow working, then add the outbox behind the same publisher interface once the basics are stable.

## Alternatives considered

| Option | Why not |
|---|---|
| **Synchronous calls in the request** | Breaks the requirement above. One slow provider call blocks users. |
| **Spring `@Async` / in-memory executor only** | Jobs vanish on restart, there are no retries or dead-letter handling, and nothing is visible to operate. |
| **Database job table with a polling worker** | Simple and reliable, and it is essentially the outbox idea. We still choose RabbitMQ for built-in retry and dead-letter handling, per-queue consumer control, and because it is widely used in real systems. |
| **Kafka** | Built for high-volume event streaming and replay. Far more operational weight than a few job queues need. |

## Consequences

**Positive**
- Core ticketing is isolated from AI failures and latency.
- Failed jobs are visible in dead-letter queues and can be replayed.
- Workers can be scaled or limited per queue (useful for provider rate limits).

**Negative and mitigations**
- **Results are not instant.** The UI shows "pending" and polls (architecture.md, 5.4). Accepted.
- **More moving parts** (a broker to run, monitor and test). Mitigation: RabbitMQ management UI and Docker Compose, plus a mock LLM client for tests.
- **Phase 1 can lose a job** in a narrow crash window. Mitigation: documented here, with the outbox as the planned fix, plus the stuck-job sweeper for rows that already exist.
- **At-least-once delivery** means duplicates can happen. Mitigation: idempotent consumers (rule 4).
- **Dead-letter queues need attention.** Mitigation: surface DLQ depth in logs, and later on the admin AI dashboard.

## When to revisit

If message volume or ordering needs grow far beyond simple jobs, reconsider the broker. If phase 2 turns out to be heavier than expected, a polling relay on the outbox table can replace direct publishing entirely.
