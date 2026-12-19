# Production tenant boundary and mapping audit — 2026-12-19

**Project:** Web-Sekolah (`nofznzznzjsvnkrmzpwx`)  
**Mode:** Read-only data inventory after additive tenant foundation deployment. No operational records, Auth identities, or Storage objects were backfilled or moved.

## Executive result

The existing production dataset still represents one school installation, with a strong identity candidate:

- School candidate: **SMK Negeri 4 OKU**
- NPSN: **10604742**
- Singleton identity configuration: one row in each of `school_settings`, `school_profiles`, `admissions_settings`, and `site_settings`.
- The configured website value is `https://susa-sosa.my.id`. This is editable application content and is **not** proof of domain ownership.
- The new tenant registry is empty: zero rows in `schools`, `school_domains`, `school_memberships`, `school_membership_roles`, and `platform_user_roles`.

This candidate is not yet a production tenant. No hostname is verified, no membership has been backfilled, and no operational table has a `school_id` boundary yet.

## Current account and role aggregates

Only aggregate counts are recorded here; no user IDs, names, or email addresses are included.

| Measure | Count |
|---|---:|
| `public.users` accounts | 5 |
| Active, non-deleted accounts | 5 |
| Accounts matching `auth.users` | 5 |
| Accounts without a legacy role | 0 |
| Legacy role assignments | 10 |
| Accounts linked to a teacher record | 2 |
| Accounts linked to a student portal account | 2 |
| Orphan teacher-user links | 0 |
| Orphan student-portal links | 0 |

Legacy role assignment distribution:

| Legacy role | Assignments | Distinct accounts |
|---|---:|---:|
| `admin_sekolah` | 1 | 1 |
| `editor` | 1 | 1 |
| `guru` | 2 | 2 |
| `operator_ppdb` | 3 | 3 |
| `siswa` | 2 | 2 |
| `super_admin` | 1 | 1 |

Account-level relationship patterns observed (without account identifiers):

- Two `siswa` accounts each have a student-portal link.
- Two teacher-linked accounts carry school roles; one has `guru` + `operator_ppdb`, and one has `admin_sekolah` + `editor` + `guru` + `operator_ppdb`.
- One account carries `operator_ppdb` and `super_admin`, but has no teacher or student link. Its school membership and PPDB role must be reviewed explicitly. **Never copy `super_admin` into `school_membership_roles`.**
- The role counts alone are not authorization evidence and must not drive a bulk copy.

### Teacher and student relationship coverage

| Relationship | Records | Linked |
|---|---:|---:|
| Teacher records | 3 | 2 user links |
| Student records | 8 | 2 portal accounts |

Invitation state:

| Invitation type | Total | Claimed | Expired and unclaimed | Pending and unexpired |
|---|---:|---:|---:|---:|
| Teacher | 2 | 2 | 0 | 0 |
| Student portal | 7 | 2 | 5 | 0 |

Expired student invitations must not create memberships. A claimed invitation is relationship evidence, but the account and school role still need to be checked against the row-level manifest before backfill.

## Operational table inventory

Exact production row counts, queried without selecting business or personal row values:

| Table | Rows | Table | Rows |
|---|---:|---|---:|
| `academic_years` | 1 | `achievements` | 1 |
| `activity_logs` | 213 | `admission_applications` | 7 |
| `admission_document_upload_authorizations` | 27 | `admission_documents` | 19 |
| `admission_rate_limit_buckets` | 7 | `admission_status_events` | 8 |
| `admissions_settings` | 1 | `announcements` | 0 |
| `attendance_entries` | 2 | `attendance_entry_history` | 2 |
| `attendance_sessions` | 1 | `class_groups` | 2 |
| `departments` | 2 | `events` | 1 |
| `facilities` | 1 | `galleries` | 0 |
| `gallery_images` | 0 | `news` | 0 |
| `news_categories` | 0 | `school_profiles` | 1 |
| `school_settings` | 1 | `site_settings` | 1 |
| `student_class_enrollments` | 4 | `student_class_history` | 4 |
| `student_portal_accounts` | 2 | `student_portal_invitations` | 7 |
| `student_portal_registration_requests` | 0 | `student_status_history` | 11 |
| `students` | 8 | `teacher_account_invitations` | 2 |
| `teacher_user_links` | 2 | `teachers` | 3 |
| `user_roles` | 10 | `users` | 5 |
| `roles` | 7 | `permissions` | 130 |
| `role_permissions` | 109 |  |  |

The tenant registry and membership tables currently contain zero rows. The role and permission catalogs remain global.

## Storage inventory

| Bucket | Visibility | Objects |
|---|---|---:|
| `admission-docs` | Private | 19 |
| `media` | Public | 4 |
| `public-docs` | Public | 0 |
| **Total** |  | **23** |

The verified backup includes all 23 current Storage objects. Storage paths still use the legacy layout; tenant-prefixed paths and Storage policies must be designed and tested before any object move. Do not infer tenant ownership from an object path alone.

## Data-boundary classification

### Global/platform data

- `auth.users` and `public.users`: global identity; one user may join multiple schools.
- `roles`, `permissions`, `role_permissions`: shared role and permission catalog.
- `platform_user_roles`: platform-only privileges; never copied into school role assignments.
- `user_roles`: legacy global authorization bridge; retain until all callers and account mappings have moved safely.

### School-scoped data

The following are school content or operational data and need a tenant key, tenant-aware uniqueness, and same-school relationship enforcement:

- School identity/configuration: `school_settings`, `school_profiles`, `admissions_settings`, `site_settings`.
- Public content: `achievements`, `announcements`, `events`, `facilities`, `galleries`, `gallery_images`, `news`, `news_categories`.
- Academic operations: `academic_years`, `departments`, `teachers`, `students`, `class_groups`, `student_class_enrollments`, `student_class_history`, `student_status_history`.
- Attendance: `attendance_sessions`, `attendance_entries`, `attendance_entry_history`.
- Student/teacher identity links and invitations: `student_portal_accounts`, `student_portal_invitations`, `student_portal_registration_requests`, `teacher_user_links`, `teacher_account_invitations`.
- Admissions and private uploads: `admission_applications`, `admission_documents`, `admission_status_events`, `admission_document_upload_authorizations`, `admission_rate_limit_buckets`.
- Audit: `activity_logs` should carry a nullable tenant scope for school actions and a distinct platform scope for platform actions.

## Constraint and relationship changes required

The live catalog currently has global unique keys that must be reviewed before adding a second school. Likely tenant-scoped candidates include:

- Academic/content slugs and names: `academic_years.name`, the one-active-academic-year partial index, `departments.slug`, `teachers.slug`, `achievements.slug`, `announcements.slug`, `events.slug`, `facilities.slug`, `galleries.slug`, `news.slug`, `news_categories.name/slug`.
- School-specific identifiers: `students.nis`, `students.nisn`, `admission_applications.application_number`.
- Relationship uniqueness: `student_class_enrollments(student_id, academic_year_id)`, `attendance_sessions(class_group_id, attendance_date)`, `student_portal_registration_requests.user_id`, teacher/student account links, and open-invitation indexes.
- Singleton keys: boolean primary keys on `school_settings`, `school_profiles`, and `admissions_settings`; `site_settings.key` currently has a global primary key.

Global identity/catalog keys such as `users.email`, `roles.slug`, `permissions.code`, and `school_domains.hostname` should remain global where that is the intended product rule. Storage object paths may remain globally unique if the path itself contains the tenant prefix.

Current foreign keys are mostly single-column relationships. Cross-tenant protection will require composite unique keys and composite foreign keys for related school-owned records, including department-to-student/teacher/class/admission relationships; academic-year/class/student enrollment; attendance session/entry/enrollment; portal accounts/invitations; teacher links/invitations; admission application/documents/events; and gallery/image relationships.

Do not add `school_id` and assume filtering is enough. The final model must enforce same-school references at the database layer.

## Required decisions and next-stage gates

1. Confirm the candidate school identity (SMK Negeri 4 OKU / NPSN 10604742) as the first tenant.
2. Review the one `operator_ppdb` + `super_admin` account that has no teacher/student relationship. Decide whether it receives only platform scope or also an explicit school-scoped PPDB membership. The `super_admin` role itself remains platform-only.
3. Produce the private row-level mapping manifest for all five accounts and all school-owned records. Keep user IDs/emails out of the public repository.
4. Resolve the one unlinked teacher record and the six students without portal accounts as data relationships, not as invitations or user memberships.
5. Verify school domain ownership independently. Do not set `susa-sosa.my.id` to verified based on the editable website field.
6. Design additive tenant-key migrations and preflight duplicate/orphan checks before any backfill.
7. Add and verify tenant-aware RLS, composite foreign keys, unique constraints, application query context, and Storage policies before onboarding a second school.

**Status: mapping is partially evidenced but not ready for automatic backfill.** The three additive tenant foundation migrations are deployed and the migration ledger now matches GitHub exactly. Operational data, legacy roles, application routes, and Storage paths remain in the single-school compatibility state.
