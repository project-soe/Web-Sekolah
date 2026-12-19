# Stage 1D — Existing tenant mapping dry-run

**Audit date:** 2026-12-16  
**Environment:** Supabase production project `Web-Sekolah` (`nofznzznzjsvnkrmzpwx`)  
**Mode:** Read-only inspection. No production DDL, DML, Auth, Storage, or migration-history changes were performed.

## Executive result

The current production dataset has one strong school-identity candidate:

- **School:** SMK Negeri 4 OKU
- **NPSN:** 10604742
- **Evidence:** exactly one row in each of `school_settings`, `school_profiles`, and `admissions_settings`; exactly one row in `site_settings`.
- **Tenant status:** candidate only. No `schools` row has been created and no operational data has been assigned to a tenant.

This is consistent with the current single-school application becoming the first tenant in the shared Supabase project. It is not yet sufficient authorization to backfill: operational tables do not carry `school_id`, so row ownership is inferred from the application's current single-school configuration rather than enforced by a relational key.

## Singleton configuration snapshot

| Table | Rows |
|---|---:|
| `school_settings` | 1 |
| `school_profiles` | 1 |
| `site_settings` | 1 |
| `admissions_settings` | 1 |

The current `school_settings` identity fields report the school and NPSN above. The configured `website` value is `https://susa-sosa.my.id`. This field is application content, **not proof of domain ownership**. It must not be inserted into `school_domains` as verified without a separate DNS/HTTP ownership challenge.

## Operational data row-count snapshot

Counts are exact `count(*)` results from read-only aggregate queries. No row values or student/teacher PII were selected.

| Table | Rows |
|---|---:|
| `academic_years` | 1 |
| `class_groups` | 2 |
| `student_class_enrollments` | 4 |
| `student_class_history` | 4 |
| `student_status_history` | 11 |
| `departments` | 2 |
| `teachers` | 3 |
| `students` | 8 |
| `teacher_user_links` | 2 |
| `teacher_account_invitations` | 2 |
| `student_portal_accounts` | 2 |
| `student_portal_invitations` | 7 |
| `student_portal_registration_requests` | 0 |
| `attendance_sessions` | 1 |
| `attendance_entries` | 2 |
| `attendance_entry_history` | 2 |
| `admission_applications` | 7 |
| `admission_documents` | 19 |
| `admission_status_events` | 8 |
| `admission_document_upload_authorizations` | 27 |
| `activity_logs` | 213 |

Other public content tables were not included in this count snapshot. All 39 public base tables were confirmed present in the schema inventory.

## Legacy global role inventory

| Legacy role | Assignments | Distinct users |
|---|---:|---:|
| `admin_sekolah` | 1 | 1 |
| `editor` | 1 | 1 |
| `guru` | 2 | 2 |
| `operator_ppdb` | 3 | 3 |
| `siswa` | 2 | 2 |
| `super_admin` | 1 | 1 |

Counts are not a user-by-user migration manifest. They do not establish that every account should receive a membership in the candidate school.

### Mapping rules — do not automate from role counts alone

1. `super_admin` is a platform role and must be reviewed for `platform_user_roles`; never copy it into `school_membership_roles`.
2. `admin_sekolah`, `editor`, `operator_ppdb`, `guru`, and `siswa` are candidate school roles, but each account must be matched to the candidate school using verified operational evidence.
3. Existing `teacher_user_links` and `student_portal_accounts` provide relationship evidence for some teacher/student accounts, but the current counts show these links do not cover every teacher/student record.
4. Invitation rows must be reviewed with their target teacher/student and email-binding rules. A pending invitation alone must not create an active membership.
5. Accounts without sufficient evidence remain unmapped and require manual review. Do not create memberships for all users or copy global roles wholesale.

## Domain mapping decision

No verified hostname is inferred from `school_settings.website`. The value is editable application data, may be stale, and does not prove DNS control. Domain onboarding must separately:

1. normalize the hostname with the application helper;
2. create a `pending` `school_domains` record;
3. issue a one-time DNS TXT or HTTP challenge and store only its hash/metadata;
4. verify ownership server-side;
5. set `verified` and `verified_at` only after successful proof.

## Backfill readiness

**Status: NOT READY.** The following gates remain:

- Produce a fresh production backup covering database data and required Storage metadata/objects.
- Verify archive integrity and perform a restore test in an isolated environment.
- Build a row-level mapping manifest for every account and operational table; record unresolved rows without changing them.
- Confirm the candidate school identity and domain with the system owner.
- Review the manifest and expected row counts before any DDL/DML backfill.
- Prepare rollback steps and keep old Storage objects until copy/checksum verification is complete.

Previously created backups from November 2026 predate this audit and are not accepted as the current pre-migration backup.

## Next implementation boundary

Stage 1A–1C are additive foundations and their tests run in ephemeral PostgreSQL CI. The new tenant helper functions are not yet used by application sessions or routes. The legacy global RBAC remains active.

The next data-boundary migration must be separate and incremental. It must not:
- bulk-copy `user_roles` into memberships;
- treat a client-supplied `school_id`, hostname, or `Origin` header as authorization;
- enable tenant RLS on operational tables before the relevant rows, composite keys, server paths, and policies are ready;
- run against production before the backup/restore and mapping gates above are satisfied.

**No production data was modified by this dry-run.**
