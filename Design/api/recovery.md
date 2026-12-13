# LE2 recovery procedure

The system administrator owns the backup and records each run through
`POST /api/actions/backup/<run-uuid>`. Keep credentials out of run references.
A scheduled row tracks operator work. It does not launch a backup job.

1. In the operations console, configure backups for the approved interval.
   Register the scheduled time in UTC. Mark the run running when the backup starts.
2. Export a consistent database snapshot, including the private command receipts
   and deletion decisions, and copy the private listing-photos objects separately.
   Inventory object paths, sizes and SHA-256 hashes. Store the manifest and
   protected copies outside the source project. Restrict access to recovery staff.
3. Check the latest successful console job against the scheduled time and
   compare the manifest with stored records. Record a failed status on any
   missing artifact. Never treat an API success code as proof of backup integrity.
4. Restore to a separate, empty test project with outgoing integrations disabled.
   Restore migrations, rows and objects. Compare counts and hashes. Apply later
   deletion decisions and retention deadlines before granting any user access.
   Check archived users cannot sign in, archived photos cannot be fetched, and
   a valid owner can recover the listing with its image.
5. Record succeeded only after verifying both types of data. Include the
   non-secret reference, records, photos and scope in notes. Review via
   `GET /api/sync/backup_run`. Keep or retire the test copy under the
   approved retention schedule.

## Protected-preview drill

The test used an in-memory ZIP containing the API listing and a synthetic
16 by 16 JPEG downloaded from the private bucket through the proxy. The archive
was reopened and both entries compared before restoring to a second UUID.
The test compared the new listing's supplied business fields and JPEG bytes
against the originals. The original row remained intact. No external copy
was retained. This drill covers one record and one image.

Run `abbb0dc0-95cc-421b-bedf-05f964eb2637` has archive SHA-256
`c0b710a33b9f1a5b7a4ca435d9654261029ac40a675bf444a5d49e56bf653ea0`.
