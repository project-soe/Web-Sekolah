# Legacy tenant ownership graph and mapping evidence audit

Date: 2026-12-20  
Status: read-only production data and relationship audit; no ownership assignment approved

## 1. Scope and safety

This audit extends the tenant write-path/legacy-ownership readiness audit. It examines aggregate production relationships and identity-link coverage to determine which legacy records have reliable parent/child lineage and which records remain ambiguous.

No production schema, row, role, grant, RLS policy, RPC, Storage object, Worker configuration, or application code was changed. No school, domain, membership, or platform role was created. No `school_id` was assigned. No first tenant was selected.

Architecture remains one shared Supabase project/database with tenant isolation by trusted hostname, `school_id`, school membership, tenant-scoped authorization, RLS, RPCs, and Storage.

## 2. Production baseline

The prior production ownership snapshot remains the baseline:

- 0 rows in `schools`, `school_domains`, `school_memberships`, `school_membership_roles`, and `platform_user_roles`.
- 10 legacy global `user_roles` assignments.
- 36 tables contain `school_id`, with 334 rows total; all 334 are unassigned (`school_id IS NULL`).
- Singleton-style rows: one each in `school_settings`, `school_profiles`, `admissions_settings`, and `site_settings`.
- No tenant is active and no school domain is verified/mapped.

A focused lineage query covered 325 rows across core student, teacher, class, attendance, portal, PPDB, invitation, and activity tables; all 325 were unassigned. This is a subset of the 334-row/36-table baseline, not a replacement total.

## 3. Aggregate relationship graph

Production read-only counts:

| Relationship / entity | Rows | Observed linkage |
| --- | ---: | --- |
| Students | 8 | 5 have a department relation; 4 are referenced by class enrollment |
| Teachers | 3 | 3 have a department relation |
| Departments | 2 | Root entities; no tenant assignment |
| Academic years | 1 | Root entity; no tenant assignment |
| Class groups | 2 | 1 has a homeroom teacher relation |
| Student class enrollments | 4 | All 4 resolve to a student, class group, and academic year |
| Student class history | 4 | All 4 match an enrollment and the same student |
| Student status history | 11 | Student parent relation exists by FK; school ownership still unresolved |
| Attendance sessions | 1 | Class group and academic-year parents exist |
| Attendance entries | 2 | Both resolve to an attendance session and student |
| Student portal accounts | 2 | Both resolve to a student |
| Student portal invitations | 7 | All 7 resolve to a student |
| Teacher-user links | 2 | Both resolve to a teacher |
| Teacher account invitations | 2 | Both resolve to a teacher |
| PPDB applications | 7 | Application roots; no school assignment |
| PPDB documents | 19 | All 19 resolve to an application |
| PPDB status events | 8 | All 8 resolve to an application |
| PPDB upload authorizations | 27 | All 27 resolve to an application |

These results show internal relational integrity for the inspected sample. They do not identify which legal school owns the root records. A valid foreign key proves the parent-child relation, not the tenant.

### Recommended inheritance rules after owner approval

- A child record should inherit the exact `school_id` of its authoritative parent and be checked against every additional parent relation.
- Enrollment ownership must agree across student, class group, and academic year.
- Attendance entry ownership must agree across session, student, and enrollment.
- Student class history ownership must agree across student, enrollment, academic year, and old/new class groups.
- Portal invitation/account ownership must agree with the linked student.
- Teacher invitation/link ownership must agree with the linked teacher.
- PPDB document, status-event, and upload-authorization ownership must agree with the application.
- A mismatch is an exception; never resolve it by choosing whichever parent happens to have a non-null `school_id`.

All these relationships currently have NULL `school_id` on both sides, so the composite foreign keys do not yet establish a tenant mapping.

## 4. Identity links and legacy roles

The database has 10 legacy global role assignments:

| Role | Assignments |
| --- | ---: |
| Admin Sekolah | 1 |
| Editor | 1 |
| Guru | 2 |
| Operator PPDB | 3 |
| Siswa | 2 |
| Super Admin | 1 |

Aggregate identity-link inspection found:
- 2 student portal account users are linked to student rows.
- 2 teacher-link users are linked to teacher rows.
- Role-to-link overlap exists in the legacy identity model; a role assignment is not itself proof of school ownership.
- 5 distinct users appear as actors in the 213 activity log rows.
- The role model remains global and cannot be copied wholesale into `school_membership_roles`.

Rules:
1. Never migrate global `Super Admin` into a school membership role.
2. Do not infer that a user belongs to a school from email domain, display name, legacy role name, or presence in `user_roles`.
3. Student account links and teacher links identify an account-to-entity relationship; they do not independently prove which school owns that entity.
4. Membership must be created only after the school owner and each account's role/relationship are reviewed.
5. A person may hold a platform role and one or more school memberships; keep these authorization planes distinct.

## 5. Activity log evidence limitations

The 213 activity rows span modules for authentication, students, student portal, teachers, school settings/profile, classes, departments, facilities, admissions, events, achievements, and site settings. Five distinct user IDs appear as actors.

The `activity_logs` schema stores `user_id`, `module`, `entity_type`, `entity_id` (text), `action`, `summary`, and optional `changes`; `entity_id` is not a typed FK. Some auth events have no entity type. Consequently:
- A log's actor can help corroborate who performed an operation, but not which school owned the affected record.
- `module` and `entity_type` are useful hints, not a referential ownership guarantee.
- `entity_id` requires careful type-aware matching to source rows; it must not be blindly cast to UUID or used as an ownership source.
- Logs with no resolvable entity, platform/auth events, or ambiguous actor ownership should remain unassigned or be moved to a separately defined platform audit model.
- Do not bulk-assign all 213 logs based on the current singleton settings record or the majority actor.

## 6. Settings and school identity evidence

The single legacy `school_settings` row contains school identity metadata, and there is one `school_profiles` row and one `admissions_settings` row. This strongly suggests the current application was operated with a single-school configuration, but it does not authorize first-tenant selection.

Important distinctions:
- A school name/NPSN in a legacy settings row is identity evidence that must be cross-checked with the operator's explicit ownership instruction and authoritative records.
- The `website` text in settings is not a verified hostname mapping and must not be treated as domain control.
- A single `school_settings` row is not proof that every global role, auth event, content row, PPDB applicant, Storage object, or activity log belongs to the same legal entity.
- `school_settings`, `school_profiles`, and `admissions_settings` must become per-school records only after singleton semantics and the legacy row's owner are explicitly approved.
- `site_settings` contains a global-key configuration row; decide platform-vs-school scope separately. Do not duplicate a global key into tenant rows until application conflict targets and RLS semantics are changed.

The currently populated school identity in settings remains an unapproved legacy identity candidate. It is not the first tenant, and this audit does not select it.

## 7. PPDB ownership chain

The PPDB data graph is internally connected:
- 7 applications;
- 19 documents;
- 8 status events;
- 27 upload authorizations.

The inspected schema does not provide a direct student FK from an application to a student. Applicant names, guardian contacts, phone numbers, email, and origin-school text are not reliable tenant ownership keys. The application itself is the root capability boundary; every document/event/authorization must inherit its school from the application.

The public PPDB application number and tracking-token hash are globally unique/capability-oriented in the existing design. Keep global uniqueness unless a separately reviewed numbering strategy replaces it. A tracking token must never be allowed to cross school context once hostname-bound tracking is implemented.

## 8. Ownership classification and mapping ledger

Before any backfill, produce a row-level ledger outside production with:
- source table and primary key (stored in a restricted artifact, not public documentation);
- proposed school identity and target `school_id`;
- evidence class and exact evidence reference;
- parent/child lineage validation result;
- actor/account review where relevant;
- Storage object manifest reference;
- reviewer, approval date, and exception reason;
- pre-backfill checksum/count and rollback reference.

Classify each record:
- **Root — owner approval required:** school settings/profile, departments, academic years, students, teachers, content roots, and PPDB applications.
- **Child — inherit only after root approval:** class groups, enrollments/history, attendance, portal links/invitations, teacher links/invitations, PPDB documents/events/upload authorizations, gallery images, and other dependent records.
- **Ambiguous — leave NULL:** activity logs without a deterministic entity owner, global auth/platform events, unresolved identity links, singleton/global configuration, and any record whose parent lineage conflicts.
- **Platform/global — separate disposition:** global roles, platform settings, global abuse-rate-limit data, and platform audit events. Do not force these into a school tenant merely because the app currently has one school profile.

No primary keys, Auth user IDs, names, emails, phone numbers, addresses, tracking hashes, or document paths are included in this public repository audit.

## 9. Safe backfill prerequisites

A future backfill must not begin until all are true:
1. The operator explicitly approves the legal school identity that owns the existing production dataset.
2. Official identity evidence (including NPSN and supporting documents) is cross-checked with that approval.
3. The exact production hostname is verified and mapped to that school.
4. Every root record is reviewed; children inherit ownership only after all parent relations agree.
5. Account-to-student/teacher relationships and memberships are approved individually.
6. Activity logs and global settings have an explicit school/platform/unassigned disposition.
7. Storage objects have a reversible path manifest and tenant policy tests.
8. A fresh backup and isolated restore test pass.
9. Two disposable schools pass cross-tenant read/write/IDOR tests.
10. Backfill is idempotent, produces before/after counts and checksums, and can be rolled back without deleting source rows.

## 10. Explicitly not done

This audit does not:
- create a school or verified domain;
- select the first tenant;
- create memberships or copy legacy roles;
- assign any `school_id`;
- backfill activity logs or singleton settings;
- modify data, schema, RLS, grants, RPCs, Storage, or application code;
- move or rename Storage objects;
- activate tenant routing.

The 334 legacy rows remain unassigned. The ownership graph is more clearly understood, but legal ownership is still an explicit approval gate.
