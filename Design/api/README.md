# Moth Gold API reference

The API returns a data/feedback envelope for every outcome.

## Synchronization

GET /api/sync/<table>?page=1&pageSize=50&since=<ISO-8601> returns rows visible
to the bearer-token account. Pages are ordered by updated_at, uuid, and
pageSize is capped at 100.

POST /api/sync/<table> accepts {"items": [...]} with 1-100 rows. Rows are
identified by uuid; id and actor fields are server-controlled. Unknown
columns are rejected. A row older than the stored updated_at is returned in
older. A row whose registered parent is absent is returned in orphans and does
not fail the batch. Newer rows are merged idempotently; archived_at is a
soft-delete tombstone.

GET /api/sync/full is restricted to system administrators and returns one
scoped page for every registered table.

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

The registry in moth_gold/table_registry.py is the source of truth for
allowed columns, parent tables, and minimum read/write role. Row ownership and
participation checks are applied by the server. The business specification
does not currently define payloads or predicates for every feature route, so
those routes remain documented as gaps rather than being guessed.
