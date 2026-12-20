# Tenant identity and singleton settings cardinality audit

**Audit date:** 2026-12-20  
**Scope:** Read-only production schema and row-count inspection for account-to-school cardinality and singleton configuration tables.  
**Status:** Design findings only; no production data or schema changed.

## Executive summary

The tenant foundation currently has no provisioned schools, memberships, membership roles, or platform-role assignments. The legacy application still has 10 rows in `user_roles`. Two student portal account links and two teacher account links exist, and all four have `school_id IS NULL`.

The current uniqueness constraints encode platform-wide identity assumptions that must be revisited before tenant backfill:

- `student_portal_accounts` uses `user_id` as its primary key and `student_id` as a global unique key.
- `teacher_user_links` uses `teacher_id` as its primary key and has a global unique key on `user_id`.
- These constraints currently prevent one auth user from being linked to multiple student records or multiple teacher records anywhere in the shared database. Whether that is intended product behavior is not established by the current data.

The three school configuration tables are singleton-shaped using boolean primary keys, but each currently contains one unassigned row. They need an explicit tenant-scoped singleton model before multiple schools are onboarded. `site_settings` has a global primary key on `key`; its current `theme.colors` row is unassigned and public.

## Production evidence

Read-only queries against the production project returned:

| Table | Rows | Unassigned school_id |
|---|---:|---:|
| `student_portal_accounts` | 2 | 2 |
| `teacher_user_links` | 2 | 2 |
| `school_memberships` | 0 | — |
| `school_membership_roles` | 0 | — |
| `platform_user_roles` | 0 | — |
| `school_settings` | 1 | 1 |
| `school_profiles` | 1 | 1 |
| `admissions_settings` | 1 | 1 |
| `site_settings` | 1 | 1 |

Additional aggregate checks:

- Both student portal account rows have distinct `user_id` and `student_id` values.
- Both teacher link rows have distinct `user_id` and `teacher_id` values.
- No auth user is currently shared between the student-account and teacher-link tables.
- There are 10 legacy `user_roles` rows.
- The only current `site_settings` key is `theme.colors`; it is marked public and has no `school_id`.
- No school or membership has been created. No legacy role was copied into the new tenant membership model.

No user IDs, student IDs, teacher IDs, names, emails, or tokens are included in this document.

## Account-to-school cardinality

### Student portal accounts

Current constraints:

- Primary key: `(user_id)`
- Global unique: `(student_id)`
- Tenant composite FK: `(school_id, student_id) -> students(school_id, id)`, currently `NOT VALID`
- Legacy single-column student FK remains in place.

Questions that must be answered by product policy before changing constraints:

1. Is a portal login strictly one student identity globally?
2. Can a parent/guardian login represent more than one student?
3. Can the same auth user have student identities in different schools?
4. Is a student account always a student self-service account, or may it become a guardian-linked account?

Possible models (not selected):

- **One user = one student globally:** retain the current `user_id` primary key and document/enforce that product rule.
- **One user = one student per school:** use a tenant-scoped uniqueness key such as `(school_id, user_id)`, while preserving a deliberate uniqueness rule for each student.
- **One user = multiple students:** introduce a separate user-to-student relationship model; do not overload a one-row account table.

Do not change the current key until the intended student/guardian experience and existing portal claim/approval flows are confirmed.

### Teacher user links

Current constraints:

- Primary key: `(teacher_id)`
- Global unique: `(user_id)`
- Tenant composite FK: `(school_id, teacher_id) -> teachers(school_id, id)`, currently `NOT VALID`
- Legacy single-column teacher FK remains in place.

The global unique `user_id` currently prevents one user account from representing teacher records in more than one school. A multi-school teacher is a plausible operational case, but the current evidence does not establish whether the product should support it.

Potential tenant model if multi-school teaching is supported:

- Keep each teacher record linked to one user at most.
- Scope user uniqueness by school, e.g. `UNIQUE (school_id, user_id)`.
- Keep the teacher identity relationship tenant-bound and preserve the composite FK.
- Review invitation-claim RPCs and all upsert/conflict targets before changing the index.

Do not remove the global unique index until invitation flows and cross-school tests are updated.

### Platform roles versus school roles

Production currently has 10 legacy `user_roles` rows and zero rows in the new `platform_user_roles`, `school_memberships`, and `school_membership_roles` tables.

Keep these authority domains separate:

- Platform-level roles (e.g. super administrator or platform support) belong in `platform_user_roles`.
- School staff/student roles belong to a school membership and its school-scoped role assignments.
- A legacy global role name is not proof of school membership.
- Never copy a legacy super-admin assignment into a school membership.
- Role migration requires an explicit identity-to-school evidence map and reviewed role translation.

## Singleton configuration tables

### `school_settings`

Current shape: boolean `id` primary key with a `school_id` column and composite unique key `(school_id, id)`. One existing row has no school assignment.

Recommended target semantics: one settings row per school. Keep the boolean singleton identifier only if it remains useful for compatibility, but enforce one row per school with an explicit unique constraint on `school_id` (after handling the legacy NULL row deliberately). All reads/writes and upserts must carry trusted tenant context.

### `school_profiles`

Current shape: boolean `id` primary key, composite unique key `(school_id, id)`, and one unassigned row.

Recommended target semantics: one profile row per school, with school-scoped read/write authorization. The current public singleton policy must not remain globally visible once the application serves multiple school domains.

### `admissions_settings`

Current shape: boolean `id` primary key, composite unique key `(school_id, id)`, and one unassigned row.

Recommended target semantics: one admissions configuration per school. PPDB submission, tracking, upload authorization, and document finalization must all resolve the same school from trusted request context and use that school's admissions settings. The existing global application-number sequence and global rate-limit buckets are separate concerns and may remain platform-global if intentionally designed that way.

### `site_settings`

Current shape: text `key` primary key, `school_id` column, one public unassigned row `theme.colors`.

The current key-only primary key and application upsert conflict target `key` encode global configuration. Decide which keys are platform-wide and which are school-owned:

- Platform settings should remain in a clearly platform-scoped namespace/model and must not be read as a school theme by accident.
- School settings should use tenant-scoped identity such as `(school_id, key)`.
- Public theme reads must resolve the verified hostname first and return only that school's public theme.
- Update the theme action's conflict target and cache invalidation strategy as part of the same cutover.
- Do not simply add `school_id` to the primary key without addressing the existing global `key` primary key and legacy `theme.colors` row.

## Required implementation gates

1. Confirm student/guardian account cardinality and multi-school teacher policy.
2. Define the platform-versus-school settings key catalogue.
3. Decide how the existing unassigned singleton rows will be assigned, retained as platform configuration, or replaced. Do not infer ownership from the website field or legacy role names.
4. Update application read/write paths, upsert conflict targets, invitation claims, and cache keys.
5. Add tests for:
   - one user linked to student identities in two schools (allowed or rejected according to policy);
   - one teacher user linked across two schools (allowed or rejected according to policy);
   - cross-school invitation claim rejection;
   - a school cannot read or mutate another school's settings;
   - public theme resolution returns only the verified host's school theme;
   - platform settings remain inaccessible to ordinary school members unless explicitly granted.
6. Back up and verify restore before production rollout.
7. Backfill only from an approved mapping ledger, then validate composite foreign keys and replace legacy constraints in a separate, reversible rollout.

## Explicit non-actions

This audit did not:

- create or activate a school;
- assign any `school_id`;
- alter primary keys, unique indexes, foreign keys, RLS, grants, policies, functions, or Storage;
- migrate legacy roles;
- change application code or deployment configuration;
- select a first tenant school.

All four current account-link rows and all four singleton/configuration rows remain untouched.
