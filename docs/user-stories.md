# Triagely: User Stories

| | |
|---|---|
| **Status** | Draft v1 (Week 1, Session 1.3) |
| **Based on** | docs/product-brief.md |
| **Next** | ER diagram + schema (1.4). Stories become GitHub issues in 1.7. |

## How to read this

- **Format:** *As a `<role>`, I want `<capability>`, so that `<benefit>`.*
- **Acceptance criteria:** Given (starting situation), When (action), Then (observable result). Each criterion should be testable with one API call or one UI action.
- **Priority:** **Must** = needed for the MVP. **Should** = only if time allows.
- **Week:** when it is planned to be built (see roadmap.md).
- **Quality check (INVEST):** each story should be Independent, Negotiable, Valuable, Estimable, Small (1 to 3 days) and Testable.

**Roles:** Customer (Priya), Agent (Rahul), Admin (Meera), System (automated behaviour).

## Summary

| Epic | Code | Stories | Weeks |
|---|---|---|---|
| Tenants and Authentication | AUTH | 6 | 3 |
| Ticket Lifecycle | TKT | 8 | 4 |
| Comments and Attachments | COM | 4 | 4 to 5 |
| SLA | SLA | 4 | 5 |
| AI Triage | TRI | 5 | 6 to 7 |
| Knowledge Base | KB | 5 | 8 |
| RAG Draft Replies | RAG | 5 | 9 |
| Duplicate Detection | DUP | 3 | 10 |
| Evaluation and Dashboard | EVAL | 3 | 7 to 10 |
| Audit and Administration | ADM | 3 | 3 to 5 |
| Notifications | NOT | 1 | Stretch |

Total: 47 stories (40 Must, 7 Should; see the priority tag on each).

---

## Epic AUTH: Tenants and Authentication

**Decision note:** a customer picks the company through a slug in the portal URL (for example `/c/acme/register`). Tenants themselves are created by seed script in the MVP.

### US-AUTH-01: Customer registers (Must, Week 3)
As a **Customer**, I want to create an account on a company's support portal, so that I can raise and track my tickets.
- Given a valid company portal, when I submit a unique email and a valid password, then my account is created with the Customer role in that company.
- Given an account with my email already exists in that company, when I register again, then I get an "email already in use" error.
- Given my password is shorter than 8 characters, when I submit, then registration is rejected with a validation message.

### US-AUTH-02: User logs in (Must, Week 3)
As a **user**, I want to log in with my email and password, so that I can access my workspace.
- Given valid credentials for a company, when I log in, then I receive an access token in the response and a refresh token in an HttpOnly cookie (never in the response body).
- Given a wrong password or unknown email, when I log in, then I get the same generic "invalid credentials" error.
- Given 5 failed attempts in a short window, when I try again, then I am temporarily blocked.

### US-AUTH-03: Session renews automatically (Must, Week 3)
As a **user**, I want my session to renew without logging in again, so that I am not interrupted mid-work.
- Given my access token expired and my refresh cookie is valid, when the app calls refresh (no request body), then I get a new access token and the cookie is replaced with a rotated refresh token.
- Given my refresh token is expired or revoked, when I call refresh, then I get a 401 and must log in again.
- Given an old refresh token that was already replaced, when someone sends it again, then the server returns 401, revokes that token chain, and records a `REFRESH_TOKEN_REUSE_DETECTED` audit entry.
- Given I reload the page, when the app starts, then it silently calls refresh and restores my session without asking me to log in.

### US-AUTH-04: User logs out (Must, Week 3)
As a **user**, I want to log out, so that nobody else can use my session on a shared computer.
- Given I am logged in, when I log out, then my refresh token is revoked, the refresh cookie is cleared, and the token cannot be used again.

### US-AUTH-05: Admin creates team members (Must, Week 3)
As an **Admin**, I want to create Agent accounts and change roles, so that my team can work in the system.
- Given I am an Admin, when I create a user with the Agent role, then they can log in and see the agent workspace.
- Given I am an Agent or Customer, when I try to create or change users, then I get a 403.

### US-AUTH-06: Roles and tenants are enforced (Must, Week 3)
As an **Admin**, I want each role limited to its own permissions and each company's data isolated, so that nothing leaks to the wrong person.
- Given I am a Customer, when I request another customer's ticket, then I get a 404.
- Given a user from Company A, when they request any resource of Company B, then it is never returned, whatever ID they use.

---

## Epic TKT: Ticket Lifecycle

**Statuses:** `NEW → OPEN → PENDING_CUSTOMER → RESOLVED → CLOSED`

### US-TKT-01: Customer creates a ticket (Must, Week 4)
As a **Customer**, I want to submit a ticket describing my problem, so that the company can help me.
- Given I am logged in, when I submit a subject (max 150 characters) and a description, then a ticket is created with status `NEW` and a unique ticket number.
- Given the subject or description is empty, when I submit, then I get a validation error and no ticket is created.
- Given my ticket was created, when I open "My Tickets", then it appears at the top.

### US-TKT-02: Customer tracks ticket status (Must, Week 4)
As a **Customer**, I want to see the current status and history of my tickets, so that I know where my issue stands without contacting anyone.
- Given I am logged in and have raised tickets, when I open "My Tickets", then I see only my tickets, each with status and last-updated time.
- Given an agent changed my ticket's status, when I open the ticket, then I see the status history with timestamps.
- Given a ticket belongs to another customer, when I request it by ID, then I get a 404.

### US-TKT-03: Customer views a ticket conversation (Must, Week 4)
As a **Customer**, I want to open a ticket and read the full conversation, so that I do not have to repeat myself.
- Given my ticket has public replies, when I open it, then I see them in time order with author and time.
- Given the ticket has internal notes, when I open it, then I do not see them.

### US-TKT-04: Agent works a ticket queue (Must, Week 4)
As an **Agent**, I want a queue I can filter, sort and page through, so that I can find what to work on next.
- Given tickets exist, when I filter by status, priority or assignee, then only matching tickets are returned.
- Given more tickets than one page, when I request page 2, then I get the next set with total count.
- Given I sort by "due soonest", when the list loads, then the most urgent SLA deadlines come first (after Week 5).

### US-TKT-05: Agent assigns a ticket (Must, Week 4)
As an **Agent**, I want to assign a ticket to myself or a colleague, so that it is clear who owns it.
- Given an unassigned ticket, when I click "Assign to me", then I become the assignee and the change is audited.
- Given a ticket assigned to someone else, when I reassign it to another agent in my company, then the assignee changes.
- Given I try to assign it to a user in another company or a customer, when I submit, then it is rejected.

### US-TKT-06: Agent changes ticket status (Must, Week 4)
As an **Agent**, I want to move a ticket through its lifecycle, so that its state is always accurate.
- Given a ticket in `OPEN`, when I set `PENDING_CUSTOMER`, then the status changes and is recorded in history.
- Given a ticket in `NEW`, when I try to set `CLOSED` directly, then I get a 409 "invalid transition".

### US-TKT-07: Customer reopens a resolved ticket (Should, Week 4)
As a **Customer**, I want to reopen a resolved ticket, so that I can say the problem is not fixed.
- Given my ticket is `RESOLVED` for less than 7 days, when I reply or click reopen, then it returns to `OPEN`.
- Given it is `CLOSED`, when I try to reopen it, then I am told to create a new ticket.

### US-TKT-08: Admin oversees all tickets (Must, Week 4)
As an **Admin**, I want to see and reassign any ticket in my company, so that I can fix workload problems.
- Given I am an Admin, when I list tickets, then I see all tickets in my company only.
- Given a ticket is stuck with an inactive agent, when I reassign it, then the new assignee is notified in the ticket history.

---

## Epic COM: Comments and Attachments

### US-COM-01: Agent replies to the customer (Must, Week 4)
As an **Agent**, I want to post a public reply, so that the customer gets my answer.
- Given a ticket I can access, when I post a reply, then it appears in the customer's view.
- Given the ticket was `OPEN`, when I send a reply, then I can optionally set it to `PENDING_CUSTOMER` in the same action.

### US-COM-02: Agent adds an internal note (Must, Week 4)
As an **Agent**, I want private notes on a ticket, so that my team shares context the customer should not see.
- Given I add an internal note, when the customer views the ticket, then the note is not returned by the API.
- Given another agent opens the ticket, when they view it, then the note is visible and marked internal.

### US-COM-03: Upload attachments (Must, Week 5)
As a **Customer or Agent**, I want to attach files (for example screenshots), so that the problem is easier to understand.
- Given a file within the size and type limits, when I upload it, then it is stored and listed on the ticket.
- Given a file over the limit or of a blocked type, when I upload it, then it is rejected with a clear message.

### US-COM-04: Download attachments securely (Must, Week 5)
As a **user**, I want to download attachments only from tickets I can access, so that files stay private.
- Given I can view a ticket, when I request its attachment, then the file is returned.
- Given I cannot view the ticket, when I request the attachment URL, then I get a 404.

---

## Epic SLA: Service Level Agreements

### US-SLA-01: Admin configures SLA targets (Must, Week 5)
As an **Admin**, I want to set first-response and resolution targets per priority, so that my team has clear deadlines.
- Given I am an Admin, when I set "High: first response 1h, resolution 8h", then the policy is saved for my company.
- Given I am an Agent, when I try to edit SLA policy, then I get a 403.

### US-SLA-02: Deadlines are calculated automatically (Must, Week 5)
As a **System**, I want to compute due times from the SLA policy, so that nobody calculates them by hand.
- Given a ticket is created or its priority changes, when the SLA is calculated, then first-response and resolution due times are stored.
- Given an agent sends the first public reply, when it is saved, then the first-response timer stops.

### US-SLA-03: Timer pauses while waiting on customer (Must, Week 5)
As an **Agent**, I want the SLA clock to pause when we are waiting for the customer, so that we are not penalised for their delay.
- Given a ticket moves to `PENDING_CUSTOMER`, when time passes, then the resolution due time is extended accordingly.
- Given the customer replies, when the ticket returns to `OPEN`, then the timer resumes.

### US-SLA-04: SLA status is visible and breaches are flagged (Must, Week 5)
As an **Agent or Admin**, I want to see on track, at risk or breached, so that I can act before a breach.
- Given a ticket has used 80% or more of its time, when the scheduler runs, then it is marked "at risk".
- Given a due time passes without completion, when the scheduler runs, then it is marked "breached" once and the event is audited.

---

## Epic TRI: AI Triage

### US-TRI-01: System suggests category, priority and sentiment (Must, Week 7)
As a **System**, I want to classify new tickets in the background, so that agents start with a sorted queue.
- Given a ticket is created, when the triage job completes, then suggested category, priority, sentiment and confidence scores are saved.
- Given the ticket was just created, when the customer submits, then the response returns immediately without waiting for AI.

### US-TRI-02: Agent sees suggestions with confidence (Must, Week 7)
As an **Agent**, I want to see the AI suggestions and how sure it is, so that I can judge whether to trust them.
- Given a triage result exists, when I open the ticket, then I see each suggestion with its confidence.
- Given no result exists yet, when I open the ticket, then I see "triage pending", not an error.

### US-TRI-03: Agent accepts or overrides suggestions (Must, Week 7)
As an **Agent**, I want to accept or change each suggestion, so that I stay in control.
- Given a suggestion, when I accept it, then it is applied to the ticket and my decision is stored.
- Given I choose a different value, when I save, then the ticket uses my value and the override is stored for evaluation.

### US-TRI-04: AI failures do not block work (Must, Week 6 to 7)
As a **System**, I want failed AI jobs retried and parked safely, so that a provider outage never stops ticket handling.
- Given the AI provider returns an error, when the job runs, then it is retried with backoff.
- Given retries are exhausted, when the job fails, then it goes to the dead-letter queue and the ticket stays usable with manual triage.
- Given the app crashes right after a ticket is saved, when it restarts, then the triage job is still published (the intent was stored in the same transaction as the ticket) and no manual action is needed.
- Given a triage job is stuck beyond the time limit, when the sweeper runs, then it is re-queued up to a retry limit and only then marked `FAILED`.

### US-TRI-05: Admin toggles AI features (Should, Week 7)
As an **Admin**, I want to turn AI triage on or off for my company, so that I control cost and risk.
- Given triage is off, when a ticket is created, then no AI job is queued.

---

## Epic KB: Knowledge Base

### US-KB-01: Create articles (Must, Week 8)
As an **Agent or Admin**, I want to write help articles, so that answers are stored once and reused.
- Given I submit a title and body, when I save, then a draft article is created in my company.
- Given the title or body is empty, when I save, then I get a validation error.

### US-KB-02: Edit, publish and unpublish (Must, Week 8)
As an **Admin**, I want to control which articles are live, so that only approved content is used by AI.
- Given a draft article, when I publish it, then it becomes available for search and drafting.
- Given a published article, when I unpublish it, then it is excluded from search and drafts.

### US-KB-03: Published articles are indexed automatically (Must, Week 8)
As a **System**, I want articles chunked and embedded when published or edited, so that search stays current.
- Given an article is published or edited, when the indexing job finishes, then its chunks exist in the vector store tagged with its company.
- Given an article is deleted or unpublished, when the job runs, then its chunks are removed.

### US-KB-04: Search the knowledge base by meaning (Must, Week 8)
As an **Agent**, I want to search articles in natural language, so that I find answers even when I do not know the exact words.
- Given a published article about refunds, when I search "get my money back", then that article ranks in the results.
- Given articles from another company, when I search, then none of them appear.
- Given the vector store is unavailable, when I search, then I see a clear "search is temporarily unavailable" message, not an empty result list.

### US-KB-05: Admin rebuilds the search index (Should, Week 8)
As an **Admin**, I want to rebuild the knowledge-base search index from stored articles, so that search and drafting recover after a vector-store loss or an embedding-model change.
- Given published articles exist in the database, when I start a re-index, then the request returns 202 and every published article's chunks are re-embedded and stored again in the background.
- Given the re-index finishes, when I check the result, then the number of indexed chunks matches the number of chunk rows for my company.
- Given I am an Agent or Customer, when I start a re-index, then I get a 403.

---

## Epic RAG: Draft Replies

### US-RAG-01: Agent requests a draft reply (Must, Week 9)
As an **Agent**, I want an AI-drafted reply to a ticket, so that I answer faster.
- Given an open ticket, when I click "Draft reply", then I get a draft based on the ticket conversation and relevant articles.
- Given the draft is still generating, when I wait, then I see a progress state, not a frozen screen.

### US-RAG-02: Draft shows citations (Must, Week 9)
As an **Agent**, I want each draft to show the articles it used, so that I can verify before sending.
- Given a draft, when I view it, then each cited source links to the article (and the passage used).
- Given a citation points to a chunk that does not exist for my company, when the server validates the draft, then the draft is rejected and not shown.

### US-RAG-03: Draft declines when knowledge is missing (Must, Week 9)
As an **Agent**, I want the AI to say it does not know instead of guessing, so that customers never get invented answers.
- Given no article passes the relevance threshold, when I request a draft, then I see "not enough information in the knowledge base" and no fabricated reply.
- Given the vector store or the AI provider is unavailable, when I request a draft, then the draft ends as `FAILED` with a "try again later" message, never as "not enough information".

### US-RAG-04: Agent edits and sends the draft (Must, Week 9)
As an **Agent**, I want to edit the draft before sending, so that the final reply is mine.
- Given a draft, when I edit and send it, then the sent reply is a normal public reply.
- Given I sent it, when the system stores the result, then both the draft and the final text are saved for evaluation.

### US-RAG-05: Drafts only use my company's knowledge (Must, Week 9)
As an **Admin**, I want drafts limited to my company's articles, so that no other company's information is exposed.
- Given two companies with similar articles, when Company A requests a draft, then no chunk from Company B is retrieved or cited.

---

## Epic DUP: Duplicate Detection

### US-DUP-01: System flags likely duplicates (Must, Week 10)
As a **System**, I want to compare new tickets with recent open ones, so that agents see related issues.
- Given a ticket very similar to an open one, when the duplicate job completes, then the ticket shows "possible duplicate of #123" with a similarity score.
- Given no similar tickets, when the job completes, then nothing is shown.

### US-DUP-02: Agent links duplicates (Must, Week 10)
As an **Agent**, I want to link a duplicate to a main ticket, so that I answer once.
- Given a duplicate suggestion, when I confirm, then the tickets are linked and the duplicate references the main ticket.
- Given I link them, when the action completes, then it is audited.

### US-DUP-03: Agent dismisses a wrong suggestion (Should, Week 10)
As an **Agent**, I want to dismiss a wrong duplicate suggestion, so that the system learns what is not a duplicate.
- Given a suggestion, when I dismiss it, then it disappears and the dismissal is stored for precision metrics.

---

## Epic EVAL: Evaluation and Dashboard

### US-EVAL-01: Capture AI suggestion versus final decision (Must, Week 7)
As a **System**, I want to store what the AI suggested and what the human chose, so that quality can be measured.
- Given an agent accepts or overrides a triage value, when saved, then both values and a timestamp are recorded.

### US-EVAL-02: Admin views AI quality metrics (Must, Week 10)
As an **Admin**, I want a dashboard of AI performance, so that I can prove it works.
- Given decisions exist, when I open the dashboard, then I see triage accuracy, draft acceptance rate and edit rate, duplicate precision.
- Given I choose a date range, when the dashboard reloads, then the numbers reflect only that period.

### US-EVAL-03: Run evaluation on the labelled dataset (Should, Week 10)
As a **developer or Admin**, I want to run the AI against the frozen test set, so that I can compare versions fairly.
- Given the dataset exists, when I run an evaluation, then a report with accuracy and a confusion matrix is produced and saved.

---

## Epic ADM: Audit and Administration

### US-ADM-01: Important actions are audited (Must, Week 4)
As an **Admin**, I want every significant change recorded, so that I can see who did what and when.
- Given a status change, assignment, role change or AI action, when it happens, then an audit entry stores actor (user or system), action, target, old and new values, and time.
- Given an audit entry exists, when anyone tries to edit or delete it through the API, then it is not allowed.

### US-ADM-02: Admin views and filters the audit log (Must, Week 5)
As an **Admin**, I want to search the audit trail, so that I can investigate issues.
- Given audit entries, when I filter by user, action or date, then only matching entries are shown, paged.
- Given I am an Agent, when I request the audit log, then I get a 403.

### US-ADM-03: Admin deactivates a user (Should, Week 3)
As an **Admin**, I want to deactivate a user, so that people who left cannot log in.
- Given an active user, when I deactivate them, then their refresh tokens are revoked and login fails.
- Given they had assigned tickets, when I deactivate them, then those tickets are flagged for reassignment.

---

## Epic NOT: Notifications (stretch)

### US-NOT-01: Customer is notified of ticket updates (Should, Stretch)
As a **Customer**, I want an email when my ticket gets a reply or changes status, so that I do not have to keep checking.
- Given an agent replies publicly or changes my ticket's status, when it is saved, then I receive an email with a link to the ticket.
- Given the change was an internal note, when it is saved, then I receive nothing.

---

## Open questions carried forward

1. **Categories and priorities:** fixed lists for the MVP (for example Billing, Technical, Account, General; Low, Medium, High, Urgent) or configurable? Assumed fixed. Decide in 1.4.
2. **Business hours for SLA:** 24x7 in the MVP (assumed).
3. **Ticket numbering:** per company sequence (`ACME-1042`) or global ID? Decide in 1.4.
4. **Agent visibility:** can agents see all tickets or only team queues? Assumed all in the company. (Decided: all tickets in the company.)
5. **Embedding model tracking:** add an `embedding_model` column to `kb_chunks` so re-indexing can target chunks produced by an old model? Decide when writing the KB migration (Week 8).
6. **Outbox for AI jobs:** TRI-04 assumes the job intent is stored in the same transaction as the ticket. The exact table (`outbox_events`, or a `PENDING` row) is decided in ADR-0003.
