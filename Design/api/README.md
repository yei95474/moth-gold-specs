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
allows GET and POST for offer and request. Production verification used a
synthetic contributor whose listings and session were retired after the test.

POST /api/sync/offer and POST /api/sync/request accept `{"items": [...]}`
with 1–100 changes from a verified contributor. The change must name an
existing owned UUID, a timezone-qualified `updated_at` and an `action`.
An active, unexpired offer accepts `edit` with `title`, `description`, or
both. An active offer or open request accepts `close` with no client-managed
listing fields. The server stamps the closure and changes the status.
Unknown UUIDs and other owners' UUIDs receive the same denial.

Generic sync cannot publish listings, edit request text, reassign owners,
renew expiry, remove or restore listings, or set moderation metadata and
archive tombstones. Publication still uses the dedicated batch endpoints.
Earlier or equal versions go in `older`. Missing registered listing parents
go in `orphans`. A change that became ineligible during the database update
goes in `conflicts` and should be pulled again. Other tables reject generic
contributor sync writes. The production proxy allows sync POST for offer and
request only.

GET /api/sync/full is restricted to system administrators and currently returns
one page per administrative table. Marketplace and private participant data
require explicit recovery access rules. Admin full sync is outside the web
proxy allow-list.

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
| MG-601 | Sync completed with orphan rows or conflicts |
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
