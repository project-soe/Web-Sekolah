# Tenant server-entrypoint inventory — 2026-12-23

## Scope and method

Snapshot of `main` at merge commit `6efea461e6a0273f9b1bec3d65fae9d1368d2b32`.

This is a source-level inventory of application server entrypoints found in the repository tree and inspected directly:
- 23 feature action modules;
- the attendance export API route;
- the auth callback route;
- the student portal server page;
- the health API route.

The inventory records explicit `.rpc(...)` calls, legacy session helpers, and direct Storage bucket usage visible in those files. It is not a claim that every indirect database access, SQL function, trigger, scheduled operation, edge function, or external integration has been exhaustively traced. Follow-up database catalog and dependency analysis remains required.

## Executive findings

1. **The inspected feature action modules still use the legacy global session boundary.** Every one of the 23 feature action modules that performs protected school administration work calls `getSession()`; admin user management uses `requirePermission()`. No inspected feature action uses `getSchoolSession()`, `requireSchoolSession()`, or `requireSchoolPermission()`.
2. **The application has several RPC-based write paths.** RPC invocation does not itself establish tenant scope; each function must derive/validate the school boundary from trusted context and verify all referenced rows belong to that school.
3. **Storage remains shared.** The inspected uploads/deletes use shared `media` and `admission-docs` buckets. Paths and parent rows need a consistent school ownership check before tenant policies or object migration can be enabled.
4. **Public/auth entrypoints have different trust requirements.** Invitation claims and public admissions must bind opaque tokens/applications to the correct school; the callback cannot trust user-supplied school IDs.
5. **No runtime or production database changes are included in this inventory.**

## Feature action inventory

| Module | Functions / operation family | Current authorization / scope | RPCs | Storage |
|---|---|---|---|---|
| `features/admissions/actions.ts` | public submit/track, document upload, settings, status and document management | `getSession()` for admin paths; public capability-token flows require separate tenant binding | `create_admission_document_upload`, `finalize_admission_document_upload`, `submit_admission_application`, `track_admission_application` | `admission-docs` |
| `features/attendance/actions.ts` | save draft and submit attendance | `getSession()` | `save_class_attendance`, `submit_class_attendance` | — |
| `features/attendance/admin-actions.ts` | correct attendance and lock session | `getSession()` | `correct_attendance_entry`, `set_attendance_session_lock` | — |
| `features/auth/admin-user-actions.ts` | assign/remove role, activate account | `requirePermission()`; legacy global role administration | `admin_assign_user_role`, `admin_remove_user_role`, `admin_activate_user_account` | — |
| `features/auth/actions.ts` | login, student portal registration/OTP, resend, logout | authentication/capability flows; claims must bind to tenant | `claim_student_portal_invitation`, `submit_student_portal_registration` | — |
| `features/auth/teacher-account-actions.ts` | teacher invitation OTP and registration | token validation/claim; school binding must be enforced in DB | `validate_teacher_account_invitation`, `claim_teacher_account_invitation` | — |
| `features/content/achievement-actions.ts` | save/delete achievements | `getSession()` | — | `media` |
| `features/content/announcement-actions.ts` | save/delete announcements | `getSession()` | — | — |
| `features/content/department-actions.ts` | save/delete departments | `getSession()` | — | `media` |
| `features/content/event-actions.ts` | save/delete events | `getSession()` | — | `media` |
| `features/content/facility-actions.ts` | publish/save/delete facilities | `getSession()` | — | `media` |
| `features/content/gallery-actions.ts` | save/delete gallery and images | `getSession()` | — | `media` |
| `features/content/news-actions.ts` | save/delete news | `getSession()` | — | — |
| `features/content/teacher-account-actions.ts` | create/revoke teacher invitations | `getSession()` | `create_teacher_account_invitation`, `revoke_teacher_account_invitation` | — |
| `features/content/teacher-actions.ts` | save/delete teachers | `getSession()` | — | `media` |
| `features/school/actions.ts` | save school identity | `getSession()`; singleton assumptions require redesign | — | — |
| `features/school/image-actions.ts` | upload/remove school image | `getSession()`; singleton settings and shared media path | — | `media` |
| `features/school/legal-actions.ts` | save school legal information | `getSession()`; school identity must be server-derived | — | — |
| `features/school/profile-actions.ts` | save school profile | `getSession()`; profile cardinality/school key must be tenant-aware | — | — |
| `features/settings/theme-actions.ts` | save/reset theme | `getSession()`; currently global theme setting key | — | — |
| `features/students/class-actions.ts` | academic year, class groups, promotion, graduation, assignment | `getSession()` plus global permission helper | `activate_academic_year`, `promote_class_students`, `graduate_class_students` | — |
| `features/students/portal-actions.ts` | create invitation, approve/reject registration | `getSession()` | `create_student_portal_invitation`, `approve_student_portal_registration`, `reject_student_portal_registration` | — |
| `features/students/student-actions.ts` | save, lifecycle, archive, restore students | `getSession()` plus global permission helper | `transition_student_status`, `archive_student`, `restore_archived_student` | — |

## Other inspected server entrypoints

| Entrypoint | Behavior | Tenant implication |
|---|---|---|
| `src/app/api/admin/absensi/export/route.ts` | GET export/monthly summary; uses `getSession()` and `admin_attendance_monthly_summary` | Must require school session and constrain requested period/data to the resolved school. |
| `src/app/auth/callback/route.ts` | OAuth/OTP callback; claims teacher/student invitations and handles student registration | Invitation tokens must resolve to a single school-bound invitation; callback query parameters are not tenant authority. |
| `src/app/portal/page.tsx` | Student portal profile and attendance | Uses self-service RPCs `my_student_portal_profile` and `my_student_attendance`; verify these remain bound to the authenticated student's owning school. |
| `src/app/api/health/route.ts` | Public health probe against Supabase Auth | No school data access observed; keep tenant-neutral. |

## Explicit RPC inventory from inspected modules

- Admissions: `create_admission_document_upload`, `finalize_admission_document_upload`, `submit_admission_application`, `track_admission_application`.
- Attendance: `save_class_attendance`, `submit_class_attendance`, `correct_attendance_entry`, `set_attendance_session_lock`, `admin_attendance_monthly_summary`.
- Auth/invitations: `claim_student_portal_invitation`, `submit_student_portal_registration`, `validate_teacher_account_invitation`, `claim_teacher_account_invitation`, `admin_assign_user_role`, `admin_remove_user_role`, `admin_activate_user_account`.
- Teacher invitation: `create_teacher_account_invitation`, `revoke_teacher_account_invitation`.
- Students/classes: `activate_academic_year`, `promote_class_students`, `graduate_class_students`, `create_student_portal_invitation`, `approve_student_portal_registration`, `reject_student_portal_registration`, `transition_student_status`, `archive_student`, `restore_archived_student`.
- Student self-service: `my_student_portal_profile`, `my_student_attendance`.

The list is limited to literal RPC names in the inspected files; dynamic RPC names and calls inside shared helpers are outside this scan.

## Tenant cutover priority

### P0 — authorization boundary
- Migrate admin feature modules from `getSession()` / global `can()` to `requireSchoolPermission()`, deriving school identity only from trusted request context.
- Keep platform administration isolated from school administration; do not translate a platform role into school membership.
- Bind all IDs supplied by clients (student, class, attendance session, teacher, application, content row) to the active school in the database, not only in UI validation.

### P0 — RPC contracts
- Inspect each RPC definition, grants, SECURITY DEFINER status, search_path, and table writes.
- Require a server/DB-validated school scope for admin write RPCs; verify same-school relationships for every referenced row.
- Preserve student self-service RPCs as identity-derived access, and prove cross-school denial with two-school tests.
- Treat invitation and public admissions tokens as capabilities scoped to a specific school/application; do not accept a client-supplied school ID as proof.

### P1 — Storage
- Define tenant-aware object path and parent-row ownership contract for both buckets.
- Verify upload authorization, signed URL issuance, delete/replace behavior, and Storage RLS agree on bucket, school, parent record, and membership.
- Do not move or delete existing objects until a private reversible object manifest and restore-tested migration plan exist.

### P1 — school singleton/settings
- Replace global singleton assumptions in school identity/profile/legal/image settings with school-keyed records.
- Make theme storage explicitly tenant-scoped if themes are intended to vary by school; otherwise document it as an intentional platform-wide setting.

### P2 — routes, public reads, and asynchronous work
- Keep health checks tenant-neutral.
- Add tenant-aware access to any future tenant-specific API route, webhook, or scheduled task.
- Continue the separate public-query/cache audit: cache keys must include resolved school identity, and anonymous public reads must be constrained by tenant-aware RLS.

## Required validation before cutover

1. Static inventory of all action modules, route handlers, server components, RPC definitions, SQL triggers, scheduled jobs, and Storage policies.
2. Two disposable schools with distinct users, memberships, records, domains, and objects.
3. Positive tests for same-school read/write and negative tests for cross-school IDs, RPCs, invitation tokens, signed URLs, and object deletion.
4. Regression tests for the current single-school production experience.
5. Only after owner mapping is verified and backup/restore/cutover procedures are approved may operational data backfill or enforcement be planned.

## Safety status

- Documentation-only inventory.
- No application code, migrations, production data, memberships, roles, domains, RLS policies, grants, RPC definitions, or Storage objects changed.
- No production tenant was activated and no operational `school_id` backfill was performed.
