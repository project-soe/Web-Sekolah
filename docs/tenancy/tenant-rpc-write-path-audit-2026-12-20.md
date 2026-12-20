# Tenant RPC and application write-path audit

Date: 2026-12-20  
Status: read-only design audit; no production changes

## Scope

This audit follows the tenant-aware uniqueness design in [tenant-aware-unique-constraint-design-audit-2026-12-20.md](tenant-aware-unique-constraint-design-audit-2026-12-20.md). It inspects current production function definitions and application call sites for the highest-risk write paths. The shared-database model remains one Supabase project with school isolation enforced by trusted school context, `school_id`, RLS, and tenant-aware RPCs.

No production schema, data, grants, RLS policies, Storage objects, or application code were changed. No school was created or activated.

## Findings by write path

### 1. Academic-year activation

**Production RPC:** `public.activate_academic_year(target_year_id uuid)`  
**Application caller:** `src/features/students/class-actions.ts`

Observed production behavior:
- Uses legacy global `has_permission('classes:update')`.
- Acquires fixed advisory transaction lock `(2026112428, 1)`.
- Deactivates every active row in `academic_years`.
- Activates target by UUID without a school predicate.

Required tenant cutover:
- Derive the school from trusted server request context, not form data.
- Verify target year belongs to that school and caller has school-scoped `classes:update`.
- Update only rows with the resolved `school_id`.
- Use a deterministic per-school advisory lock key; avoid hash collisions causing correctness issues by using a stable lock strategy.
- Test concurrent activation within one school and simultaneous activation in two different schools. Each school must end with exactly one active year without affecting the other.

### 2. Attendance save and submit

**Production RPC:** `public.save_class_attendance(p_class_group_id uuid,p_date date,p_entries jsonb)`  
**Application caller:** `src/features/attendance/actions.ts`

Observed production behavior:
- Authorizes with legacy global `has_permission('attendance:take')`.
- Resolves class and homeroom teacher by globally unique UUID and `teacher_user_links`.
- Inserts a session with `ON CONFLICT(class_group_id,attendance_date) DO NOTHING`.
- Upserts entries with `ON CONFLICT(session_id,student_id) DO UPDATE`.
- Checks enrollment/student relationships but has no explicit trusted school context.

Required tenant cutover:
- Resolve school once at the server boundary and pass it through a trusted RPC contract.
- Validate class, teacher membership, session, student, enrollment, and all updates against the same school.
- Decide whether composite conflict targets are needed; global UUIDs already make the old conflict targets unique, but they do not authorize access.
- Keep status validation, duplicate payload rejection, seven-day window, and draft/submit state checks.
- Add negative tests: a teacher in school A cannot save or submit attendance for school B; a student/enrollment from B cannot be injected into an A class; school A saves must not mutate B sessions/entries.

### 3. Public PPDB submission, tracking, and document upload

**Production RPCs:**
- `submit_admission_application(...)`
- `track_admission_application(p_application_number text,p_tracking_token text)`
- `create_admission_document_upload(...)`
- `finalize_admission_document_upload(...)`

**Application caller:** `src/features/admissions/actions.ts`

Observed production behavior:
- Submission reads singleton `admissions_settings WHERE id=true`.
- Department validation is global by department UUID and published flag.
- Application number uses global sequence `admission_application_number_seq` and `SPMB-YYYY-NNNNNN`.
- Submission and tracking use intentionally global IP/phone/application rate-limit buckets.
- Tracking locates the application by global application number and tracking-token hash.
- Upload authorization and finalization find the application by global application number plus tracking-token hash, then use application ID for documents and authorization rows.

Required tenant cutover:
- Resolve public school by verified hostname before submission/tracking/upload.
- Read the admissions singleton scoped to that school; validate department with the same school.
- Bind application lookup and all related status/document/authorization queries to that school.
- Preserve token hash verification, expiry, one-use upload authorization, file metadata verification, upload limits, and global abuse protections.
- Decide application number semantics. Keeping a globally allocated sequence is safe and unambiguous; tenant-local numbering requires a school identifier in the public number or a mandatory school-bound tracking context, plus a concurrency-safe per-school allocator.
- Add tests for identical local sequence candidates in two schools, wrong-host tracking, wrong-school department, and cross-tenant document authorization/finalization. A token from school A must never disclose or mutate school B data.

### 4. Student portal registration approval and invitation claim

**Production RPCs:** `approve_student_portal_registration(p_request_id uuid)`, `claim_student_portal_invitation(p_token text)`

Observed production behavior:
- Approval selects registration request by ID, matches active student by normalized NIS/name/birth date, then checks global uniqueness of `student_portal_accounts.user_id` and `student_id`.
- Invitation claim resolves token hash globally, validates invited email, then checks global user/student portal-account uniqueness.
- Both create the student portal account and assign the global `siswa` role in `user_roles`.

Required tenant cutover:
- Scope registration request, matched student, invitation, and portal account to the same school.
- School-specific roles should be represented by `school_memberships` / `school_membership_roles`; do not copy a school role into global platform RBAC.
- Decide whether one global auth user can have student profiles in more than one school. If yes, global `student_portal_accounts.user_id` uniqueness is incompatible with that product behavior and the relation must become tenant-scoped. Preserve one portal account per student per school.
- Prevent NIS matching from finding a student in another school.

### 5. Teacher invitation claim

**Production RPC:** `claim_teacher_account_invitation(p_token text)`

Observed production behavior:
- Resolves invitation by globally unique token hash and checks email verification and exact invitation email.
- Rejects if teacher is already linked or the global user is already linked in `teacher_user_links`.
- Creates teacher link and global `guru` role in `user_roles`.

Required tenant cutover:
- Scope invitation, teacher, and teacher link to one school.
- Decide whether one global auth user can teach in multiple schools. If yes, uniqueness of `teacher_user_links.user_id` must be scoped by school, while one link per teacher per school remains enforced.
- Assign school role through membership-role tables, not global role rows, while preserving any distinct platform-wide role semantics.
- Test invitation from school A cannot claim a teacher or membership in school B.

### 6. Settings writes

**Application callers:**
- `src/features/settings/theme-actions.ts` upserts `site_settings` with `onConflict: "key"` and deletes by key.
- `src/features/admissions/actions.ts` updates `admissions_settings WHERE id=true`.

Required tenant cutover:
- Classify settings keys as platform-global or school-owned.
- For school-owned theme settings, use `(school_id,key)` conflict target and tenant predicate on reads, updates, and deletes.
- Keep platform-wide settings in a distinct platform scope; do not silently duplicate platform configuration into each school.
- Scope admissions settings by resolved school.
- Include school identity in Next.js cache keys and revalidation paths/tags.

## Important distinction: uniqueness is not authorization

UUID primary keys and globally unique token hashes may remain global. That does not make an RPC tenant-safe. Every privileged function must verify that the record, all referenced records, and all mutations belong to the trusted school context. A client-supplied UUID or `school_id` is only an identifier, never proof of authorization.

## Implementation sequence

1. Complete the repository-wide inventory of privileged functions, server actions, reads, triggers, and cache keys.
2. Define the cross-school global-user membership model and settings/application-number semantics.
3. Introduce a single server-only school-context resolver and thread the trusted context into all server actions and RPC contracts.
4. Add school membership permission checks to each RPC and ensure service-role paths cannot bypass tenant predicates.
5. Add cross-tenant negative tests and per-school concurrency tests before changing uniqueness.
6. Backfill legacy rows only after verified school mapping and explicit treatment of invitations, role assignments, Storage paths, and audit logs.
7. Add tenant-scoped unique indexes and switch application conflict targets in a coordinated migration.
8. Validate the 30 composite foreign keys after backfill and resolve violations before enabling tenant policies.
9. Only then remove legacy global unique constraints that block intended cross-school reuse.

## Production state guardrail

The 30 composite tenant foreign keys remain `NOT VALID`. Legacy school-owned records remain unassigned (`school_id IS NULL`); no tenant is activated. This audit authorizes no backfill, uniqueness replacement, constraint drop, policy enablement, or production function replacement.
