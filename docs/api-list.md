# Triagely: API List (v1)

| | |
|---|---|
| **Status** | Draft v1 (Week 1, Session 1.5) |
| **Base path** | `/api/v1` |
| **Format** | JSON (`application/json`), except file upload/download |
| **Auth** | `Authorization: Bearer <access token>` unless marked Public |

---

## 1. Conventions

**Roles:** `A` = Admin, `G` = Agent, `C` = Customer. "A,G" means Admin or Agent.

**Tenant:** never sent by the client. It is read from the JWT. The only exception is login and register, which take a `tenantSlug`, because the user is not authenticated yet and email is unique only per company.

**Identifiers:** tickets are addressed by their internal numeric `id` in URLs. Responses also include the display `ticketNumber` (for example `ACME-1042`).

**Pagination:** `?page=0&size=20&sort=createdAt,desc`. Response shape:
```json
{ "items": [ ... ], "page": 0, "size": 20, "totalItems": 134, "totalPages": 7 }
```

**Errors:** RFC 7807 `ProblemDetail`:
```json
{ "type": "about:blank", "title": "Validation failed", "status": 400,
  "detail": "One or more fields are invalid",
  "errors": [ { "field": "subject", "message": "must not be blank" } ] }
```

**Status codes used**
| Code | Meaning |
|---|---|
| 200 / 201 / 204 | OK / Created / No content |
| 202 | Accepted: work continues in the background (AI drafts, re-triage) |
| 400 | Validation error |
| 401 | Not logged in or token expired |
| 403 | Logged in but the role is not allowed (for example a customer calling an admin endpoint) |
| 404 | Not found **or not visible to you** (including other tenants' and other customers' data) |
| 409 | Conflict: invalid status transition, duplicate email, optimistic-lock clash |
| 413 / 415 | Attachment too large / type not allowed |
| 429 | Rate limit exceeded |

---

## 2. Endpoints

### 2.1 Auth (`auth`)

| Method | Path | Who | Purpose | Story |
|---|---|---|---|---|
| GET | `/public/tenants/{slug}` | Public | Company name for the portal page. 404 if unknown. | AUTH-01 |
| POST | `/auth/register` | Public | Customer self-registration. Body: `tenantSlug, email, password, fullName` | AUTH-01 |
| POST | `/auth/login` | Public | Body: `tenantSlug, email, password`. Returns the access token in the JSON body and sets the refresh token as an HttpOnly cookie (never in the body). | AUTH-02 |
| POST | `/auth/refresh` | Public (refresh cookie) | **No request body.** Reads the refresh token from the `refresh_token` cookie, rotates it (sets a new cookie) and returns a new access token. A reused old token returns 401 and revokes that token chain. | AUTH-03 |
| POST | `/auth/logout` | Any | Revokes the refresh token from the cookie and clears the cookie | AUTH-04 |
| GET | `/auth/me` | Any | Current user profile and role | AUTH-06 |

### 2.2 Users and tenant settings (`user`, `tenant`)

| Method | Path | Who | Purpose | Story |
|---|---|---|---|---|
| GET | `/users` | A | List users in the tenant (filter: `role`, `active`) | AUTH-05 |
| POST | `/users` | A | Create an Agent/Admin account | AUTH-05 |
| PATCH | `/users/{id}/role` | A | Change role | AUTH-05 |
| PATCH | `/users/{id}/active` | A | Activate or deactivate (revokes refresh tokens) | ADM-03 |
| GET | `/agents` | A,G | Lightweight list of assignable agents (id, name) | TKT-05 |
| GET | `/tenant/settings` | A | Read company settings | TRI-05 |
| PATCH | `/tenant/settings` | A | Update settings, for example `aiTriageEnabled` | TRI-05 |

### 2.3 Tickets (`ticket`)

| Method | Path | Who | Purpose | Story |
|---|---|---|---|---|
| POST | `/tickets` | C | Create a ticket: `subject, description` | TKT-01 |
| GET | `/tickets` | C,G,A | List. Customers get only their own. Filters: `status, priority, category, assigneeId, sla, q` | TKT-02, TKT-04, TKT-08 |
| GET | `/tickets/{id}` | C,G,A | Ticket detail (with SLA info; triage summary for staff) | TKT-02, TKT-03 |
| PATCH | `/tickets/{id}` | G,A | Update `priority`, `category`, `sentiment` | TRI-03 |
| POST | `/tickets/{id}/assign` | G,A | Body: `assigneeId` (or null to unassign) | TKT-05, TKT-08 |
| POST | `/tickets/{id}/status` | G,A | Body: `toStatus`. 409 if the transition is invalid | TKT-06 |
| POST | `/tickets/{id}/reopen` | C | Reopen a `RESOLVED` ticket within the allowed window | TKT-07 |
| GET | `/tickets/{id}/history` | C,G,A | Status history timeline | TKT-02 |

### 2.4 Comments and attachments (`ticket`)

| Method | Path | Who | Purpose | Story |
|---|---|---|---|---|
| GET | `/tickets/{id}/comments` | C,G,A | Thread. Customers never receive `INTERNAL` comments. | TKT-03, COM-02 |
| POST | `/tickets/{id}/comments` | C,G,A | Body: `body, visibility` (customers can only post `PUBLIC`). Optional `thenStatus` for agents. | COM-01, COM-02 |
| POST | `/tickets/{id}/attachments` | C,G,A | Multipart upload (size and type limits) | COM-03 |
| GET | `/attachments/{id}/download` | C,G,A | Streams the file after an access check on its ticket | COM-04 |

### 2.5 SLA (`sla`)

| Method | Path | Who | Purpose | Story |
|---|---|---|---|---|
| GET | `/sla-policies` | A,G | Current targets per priority | SLA-01 |
| PUT | `/sla-policies` | A | Replace targets for all priorities | SLA-01 |

SLA fields (`firstResponseDueAt`, `resolutionDueAt`, `slaStatus`) are returned inside ticket responses. No separate "timer" API is needed.

### 2.6 AI triage (`ai`)

| Method | Path | Who | Purpose | Story |
|---|---|---|---|---|
| GET | `/tickets/{id}/triage` | G,A | Latest suggestion with confidences, or `PENDING` / `FAILED` | TRI-02 |
| POST | `/tickets/{id}/triage/decisions` | G,A | Body: per field `ACCEPT` or `OVERRIDE` + value. Applies to the ticket and writes `ai_feedback`. | TRI-03, EVAL-01 |
| POST | `/tickets/{id}/triage/retry` | G,A | Re-queue triage (returns 202) | TRI-04 |

### 2.7 Knowledge base (`kb`)

| Method | Path | Who | Purpose | Story |
|---|---|---|---|---|
| POST | `/kb/articles` | G,A | Create a draft article | KB-01 |
| GET | `/kb/articles` | G,A | List (filter `status`, `q` on title) | KB-01 |
| GET | `/kb/articles/{id}` | G,A | Read one | KB-01 |
| PUT | `/kb/articles/{id}` | G,A | Edit (bumps version, re-indexes if published) | KB-02 |
| POST | `/kb/articles/{id}/publish` | A | Publish (triggers indexing) | KB-02, KB-03 |
| POST | `/kb/articles/{id}/unpublish` | A | Back to draft (removes vectors) | KB-02 |
| DELETE | `/kb/articles/{id}` | A | Archives the article (soft delete) | KB-02 |
| GET | `/kb/search?q=...&limit=5` | G,A | Semantic search over published articles | KB-04 |

### 2.8 RAG drafts (`ai`)

| Method | Path | Who | Purpose | Story |
|---|---|---|---|---|
| POST | `/tickets/{id}/drafts` | G,A | Request a draft. Returns **202** + `draftId` | RAG-01 |
| GET | `/tickets/{id}/drafts/{draftId}` | G,A | Poll: `status, draftText, citations[], topRelevanceScore` | RAG-01, RAG-02, RAG-03 |
| POST | `/tickets/{id}/drafts/{draftId}/send` | G,A | Body: `finalText`. Creates the public reply, stores `finalText` and edit ratio | RAG-04 |
| POST | `/tickets/{id}/drafts/{draftId}/discard` | G,A | Mark draft as discarded (counts in metrics) | RAG-04 |

### 2.9 Duplicates (`ai`)

| Method | Path | Who | Purpose | Story |
|---|---|---|---|---|
| GET | `/tickets/{id}/duplicates` | G,A | Open suggestions with similarity scores | DUP-01 |
| POST | `/tickets/{id}/duplicates/{suggestionId}/link` | G,A | Confirm: links the ticket to the main one | DUP-02 |
| POST | `/tickets/{id}/duplicates/{suggestionId}/dismiss` | G,A | Dismiss a wrong suggestion | DUP-03 |

### 2.10 Metrics and evaluation (`eval`)

| Method | Path | Who | Purpose | Story |
|---|---|---|---|---|
| GET | `/metrics/ai?from=...&to=...` | A | Triage accuracy per field, draft acceptance and edit rate, citation validity, duplicate precision | EVAL-02 |
| POST | `/evaluations` | A | Start an evaluation run on the labelled dataset (returns 202) | EVAL-03 |
| GET | `/evaluations/{id}` | A | Report: accuracy and confusion matrix | EVAL-03 |

### 2.11 Audit (`audit`)

| Method | Path | Who | Purpose | Story |
|---|---|---|---|---|
| GET | `/audit-log` | A | Filters: `actorId, action, entityType, entityId, from, to`; paged | ADM-02 |

There is deliberately **no** create, update or delete endpoint for the audit log.

### 2.12 Operational (no `/api/v1` prefix)

| Method | Path | Who | Purpose |
|---|---|---|---|
| GET | `/actuator/health` | Public | Liveness check (already working) |
| GET | `/swagger-ui.html`, `/v3/api-docs` | Public in dev (Week 11) | API docs |

---

## 3. Role matrix (summary)

| Capability | Customer | Agent | Admin |
|---|---|---|---|
| Register / login | yes | yes | yes |
| Create ticket | yes | no | no |
| See tickets | own only | all in tenant | all in tenant |
| Reply publicly | own ticket | yes | yes |
| Internal notes | no (and cannot read) | yes | yes |
| Change status / assign | reopen only | yes | yes |
| See AI triage / drafts / duplicates | no | yes | yes |
| Manage KB articles | no | create, edit | create, edit, publish |
| Manage users, SLA, settings | no | no | yes |
| AI dashboard, audit log | no | no | yes |

---

## 4. Example payloads

**Login**
```http
POST /api/v1/auth/login
{ "tenantSlug": "acme", "email": "priya@example.com", "password": "S3cret!pass" }
```
```http
HTTP/1.1 200 OK
Set-Cookie: refresh_token=r3fr3sh...; HttpOnly; Secure; SameSite=Strict; Path=/api/v1/auth; Max-Age=604800
```
```json
{ "accessToken": "eyJ...", "expiresInSeconds": 900,
  "user": { "id": 7, "fullName": "Priya", "role": "CUSTOMER" } }
```

**Refresh (no body, the browser sends the cookie automatically)**
```http
POST /api/v1/auth/refresh
Cookie: refresh_token=r3fr3sh...
```
```json
{ "accessToken": "eyJ...(new)", "expiresInSeconds": 900 }
```
The response also carries a new `Set-Cookie` with the rotated refresh token.

**Refresh-token cookie rules**
- Attributes: `HttpOnly` (JavaScript cannot read it), `Secure`, `SameSite=Strict`, `Path=/api/v1/auth` (sent only to auth endpoints), `Max-Age` equal to the refresh token lifetime.
- The access token stays in the response body and is held **in memory** by the Angular app. After a page reload the app calls `/auth/refresh` once to get a new access token.
- Because this endpoint is cookie-authenticated, it needs CSRF protection: `SameSite=Strict` plus a check that the `Origin` header is an allowed origin.
- In development, Angular (`:4200`) calls the API (`:8080`) cross-origin, so use the Angular dev proxy or enable CORS with `allowCredentials` and send requests with `withCredentials: true`.

**Create ticket**
```http
POST /api/v1/tickets
{ "subject": "Charged twice for my subscription", "description": "I was billed on 3 Dec and again on 4 Dec." }
```
```json
{ "id": 1042, "ticketNumber": "ACME-1042", "status": "NEW", "priority": "MEDIUM",
  "category": null, "slaStatus": "ON_TRACK",
  "firstResponseDueAt": "2026-12-06T10:30:00Z", "createdAt": "2026-12-06T09:30:00Z" }
```

**Invalid transition**
```json
{ "type": "about:blank", "title": "Invalid status transition", "status": 409,
  "detail": "Cannot move ticket from NEW to CLOSED" }
```

**Draft with citations**
```json
{ "draftId": 55, "status": "READY",
  "draftText": "Hi Priya, a duplicate charge usually reverses within 5 business days [1] ...",
  "citations": [ { "position": 1, "articleId": 12, "articleTitle": "Refund timelines",
                   "snippet": "Duplicate charges are reversed within 5 business days...",
                   "relevanceScore": 0.87 } ] }
```

---

## 5. Build order (matches the roadmap)

| Week | Endpoints delivered |
|---|---|
| 3 | Auth, users, `/auth/me`, tenant public info |
| 4 | Tickets, comments, assign, status, history, audit write |
| 5 | Attachments, SLA policies, audit search |
| 7 | Triage, triage decisions, tenant settings (AI toggle) |
| 8 | KB articles and search |
| 9 | Drafts |
| 10 | Duplicates, metrics |
| 11 | OpenAPI docs, evaluation runs |
