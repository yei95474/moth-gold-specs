# LE2 Activity 4 traceability

The basis for this audit is the LE2 Secure Architecture PDF, Activity 4, the
adopted `Analysis/business-logic-v1.1.md`, the `v1.0.0.sql` schema snapshot,
and the `v1.0.1.sql` forward migration.

| Requirement | Implementation and verification | Remaining work |
| --- | --- | --- |
| Public discovery, policy reads | Health and guest offer discovery reach production Supabase through Nuxt and Flask. The policy endpoint filters for published, currently effective, unarchived rows. Production has zero such policy rows. | Publish team-approved database policy records before testing a populated policy response. |
| Google sign-in and eligibility | Contributor authorization already checks active account, contributor role, and verified eligibility, using a temporary server-configured bearer mapping. | Google sign-in, approved pilot rule, and a controlled deployment test identity. |
| Offer and request management | Batch create and list routes exist. Scoped offer/request read sync routes are allow-listed by Nuxt. | Live positive contributor tests, listing edit/close/renew lifecycle, optional photos, linked-offer replies and availability. |
| Inbox, exchanges, reviews | The schema records conversations, messages, exchanges, two confirmations and reviews. | Feature endpoints, participant read scope, and atomic completion/cancellation for goods offers. |
| Safety and platform operations | The schema records reports, moderation actions, blocks, role assignments, deletion requests and backups. | Feature endpoints and transactional side effects, delegated staff visibility, support ownership and retention decisions, and a test restore procedure. |
| Scoped pull, count, and paging | Owner scope and `since` apply before both the exact count and page query. A live request without a bearer receives MG-401. Fixture tests exercise a signed contributor. | Signed production read tests, participant/join-based read scopes, and positive live tests for records outside the owner-scoped tables. |
| Sync push | Production listing sync restricts offers to title/description edits or owner closure and requests to owner closure. The database checks account eligibility, ownership, listing state, parents, and version. A synthetic contributor verified both write routes through the live proxy. Older rows, orphans, and concurrent state conflicts are reported separately. | A normal contributor sign-in flow, participant-scoped write contracts, and other feature lifecycle operations. |
| Admin full sync | The API checks the system-administrator role and currently returns pages for administrative tables. | Define and implement recovery access and pagination for other tables. Full sync remains outside the web proxy allow-list. |

## Database and code drift

The production Flask role received column-level access for health and guest offer
search during LT8. LE2 migration `v1.0.1.sql` adds the eight columns needed for
policy reads. Neither migration introduces anonymous access or disables RLS.
Production has `v1.0.2.sql` for listing version protection and
`v1.0.3.sql` for the restricted update function. `v1.0.4.sql` records the
column privileges used in the production rollout. The full baseline remains
`v1.0.0.sql`.
