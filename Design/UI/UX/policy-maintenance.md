# Keep policies current

**Rule:** Before every release that changes the web app, API, database schema or
migrations, authentication, browser storage, hosting/dependencies, or data
retention, compare the live behavior with the Privacy, Terms, Cookies, and Data
Deletion pages and update them in the same release. The product owner must also
review the pages at least quarterly and before opening a new pilot community.

**Why:** users rely on the public disclosures to understand what is collected,
where it goes, how long it remains, and how to exercise their choices. A stale
statement can hide a new tracker, contradict server behavior, or promise deletion
that the actual system does not perform.

## Required review

1. Inventory every browser cookie, localStorage/sessionStorage key, IndexedDB
   database, service worker, and embedded third party from the actual source and
   built output. Update the complete key/third-party lists, not only summaries.
2. Compare API routes, logging, schema snapshots, and all forward migrations.
   Identify which data is currently collected versus merely planned; describe
   purposes, recipients, access controls, retention, backup behavior, and
   deletion limits from verified implementation.
3. Recheck hosting, authentication, email, analytics, payment, and storage
   vendors and their data regions/retention. Do not infer vendor practices from
   a package name alone.
4. Verify the configured public identity and release metadata:
   - App name (`NUXT_PUBLIC_APP_NAME`, e.g., `SaBai`)
   - Official app URL (`NUXT_PUBLIC_APP_URL`)
   - Privacy/support contact email (`NUXT_PUBLIC_CONTACT_EMAIL`)
   - Effective date (`NUXT_PUBLIC_EFFECTIVE_DATE`)
   Confirm that the contact mailbox is monitored and that deletion requests can be
   verified and completed. Keep these values synchronized with the deployment
   environment and see [`policy-inventory.md`](./policy-inventory.md) for the
   full schema, API, storage, and open-decisions evidence trail.
5. Run `corepack yarn test`, `corepack yarn typecheck`, `corepack yarn build`, and
   `corepack yarn generate` in `moth-gold-web`; inspect rendered policy routes
   and confirm placeholder contacts are absent before launch.
6. Obtain legal/privacy owner approval for material changes before deployment.

**Miss →** undocumented storage or a changed server flow makes the policy
misleading; a broken deletion route or unmonitored contact leaves a request
unhandled. Record unresolved items for release approval rather than making an
unsupported promise.
