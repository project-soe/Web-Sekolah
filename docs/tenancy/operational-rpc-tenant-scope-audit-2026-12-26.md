# Audit tenant scope for legacy operational RPCs — 2026-12-26

**Repository:** `project-soe/Web-Sekolah`  
**Supabase project:** `nofznzznzjsvnkrmzpwx`  
**Scope:** Read-only review of live PostgreSQL function definitions and the tenant-scope columns on affected tables.

## Executive summary

Three existing `SECURITY DEFINER` RPCs still authorize through the legacy global `public.has_permission(text)` helper and do not enforce a school boundary internally:

- `public.archive_student(uuid)`
- `public.restore_archived_student(uuid)`
- `public.save_class_attendance(uuid,date,jsonb)`

This is not evidence of a currently exploitable cross-school path today: the live database currently has zero schools, memberships, platform roles, and school domains, and operational records have not been assigned to tenants. It is, however, a **tenant-cutover blocker**. Do not create the first tenant or enable tenant operations until these RPCs and their callers have a tested school-scoped contract.

All seven affected operational tables currently have nullable `school_id` columns: `students`, `student_portal_accounts`, `student_portal_invitations`, `student_class_enrollments`, `class_groups`, `attendance_sessions`, and `attendance_entries`.

## Live function findings

### 1. `archive_student(p_student_id uuid)`

Observed live behavior:

- Calls `public.has_permission('students:delete')`, which resolves legacy global roles through `users`, `user_roles`, `role_permissions`, and `permissions`.
- Selects the target student using only `students.id = p_student_id`.
- Checks portal account, invitation, and active enrollment state using student ID only.
- Updates `students` by ID only.
- Runs as `SECURITY DEFINER SET search_path TO ''`.

Risk at tenant cutover: a caller with the legacy global permission is not required by this RPC to be an active member of the target school or to hold the archive permission in that school. The function also does not assert that related portal/enrollment rows belong to the same school.

### 2. `restore_archived_student(p_student_id uuid)`

Observed live behavior:

- Calls `public.has_permission('students:update')`.
- Updates the student by ID and `archived_at` only.
- Does not verify active school membership or school-specific restore permission.
- Runs as `SECURITY DEFINER SET search_path TO ''`.

Risk at tenant cutover: same global-authorization and unscoped-ID problem as archive. Restore must be scoped to the caller's active school and must not rely on a globally granted legacy permission.

### 3. `save_class_attendance(p_class_group_id uuid, p_date date, p_entries jsonb)`

Observed live behavior:

- Calls `public.has_permission('attendance:take')`; admin visibility uses `public.has_permission('attendance:view_all')`.
- Selects the class group by ID and checks a global permission or a teacher link.
- Creates/selects attendance sessions using `class_group_id` and date.
- Validates active enrollments and students by IDs/class/year, but does not require matching `school_id` across the class, session, enrollment, student, and entry.
- Runs as `SECURITY DEFINER SET search_path TO ''`.

Risk at tenant cutover: class membership and attendance writes are not bound to a tenant. Global role permission or a teacher link is not a substitute for active membership and school-scoped authorization. The session conflict key and every read/write path must be reviewed against the intended tenant uniqueness model before changing this RPC.

## Required replacement contract

A future forward-only migration should replace these functions only after migration-ledger reconciliation and verified DB + Storage backup/restore.

1. Accept a `p_school_id uuid` only as a selector from trusted server-side school context. It is not an authorization credential.
2. Independently require `auth.uid()` and an active membership in `p_school_id`, using the canonical school permission helper (for example `has_school_permission(p_school_id, '<permission>')`) for the exact action.
3. Apply school scope to every target and related row: student, class group, enrollment, portal account/invitation, attendance session, and attendance entry.
4. Verify cross-table relationships remain inside the same school. Do not trust a caller-supplied student/class/session ID to prove ownership.
5. For teacher attendance, require both the school's attendance permission and the teacher-to-class assignment to match the same school; define explicitly whether school admins with `attendance:view_all` may record attendance.
6. Preserve existing business invariants: archive preconditions, invitation/portal-link restrictions, enrollment checks, attendance date window, draft-only writes, payload validation, duplicate-student rejection, and transactional rollback.
7. Preserve least-privilege EXECUTE grants. Because these functions are `SECURITY DEFINER`, review function ACLs explicitly and do not broaden `PUBLIC`/anon execution.
8. Update server actions/routes to pass the trusted school context and reject absent/mismatched school context. A hostname lookup alone must never grant membership.
9. Add two-school database regression tests: allowed same-school operation; denied cross-school student/class/session IDs; denied inactive/non-member user; denied wrong school permission; denied mismatched related rows; and rollback on invalid attendance payload.

## Deployment and sequencing gates

- Migration ledger remains unreconciled: the latest production version is `20261219093610`; the fresh read-only inventory has 67 GitHub migration files, 68 production ledger rows, 62 exact matches, 5 GitHub-only versions, and 6 production-only versions.
- The fresh DB + Storage backup and isolated restore proof are still missing.
- Do not run `supabase db push`, repair ledger rows, apply these RPC changes, create a school, assign memberships, or backfill `school_id` until the backup/restore and migration-history gates are satisfied.
- Do not backfill existing null `school_id` values by guessing. Tenant assignment requires an explicit, reviewed mapping from authoritative school ownership data.

## Verification performed

Read-only live queries on 2026-12-26 confirmed the three function definitions, `SECURITY DEFINER` status, empty search path, and nullable `school_id` columns on the seven tables listed above. All three functions are executable by `authenticated` and `service_role`, but not by `anon`; their ACLs do not grant `PUBLIC` execution. The live `has_permission(text)` definition authorizes through the legacy global role tables; it does not check `school_memberships`.

No production SQL, data, Auth, Storage, or ACL was changed during this audit.
