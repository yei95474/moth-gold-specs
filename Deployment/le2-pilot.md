# SaBai pilot setup

Use [the adopted business logic](../Analysis/business-logic-v1.1.md) and the
[policy review checklist](../Design/UI/UX/policy-maintenance.md) before opening
participation. Google configuration is independent of the following steps.

1. Run [the status query](le2-pilot-status.sql) as a database operator.
   Categories and expiry are shared across the marketplace. A null pilot name
   means no unarchived area exists. A missing role or policy needs attention.
2. Obtain the approved area, eligibility rule, ordered category list and expiry.
   In a working copy of [the setup transaction](le2-pilot-setup.sql), replace
   the input marker with four SET LOCAL statements. For example, the following
   values are synthetic test data only.

   ```sql
   SET LOCAL sabai.pilot='Synthetic';
   SET LOCAL sabai.categories='["Alpha","Beta"]';
   SET LOCAL sabai.days='30';
   SET LOCAL sabai.eligibility='test';
   ```

   Review the transaction with ROLLBACK before committing. A successful commit
   activates the supplied area and categories. Rerunning the same values keeps
   existing IDs. A conflicting setup raises an error. Review different names,
   ordering or lifetimes with the administrator before changing existing rows.
3. The eligibility setting records the operator rule. It does not automatically
   verify student enrollment or grant access. Verify membership under the
   agreed rule before linking an identity, assigning its pilot area and marking
   eligibility verified. Do not use an email domain alone as proof.
4. Confirm the people responsible for administration, moderation, support and
   backups. A trusted operator must bootstrap the first system administrator
   with both an account and matching role assignment. Use authenticated staff
   operations for subsequent assignments. Confirm the deletion mailbox is
   monitored before designating its owner. Keep identities out of this repo.
5. Review retention periods, backup handling and approved policy versions.
   Publish terms, community rules, privacy notice and support contact through
   the administrator workflow. Check each public policy endpoint against the
   approved copy. Each posting contributor must accept current terms and rules.
6. Run the status query again. Verify with a guest and two approved contributors
   through the production proxy once Google is enabled. Follow the pilot
   acceptance checks in the business logic and retain redacted evidence.

The report counts currently discoverable offers by verified owners, distinct
nonremoved requests with at least one linked reply, and completed exchanges
attributed to their original offer area. Closed requests still count when they
have a linked reply. These are current database counts, not daily event totals.
