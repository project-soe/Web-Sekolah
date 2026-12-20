# Production Tenant Unique-Constraint Audit — 2026-12-20

## Scope and method

Read-only inventory of unique indexes on the 33 school-owned tables that received nullable `school_id` in Stage 2B, reviewed after Stage 2D composite foreign keys were deployed.

Production project: `Web-Sekolah`  
PostgreSQL: `17.12`  
Tenant architecture: shared Supabase project, shared database, tenant isolation by `school_id`.

This document records the live production index definitions and a migration-planning classification. **No unique index, primary key, application query, or production row was changed by this audit.**

## Verified Stage 2D baseline

- PR #101 merged after both CI jobs passed.
- Migration `20261219093700_tenant_composite_foreign_keys.sql` applied successfully.
- 30/30 expected composite foreign keys exist with the expected child/parent column pairs and delete actions.
- All 30 remain `NOT VALID`; no legacy-row validation or backfill was attempted.
- Existing sample data remains: 8 students, 3 teachers, 7 admission applications, 1 academic year; all still have `school_id IS NULL`.
- `schools` remains empty. No school has been created or activated.

## Existing unique indexes requiring tenant-scope design

These indexes currently enforce uniqueness across the entire shared database and may prevent two independent schools from using the same local identifier.

| Area | Current production uniqueness | Intended tenant-aware design to evaluate |
|---|---|---|
| Academic years | `academic_years(name)`; partial unique `(is_active) WHERE is_active` | `(school_id, name)`; one active academic year per school, using a partial unique index on `school_id` |
| Content slugs | `slug` on achievements, announcements, events, facilities, galleries, news, departments, teachers | `(school_id, slug)` |
| News categories | `news_categories(name)` and `news_categories(slug)` | `(school_id, name)` and `(school_id, slug)` |
| Student identifiers | `students(nis)`, `students(nisn)` | Per-school uniqueness for each identifier; preserve intended NULL/blank semantics |
| PPDB numbering | `admission_applications(application_number)` | `(school_id, application_number)`; retain global uniqueness for tracking-token hashes |
| Class groups | `(academic_year_id, name)` | Evaluate `(school_id, academic_year_id, name)` and ensure academic year belongs to the same school |
| Attendance sessions | `(class_group_id, attendance_date)` | Evaluate `(school_id, class_group_id, attendance_date)` |
| Attendance entries | `(session_id, enrollment_id)`; `(session_id, student_id)` | Evaluate tenant-prefixed equivalents; retain same-school relationship enforcement |
| Student enrollments | `(student_id, academic_year_id)` | Evaluate `(school_id, student_id, academic_year_id)` |
| Gallery images | `(gallery_id, image_path)` | Evaluate `(school_id, gallery_id, image_path)` |
| Student portal registration | `student_portal_registration_requests(user_id)` | `(school_id, user_id)` if one user may register in more than one school |
| Student portal account | Primary key `user_id`; unique `student_id` | Review account cardinality and all dependent FKs before allowing one user to hold student accounts in multiple schools |
| Student invitations | Partial unique open invitation by `student_id` | Tenant-aware partial uniqueness; token hash remains globally unique |
| Teacher account links | Primary key `teacher_id`; unique `user_id` | Review as `(school_id, teacher_id)` and `(school_id, user_id)` so one user can teach in multiple schools |
| Teacher invitations | Partial unique open invitation by `teacher_id` | Tenant-aware partial uniqueness; invitation token remains globally unique |

## Unique keys that should remain global unless a separate design proves otherwise

- Global primary keys on UUID `id` values. They remain the stable row identifiers and the existing single-column FKs are retained during compatibility rollout.
- `admission_applications(tracking_token_hash)`: tracking tokens must not collide across schools.
- `admission_document_upload_authorizations(object_path)` and `admission_documents(object_path)`: Storage object paths must remain globally unambiguous.
- `student_portal_invitations(token_hash)` and `teacher_account_invitations(token_hash)`: invitation token hashes remain globally unique.
- Platform identity and RBAC uniqueness (users, permissions, roles, platform role assignments) remains platform-scoped, not school-scoped.
- `school_domains(hostname)` remains globally unique because one hostname must resolve to at most one school.

## Singleton and key-value tables need a deliberate model

- `school_settings` currently has a global primary key on `id`.
- `admissions_settings` currently has a global primary key on `id` and is used as a singleton by legacy application code.
- `site_settings` currently has a global primary key on `key`.

Do not simply add a nullable `school_id` to a unique key and assume the old singleton behavior is preserved. The design must explicitly distinguish tenant rows from any platform-level row, define one-row-per-school semantics, and update all application reads/writes atomically with the schema transition.

## Rollout constraints

1. Do not drop or weaken any existing global unique constraint while legacy rows still have `school_id IS NULL`.
2. Do not add replacement indexes that imply application cutover is complete. Existing global indexes continue to constrain writes until a separately reviewed cutover.
3. Before changing uniqueness, inventory duplicate candidates and NULL/blank behavior, review all dependent foreign keys, RPCs, triggers, and application upserts.
4. For partial unique indexes, preserve the exact predicate semantics (for example, claimed/revoked invitation state).
5. Decide whether global platform rows need their own partial unique index, separate from tenant rows.
6. Coordinate the schema change with hostname-scoped application reads/writes and tenant backfill. Do not activate tenants or backfill records as part of a uniqueness-only migration.
7. Test same-school duplicates are rejected and cross-school duplicates are allowed in an isolated database test before production deployment.

## Recommended next stage

Prepare a design-only change for tenant-scoped uniqueness and singleton semantics. The implementation should be split from legacy backfill and application cutover, with particular care around student/teacher account cardinality and the two settings singleton tables.
