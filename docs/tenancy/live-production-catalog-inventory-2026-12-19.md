# Live production tenant catalog inventory — 2026-12-19

**Project:** Web-Sekolah (`nofznzznzjsvnkrmzpwx`)  
**Architecture:** one shared Supabase project; shared database with school-scoped rows.  
**Method:** read-only PostgreSQL catalog queries and Supabase security advisor. No operational rows, Auth identities, Storage objects, grants, policies, or production settings were changed.

## Executive result

The application is not ready for multi-school data isolation or tenant cutover.

- 44 ordinary tables exist in the `public` schema.
- RLS is enabled on all 44 tables.
- Only 3 tables currently contain a `school_id` column: `school_domains`, `school_memberships`, and `school_membership_roles`.
- The operational school-owned tables still have no tenant key.
- 13 tables have RLS enabled but no RLS policies. This is deny-by-default for direct Data API access, but does not by itself prove that privileged RPCs, service-role callers, or application server code are tenant-safe.
- Existing application queries still include singleton-school assumptions. The hostname resolver and request-scoped context are intentionally opt-in and not wired into global routing or queries.

## Tenant-key inventory

### Existing `school_id` columns

- `school_domains`
- `school_memberships`
- `school_membership_roles`

### Tables without `school_id`

`academic_years`, `achievements`, `activity_logs`, `admission_applications`, `admission_document_upload_authorizations`, `admission_documents`, `admission_rate_limit_buckets`, `admission_status_events`, `admissions_settings`, `announcements`, `attendance_entries`, `attendance_entry_history`, `attendance_sessions`, `class_groups`, `departments`, `events`, `facilities`, `galleries`, `gallery_images`, `news`, `news_categories`, `permissions`, `platform_user_roles`, `role_permissions`, `roles`, `school_profiles`, `school_settings`, `schools`, `site_settings`, `student_class_enrollments`, `student_class_history`, `student_portal_accounts`, `student_portal_invitations`, `student_portal_registration_requests`, `student_status_history`, `students`, `teacher_account_invitations`, `teacher_user_links`, `teachers`, `user_roles`, `users`.

The `schools` table is the tenant registry and uses its own primary key `id`; it is not expected to have a `school_id` column. Global identity and authorization catalog tables (such as `users`, `roles`, and `permissions`) also require an explicit global-vs-tenant classification rather than a blanket column addition.

## RLS policy inventory

All 44 public tables have RLS enabled. These 13 currently have zero policies:

- `admission_document_upload_authorizations`
- `admission_rate_limit_buckets`
- `admission_status_events`
- `attendance_entries`
- `attendance_entry_history`
- `attendance_sessions`
- `platform_user_roles`
- `school_domains`
- `school_membership_roles`
- `school_memberships`
- `schools`
- `teacher_account_invitations`
- `teacher_user_links`

Do not add broad direct table policies merely to clear the advisor. Some of these tables are intended to be accessed through narrowly scoped server-side RPCs. Before adding policies, inspect grants, every RPC and its caller, and whether the function is safe for its execution role.

## Security advisor observations

The security advisor reported:

1. `rls_enabled_no_policy` for the 13 tables listed above.
2. SECURITY DEFINER RPCs callable by `anon` and/or `authenticated`. Several are legacy PPDB, invitation, attendance, and account-management functions. The new public hostname resolver is also callable by `anon` by design because public tenant identity resolution must be possible before login.
3. Leaked-password protection is disabled in Supabase Auth.

These findings are not all equivalent vulnerabilities. Each function requires a caller/privilege review: verify its authorization checks, fixed `search_path`, grants, and data scope. Do not blanket-revoke execute privileges because that can break public PPDB, tracking, uploads, or invitation flows. Leaked-password protection should be enabled through Auth configuration after checking the current sign-up/password UX and rollout impact.

## Required engineering sequence

1. Build a complete table relationship graph and classify each table as global, school-owned, platform-only, or mixed-scope.
2. Add nullable `school_id` columns to school-owned tables in additive migrations, with no backfill yet.
3. Design composite unique constraints and composite foreign keys so child rows cannot reference another school's parent rows.
4. Convert singleton keys and global unique indexes to tenant-scoped keys where appropriate.
5. Review every SECURITY DEFINER function and server-side query for tenant context; keep public identity resolution separate from membership authorization.
6. Add tenant-aware RLS policies with SELECT/INSERT/UPDATE/DELETE coverage and UPDATE `USING` plus `WITH CHECK`.
7. Backfill only after a school identity and private row-level mapping manifest are approved.
8. Verify Storage path isolation and PPDB upload authorization before tenant activation.
9. Run two-tenant negative tests for table access, RPCs, public pages, and Storage before enabling production routing.

## Explicit non-actions

This inventory did not create a school tenant, verify a hostname, backfill `school_id`, create memberships, change RLS policies, alter grants, move Storage objects, or enable tenant routing.

**Status: additive tenant foundation deployed; operational tenant schema, query isolation, and RLS cutover remain pending.**
