# Policy Evidence Inventory

**Purpose:** Engineering evidence trail backing the public Privacy, Terms, Cookies, and Data Deletion pages in `moth-gold-web`. Keep public policy prose accessible for general readers, and record technical details here when reviewing or updating disclosures per [`policy-maintenance.md`](./policy-maintenance.md).

**Last verified against:**
- `moth-gold-specs/Analysis/business-logic-v1.1.md`
- `moth-gold-specs/Design/db-schema/v1.0.0.sql`
- `moth-gold-api` (`app.py`, `moth_gold/auth.py`, `moth_gold/listings.py`, `moth_gold/database.py`, `moth_gold/supabase_client.py`)
- `moth-gold-web`

---

## 1. Database Schema Inventory (`v1.0.0.sql`)

The baseline PostgreSQL schema defines **23 tables** in the `public` schema, all with Row Level Security (RLS) enabled and no `anon`/`authenticated` policies (direct client table access is denied by default; the API connects with a service-role client). Presence in `v1.0.0.sql` is a design baseline and does not mean every table is populated or exposed by the live API.

| Domain | Tables |
| --- | --- |
| Identity and onboarding | `account`, `credential`, `consent`, `policy`, `policy_acceptance`, `pilot_area`, `staff_role_assignment` |
| Configuration and operations | `category`, `setting`, `backup_run`, `account_deletion_request` |
| Listings | `photo`, `offer`, `request`, `request_reply` |
| Inbox, exchange, and trust | `conversation`, `message`, `exchange`, `exchange_confirmation`, `review` |
| Moderation | `report`, `moderation_action`, `account_block` |

### Notable Schema Rules
- `account.display_name` is the only public profile field; email, phone, and exact location are not public profile fields.
- `credential` stores `provider` (`google`), `provider_subject`, and private `email` / `email_verified_at`.
- `archived_at` implements soft deletion across synced tables; normal reads gate on `archived_at IS NULL`.
- `account_deletion_request` tracks `source` (`android`, `web`), `status` (`pending`, `verified`, `processing`, `completed`, `rejected`), `reason`, `assigned_to`, `verified_by`/`verified_at`, `processed_by`/`processed_at`, `retention_until`, and `resolution_note`.
- `cookie_consent` is **not** in `v1.0.0.sql` yet; browser cookie preferences remain client-only behind `saveCookieConsent` in `moth-gold-web/utils/cookie-consent.ts` until a backend contract and migration add it.

---

## 2. Current API Behavior (`moth-gold-api`)

### Live Endpoints
- `GET /api/health`: selects `uuid` (`limit 1`) from `setting` to verify Supabase connectivity.
- `GET /api/offers`: unauthenticated public discovery of `offer` rows where `status = 'active'`, `archived_at IS NULL`, `expires_at > now()`, owner `account.account_status = 'active'`, and `pilot_area.is_active = true`. Omits flat `owner_uuid` and `pilot_area_uuid` columns and instead returns `owner: { uuid, displayName }` and `pilotArea: { uuid, name }` alongside `uuid`, `category_uuid`, `kind`, `title`, `description`, `price_amount`, `currency_code`, `status`, `published_at`, `expires_at`, and `created_at`.
- `GET /api/requests`: requires contributor auth (`require_contributor`), returns `open`, non-expired, non-archived `request` rows using the same owner/pilot-area projection.
- `POST /api/offers/batch` and `POST /api/requests/batch`: require contributor auth, active `account_status`, `account_role = 'contributor'`, `eligibility = 'verified'`, assigned `pilot_area_uuid`, and `policy_acceptance` of the latest published `terms` and `community_rules` policies. Validates client-generated UUIDs, active `category_uuid` values, and `setting` (`feature = 'marketplace'`, `name = 'listing_expiry_days'`), stamps `owner_uuid`, `pilot_area_uuid`, `created_by`, and `expires_at` server-side, and inserts idempotently (`on_conflict=uuid`).

### Authentication, Secrets, and Logging
- **Authentication** uses Google via Supabase Auth. Production rejects temporary bearer fixtures. The server validates the session and resolves the Google identity to an existing marketplace credential. Sign-in alone does not establish eligibility. The Google provider was disabled during the production check on 13 December 2026.
- **Database credentials:** `moth_gold/supabase_client.py` reads `SUPABASE_URL` and `SUPABASE_KEY` (`require_server_key=True` enforces a `service_role` JWT or `sb_secret_` key). Keys and tokens are server-side secrets and must never be sent to clients or logged.
- **CORS:** Configured via `CORS_ORIGINS` on `/api/*` with `supports_credentials=False`.
- **Logging:** Flask logs `DatabaseConfigurationError`, `DatabaseRequestError`, and unhandled exceptions. No application analytics, request-history table, or configured platform log retention exists in the API source.

### Implemented scope and remaining limits

The [API reference](../../api/README.md) describes scoped sync, replies, messages, exchanges, reviews, moderation, blocking, private photos, deletion processing and staff operations. See the [production evidence](../../api/le2-production.md) for the distinction between deployed routes and signed-in verification.

- Public deletion requests use email. Authenticated deletion operations archive records. A retention date does not run an automatic purge.
- Backup records track operator work. Scheduling, backup storage and restore verification require the [recovery procedure](../../api/recovery.md).
- Cookie preferences remain browser-local. No server-side cookie consent table was added.
- The private sync receipt table stores replay metadata including actor IDs, command fingerprints and results. Include it in retention and recovery review.

---

## 3. Web App Browser Storage Inventory (`moth-gold-web`)

| Storage | Key | Value / Structure | Written When |
| --- | --- | --- | --- |
| `localStorage` | `mg.cookie-notice.dismissed` | String `'true'` (legacy `mg.` prefix retained for compatibility) | Dismissing the one-time cookie notice OR saving preferences in Manage cookies (`saveCookieConsent`) |
| `localStorage` | `mg.cookie-consent.v1` | JSON `{ necessary: true, functional: boolean, analytics: boolean, marketing: boolean, updatedAt: string }` | Saving preferences in Manage cookies (`saveCookieConsent`) |
| `sessionStorage` | `sabai.contributor-auth` | Supabase session | Contributor sign-in |
| `sessionStorage` | `sabai.contributor-auth-code-verifier` | PKCE verifier | Starting the Google redirect |


---

## 4. Third-Party Boundaries

- **Supabase:** PostgreSQL + PostgREST over HTTPS used by `moth-gold-api`; private listing-photos bucket for JPEG uploads and Supabase Auth for sessions.
- **Vercel:** Specified hosting/deployment platform for `moth-gold-web` and `moth-gold-api`; infrastructure/security request logging behavior and retention require verification before launch.
- **Google:** OAuth identity provider. The web client checks provider availability before redirecting.
- **Visitor's email provider:** `/data-deletion` builds a `mailto:` link that opens in the visitor's own email client; the web app does not transmit the message.

---

## 5. Open Launch & Legal Decisions

1. **Production app URL** (`NUXT_PUBLIC_APP_URL`) — live deployment at `https://moth-gold-web.vercel.app`.
2. **Monitored privacy/support email** (`NUXT_PUBLIC_CONTACT_EMAIL`) and named support/privacy owner responsible for verifying and processing deletion requests.
3. **Retention periods** for accounts, messages, reports, backups, and deleted/archived records (`setting` / `account_deletion_request.retention_until`), plus backup purge behavior.
4. **Hosting & database regions and log retention** for Vercel and Supabase.
5. **Legal entity, governing law, and regulatory compliance** including the Philippine Data Privacy Act of 2012 (RA 10173), verification procedures, and response deadlines.
6. **Seller model & marketplace compliance** under the Philippine Internet Transactions Act (RA 11967) and Google Play UGC / Account Deletion policies.
7. **User content licence scope/duration**, **age limits**, limitation of liability, warranty, indemnity, and dispute resolution terms.
