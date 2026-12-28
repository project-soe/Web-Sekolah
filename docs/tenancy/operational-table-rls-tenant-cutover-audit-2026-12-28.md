# Operational table RLS tenant cutover audit — 2026-12-28

**Source:** read-only production `pg_policies` inspection for admissions, student portal, departments, students, and teachers.  
**Purpose:** identify existing row-level policies that remain global and must be redesigned before the second school is activated.

## Executive summary

The live policies on these operational tables still use legacy global `has_permission(...)` checks or broad public predicates. They do not constrain rows by `school_id`. In the current single-school state this matches the legacy application model; it is not ready for multiple active schools.

This is a separate concern from the `SECURITY DEFINER` RPC review: even if a server action begins using `requireSchoolPermission()`, direct Supabase Data API queries remain governed by these table policies. Application-level checks do not replace RLS.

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

### Related tables with no policy in this query

The earlier Security Advisor snapshot identified RLS-enabled/no-policy tables including `teacher_account_invitations`, `teacher_user_links`, `school_memberships`, `school_membership_roles`, `schools`, and `school_domains`. A no-policy posture can be intentional deny-by-default when access is through vetted RPCs. Do not add broad policies merely to make direct API calls succeed; verify each intended access path.

## Specific risks to avoid at tenant activation

1. **Public cross-school content bleed:** `departments_public_select` and `teachers_public_select` currently filter only on publication status. After multiple schools have published content, a public Data API query can return rows from every school unless the public read path is changed.
2. **Admissions settings disclosure:** `admissions_settings_public_read` currently has `USING (true)`. It is only a single row today, but if the table becomes one row per school this policy would expose all schools' settings to anonymous callers.
3. **Global staff visibility:** policies using `has_permission` permit global role permissions to govern all rows. A staff member with the legacy permission can query across schools if the policy remains unchanged.
4. **Parent-child mismatch:** document INSERT checks that an application with the given ID exists, but does not prove the application belongs to the same school as the document.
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
