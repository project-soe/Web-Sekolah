# SECURITY DEFINER RPC tenant-cutover inventory — 2026-12-28

**Project:** `nofznzznzjsvnkrmzpwx`  
**Method:** read-only catalog inspection and Supabase Security Advisor snapshot.  
**Purpose:** identify the authenticated-callable `SECURITY DEFINER` surface that must be classified before enabling multi-tenant operational access.

## Executive findings

A live catalog scan found **44 public-schema SECURITY DEFINER functions executable by `authenticated`**.

A simple source-text scan of their live definitions found:
- **24** definitions contain a call/reference to legacy `has_permission`.
- **1** contain `has_school_permission` (this is the helper itself, not evidence that application RPCs already use tenant authorization).
- **3** mention `school_id` in their function source.

This scan is a triage heuristic only. It does not prove authorization correctness or incorrectness: helper functions, token-based public workflows, and platform-wide administration functions need different contracts. In particular, lack of a literal `school_id` reference does not by itself establish a vulnerability. Each function needs manual review of its full body, grants, callers, and related-table ownership checks.

The three confirmed tenant-cutover blockers already documented in [the operational RPC audit](operational-rpc-tenant-scope-audit-2026-12-26.md) remain:
- `archive_student(uuid)`
- `restore_archived_student(uuid)`
- `save_class_attendance(uuid,date,jsonb)`

They use legacy global permissions and unscoped row identifiers.

## Catalog inventory

| Function | Uses legacy permission | Uses tenant permission | Mentions school_id |
|---|---:|---:|---:|
| `admin_activate_user_account(uuid)` | yes | no | no |
| `admin_assign_user_role(uuid,uuid)` | yes | no | no |
| `admin_attendance_monthly_summary(date)` | yes | no | no |
| `admin_remove_user_role(uuid,uuid)` | yes | no | no |
| `approve_student_portal_registration(uuid)` | yes | no | no |
| `archive_student(uuid)` | yes | no | no |
| `can_cleanup_admission_document_upload(text)` | no | no | no |
| `can_manage_gallery_images(uuid)` | yes | no | no |
| `can_manage_media()` | no | no | no |
| `can_manage_media_folder(text)` | yes | no | no |
| `can_manage_public_docs()` | no | no | no |
| `can_upload_admission_document(text)` | no | no | no |
| `claim_student_portal_invitation(text)` | no | no | no |
| `claim_teacher_account_invitation(text)` | no | no | no |
| `correct_attendance_entry(uuid,text,text,text)` | yes | no | no |
| `create_admission_document_upload(text,text,text,text)` | no | no | no |
| `create_student_portal_invitation(uuid)` | yes | no | no |
| `create_teacher_account_invitation(uuid)` | yes | no | no |
| `finalize_admission_document_upload(text,text,text,text,integer)` | no | no | no |
| `graduate_class_students(uuid,date)` | yes | no | no |
| `has_any_permission(text[])` | no | no | no |
| `has_permission(text)` | yes | no | no |
| `has_school_permission(uuid,text)` | no | yes | yes |
| `is_super_admin()` | no | no | no |
| `log_activity(text,text,text,text,text,jsonb)` | yes | no | no |
| `my_access()` | no | no | no |
| `my_platform_access()` | no | no | no |
| `my_school_access(uuid)` | no | no | yes |
| `my_student_attendance()` | yes | no | no |
| `my_student_portal_profile()` | yes | no | no |
| `my_teacher_attendance_roster(date)` | yes | no | no |
| `reject_student_portal_registration(uuid)` | yes | no | no |
| `resolve_school_by_hostname(text)` | no | no | yes |
| `restore_archived_student(uuid)` | yes | no | no |
| `revoke_teacher_account_invitation(uuid)` | yes | no | no |
| `role_assignable(uuid)` | no | no | no |
| `save_class_attendance(uuid,date,jsonb)` | yes | no | no |
| `set_attendance_session_lock(uuid,boolean,text)` | yes | no | no |
| `submit_admission_application(text,text,text,date,text,text,text,text,text,uuid,text)` | no | no | no |
| `submit_class_attendance(uuid)` | yes | no | no |
| `submit_student_portal_registration(text,text,date)` | no | no | no |
| `track_admission_application(text,text)` | no | no | no |
| `transition_student_status(uuid,text)` | yes | no | no |
| `validate_teacher_account_invitation(text,text)` | no | no | no |

## Legacy permission references — priority review queue

The following **24** function definitions contain legacy `has_permission` references and must be manually reviewed for school-specific authorization, data scoping, and whether they are legitimately platform-wide:

`admin_activate_user_account(uuid)`, `admin_assign_user_role(uuid,uuid)`, `admin_attendance_monthly_summary(date)`, `admin_remove_user_role(uuid,uuid)`, `approve_student_portal_registration(uuid)`, `archive_student(uuid)`, `can_manage_gallery_images(uuid)`, `can_manage_media_folder(text)`, `correct_attendance_entry(uuid,text,text,text)`, `create_student_portal_invitation(uuid)`, `create_teacher_account_invitation(uuid)`, `graduate_class_students(uuid,date)`, `has_permission(text)`, `log_activity(text,text,text,text,text,jsonb)`, `my_student_attendance()`, `my_student_portal_profile()`, `my_teacher_attendance_roster(date)`, `reject_student_portal_registration(uuid)`, `restore_archived_student(uuid)`, `revoke_teacher_account_invitation(uuid)`, `save_class_attendance(uuid,date,jsonb)`, `set_attendance_session_lock(uuid,boolean,text)`, `submit_class_attendance(uuid)`, `transition_student_status(uuid,text)`

Do not mass-replace these calls. Some functions may be platform administration, activity logging, self-service portal, or token workflows and require distinct policy designs. In particular:
- Platform functions should use platform-role checks and must not silently inherit school-admin authority.
- School operational functions must require active membership and the precise permission in the selected school, then scope every read/write and related row by that school.
- Invitation/claim and admissions public flows must be evaluated by their high-entropy token binding, expiry, one-time-use semantics, and narrow returned data; they are not ordinary authenticated school RPCs.
- Media/gallery functions must bind the target asset/folder to the school or explicitly designated platform-public namespace.
- Student/teacher self-service RPCs must prove the account-to-record binding and ensure that linked record belongs to the active school context.

## Current Security Advisor snapshot

Read from Supabase on 2026-12-28:
- 8 anon-executable `SECURITY DEFINER` functions: token-driven admissions/document upload, public application tracking/submission, hostname resolver, and teacher invitation validation. These require endpoint-by-endpoint review; do not revoke grants wholesale because that could break public flows.
- 44 authenticated-executable `SECURITY DEFINER` functions (the catalog scan above).
- Leaked Password Protection is disabled. This is an Auth configuration warning and is not changed as part of this tenant audit.
- 13 tables have RLS enabled but no policies: `admission_document_upload_authorizations`, `admission_rate_limit_buckets`, `admission_status_events`, `attendance_entries`, `attendance_entry_history`, `attendance_sessions`, `platform_user_roles`, `school_domains`, `school_membership_roles`, `school_memberships`, `schools`, `teacher_account_invitations`, and `teacher_user_links`. This can be an intentional deny-by-default posture when access is exclusively through vetted RPCs; confirm each table's intended access path and add regression tests rather than blindly creating permissive policies.
- Performance findings: 69 unindexed foreign keys and 60 unused indexes. Do not automatically add/drop indexes based on the advisor snapshot; verify workload and query plans, especially because tenant-scoped composite FK/index work is still being reconciled.

## Required next work

1. Build a function-by-function matrix with full function body, grants, calling route/server action, target tables, tenant permission, tenant predicate, and regression tests.
2. Prioritize school operations: attendance (save/submit/correct/lock/roster/monthly summary), student lifecycle (archive/restore/status/graduation), portal registration/profile/history, teacher invitations, and student/teacher invitation management.
3. Separate platform administration and global media/public content from school-owned resources.
4. For every changed RPC, add two-school isolation tests plus non-member, inactive-member, wrong-permission, mismatched-related-row, and service-role behavior tests where applicable.
5. Do not deploy these changes until migration ledger reconciliation and fresh database + Storage backup/isolated restore proof are complete.

## Production safety and tenant state

A fresh read-only count on 2026-12-28 confirms:
- `schools = 0`
- `school_memberships = 0`
- `platform_user_roles = 0`
- `school_domains = 0`
- `students.school_id IS NULL = 8`
- `teachers.school_id IS NULL = 3`

No school has been created and no existing student/teacher records have been assigned to a tenant. No production schema, row data, Auth configuration, Storage object, or function ACL was changed during this audit.

## Migration deployment gate

The current repository/production migration inventory remains:
- GitHub `main`: 67 SQL migration files.
- Production ledger: 68 rows.
- Exact version matches: 62.
- GitHub-only: 5 (`20261219135048`, `20261219141052`, `20261220061446`, `20261220130334`, `20261226170000`).
- Production-only: 6 (`20261216092129`, `20261216092345`, `20261216092532`, `20261216095246`, `20261219093600`, `20261219093610`).
- Latest production version: `20261219093610`.

Do not run `supabase db push`, apply a new production migration, edit/delete ledger rows, create the first school, or backfill `school_id` until backup/restore and migration-history reconciliation gates are satisfied.
