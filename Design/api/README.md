# Moth Gold API reference

The API returns a data/feedback envelope for every outcome.

## Feature routes

| Method and path | Access and behavior |
| --- | --- |
| GET /api/health | Public through the proxy. Performs a lightweight database read. |
| GET /api/offers | Public through the proxy. Searches active, unexpired offers from active accounts and areas. Accepts `q`, `categoryUuid`, `page`, and `pageSize`. |
| GET /api/requests | Verified contributor. Lists open, unexpired requests and accepts the same search and paging parameters as offers. |
| POST /api/offers/batch | Verified contributor with current policy acceptance. Accepts `items` containing UUID, category, kind, title, description, and optional price information. |
| POST /api/requests/batch | Verified contributor with current policy acceptance. Accepts `items` containing UUID, category, title, and description. |
| GET /api/policies/<type> | Public through the proxy. Accepts `privacy_notice`, `community_rules`, `terms`, or `support_contact`. Returns the most recently published, currently effective policy of that type. An absent policy returns MG-404. Production has no currently effective published database policies. The existing public web policy pages are served separately. |

## Synchronization

GET /api/sync/<table>?page=1&pageSize=50&since=<ISO-8601> returns rows owned by
the bearer-token contributor for account, account_block, account_deletion_request,
consent, offer, policy_acceptance, request, and request_reply. The owner scope and
optional timezone-qualified change timestamp apply before counting and paging.
Pages include `total` and `hasMore` and are ordered by `updated_at`, `uuid`. The
page size is capped at 100 and the maximum offset is 5,000. The web proxy currently
allows GET for offer and request. Production verification of signed requests
requires a configured test identity and the corresponding read privileges.

POST /api/sync/<table> accepts {"items": [...]} with 1-100 rows. Rows are
identified by uuid; id and actor fields are server-controlled. Unknown
columns are rejected. A row older than the stored updated_at is returned in
older. A row whose registered parent is absent is returned in orphans and does
not fail the batch. Newer rows are merged idempotently; archived_at is a
soft-delete tombstone.

GET /api/sync/full is restricted to system administrators and currently returns
one page per administrative table. Marketplace and private participant data
require explicit recovery access rules. Generic sync writes and admin full sync
are outside the web proxy allow-list.

## Operation codes

| Code | Meaning |
|---|---|
| MG-000 | Success |
| MG-400 | Invalid request |
| MG-401 | Missing or invalid bearer session |
| MG-403 | Authenticated but not allowed |
| MG-404 | Route not found |
| MG-500 | Unexpected server failure |
| MG-502 | Back-end unavailable |
| MG-600 | Sync completed |
| MG-601 | Sync completed with orphan rows |
| MG-602 | Unknown sync table |

## Access

The registry in moth_gold/table_registry.py defines sync projections and
declares intended access. Relationship-scoped sync remains open for messages,
exchanges, confirmations, reviews, moderation and related records. Concurrent
generic writes still require database-side conflict enforcement before exposure.
Feature operations still open include Google sign-in and eligibility, listing
maintenance, request replies, messaging, exchange completion, reviews, reporting,
blocking, moderation, and administrative operations. The business specification
leaves pilot eligibility, retention, and staff ownership for the team to decide.
