# Public admissions, portal registration, and invitation RPC audit — 2026-12-28

**Source:** live PostgreSQL function definitions, ACLs, column inventory, and read-only row counts.  
**Scope:** ten remaining public/token and invitation RPCs from the 44-function SECURITY DEFINER inventory.

## Executive findings

The token-based public workflows contain several good controls: 64-character lowercase hexadecimal capability tokens, SHA-256 token-hash storage, email binding where applicable, expiry and one-time claim checks, row locking during claim/finalize, admission upload quotas, file MIME/size checks, and IP/application rate limits for admissions submission/tracking.

Those controls do not yet create a school boundary. The relevant tables have nullable `school_id` columns, but the reviewed functions do not scope reads/writes by school or populate the school identifier on new rows. The current production rows remain unassigned.

Read-only counts on 2026-12-28:

| Table | Rows | Rows with NULL school_id |
|---|---:|---:|
| `admissions_settings` | 1 | 1 |
| `admission_applications` | 7 | 7 |
| `admission_documents` | 19 | 19 |
| `admission_document_upload_authorizations` | 27 | 27 |
| `admission_status_events` | 8 | 8 |
| `student_portal_accounts` | 2 | 2 |
| `student_portal_invitations` | 7 | 7 |
| `student_portal_registration_requests` | 0 | 0 |
| `teacher_account_invitations` | 2 | 2 |
| `teacher_user_links` | 2 | 2 |

These are point-in-time counts, not ownership assignments. Do not infer which future school owns these records from domain, school name, department, or invitation text.

## 1. Public admissions workflow

### `submit_admission_application(...)`

- Executable by `anon`, `authenticated`, and `service_role`.
- Reads the single `admissions_settings` row using `id = true`; it does not select by school.
- Validates application fields, checks that a selected department is published, but the department lookup is by `id` and `is_published` only; it does not require a matching school.
- Applies global IP and normalized-phone rate limits.
- Hashes the supplied 64-hex tracking token and inserts an application without setting `school_id`.

**Tenant blocker:** a public hostname must resolve the school on the trusted server path; the function must validate that school's active admissions settings and that the selected department belongs to the same school. The application, event, document, and upload-authorization rows must inherit and enforce the same `school_id`. Keep a global abuse-control dimension as defense in depth; do not let a caller select another school's settings or department by ID.

### `track_admission_application(text,text)`

- Executable by `anon`, `authenticated`, and `service_role`.
- Requires a valid application-number shape and 64-hex token, applies IP and application rate limits, and returns only application number, status, created/reviewed timestamps, and status history.
- Matches both application number and SHA-256 token hash. It does not return applicant PII or document paths.

**Assessment:** the capability-token pattern is appropriately narrow in the current single-tenant flow. Tenant cutover must preserve it and additionally bind the application to the school resolved by the public hostname or an equivalent trusted context. Never accept a school ID from an unauthenticated request as authorization.

### `create_admission_document_upload(...)`

- Executable by `anon`, `authenticated`, and `service_role`.
- Requires application number plus tracking token; only allows applications in submitted/verified states.
- Limits total documents, per-type documents, and pending upload authorizations; creates a random object path under the application UUID and stores a one-time authorization.

**Assessment:** application-token binding and random object naming are useful controls. Tenant cutover must check that the application and authorization share the same school. The path is not an authorization by itself.

### `can_upload_admission_document(text)` and `can_cleanup_admission_document_upload(text)`

- Both are executable by `anon`, `authenticated`, and `service_role`.
- Upload checks for a matching unused, unexpired authorization by exact object path.
- Cleanup checks for a matching unused authorization by exact object path; it intentionally does not require the upload authorization to remain unexpired so abandoned pending uploads can be cleaned up.

**Assessment:** these boolean helpers are capability checks and should remain narrow. In the tenant model they must resolve the authorization through its application and school. Do not expose broad application/document metadata through these helpers.

### `finalize_admission_document_upload(...)`

- Executable by `anon`, `authenticated`, and `service_role`.
- Revalidates application number and tracking token, submitted/verified state, exact pending upload authorization, and stored object metadata (MIME and size).
- Inserts the document row and consumes the upload authorization atomically.

**Tenant blocker:** add same-school checks across application, authorization, object metadata mapping, document, and any school context. Preserve the atomic consume-once behavior and existing MIME/size limits.

## 2. Student portal registration and invitation claim

### `submit_student_portal_registration(text,text,date)`

- Requires `auth.uid()`, an eligible inactive/non-deleted user, and no existing student portal link.
- Uses the authenticated user's email and inserts a registration request.
- The function has no school selector/context parameter and does not set `school_id` on the request.

**Tenant blocker:** registration must be bound to the school whose public hostname/registration flow the user used, using trusted server context and a same-school identity match during approval. Do not perform a global NIS/name/date-of-birth match across all schools.

### `claim_student_portal_invitation(text)`

Positive controls:
- Requires an authenticated caller with an inactive, non-deleted application user.
- Requires a 64-hex token and matches its SHA-256 hash.
- Locks the invitation row, requires it to be unclaimed and unexpired, and binds the authenticated email to the invitation email.
- Requires an active student, prevents duplicate student/user links, claims the invitation, activates the user, and assigns the legacy global `siswa` role.

Tenant gaps:
- Does not assert `auth.users.email_confirmed_at` inside the function (unlike the teacher claim function); confirm the auth flow and consider enforcing verified email at the database boundary.
- Does not verify that invitation, student, and portal-account rows belong to the same school.
- Inserts `student_portal_accounts` without setting its existing `school_id` column.
- Assigns a global `user_roles` role rather than a school membership role.

**Tenant blocker:** retain the token/email/one-time semantics, add same-school validation, set the account's school identity from the invitation/student relationship, and create the correct school membership/role rather than relying on global `siswa` role assignment. Do not let a claimed invitation implicitly grant membership to another school.

## 3. Teacher invitation validation and claim

### `validate_teacher_account_invitation(text,text)`

- Executable by `anon`, `authenticated`, and `service_role`.
- Returns only a boolean.
- Checks 64-hex token, normalized email, token hash, unclaimed/unrevoked state, and expiry.

**Assessment:** narrow validation response is appropriate. Keep it non-enumerating and do not expand it to return teacher or school details. Bind validation to the invitation's intended school context when the UI is tenant-aware.

### `claim_teacher_account_invitation(text)`

Positive controls:
- Requires authenticated caller and verified auth email.
- Requires 64-hex token; locks an unclaimed, unrevoked, unexpired invitation.
- Binds auth email to invited email.
- Rejects existing teacher/user links, active/deleted users, or users with existing global roles.
- Inserts teacher link and legacy global `guru` role, activates the user, and marks invitation claimed.

Tenant gaps:
- Does not verify that invitation and teacher belong to the same school.
- Inserts `teacher_user_links` without setting its existing `school_id` column.
- Assigns a global `user_roles` role rather than a school membership role.

**Tenant blocker:** preserve the verified-email and single-claim controls; verify teacher/invitation school equality; set the linked row's school ID; and establish only the intended school membership and teacher role.

## 4. Function ACL classification

| Functions | Current executable roles | Intended access class |
|---|---|---|
| `submit_admission_application`, `track_admission_application`, `create_admission_document_upload`, `can_upload_admission_document`, `can_cleanup_admission_document_upload`, `finalize_admission_document_upload` | anon, authenticated, service_role | Public applicant capability flow; preserve token and rate-limit boundaries |
| `validate_teacher_account_invitation` | anon, authenticated, service_role | Public boolean invitation validation; do not disclose identity data |
| `claim_student_portal_invitation`, `claim_teacher_account_invitation` | authenticated, service_role | Authenticated one-time claim only |

Do not revoke anonymous grants wholesale: the admissions capability flow intentionally supports unauthenticated applicants. Review each function independently and preserve service-role behavior only where the application actually requires it.

## 5. Required tenant-aware design

1. Resolve the school from the trusted request hostname in server code; the SQL function must still verify the selected school is active and all related rows belong to it.
2. For admissions, use school-scoped settings and departments; persist `school_id` on application, status event, document, and upload authorization rows.
3. Keep applicant capability tokens scoped to one application and one school; never turn a token into general school access.
4. For student/teacher invitation claim, preserve hashed high-entropy token, email binding, expiry, row locking, and one-time use; add same-school ownership checks and school membership creation.
5. Avoid global role assignment for school-level student/teacher accounts. Keep platform roles separate.
6. Add two-school tests for cross-school application/department IDs, invitation/student/teacher mismatch, expired/reused token, wrong email, unverified email, inactive school, and partial-write rollback.
7. Reconcile existing unassigned rows only after legal owner mapping, fresh DB + Storage backup, isolated restore proof, and a reversible migration plan.

## Production safety

This audit used read-only SQL. It did not modify applications, invitations, users, Auth settings, Storage objects, policies, function ACLs, or migrations. No school was created and no `school_id` was backfilled. The production migration-ledger discrepancy and fresh DB + Storage backup/isolated restore gates remain in force.
