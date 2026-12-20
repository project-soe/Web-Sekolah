# Tenant-aware unique-constraint design audit

Date: 2026-12-20  
Status: design inventory only; no schema changes approved

## Scope and safety

This document extends the read-only production unique-index inventory recorded in [production-tenant-unique-constraint-audit-2026-12-20.md](production-tenant-unique-constraint-audit-2026-12-20.md).

The production database was inspected read-only after Stage 2D. This audit does not change production schema, data, grants, RLS, application code, or tenant activation. Existing global unique constraints and the 30 composite tenant foreign keys marked `NOT VALID` remain unchanged.

The intended architecture is one shared Supabase project/database with strict school isolation using `school_id`, trusted hostname context, memberships, tenant-aware RLS, and tenant-aware server/RPC entry points.

## Design principles

1. Keep UUID primary keys globally unique. The added `UNIQUE (school_id, id)` keys exist to support composite tenant foreign keys; they do not replace primary keys.
2. Natural keys that describe school-owned records should normally be unique within a school, not across all schools.
3. Preserve global uniqueness for security tokens, global identity, platform RBAC, and hostnames where the namespace is inherently global.
4. Keep partial-index predicates and null semantics exactly understood before replacing an index.
5. Never drop or relax legacy global uniqueness until legacy rows are mapped to a school, application writes and reads carry trusted tenant context, and all dependent RPCs, triggers, foreign keys, and upserts have been migrated and tested.
6. Do not use a client-supplied `school_id` as authorization. Resolve tenant from the trusted host/request context or a verified membership, then bind every read/write to it.

## Production uniqueness inventory and proposed treatment

| Table / key | Current production rule | Proposed direction | Notes / blockers |
|---|---|---|---|
| `academic_years(name)` | Global unique | Tenant-scoped `(school_id,name)` | Verify formatting/case semantics and null legacy rows. |
| `academic_years(is_active)` | One active row globally, partial `WHERE is_active` | One active year per school, partial `(school_id)` where active | Existing RPC uses a global advisory lock and updates every active year. Both must be scoped atomically by tenant. |
| Content slugs: `achievements`, `announcements`, `events`, `facilities`, `galleries`, `news`, `departments`, `teachers` | Global unique `slug` | Tenant-scoped `(school_id,slug)` | Confirm slug normalization and any public URL/cache keys are tenant-aware. |
| `news_categories(name,slug)` | Each globally unique | Tenant-scoped `(school_id,name)` and `(school_id,slug)` | Check case/trim behavior and references from `news.category_id`. |
| `students(nis,nisn)` | Global unique | Tenant-scoped `(school_id,nis)`, `(school_id,nisn)` | Inspect null/empty-string handling and archived students before migration. |
| `admission_applications(application_number)` | Global unique | Retain globally unique public identifier, or redesign deliberately with school code + per-school sequence | Public tracking currently accepts application number and token; do not create ambiguous identifiers. Current generator uses one global sequence and the `SPMB-YYYY-NNNNNN` format. |
| `class_groups(academic_year_id,name)` | Unique per academic-year UUID | Retain logical scope if academic-year IDs are globally unique; optionally make explicit `(school_id,academic_year_id,name)` after school-aware FK design | Composite FK already binds academic year and class group to the same school. |
| `attendance_sessions(class_group_id,attendance_date)` | Unique per class/date | Retain if class_group_id is globally unique; optionally explicit school key for clarity | Current save RPC upserts attendance entries using a legacy conflict target; see below. |
| `attendance_entries(session_id,student_id)` and `(session_id,enrollment_id)` | Unique pairs | Retain if session/student/enrollment IDs remain globally unique; tenant-aware composite alternatives are possible | Current attendance RPC uses `ON CONFLICT(session_id,student_id)`; changing index columns requires changing RPC and tests together. |
| `student_class_enrollments(student_id,academic_year_id)` | One row per student/year | Retain if IDs globally unique; explicit school key is optional | Lifecycle and promotion RPCs must scope all joins/updates by tenant regardless of uniqueness. |
| `gallery_images(gallery_id,image_path)` | Unique per gallery/path | Retain if gallery UUID remains global; optionally explicit school key | Storage path policy must independently enforce tenant prefix/isolation. |
| `student_portal_accounts(user_id)` | Primary key; one portal mapping per global user | Decide whether a global user may be a student in multiple schools; likely needs tenant-aware mapping/cardinality | A primary-key change is a data-model decision, not a mechanical index change. Also review `student_id` uniqueness and all account/profile RPCs. |
| `student_portal_registration_requests(user_id)` | Global unique | Tenant-scoped `(school_id,user_id)` if one user may request registration at multiple schools | Verify registration lifecycle and cleanup behavior. |
| `student_portal_invitations(token_hash)` | Global primary key | Keep global | Opaque security token hashes should remain globally unique. |
| `student_portal_invitations(student_id)` | Partial unique where `claimed_at IS NULL` | Tenant-scoped by school/student, preserving predicate | Expired-but-unclaimed rows currently still satisfy the predicate until cleaned/replaced; preserve semantics unless intentionally redesigned. |
| `teacher_user_links(teacher_id)` | Primary key | Keep teacher entity key globally unique | Teacher entity UUID is globally unique. |
| `teacher_user_links(user_id)` | Global unique | Decide whether one global user may be linked to teacher profiles at multiple schools; likely tenant-scoped if cross-school employment is supported | Must align with school memberships and teacher authorization semantics. |
| `teacher_account_invitations(token_hash)` | Global primary key | Keep global | Opaque token hashes remain globally unique. |
| `teacher_account_invitations(teacher_id)` | Partial unique where unclaimed and not revoked | Tenant-scoped by school/teacher, preserving predicate | Expiry semantics and revocation flow must be tested. |
| `admissions_settings(id)` | Singleton primary key | Replace singleton assumption with one settings row per school | Current public PPDB RPC reads `id=true`; all settings readers/writers and PPDB opening windows need tenant context. |
| `school_settings(id)` | Singleton primary key | One settings row per school | Current application assumes a singleton; audit all readers/writers and seed/default behavior. |
| `site_settings(key)` | Global key-value primary key | Decide platform-global vs school-owned settings by key | Current theme action upserts with `onConflict: "key"`; a tenant key requires an explicit composite conflict target and cache scoping. Do not blindly tenant-scope platform settings. |

## Dependency findings from production and repository inspection

### Academic-year activation

The production `activate_academic_year(uuid)` function:
- checks the legacy global `has_permission('classes:update')`;
- acquires a fixed global advisory transaction lock;
- deactivates every active academic year in the database;
- activates the requested row by UUID.

The application caller is `src/features/students/class-actions.ts`. Tenant cutover must pass trusted request context (not a client-selected school ID), verify the target year belongs to that school, scope both updates, and use a lock key derived from the school identity. The concurrency test `tests/database/concurrency.sh` currently asserts global one-active-year behavior and must become a cross-school concurrency test.

### Attendance upsert

The production `save_class_attendance` routine inserts into `attendance_entries` with `ON CONFLICT(session_id,student_id)`. Its conflict target currently depends on the global unique index `attendance_entries_session_id_student_id_key`. If this key is replaced with a tenant composite index, update the routine, any other callers, and concurrency/duplicate tests in the same application rollout. The other unique pair `(session_id,enrollment_id)` must be reviewed too.

### Public PPDB flow

Production functions `submit_admission_application`, `track_admission_application`, `create_admission_document_upload`, and `finalize_admission_document_upload` operate without tenant context today. The application caller is `src/features/admissions/actions.ts`.

The current submit routine reads the singleton `admissions_settings WHERE id=true`, validates `department_id` globally, applies intentionally global abuse rate limits, allocates an application number from a global sequence, and inserts the application. The tracking and upload routines find records by application number/token. Tenant rollout must bind all four routines to the trusted host-resolved school, scope departments and application/document/status rows, and retain global rate-limit protection unless a separately reviewed design says otherwise. Keep tracking token hashes and upload authorization tokens globally unique.

### Student lifecycle, portal and teacher identity

Production routine definitions show legacy joins and updates by globally unique UUIDs, including enrollment guards, promotion/graduation/status transitions, student portal invitations/claims, teacher links, and attendance operations. Global UUID uniqueness prevents accidental key collision but is not an authorization boundary. Every privileged function must check that the requested record and all related records belong to the same trusted school.

The global `user_id` uniqueness on student portal and teacher-link tables is a separate identity-cardinality decision. Do not change it until the intended cross-school user model is explicit and account/RPC flows are updated.

### Key-value settings

Repository search found `src/features/settings/theme-actions.ts` upserting `site_settings` with `onConflict: "key"`. This is a concrete application dependency on global key uniqueness. A tenant-specific settings design must update the conflict target and all settings reads, default seeds, and cache keys. Classify each key as platform-wide or school-owned first.

## Required work before any uniqueness migration

- [ ] Complete a repository-wide inventory of all `upsert`, `onConflict`, insert-ignore, and duplicate-key handling for the affected tables.
- [ ] Inventory every production RPC and trigger that reads/writes these tables, including exact grants and callers.
- [ ] Define cardinality for global users linked to student/teacher profiles across multiple schools.
- [ ] Define whether PPDB application numbers remain globally unique or become school-coded; preserve token-based tracking security either way.
- [ ] Define singleton semantics for `school_settings`, `admissions_settings`, and each `site_settings` key.
- [ ] Define handling of NULL/blank natural keys and archived records; inspect duplicates after a proposed school mapping.
- [ ] Design tenant-aware conflict targets and retain all partial-index predicates.
- [ ] Add tests proving the same natural key is allowed in two schools and rejected within one school.
- [ ] Add cross-school RPC tests for negative isolation, including attendance upsert, academic-year activation, PPDB tracking/upload, portal account claims, and settings.
- [ ] Deploy application/RPC tenant context and complete legacy backfill before removing any legacy global uniqueness that blocks cross-school duplicates.

## Current production posture

No tenant was created or activated by this audit. Legacy school-owned records remain unassigned (`school_id IS NULL`). The Stage 2D composite foreign keys remain `NOT VALID`; no validation, backfill, index replacement, or constraint drop is authorized by this document.
