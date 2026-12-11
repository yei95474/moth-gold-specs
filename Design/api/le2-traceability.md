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
| Sync push | Existing batch size and UUID checks, orphan reporting and stale-write handling have fixture coverage. A stale write targeting someone else's row now receives MG-403 without a stored row in the response. | Database-side last-write-wins for concurrent writes, write-specific column contracts, relationship validation and verification of request-time bounds. The web proxy does not expose generic sync push. |
| Admin full sync | The API checks the system-administrator role and currently returns pages for administrative tables. | Define and implement recovery access and pagination for other tables. Full sync remains outside the web proxy allow-list. |

## Database and code drift

The production Flask role received column-level access for health and guest offer
search during LT8. LE2 migration `v1.0.1.sql` adds the eight columns needed for
policy reads. Neither migration introduces anonymous access or disables RLS.
The production grants do not yet cover a complete signed-in sync or write flow.
The forward migration is a grant patch. The full baseline remains `v1.0.0.sql`.
