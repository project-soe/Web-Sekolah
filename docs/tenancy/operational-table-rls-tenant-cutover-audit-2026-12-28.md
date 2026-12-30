# Operational table RLS tenant cutover audit — 2026-12-28

**Source:** read-only production `pg_policies` inspection for admissions, student portal, departments, students, teachers, all public tables carrying `school_id`, and every anonymous SELECT policy on those tables.  
**Purpose:** identify existing row-level policies that remain global and must be redesigned before the second school is activated.

## Executive summary

The live policies on these operational tables still use legacy global `has_permission(...)` checks or broad public predicates. They do not constrain rows by `school_id`. In the current single-school state this matches the legacy application model; it is not ready for multiple active schools.

A static catalog scan covered **36 public tables that have a `school_id` column and RLS enabled**. Across all 36, **zero existing policy expressions** contain an explicit `school_id` predicate or call `has_school_permission`. Ten of the 36 have no policy at all (deny-by-default); the remaining 26 have one or more policies, but none is explicitly tenant-scoped in its policy expression. This is a triage result, not a claim that every policy-bearing table is directly exposed: actual reachability also depends on grants, function paths, and table use.

This is separate from the `SECURITY DEFINER` RPC review: even if a server action begins using `requireSchoolPermission()`, direct Supabase Data API queries remain governed by these table policies. Application-level checks do not replace RLS.

## Live policy findings

| Table | Policy behavior observed | Tenant cutover requirement |
|---|---|---|
| `admissions_settings` | `anon, authenticated` SELECT uses `true`; authenticated UPDATE uses global `admissions:update`. | Public read must expose only the current hostname's public settings, not every school's settings. Staff update must require active membership and school permission, with a same-school predicate. |
| `admission_applications` | Authenticated SELECT uses global `admissions:view`; UPDATE uses global `admissions:verify OR admissions:decide`. | Scope both operations by the caller's active school membership and `school_id`. |
| `admission_documents` | Staff SELECT uses global `admissions:documents`; DELETE uses global `admissions:delete`; INSERT checks global permission, caller `uploaded_by`, and that the application exists. | Require the document and parent application to share the same school; scope every operation by that school. |
| `departments` | Anonymous SELECT allows every `is_published` row; authenticated SELECT allows published rows or global `departments:view`; writes use global permissions. | Public listing must be bound to hostname-resolved school. Staff reads/writes must use school membership and same-school row ownership. |
| `students` | Authenticated SELECT/INSERT/UPDATE/DELETE use global `students:view/create/update/delete`. | Every operation must be school-scoped; preserve account-bound portal access as a separate narrow path. |
| `teachers` | Anonymous SELECT allows every `is_published` row; authenticated SELECT allows published rows or global `teachers:view`; writes use global permissions. | Public listing must be bound to the current school; staff operations must use school membership and school-scoped row ownership. |
| `student_portal_accounts` | Authenticated SELECT allows the linked user or anyone with global `students:view`. | Preserve self-read, but staff reads must be scoped to the school of the linked student and active membership. |
| `student_portal_invitations` | Authenticated SELECT uses global `students:view`. | Scope staff invitation reads by invitation/student school and school permission. |
| `student_portal_registration_requests` | Authenticated SELECT allows the owner or anyone with global `students:view`. | Preserve owner self-read; staff read must be scoped by request school and active membership. |

## Anonymous public-read policy inventory

The live catalog contains 14 anonymous SELECT policies on school-scoped tables. None includes a school predicate:

| Table | Current anonymous predicate | Tenant consequence |
|---|---|---|
| `achievements` | `status = 'published' AND published_at <= now()` | Public content from all schools is eligible. |
| `admissions_settings` | `true` | All school settings rows would be readable if the table becomes multi-row. |
| `announcements` | Published, within publication window, not expired | Announcements from all schools are eligible. |
| `departments` | `is_published` | Departments from all schools are eligible. |
| `events` | Published and publication time reached | Events from all schools are eligible. |
| `facilities` | `is_published` | Facilities from all schools are eligible. |
| `galleries` | Published and publication time reached | Galleries from all schools are eligible. |
| `gallery_images` | Parent gallery is published and publication time reached | Images of published galleries from all schools are eligible; policy does not compare school IDs. |
| `news` | Published and publication time reached | News from all schools is eligible. |
| `news_categories` | A related news row is published and publication time reached | The join checks category ID but not same-school identity. |
| `school_profiles` | `true` | All profile rows would be readable. |
| `school_settings` | `true` | All settings rows would be readable. |
| `site_settings` | `is_public OR has_permission('settings:view')` | Public settings from all schools are eligible; legacy global permission also bypasses school boundary. |
| `teachers` | `is_published` | Published teachers from all schools are eligible. |

These policies are appropriate only for the current single-school/public-content model. They must be redesigned before adding a second school. For public website reads, the hostname-resolved school must be part of the trusted query path; a caller-controlled query parameter is not authorization.

## Full 36-table static scan

All of the following public tables have RLS enabled and a `school_id` column. For every table, the policy expression scan found zero explicit `school_id` / `has_school_permission` markers:

- Academic/student operations: `academic_years`, `class_groups`, `student_class_enrollments`, `student_class_history`, `student_status_history`, `students`, `attendance_entries`, `attendance_entry_history`, `attendance_sessions`.
- Staff and school identity: `teachers`, `school_profiles`, `school_settings`, `school_domains`, `school_memberships`, `school_membership_roles`.
- Public content: `achievements`, `announcements`, `departments`, `events`, `facilities`, `galleries`, `gallery_images`, `news`, `news_categories`, `site_settings`.
- Admissions and portal: `admissions_settings`, `admission_applications`, `admission_documents`, `admission_document_upload_authorizations`, `admission_status_events`, `student_portal_accounts`, `student_portal_invitations`, `student_portal_registration_requests`, `teacher_account_invitations`, `teacher_user_links`.
- Audit: `activity_logs`.

Ten of these currently have no policy: `admission_document_upload_authorizations`, `admission_status_events`, `attendance_entries`, `attendance_entry_history`, `attendance_sessions`, `school_domains`, `school_membership_roles`, `school_memberships`, `teacher_account_invitations`, and `teacher_user_links`. A no-policy posture can be intentional deny-by-default when access is through vetted RPCs. Do not add broad policies merely to make direct API calls succeed; verify each intended access path.

## Specific risks to avoid at tenant activation

1. **Public cross-school content bleed:** public content policies currently filter only on publication status. After multiple schools have published content, a public Data API query can return rows from every school unless the public read path is changed.
2. **Settings disclosure:** `admissions_settings_public_read`, `school_profiles_select`, and `school_settings_select` currently have `USING (true)`. They are currently part of a single-school model, but would expose all schools' rows if these tables become multi-row.
3. **Global staff visibility:** policies using `has_permission` permit global role permissions to govern all rows. A staff member with the legacy permission can query across schools if the policy remains unchanged.
4. **Parent-child mismatch:** document INSERT checks that an application with the given ID exists, but does not prove the application belongs to the same school as the document. The public gallery/category joins also do not explicitly assert same-school identity.
5. **Permissive-policy OR behavior:** adding a tenant-scoped permissive policy does not neutralize an existing global permissive policy. The old policy must be deliberately replaced or safely constrained as part of the cutover.

## Required policy design

- For school-owned staff data, use `TO authenticated` and combine active membership/permission with `school_id = selected_school_id`; UPDATE policies need both `USING` and `WITH CHECK`.
- Derive the school selector from trusted server-side hostname context. The selector is not authority: the policy/RPC must independently validate membership and permission.
- For public reads, do not rely on a caller-supplied `school_id` query parameter. Resolve the verified hostname through a narrow resolver/RPC or use a trusted server-side query path, then filter every returned row to that school.
- Keep self-service policies bound to `auth.uid()` and verify the linked student/teacher row belongs to the same school.
- Keep public admissions capability flows application-token-bound; do not grant broad table reads to `anon`.
- Preserve intentional deny-by-default tables behind narrowly reviewed RPCs.
- Add two-school tests for public SELECT, staff SELECT/INSERT/UPDATE/DELETE, own-record reads, and cross-school parent-child references.

## Production state and safety

Read-only inspection only. No RLS policy, grant, table, function, row, Auth setting, or Storage object was changed. Production still has zero schools, zero school domains, zero memberships, and no assigned `school_id` on existing student/teacher rows.

The migration-ledger discrepancy remains 67 repository SQL migrations versus 68 production ledger rows, with 62 exact version matches, five GitHub-only versions, and six production-only versions. Do not deploy policy changes or activate a school until the discrepancy is reconciled with fresh DB + Storage backup and isolated restore proof.
