# Tenant direct-table server-action cutover audit — 2026-12-30

**Scope:** source review of selected attendance, student, class, gallery, teacher, and school-profile server actions on `main`. This is a static code-path audit, not a live browser test or proof of a production exploit.

## Executive summary

The tenant session helpers are implemented, but the reviewed direct-table server actions still authorize with the legacy global `getSession()` / `can()` model. Their Supabase queries frequently address rows by globally unique IDs or singleton keys without a `school_id` predicate. That can be acceptable only while the current single-school legacy access model and database policies remain in place; it is not a safe tenant cutover pattern.

Do not replace the caller checks alone. The application authorization, RLS policies, RPCs, Storage policies, and same-school parent/child relationships must change as one tested boundary. Existing policies are permissive by default and combine with OR semantics, so adding a restrictive-looking tenant policy alongside an old permissive policy does not close the old access path.

## 1. Attendance actions

Files:
- `src/features/attendance/actions.ts`
- `src/features/attendance/admin-actions.ts`

Observed:
- Teacher draft/save and submit actions authorize using global `attendance:take` / `attendance:submit`, then call `save_class_attendance` and `submit_class_attendance`.
- Admin correction and lock actions authorize using global `attendance:correct` / `attendance:lock`, then call `correct_attendance_entry` and `set_attendance_session_lock`.
- IDs and dates are validated at the server-action boundary, but the caller does not resolve a school context or pass a server-derived school selector.

Cutover requirements:
- Resolve active school membership and exact school permission before the action.
- Each RPC must independently validate active membership and permission, scope attendance session, class, teacher assignment, entries, and students to the same school, and reject cross-school IDs.
- Preserve the existing attendance invariants: draft/submitted/locked state transitions, teacher assignment, and correction audit trail.
- Test unauthorized non-members, inactive memberships, wrong permissions, and school A IDs supplied by a school B member.

## 2. Student actions

File: `src/features/students/student-actions.ts`

Observed:
- `saveStudent`, lifecycle transition, archive, and restore use the legacy global session and permissions.
- Direct reads, inserts, updates, and archive/restore RPC calls do not pass a school selector in the action.
- Student department and class/enrollment relationships are accepted from form data and must be checked for same-school ownership at the database boundary.

Cutover requirements:
- Use school-scoped permissions for create/update/delete and lifecycle operations.
- Scope student reads/writes by school; validate department, enrollment, class, and linked account ownership in the same school.
- Keep archive semantics (do not convert archive into destructive deletion).
- Ensure archive/restore and lifecycle RPCs independently enforce the school boundary.

## 3. Class and academic-year actions

File: `src/features/students/class-actions.ts`

Observed:
- Academic-year and class-group actions use a local helper based on global `getSession()` / `can()`.
- Direct table operations target academic years and class groups by global singleton/UUID values.
- Promotion, graduation, and student assignment use privileged RPCs; the action passes source/target IDs but no school context.
- Assignment flows read active academic year and target/source records without school filters.

Cutover requirements:
- Replace the helper with school-scoped permission checks only as part of a coordinated data/RLS/RPC migration.
- Scope academic year, class group, enrollment, department, teacher, and student joins to the same school.
- Preserve atomic activation, capacity enforcement, duplicate-enrollment protection, promotion, and graduation invariants.
- Verify concurrent operations independently for each tenant.

## 4. Gallery and teacher content actions

Files:
- `src/features/content/gallery-actions.ts`
- `src/features/content/teacher-actions.ts`

Observed:
- Both use global permissions and direct row reads/writes by UUID.
- Gallery writes create image metadata and upload to the public `media` bucket using category-first object paths (for example, the resource category is the first path segment).
- Teacher writes upload photos to the same bucket and can remove a previous object after the database update.
- Gallery image delete reads the image, its parent gallery, deletes metadata, and removes the Storage object. These related operations must remain same-school.
- Current Storage policy audit confirms media permissions are global-folder based and not school-membership based.

Cutover requirements:
- Use exact school permissions for gallery/teacher CRUD and publication.
- Validate gallery-image-to-gallery and teacher-to-school ownership before database or Storage side effects.
- Introduce a canonical school-prefixed object path only with a coordinated migration of existing paths and policies; do not infer ownership from a path alone.
- Make upload, metadata insert, cover-path update, old-object removal, and rollback behavior safe against cross-school IDs and partial failures.
- Keep public-download semantics explicit: a public bucket's object retrieval is not protected by authenticated SELECT RLS.

## 5. School profile and identity actions

Files:
- `src/features/school/actions.ts`
- `src/features/school/profile-actions.ts`

Observed:
- Both authorize through the legacy global `school:update` permission.
- Both update singleton rows using `id = true` and do not derive a tenant selector.
- A tenant design must decide whether these become per-school records or remain platform-level configuration; silently retaining a global singleton would make school identity/profile shared across tenants.

Cutover requirements:
- Define the data cardinality and migration/backfill strategy before changing these actions.
- For per-school settings, use school-scoped rows and exact school permissions with RLS and same-school enforcement.
- Keep genuinely platform-wide configuration behind explicit platform-role authorization, not legacy global permissions.

## 6. Cross-cutting implementation and test rules

1. Hostname resolution selects a school; it does not grant membership. Use `getSchoolSession()` / `requireSchoolPermission()` for school workflows.
2. The server may pass a school ID only when it comes from trusted resolved session context. A caller-supplied `school_id` is never authority.
3. Each privileged RPC must independently validate active membership, exact permission, and every row's school ownership.
4. Direct-table RLS policies must constrain SELECT, INSERT, UPDATE (`USING` and `WITH CHECK`), and DELETE. Remove or replace old permissive global policies; do not merely add tenant policies alongside them.
5. Composite foreign keys and same-school parent/child checks must cover every relation touched by a workflow.
6. Storage authorization must bind the authenticated member, school, resource permission, parent row, and object path. Upsert flows require the complete INSERT + SELECT + UPDATE policy set.
7. For each workflow, test same-school success, non-member/inactive-member denial, wrong permission denial, cross-school ID rejection, and absence of partial database or Storage side effects.
8. Keep platform administration separate from school membership; neither role system implicitly grants the other.

## Safety and release gates

This audit changed no application code, database schema, RLS policy, Storage bucket/object/policy, Auth setting, grant, or migration. It did not create or activate a school, assign a `school_id`, or backfill legacy records.

Do not enable tenant routes or deploy tenant policy/migration changes until:
- the production migration-ledger discrepancy is reconciled through a verified process;
- fresh database and Storage backups pass isolated restore validation;
- legacy row ownership is explicitly mapped;
- the full tenant-aware RPC, direct-table RLS, Storage, and two-school regression suite passes.

Related audits:
- `operational-table-rls-tenant-cutover-audit-2026-12-28.md`
- `storage-tenant-cutover-audit-2026-12-30.md`
- `tenant-rpc-server-action-caller-audit-2026-12-28.md`
- `operational-rpc-deep-dive-attendance-students-invitations-2026-12-28.md`
