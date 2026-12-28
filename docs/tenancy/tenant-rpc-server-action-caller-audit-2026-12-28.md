# Tenant RPC server-action caller audit — 2026-12-28

**Scope:** application call sites for admissions, student portal registration/invitations, and teacher invitation RPCs. Source files were read from GitHub `main`; this is a code-path review, not a live browser test.

## Executive summary

The database functions reviewed in the companion RPC audit are called from server actions that still use the legacy global session and permission model. The new tenant helpers exist, but these workflows have not been cut over to them.

The application intentionally keeps the tenant helpers opt-in until database policies, ownership mapping, trusted-host behavior, and migration history are ready. Therefore these findings are **tenant-cutover blockers**, not a claim that a second live tenant currently exists or that production data was changed.

## 1. Legacy global session boundary

`src/lib/auth/session.ts` implements `getSession()` by:
- Calling Supabase Auth `getUser()`.
- Calling `my_access()` to obtain legacy global roles and permissions.
- Requiring at least one global role.

`src/lib/rbac/access.ts` implements `can()` as `is_super_admin || permissions.includes(code)`.

By contrast, `src/lib/auth/school-session.ts` uses `getCurrentSchoolContext()` plus `my_school_access(p_school_id)`, parses the exact expected school ID, and fails closed. `requireSchoolPermission()` uses school membership permissions and explicitly does not allow platform or legacy global roles to bypass the check.

The reviewed server actions use `getSession()` / `can()`, not `getSchoolSession()` / `requireSchoolPermission()`.

## 2. Public admissions call sites

File: `src/features/admissions/actions.ts`

### Applicant flow
- `submitAdmission()` calls `submit_admission_application` without a school selector/context.
- `storeApplicantDocument()` calls `create_admission_document_upload`, uploads to the returned path, then calls `finalize_admission_document_upload`.
- `trackAdmission()` calls `track_admission_application`.
- `uploadApplicantAdmissionDocument()` reuses the same token-based upload flow.

The database audit already established that the SQL side uses a global singleton `admissions_settings WHERE id = true`, does not scope department selection by school, and inserts unassigned rows. The server action does not resolve a trusted hostname context or pass any server-derived school identity. Keep the applicant token model; add a trusted school context end-to-end before multi-school PPDB is enabled.

### Staff flow
- `saveAdmissionsSettings()` uses `getSession()` and legacy `can(..., 'admissions:update')`, then updates the singleton row by `id = true`.
- `updateAdmissionStatus()` uses legacy `getSession()` and permissions, then reads/updates an application by ID without a school filter.
- `uploadAdmissionDocument()` reads an application by ID and inserts a document record without a school filter.
- `deleteAdmissionDocument()` reads a document by ID, removes its Storage path, and deletes its metadata without a school filter.

These paths must use the active school session and exact school permission, and all database and Storage operations must bind the application/document to the same school. A permission check in TypeScript alone is not sufficient: RLS and privileged RPCs must independently enforce the same boundary.

## 3. Student portal call sites

File: `src/features/students/portal-actions.ts`

The following actions use `getSession()` and legacy global permissions:
- `createStudentPortalInvitation()`: validates a student UUID, checks global `students:view` + `students:update`, then calls `create_student_portal_invitation`.
- `approveStudentPortalRegistration()`: checks the same global permissions, then calls `approve_student_portal_registration`.
- `rejectStudentPortalRegistration()`: checks the same global permissions, then calls `reject_student_portal_registration`.

The corresponding RPCs select/update by IDs and currently lack the school membership and same-school checks documented in the operational RPC audit. The server actions also do not resolve the current school context. Before cutover, use the school session, require exact school permission, pass only the server-derived school selector, and preserve the RPC's independent authorization and row-scoping checks.

## 4. Teacher invitation call sites

File: `src/features/content/teacher-account-actions.ts`

- `createTeacherAccountInvitation()` uses `getSession()` and checks global super-admin or `teacher_accounts:manage`, then calls `create_teacher_account_invitation`.
- `revokeTeacherAccountInvitation()` uses the same global check, then calls `revoke_teacher_account_invitation`.

Neither action resolves a school context. The RPCs must bind teacher, invitation, and caller membership to the same school before tenant activation. If teacher invitation management is intended to be platform-wide, that must be an explicit platform-role workflow, not an accidental consequence of the legacy global permission system.

The public teacher claim flow in `src/features/auth/teacher-account-actions.ts` and `src/app/auth/callback/route.ts` verifies email and claims the one-time token. The claim RPC still needs to bind the invitation and teacher to one school and create the intended school membership/role.

## 5. Recommended caller cutover matrix

| Flow | Current caller auth | Required caller auth | Required DB enforcement |
|---|---|---|---|
| Public PPDB submit/track/upload | Public token capability; no school context | Trusted hostname-resolved school context plus capability token | Same school across settings, department, application, events, documents, upload authorization, and object |
| PPDB staff settings/status/documents | Legacy `getSession()` + global `can()` | `requireSchoolPermission()` for exact admissions permission | School-scoped settings and every application/document/storage row |
| Student invitation create/registration approve/reject | Legacy `getSession()` + global `can()` | `requireSchoolPermission()` for exact student permissions | Invitation/request/student/account same-school validation |
| Teacher invitation create/revoke | Legacy global permission | School permission or explicit platform-role workflow | Teacher/invitation ownership and same-school membership |
| Student/teacher invitation claim | Authenticated token claim | Preserve verified identity/token claim and resolve intended school from invitation | Same-school check; create school membership/role, not only global role |

## 6. Test requirements

For each migrated server action and RPC:
1. Same-school authorized operation succeeds.
2. A non-member and an inactive member are denied.
3. A member with the wrong school permission is denied.
4. Cross-school application, student, teacher, invitation, department, document, and object IDs are rejected.
5. A school A user cannot infer or mutate school B data by changing a form UUID.
6. A failed operation performs no partial writes or Storage side effects.
7. Platform roles do not implicitly grant school membership; school roles do not implicitly grant platform administration.
8. Public applicant tokens remain limited to one application and one school.

## Safety and release gates

This pass changed no code, database, Auth configuration, Storage object, policy, ACL, or migration. No tenant was created and no `school_id` was assigned.

Do not wire these routes into tenant mode or enable school domains until:
- the migration-ledger discrepancy is reconciled through a verified process;
- fresh DB and Storage backups have passed isolated restore validation;
- legacy data ownership is explicitly mapped;
- the tenant-aware RPC/RLS/Storage tests pass.
