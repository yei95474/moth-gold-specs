# LE2 Activity 4 verification

Verified 13 December 2026, Manila time. Scope is the protected Vercel project
`moth-gold-le2-hosted-test` and isolated Supabase project `moth-gold-le2-test`.
No production promotion. The backend is Flask behind the H3 proxy. The protected
build uses the contributor static page, a test-only, token-checked database
adapter and temporary synthetic accounts. No test session keys are in this file.

[Protected deployment](https://moth-gold-le2-hosted-test-ho9lb32fa-yei95474s-projects.vercel.app/contributor)
with ID `dpl_65Vye2mhsnu7e3muDDNK1A5jftgZ`. The deployed application uses the
migrations through v1.0.23. The preview-only adapters are separate from the
normal service-role grants. Apply versioned SQL in numeric order.

| Business logic v1.1 | Observations |
|---|---|
| Identity and discovery | Protected URL requires Vercel access. Direct Flask health returned 403. Proxy health returned 200. Missing bearer returned 401. Google sign-in returned to the exact contributor callback and loaded offers on this deployment. Signed out and archived the temporary link. Role tests used eight synthetic sessions, all revoked. |
| Offers and requests | Created both listings, linked an offer, rejected another reader, checked renewal by owner and denied a duplicate extension. Concurrent owner changes succeeded and repeated writes returned stored versions. Cross-owner writes returned 403. |
| Conversations and reviews | A recipient saw the unread count and a repeatable read receipt. The sender could not mark read. An unrelated member got no messages. Concurrent confirmations produced one pending and one completed result. A race between two goods exchanges produced one winner and one cancellation. Confirmed services stayed discoverable. A completed exchange allowed a review. |
| Moderation | Claim required before viewing a reported message. Removal hid the body. Block and suspension prevented continuation of pending exchanges. Reinstatement restored access without reviving cancelled exchanges. Dismissal and removal were audited. Removing an offer cancelled its pending exchange and removed it from search. |
| Staff and deletion | Assigned a moderator and administrator, set the support owner, changed expiry, published policies and managed categories. Revoking a staff assignment denied the next privileged request. Separate web and Android source requests completed. Unassigned staff and skipped verification were rejected. Archived accounts lost access. These were API tests, not device tests. |
| Recovery | Private Storage upload, retrieval, invalid input and non-owner denial passed. Run abbb0dc0-95cc-421b-bedf-05f964eb2637 restored a synthetic record and JPEG to a different listing. Compared the supplied fields and re-fetched image bytes. See the [recovery procedure](recovery.md). |
| Sync | Paged all 23 tables in one system-admin request after replacing a 23-call implementation that returned 502. Denied full sync to a contributor. A mixed message batch accepted the valid command and reported the orphan. Repeat, changed-payload collision, since, paging, scope, 100 accepted for processing and 101 rejected all passed. |
| Automated checks | 97 API tests (including four protected-preview checks) and 13 web tests passed. Nuxt type checking passed. The Python suite reported a gotrue dependency deprecation warning. |

## Boundaries and decisions

* Use the [API contract](README.md) for scoped routes and operation codes. Raw
  credential writes remain with Auth. Photos go through a verified upload.
  State changes use actions instead of accepting client-supplied role or status columns.
* The preview used synthetic staff and retention dates. Pilot admission criteria,
  named support owner, retention windows, purge rules and final policy copy
  still require team decisions. Account deletion archives data. No timed purge
  was enabled. Do not use test values as policy.
* The recovery exercise tests application data and Storage. It does not prove
  point-in-time recovery of a whole managed Supabase project. No production
  backups or settings were changed.
* A passing preview does not establish deployment of these changes in production,
  publication to GitHub or email submission.
