# Tenant backfill and RLS readiness plan

**Date:** 2026-12-19  
**Scope:** Read-only production catalog review after tenant foundation deployment.  
**Decision status:** First tenant identity is not yet selected. This document is tenant-neutral.

## Executive decision

The tenant registry and membership foundation is deployed, but production is **not ready for operational tenant backfill or multi-school application cutover**.

No operational data, Auth identities, legacy role assignments, or Storage objects were changed during this review. No school tenant was created or activated. The existing application remains in legacy single-school compatibility mode.

The most important newly confirmed blocker is that the current operational RLS policies still authorize through the legacy global `has_permission(...)` helper. Public content policies also select published rows without resolving a verified hostname to a tenant. Adding `school_id` columns alone would therefore not provide tenant isolation.

## Fresh production catalog findings

The live catalog was inspected read-only on 2026-12-19:

- Operational school-owned tables do not yet have a `school_id` column.
- The only current `school_id` columns are in the new tenant foundation tables.
- Existing operational policies continue to call legacy global `has_permission(text)`, or use unscoped public visibility predicates.
- Existing foreign keys are predominantly single-column references between operational records.
- Existing unique indexes are mostly global and must be reconsidered where the key is school-specific.
- The tenant helper functions exist, but they are not yet wired into operational table policies or application queries.

## Scope classification

### Global identity and authorization catalog

Keep global:

- `auth.users`, `public.users` — global login identity; a user may belong to more than one school.
- `roles`, `permissions`, `role_permissions` — shared role and permission definitions.
- `platform_user_roles` — platform-level authority only.
- `school_domains.hostname` and `schools.slug` — globally unique routing identifiers.
- `user_roles` — temporary legacy authorization bridge; do not remove until all app and database callers are migrated and verified.

### School-owned records requiring tenant scope

Add a non-null `school_id` to these operational groups after the migration design is finalized:

1. School configuration: `school_settings`, `school_profiles`, `admissions_settings`, `site_settings`.
2. Public content: `achievements`, `announcements`, `events`, `facilities`, `galleries`, `gallery_images`, `news`, `news_categories`.
3. Academic records: `academic_years`, `departments`, `teachers`, `students`, `class_groups`, `student_class_enrollments`, `student_class_history`, `student_status_history`.
4. Attendance: `attendance_sessions`, `attendance_entries`, `attendance_entry_history`.
5. School account relationships: `student_portal_accounts`, `student_portal_invitations`, `student_portal_registration_requests`, `teacher_user_links`, `teacher_account_invitations`.
6. Admissions: `admission_applications`, `admission_documents`, `admission_status_events`, `admission_document_upload_authorizations`.
7. Audit: `activity_logs` should have nullable school scope for school actions plus an explicit platform-action scope.
8. Rate limiting: `admission_rate_limit_buckets` needs a deliberate key design. It is not a normal business row; scope the bucket key by tenant where the limit is tenant-specific, while retaining global abuse controls where needed.

## Tenant-aware unique constraints

The following existing unique constraints/indexes need a migration plan before a second school can be onboarded:

- `academic_years(name)` and the one-active-academic-year partial unique index.
- Content slugs on achievements, announcements, events, facilities, galleries, news, departments, and teachers.
- `news_categories(name)` and `news_categories(slug)`.
- `students(nis)` and `students(nisn)`.
- `admission_applications(application_number)`.
- `class_groups(academic_year_id, name)`.
- `student_class_enrollments(student_id, academic_year_id)`.
- `attendance_sessions(class_group_id, attendance_date)`.
- `attendance_entries(session_id, enrollment_id)` and `attendance_entries(session_id, student_id)`.
- `gallery_images(gallery_id, image_path)`.
- `student_portal_accounts(student_id)` and relationship uniqueness for teacher links.
- `student_portal_registration_requests(user_id)` requires a product decision: a global user may apply to different schools, so school-scoped uniqueness is likely required.
- Open-invitation partial indexes for student and teacher invitations.
- Singleton keys: boolean primary keys on `school_settings`, `school_profiles`, and `admissions_settings`; `site_settings.key` must become unique per school.

Global keys such as `users.email`, `roles.slug`, `permissions.code`, `school_domains.hostname`, and `schools.slug` remain global.

## Same-school relationship enforcement

Do not rely on RLS filters alone. For every relationship between school-owned records, add a composite unique key on the referenced table such as `(school_id, id)`, then replace the single-column foreign key with a composite foreign key containing `school_id`.

At minimum, design composite enforcement for:

- departments -> students, teachers, class groups, and admission applications;
- academic years -> class groups, enrollments, attendance sessions, and class history;
- teachers -> class homeroom assignments and teacher invitations/links;
- students -> enrollments, student history, attendance entries, portal accounts, and invitations;
- class groups -> enrollments and attendance sessions;
- enrollments -> attendance entries and class history;
- attendance sessions -> attendance entries; entries -> entry history;
- galleries -> gallery images;
- admission applications -> documents, upload authorizations, and status events.

Keep actor/audit foreign keys to global `users` as global identity references. Nullable actor fields must retain their current delete semantics where possible.

## RLS and hostname routing requirements

The current policies are not tenant-safe. Before any tenant backfill or app cutover:

1. Replace global permission checks on school-owned rows with membership-scoped authorization using `has_school_permission(school_id, permission_code)`.
2. Ensure every INSERT policy checks that the new row's `school_id` is authorized for the caller.
3. Ensure UPDATE policies include both `USING` and `WITH CHECK`, preventing reassignment of a row to another tenant.
4. Ensure DELETE and SELECT policies are tenant-scoped.
5. Rewrite public SELECT policies to resolve the request hostname to an active school through the verified-domain resolver, then filter content by that resolved school. A published flag alone must never expose another school's content.
6. Child-table policies must scope through the parent using same-school joins or composite foreign keys; avoid a policy that only checks a caller-supplied parent ID.
7. Review all SECURITY DEFINER functions, RPCs, triggers, Storage policies, and Edge Functions for tenant context. Use an empty `search_path`, explicit grants, and narrow execution rights where SECURITY DEFINER is required.
8. Do not use user-editable JWT `user_metadata` for authorization. Membership remains database-backed; token claims may be stale.
9. Keep the hostname resolver's semantics narrow: a verified hostname selects the tenant but never grants a user membership or permission.

## Storage requirements

The verified production backup contains the current Storage inventory, but object paths remain in the legacy layout. Before moving any object:

- Define tenant-prefixed paths, e.g. `schools/{school_id}/...`.
- Preserve bucket visibility intent; private admission documents must remain private.
- Update Storage policies to validate the path's tenant against active membership or verified public tenant context.
- Verify upload, download, update/upsert, and delete paths independently.
- Keep a reversible object-path mapping and checksum manifest.
- Do not infer tenant ownership from the editable school website field or from a path without corroborating row relationships.

## Safe migration sequence

### Phase A — complete the design (no production data changes)

- Finish the private row-level account/record mapping only after the first tenant identity is confirmed.
- Resolve the account that currently has both `operator_ppdb` and `super_admin`; never copy the platform role into a school membership.
- Resolve the unlinked teacher record and student records without portal accounts as record relationships, not automatic invitations.
- Decide whether PPDB rate limiting is tenant-local, global, or layered.
- Inventory every application query, RPC, trigger, Edge Function, Storage policy, and public route that assumes a single global school.

### Phase B — additive schema migration

- Add nullable `school_id` columns first to school-owned tables.
- Add composite unique indexes and composite foreign keys, initially using `NOT VALID` where supported and validate after preflight.
- Add tenant-aware indexes and replace global uniqueness only after duplicate checks.
- Keep existing legacy constraints until the new constraints are validated and application compatibility is demonstrated.
- Do not enable restrictive tenant RLS until all rows are backfilled and all legitimate callers supply tenant context.

### Phase C — controlled backfill

- Require a confirmed school identity and an approved private mapping manifest.
- Backfill the tenant ID in a single transaction or controlled batches with a recorded before/after count.
- Backfill user memberships and school roles from reviewed account-level evidence, not role-count inference.
- Keep `super_admin` exclusively in platform scope.
- Exclude expired, unclaimed invitations from membership creation.
- Verify every scoped table has zero NULL tenant IDs except explicitly platform-scoped audit records.
- Verify all composite foreign keys and tenant-aware uniqueness.
- Preserve the legacy role bridge until the application cutover is complete.

### Phase D — application and RLS cutover

- Establish one trusted tenant context per request from verified hostname or an explicitly selected authorized school.
- Pass tenant context into every server-side query and mutation.
- Replace legacy global RLS policies with tenant-scoped policies as one coordinated release.
- Verify public routes, staff routes, student portal, teacher room, PPDB, file uploads, and scheduled jobs against two isolated test tenants.
- Run cross-tenant negative tests for SELECT, INSERT, UPDATE, DELETE, RPC, and Storage access.
- Remove legacy role paths only after call-site and production usage evidence supports removal.

## Required acceptance tests

A release is not ready unless automated tests prove:

- School A member cannot read or mutate School B rows, even when they know row UUIDs.
- A School A row cannot reference a School B department, student, teacher, class, enrollment, gallery, or admission application.
- An authenticated user without membership has no school-scoped access.
- A user with memberships in A and B sees only the explicitly selected tenant context.
- A verified hostname resolves only its active school; pending, malformed, and unverified hosts resolve no school.
- Public pages on hostname A never expose content from B.
- Platform administrators can use explicitly platform-scoped operations without receiving implicit school membership.
- Storage private objects cannot be fetched across tenant boundaries.
- Existing single-school workflows continue to pass during the compatibility period.

## Explicitly out of scope until identity is confirmed

- Creating or activating the first `schools` row.
- Verifying any school domain.
- Backfilling any operational `school_id`.
- Creating school memberships or copying legacy roles.
- Moving Storage objects.
- Enabling tenant-enforcing policies on operational tables.
- Removing legacy RBAC or changing production application behavior.

**Current status: tenant foundation deployed; tenant backfill and cutover blocked pending school identity, private account mapping, complete app/RPC/Storage inventory, and tenant-aware RLS implementation.**
