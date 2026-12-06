# ADR-0004: Qdrant as the vector store

| | |
|---|---|
| **Status** | Accepted |
| **Date** | 2026-12-06 |
| **Deciders** | Vaishnavi (project owner) |
| **Related** | ADR-0001, ADR-0003, er-diagram.md (D8, D10, `kb_chunks`), architecture.md (Sections 5.4, 5.5, 6) |

## Context

Two features need **semantic search**, which means finding text by meaning rather than by exact words:

- **RAG draft replies:** find the knowledge-base chunks most relevant to a ticket.
- **Duplicate detection:** find recent tickets similar to a new one.

Both work by turning text into vectors (embeddings) and finding the nearest vectors. We need a store that does fast nearest-neighbour search, supports **filtering by tenant**, and fits a single-developer setup.

Constraints:

- MySQL 8 is the source of truth and has no vector index or similarity search. Storing vectors there and comparing them in Java would not scale.
- Tenant isolation is mandatory (ADR-0001), including in search results.
- If the vector store fails, the rest of the product must keep working (ADR-0003).

## Decision

Use **Qdrant**, run as a Docker container, as a **vector-only store**.

**What lives where**
- **MySQL** holds all real data: article text, chunk text (`kb_chunks.content`), tickets, citations. It is the source of truth.
- **Qdrant** holds only vectors and a small payload. Nothing exists there that cannot be rebuilt from MySQL.

**Collections**
- One shared collection per vector type: `kb_chunks` and `tickets`. Not one collection per tenant.
- Each point has a payload with `tenant_id`, plus `article_id` and `chunk_id` for knowledge-base chunks.
- A **payload index on `tenant_id`** keeps filtered search fast. Check the current Qdrant documentation for tenant-optimised indexing options when implementing.
- Point ids: `kb_chunks.qdrant_point_id` (UUID) for chunks, and the ticket id for tickets.

**Safety rules**
1. **Every search applies a `tenant_id` filter.** The filter is added in one shared search method, never written ad hoc by callers.
2. **Cosine similarity** is the distance metric.
3. **A relevance threshold** decides `NO_ANSWER`. Below it, the draft worker returns `NO_ANSWER` instead of guessing. The value is tuned later using the eval data.
4. **Indexing is idempotent:** `kb_chunks.content_hash` skips re-embedding unchanged chunks, and re-indexing deletes old chunks in both MySQL and Qdrant first.
5. **The embedding model is part of the collection's identity.** Vector size is fixed per collection, so changing the model means creating a new collection (for example `kb_chunks_v2`) and re-embedding from MySQL.
6. **Qdrant is accessed only through our own wrapper** (a `VectorStore` interface), so tests can use a fake and a future switch stays contained.

## Alternatives considered

| Option | Why not |
|---|---|
| **pgvector (PostgreSQL)** | Good option, and it would keep vectors next to the data. But our system of record is MySQL, and adding or switching to PostgreSQL just for this adds cost. |
| **MySQL only** (vectors as blobs, similarity computed in Java) | Scans every row on every search. Fine for a toy, not for real data, and poor for filtering. |
| **Elasticsearch / OpenSearch** | Can do vector search plus full-text, but heavy to run and operate for one developer. Overkill for our needs. |
| **In-memory index inside the app** | Lost on every restart and not shareable between instances. |
| **One Qdrant collection per tenant** | Strong separation, but many collections add memory and management overhead. Payload-based filtering is the usual pattern for many small tenants. |

## Consequences

**Positive**
- Purpose-built, fast nearest-neighbour search with rich payload filtering.
- Easy to run locally and in Docker Compose.
- Because MySQL stays the source of truth, a wiped or corrupted Qdrant is a **rebuild**, not data loss.

**Negative and mitigations**
- **One more service to run and monitor.** Accepted. Compose handles it.
- **Data lives in two places and can drift.** Mitigation: all writes go through the indexing worker, with idempotent re-indexing and a rebuild job that reads MySQL.
- **A missing tenant filter leaks other tenants' content into AI drafts.** Mitigation: the filter is applied in one place, and a tenant-isolation test checks that tenant A's query never returns tenant B's chunks.
- **Changing the embedding model needs a full re-embed.** Mitigation: versioned collection names and the rebuild job.
- **Qdrant downtime** disables drafts and duplicate suggestions only. Core ticketing is unaffected (ADR-0003).
- **Client library choice** (Spring AI integration or the plain Qdrant Java client, and Spring Boot 4 compatibility) is decided in session 6.5, behind the `VectorStore` interface.

## When to revisit

If we move to PostgreSQL for other reasons, pgvector becomes attractive because it removes a service. If tenant count or data volume grows by orders of magnitude, revisit the collection layout and indexing options.
