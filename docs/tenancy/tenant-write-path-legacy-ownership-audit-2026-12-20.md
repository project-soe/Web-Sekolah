# Tenant write paths and legacy ownership readiness audit — 2026-12-20

## Scope and safety

This document records a source and read-only production audit for the shared-database multi-tenant rollout. It covers representative server actions, RPC write paths, global authorization assumptions, and the current ownership state of legacy rows.

No production schema, data, RLS, grants, Storage objects, bucket settings, application code, or tenant activation was changed. No school has been selected as the first tenant.

## Executive result

**Legacy ownership is not yet assigned.** Production has 0 schools, 0 school domains, 0 school memberships, 0 school membership roles, and 0 platform role assignments. The 36 tables that currently contain `school_id` have 334 rows in total; all 334 have `school_id IS NULL`, and 0 rows are assigned to a school.

This is an intentional safe intermediate state after additive schema rollout. It is not evidence that the rows are safe to expose to a tenant. Tenant activation and data backfill remain blocked until a school mapping is explicitly approved and every write path is tenant-aware.

## 1. Live production ownership snapshot

Read-only production catalog/data counts:

| Item | Rows |
| --- | ---: |
| `schools` | 0 |
| `school_domains` | 0 |
| `school_memberships` | 0 |
| `school_membership_roles` | 0 |
| `platform_user_roles` | 0 |
| Legacy `user_roles` assignments | 10 |
| `school_settings` | 1 |
| `school_profiles` | 1 |
| `admissions_settings` | 1 |
| `site_settings` | 1 |
| Tables with `school_id` | 36 |
| Rows across those 36 tables | 334 |
| Rows with `school_id IS NULL` | 334 |
| Rows with non-null `school_id` | 0 |

Legacy global role assignments, by role name (counts only):

- Admin Sekolah: 1
- Editor: 1
- Guru: 2
- Operator PPDB: 3
- Siswa: 2
- Super Admin: 1

Do not copy legacy role assignments directly into school memberships. In particular, `Super Admin` is a platform-level identity and must never become a school membership role. The existing role table is global and contains a mixed legacy permission model.

### Non-empty tenant-scoped table inventory

| Table | Rows | Current owner |
| --- | ---: | --- |
| `activity_logs` | 213 | Unassigned |
| `admission_applications` | 7 | Unassigned |
| `admission_document_upload_authorizations` | 27 | Unassigned |
| `admission_documents` | 19 | Unassigned |
| `admission_status_events` | 8 | Unassigned |
| `admissions_settings` | 1 | Unassigned |
| `academic_years` | 1 | Unassigned |
| `achievements` | 1 | Unassigned |
| `attendance_entries` | 2 | Unassigned |
| `attendance_entry_history` | 2 | Unassigned |
| `attendance_sessions` | 1 | Unassigned |
| `class_groups` | 2 | Unassigned |
| `departments` | 2 | Unassigned |
| `events` | 1 | Unassigned |
| `facilities` | 1 | Unassigned |
| `school_profiles` | 1 | Unassigned |
| `school_settings` | 1 | Unassigned |
| `site_settings` | 1 | Semantics undecided |
| `student_class_enrollments` | 4 | Unassigned |
| `student_class_history` | 4 | Unassigned |
| `student_portal_accounts` | 2 | Unassigned |
| `student_portal_invitations` | 7 | Unassigned |
| `student_status_history` | 11 | Unassigned |
| `students` | 8 | Unassigned |
| `teacher_account_invitations` | 2 | Unassigned |
| `teacher_user_links` | 2 | Unassigned |
| `teachers` | 3 | Unassigned |

The remaining tables with `school_id` currently contain zero rows. All counts are aggregate and omit personal identifiers.

The legacy `school_settings.website` value and the apparent single-school nature of the current dataset are not proof of legal ownership, domain control, or first-tenant selection. They must not be used as an automatic mapping rule.

## 2. Server action write-path findings

The inspected application actions currently combine application-level `getSession()/can(...)` checks with Supabase table writes or RPC calls. The legacy `can()` helper evaluates the global permission model; it is not a school-membership check and does not provide a trusted `school_id`.

### Student and academic data

- `src/features/students/student-actions.ts`: inserts and updates `students` without `school_id`; archive/restore/status transitions call RPCs by student UUID.
- `src/features/students/class-actions.ts`: creates academic years and class groups without `school_id`; update and bulk promotion/graduation operations identify rows by UUID and global permission.
- `src/features/students/portal-actions.ts`: student portal invitations, approval, and rejection call RPCs using student/request UUIDs. The action-level checks use global student permissions.
- `src/features/attendance/actions.ts`: saves attendance by class-group UUID and date through `save_class_attendance`; submission calls `submit_class_attendance` by session UUID.
- `src/features/attendance/admin-actions.ts`: correction and lock/unlock RPCs identify attendance entry/session by UUID and global attendance permissions.

Required change: derive school context from the verified request hostname on the server, verify the actor's active membership and school-scoped permission, and make each RPC/table write verify that the target row and every related row belong to that same school. Never accept a posted `school_id` as authorization evidence.

### Content, school identity, profile, legal data, and theme

Inspected action modules include:

- `src/features/content/achievement-actions.ts`
- `src/features/content/announcement-actions.ts`
- `src/features/content/department-actions.ts`
- `src/features/content/event-actions.ts`
- `src/features/content/facility-actions.ts`
- `src/features/content/gallery-actions.ts`
- `src/features/content/news-actions.ts`
- `src/features/content/teacher-actions.ts`
- `src/features/school/actions.ts`
- `src/features/school/legal-actions.ts`
- `src/features/school/profile-actions.ts`
- `src/features/school/image-actions.ts`
- `src/features/settings/theme-actions.ts`

These modules use the legacy session/permission model and write tenant-owned tables without consistently assigning or verifying `school_id`. School identity/profile/legal/media writes still rely on singleton-style records or legacy category Storage paths. Theme writes use the global `site_settings.key` conflict target (notably `theme.colors`), so blindly adding school rows would still collide globally or overwrite another school's theme.

Required change: scope every insert, select-before-update, update, delete, upsert conflict target, and activity log to the resolved school. Define a per-school settings/profile/admissions settings key strategy before converting singleton writes. Decide whether `site_settings` is platform-only, school-scoped, or split into separate platform and school settings.

### PPDB

`src/features/admissions/actions.ts` calls:

- `submit_admission_application`
- `track_admission_application`
- `create_admission_document_upload`
- `finalize_admission_document_upload`

The public applicant flow has no authenticated school membership, so tenant context must come from the verified hostname. Submission currently sends applicant data and optional department UUID, but not a school identifier. Tracking and document upload use application number plus tracking token; those secrets are global capabilities and must be bound to the owning application's school. Admin admission settings use the singleton `admissions_settings` row and global `admissions:update` permission.

Required change: bind application creation to the verified school; verify department belongs to that school; keep tracking tokens globally unique but require exact application+school binding; ensure upload authorization, application, document row, and Storage object share one `school_id`. Decide and enforce one admissions settings row per school. Preserve the global rate-limit bucket as platform-wide abuse protection unless a separate reviewed policy is adopted.

### Teacher invitation and account claim

Teacher activation validates and claims an invitation through `validate_teacher_account_invitation` and `claim_teacher_account_invitation`. Invitation token hashes remain globally unique, but the invitation, teacher, claimed Auth user, membership, and school role must be linked atomically to the same school. The global legacy `Guru` role must not be treated as a tenant membership.

### Activity logging

The live `activity_logs` table has 213 rows and all are currently unassigned. Existing actions call `logActivity()` after writes. Tenant-aware logging must derive school identity from the same trusted server context as the business write, not from client form data. For atomic business changes, consider writing the activity record inside the corresponding RPC/transaction so a successful mutation cannot leave an unrelated or missing tenant audit record.

## 3. RPC write-path contract

The previous RPC audit identified these global assumptions that must be corrected or explicitly classified:

| RPC family | Current identifier/context | Tenant requirement |
| --- | --- | --- |
| Academic-year activation | target year UUID; global lock and global deactivation | lock and deactivate only within one school; verify target year belongs to that school |
| Attendance save/submit/correct/lock | class/session/entry UUID | verify membership and same-school class, year, student, enrollment, session, and entry |
| Student lifecycle/archive/restore | student UUID | verify same-school student and related enrollment/history/portal records |
| Student portal invite/approval/claim | student/request UUID and global token | bind invitation, student, registration, Auth user and membership to one school |
| Teacher invitation validate/claim | global token and teacher UUID | bind teacher, invitation, Auth user and membership to one school |
| PPDB submit/track/upload/finalize | application number and tracking token | derive school from hostname at submit; bind every later capability and object to that application and school |
| Activity logging | entity UUID and global actor | persist tenant identity from trusted request context |
| Theme/settings writes | global key/singleton ID | distinguish platform-global from per-school setting and conflict keys |

All RPCs must enforce tenant scope inside the database function, even when the server action already checks membership. Server-side checks improve UX but cannot replace database authorization. SECURITY DEFINER functions require especially strict caller checks and fixed safe search paths.

## 4. Legacy ownership mapping protocol

Do not infer tenant ownership from one school profile, one website string, current data counts, user email, role name, or the fact that the database currently serves one deployment.

Before backfill, prepare a reviewed mapping ledger with these fields:

- source table and primary key;
- target `school_id`;
- ownership evidence and its source;
- parent/foreign-key lineage;
- reviewer and approval date;
- exceptions/ambiguous rows;
- related Storage object mapping;
- rollback reference.

Recommended evidence hierarchy:

1. Explicit owner approval identifying the school that owns the existing production deployment and its records.
2. Authoritative school identity evidence (for example NPSN and official school documents) cross-checked against the operator's instruction.
3. Verified control of the hostname/domain intended for the school.
4. Relational consistency: students, teachers, departments, classes, attendance, portal accounts, invitations, PPDB applications, documents, and history must form one coherent ownership graph.
5. Explicit review of every exception; never silently assign unresolved rows.

The current candidate school mentioned in prior discovery remains unapproved. This document does not designate it or any other school as the first tenant.

### Dependency-aware backfill order (after approval only)

1. Create the approved school identity and verified hostname mapping.
2. Map root entities/settings: departments, academic years, teachers, students, school profile/settings, admissions settings, and content.
3. Map dependent entities: class groups, enrollments, histories, attendance, gallery images, news categories, and related content.
4. Map portal accounts/invitations, teacher invitations/links, PPDB applications, documents, status events, and upload authorizations.
5. Map activity logs using audited actor/entity ownership; leave genuinely platform-level events unassigned or move them to a separate platform audit model.
6. Map legacy Storage objects to the same tenant namespace without moving/deleting objects until an exact reversible manifest and policy test exist.
7. Verify all same-school composite relationships, row counts, checksums/paths, and cross-tenant negative tests before setting the tenant active.

This order is a planning guide only; exact table dependencies and existing data exceptions must be confirmed from production foreign keys and row-level lineage before writing a backfill migration.

## 5. Required test cases

Use disposable schools A and B and separate memberships:

- Each create/update/delete action writes only A's `school_id` when invoked on A's verified host.
- A cannot update a B UUID by changing a hidden form field.
- A cannot attach B's department, teacher, class, academic year, student, enrollment, attendance session, gallery, or document.
- A school staff member cannot use global `can()` permission to bypass missing membership in B.
- Academic-year activation in A never deactivates B's active year.
- Attendance save and submit reject mixed-school student IDs and class/session IDs.
- PPDB tracking token for A cannot read or upload to B's application even if application numbers/path values are manipulated.
- Portal and teacher invitation claims create membership only for the invitation's school; expired/revoked/claimed tokens cannot create a membership.
- Theme/settings writes in A cannot collide with or overwrite B's values.
- Activity log rows inherit the same school as the mutation and cannot be assigned by request payload.
- Legacy backfill maps all 334 current rows deterministically or leaves documented exceptions unassigned; it must never silently set every row to the first created school.

## 6. Release gates

Do not proceed to tenant backfill, tenant RLS activation, hostname routing cutover, or school domain activation until:

1. The first tenant owner is explicitly approved.
2. Every legacy row and Storage object has a reviewed ownership mapping or a documented platform/global disposition.
3. Application write paths and RPCs derive and enforce trusted school context.
4. Per-school settings semantics and user-to-school membership cardinality are decided.
5. Two-school cross-tenant positive and negative tests pass.
6. Backup and restore tests cover the pre-cutover and post-cutover states.
7. Migration ledger, CI, advisors, and post-deploy verification are clean.

## 7. Explicitly not done

This audit does not create schools or memberships, assign any `school_id`, modify RPCs, change role grants, change RLS/Storage, move objects, validate composite FKs, or select the first tenant.
