# LE2 production verification

13 December 2026, Manila time. All three LE2 branches were fast-forwarded
to main. The initial release used API d320f6a and web 2242a52.
Web 0d2ecbe adds a provider availability check before the OAuth redirect.

## Verified

- Production Supabase applied v1.0.5 through v1.0.24 in a transaction.
  The dashboard also enabled receipt row security, recorded as v1.0.25.
  All 16 tested API functions permit service_role and deny direct execution
  by anon and authenticated. The listing-photos bucket is private and JPEG-only.
- A transaction created temporary accounts and exercised policy acceptance,
  messaging, recipient receipts, exchange completion, review submission,
  moderation, administrator versus contributor sync and a deletion request.
  The transaction rolled back. Zero active marketplace accounts remained.
  This exercised SQL as the database operator, without OAuth.
- The first live release returned 200 for health and guest search. Of 65
  proxy checks, 58 protected requests returned 401 without a session and five
  missing policies or photos returned 404. The direct API health route returned
  403 without proxy credentials. The contributor page loaded on the live domain.
- Local API tests passed 94 checks. Four preview-only checks were skipped
  because their synthetic sessions had been revoked. The web suite passed
  13 tests and type checking.

## Pending verification

Google was disabled and this dashboard role could not edit redirect URLs.
An owner must configure the production Google client and allow the live
contributor callback. Test a linked, approved contributor through the live proxy
after the owner change. Positive signed-in checks in the protected preview
are separate evidence.

No active pilot area, category, expiry setting, support owner or published
database policy existed during verification. The team must approve the
pilot, account eligibility, operator assignments, policies and retention
periods before opening participation. Do not copy test policies or staff
accounts to production. No production backup restore was attempted.
