# Moth Gold API reference

The API returns a data/feedback envelope for every outcome.

## Feature routes

| Method and path | Access and behavior |
| --- | --- |
| GET /api/health | Public through the proxy. Performs a lightweight database read. |
| GET /api/auth/contributor | Requires a valid Google OAuth session from the configured Supabase Auth project and a linked, active, verified marketplace contributor. Returns `{"status":"ready"}` within the response envelope. |
| GET /api/categories | Public through the proxy. Lists unarchived category UUIDs, names, active flags, and display ranks. Inactive categories remain filterable for existing listings. |
| GET /api/offers/<uuid> | Public through the proxy. Returns one offer using guest visibility rules, or 404 if unavailable. |
| GET /api/offers | Public through the proxy. Searches active, unexpired offers from active accounts and areas. Accepts `q`, `categoryUuid`, `page`, and `pageSize`. |
| GET /api/requests | Verified contributor. Lists open, unexpired requests and accepts the same search and paging parameters as offers. |
| POST /api/offers/batch | Verified contributor with current policy acceptance. Accepts `items` containing UUID, category, kind, title, description, and optional price information. |
| POST /api/requests/batch | Verified contributor with current policy acceptance. Accepts `items` containing UUID, category, title, and description. |
| GET /api/policies/<type> | Public through the proxy. Accepts `privacy_notice`, `community_rules`, `terms`, or `support_contact`. Returns the most recently published, currently effective policy of that type. An absent policy returns MG-404. Production has no currently effective published database policies. The existing public web policy pages are served separately. |

## Conversations, policies and listings

Migration v1.0.14 supports `POST /api/offers/<offer_uuid>/conversation` and
`POST /api/conversations/<conversation_uuid>/messages`. A verified contributor
can open one conversation per active offer they do not own. A participant who
has accepted the current terms and rules can send `uuid` and `body`. Blocks
in either direction prevent opening and sending. A retry with the same message
UUID and text returns the same result without inserting another message.

`POST /api/requests/<request_uuid>/replies` accepts `offerUuid`. A verified
contributor can link their active, unexpired offer to another contributor's
open, unexpired request. Blocks in either direction prevent linking. An
eligible retry returns the same reply UUID. This route requires migration v1.0.13.

`POST /api/offers/<offer_uuid>/renew` accepts `available: true` and
the timezone-qualified `expectedExpiry` of the expired offer. Only its
verified owner can renew it, and its category must still be active.
Replaying the previous expiry cannot extend the offer a second time.
This route requires migration v1.0.11.

`GET /api/members/<member_uuid>/reviews` returns published member reviews
to verified contributors. It accepts `page` and `pageSize` and requires
migration v1.0.9.

`POST /api/exchanges/<exchange_uuid>/review` takes an integer `rating`
from 1 to 5 and optional `body` of up to 1,000 characters. Only a verified
participant in a completed exchange can submit. The server identifies the
other participant and returns the existing review UUID on repeat submissions.
This route requires migration v1.0.10.

`POST /api/policies/<policy_uuid>/accept` records a verified contributor's
acceptance of a currently effective terms or community rules version. It takes
no body, uses the account from the session, and returns the same success on a
repeat. The route requires migration v1.0.8.

The Google implementation uses a Supabase Auth access token as the bearer.
Flask validates it against the configured Auth service and looks up the
administrator-linked Google provider subject through `v1.0.5.sql`. It never
links by email or creates or verifies a marketplace contributor on sign-in.
Temporary bearer fixtures work in local development and preview only.
The team must configure Google in the target Supabase project and allow
the exact website `/contributor` return URL before enabling sign-in there.

## Photos and exchanges

`POST /api/offers/<uuid>/photo` accepts a base64 `jpeg` string from the active owner.
The server re-encodes up to 8 million pixels and stores a private JPEG up to
350,000 bytes. A new image archives the previous metadata. Guest GET returns
`uuid` and `jpeg` only for a discoverable offer. Provision a private
`listing-photos` bucket. The preview uses a separate token-checked Storage adapter.

* POST /api/messages/<uuid>/read records the first recipient receipt.
* POST /api/conversations/<uuid>/exchanges accepts an exchange `uuid`.
* POST /api/exchanges/<uuid>/confirm or /cancel takes no fields. Both participants
  confirm independently. Completing goods closes the listing and cancels competitors.
  Service listings stay open. Closure and expiry allow existing exchanges to continue.

## Operation contracts

Use `/api/actions/<operation>/<target-uuid>`. GET reads and POST changes state.
The authenticated identity always comes from the bearer. A staff account must
also have a matching unrevoked assignment. Empty POST bodies are allowed for
operations without fields.

| Operation | Target and access | Fields or result |
|---|---|---|
| GET inbox | Contributor, own account (session determines scope) | threads, unread and pending counts |
| GET replies | Request owner, request | linked offer UUIDs and availability |
| block, unblock | Contributor, peer | No fields. Blocking cancels pending exchanges. |
| report | Contributor, content UUID | uuid, type, reason, optional details. Use spam, scam, prohibited_item, harassment, inappropriate_content or other. |
| claim, GET evidence | Moderator, report | Claim before reading the reported message. |
| dismiss, remove, suspend | Assigned moderator, report | reason. Suspension requires an account report. |
| reinstate | Moderator, suspended contributor | reason |
| category | Administrator, category | name, active |
| expiry | Administrator, correlation UUID | days from 1 to 3650 |
| publish | Administrator, new policy | type, title, body, version |
| role | System administrator, another verified account | role. Assign contributor to revoke staff access. |
| support | System administrator, administrator | Designate support owner and reassign outstanding requests. |
| deletion | Account owner, request | source android or web, optional reason |
| process | Designated administrator, request | status, note. Move from pending through verified, processing (include retentionUntil), completed. Rejection allowed before processing. |
| backup | System administrator, run UUID | status scheduled with scheduledAt, then running and succeeded or failed. Success requires reference, records, photos. Optional notes. This records the operator's checks. |

## Synchronization

`GET /api/sync/<table>?page=1&pageSize=50&since=<ISO-8601>` applies the same
scope and strict timestamp filter to the page and its `total`. Pages are ordered
by updated_at then uuid, carry hasMore, and allow 1 to 100 items at offsets up to 5000.
Contributors read their account, consents, blocks, requests, offers, acceptances,
deletions, photos, reports, related reviews and replies, plus published policies,
areas and categories. Only participants receive conversations, messages, exchanges
and confirmations. Archived messages have no body. Staff see the report queue
and their own actions as moderators, or pilot settings, policies, areas, categories
and assigned deletion cases as administrators. The system administrator can request
`GET /api/sync/full` with the same parameters for one page of all 23 tables in
a single snapshot. Credential identifiers, email and message text are withheld.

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
goes in `conflicts` and should be pulled again. Use lifecycle commands for other writable tables.

Send `POST /api/sync/<table>` with 1 to 100 commands. Example for message sync

```json
{"items":[{"uuid":"ed70efb2-6299-4a4d-952d-397213926ab3","target":"07ee6b2e-b210-4a7f-b50e-b4ae321837c7","action":"send","updated_at":"2026-12-12T10:00:00Z","data":{"body":"Still available?"}}]}
```

The command UUID is the retry key. Store the resulting entity UUID from
`accepted`. An identical retry returns the earlier receipt in `older`. Reusing
a key with different data returns a conflict. Missing message threads, exchanges,
linked listings and other checked parents appear in `orphans`. A prohibited action
rejects the transaction. State transitions always enforce current permissions.
Use the same target and fields as the operation table above for matching names.

| Resource | Commands |
|---|---|
| account, consent | profile (own UUID, name), consent (privacy policy UUID, purpose and active) |
| policy, policy_acceptance | publish, accept (policy UUID) |
| pilot_area, category | area or category (name, active) |
| staff_role_assignment, setting | role, expiry or support |
| backup_run, account_deletion_request | backup, deletion or process |
| request_reply, conversation | reply (request UUID, offerUuid), conversation (offer UUID) |
| message | send (thread UUID, body), read (message UUID) |
| exchange, exchange_confirmation | open (thread), cancel (exchange), confirm (exchange) |
| review | review (exchange, rating and optional body) |
| report, moderation_action | report or claim, dismiss, remove, suspend or reinstate |
| account_block | block or unblock |

Credential writes are managed by authentication. Photo bytes use the dedicated
upload endpoint. Neither accepts raw row pushes. The server owns all tombstones.

## Operation codes

| Code | Meaning |
|---|---|
| MG-000 | Success |
| MG-001 | Created |
| MG-002 | Healthy |
| MG-400 | Invalid request |
| MG-401 | Missing or invalid bearer session |
| MG-403 | Authenticated but not allowed |
| MG-404 | Route not found |
| MG-413 | Payload too large |
| MG-503 | Database unavailable |
| MG-504 | Configuration error |
| MG-500 | Unexpected server failure |
| MG-502 | Back-end unavailable |
| MG-600 | Sync completed |
| MG-601 | Sync completed with orphan rows or conflicts |
| MG-602 | Unknown sync table |
