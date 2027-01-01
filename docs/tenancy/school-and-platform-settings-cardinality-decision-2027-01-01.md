# Decision record: school and platform settings cardinality — 2027-01-01

**Status:** Proposed ownership model; no schema or production changes authorized.  
**Production inspection:** Read-only Supabase catalog and aggregate row-count queries on 2027-01-01.  
**Repository baseline:** `a6475e926a5ce358b5f6b23c86140784c378c236` (PR #139 merged).

## Executive decision

The four settings tables must not be treated as interchangeable:

- `school_settings`: school-owned singleton (one row per school).
- `school_profiles`: school-owned singleton (one row per school).
- `admissions_settings`: school-owned singleton (one row per school).
- `site_settings`: mixed ownership is likely. Theme and public website presentation settings are school-owned; platform-wide operational/security settings, if any, must remain platform-owned. Each key needs an explicit ownership classification before schema or RLS changes.

Do not backfill the current rows to an assumed school. The live database has no school ownership assigned to any of these rows.

## Live database observations

Read-only checks against production found:

| Table | Rows | `school_id IS NULL` | `school_id IS NOT NULL` |
|---|---:|---:|---:|
| `school_settings` | 1 | 1 | 0 |
| `school_profiles` | 1 | 1 | 0 |
| `admissions_settings` | 1 | 1 | 0 |
| `site_settings` | 1 | 1 | 0 |

Catalog details:

- The first three tables use a boolean `id` primary key constrained to a singleton value, plus a composite unique key `(school_id, id)`. Their current schema is still structurally anchored to the old global singleton. The nullable `school_id` column and composite key do not by themselves prove complete per-school support.
- `site_settings` has `key` as its primary key. Adding nullable `school_id` did not permit two schools to own the same setting key.
- All four tables have a `school_id` foreign key to `schools`, but all current rows remain unassigned.
- The current application query modules for school settings and school profile call `maybeSingle()` without a tenant argument. Theme query selects `site_settings` by `key='theme.colors'` and `is_public=true`, also without tenant scope.

These facts are based on catalog metadata and aggregate counts only. No setting values were read or changed.

## Ownership model

### 1. `school_settings` — school-owned

Contains school identity and contact/accreditation information (name, NPSN/NSS, address, contact channels, establishment and operational decrees, accreditation metadata). These are inherently attributes of an individual school.

Target invariant:
- exactly zero or one row per `school_id`;
- non-null `school_id` for all tenant-owned rows after an approved data migration;
- no global fallback row in tenant-aware runtime;
- all reads/writes require a resolved school context; writes require school permission;
- the current legacy row must remain unmapped until the school ownership is explicitly confirmed.

### 2. `school_profiles` — school-owned

Vision, mission, history, objectives, headmaster message and related school profile media are school-specific.

Target invariant:
- exactly zero or one row per `school_id`;
- parent/media references must resolve to objects owned by the same school;
- public reads expose only intended fields for the hostname-resolved school;
- edits require school membership and settings/profile permission.

### 3. `admissions_settings` — school-owned

Admission open/close status, dates and instructions are specific to a school's PPDB process.

Target invariant:
- exactly zero or one row per `school_id`;
- public application status and admission submission flow resolve the school from a verified domain;
- application, documents, rate limits, upload authorizations and settings all bind to the same school;
- a missing school setting must fail closed or use a deliberately defined per-school default, never borrow another school's global row.

The current boolean singleton primary key must be redesigned before multiple schools can own independent rows.

### 4. `site_settings` — classify each key

The table currently uses a global primary key `key`, so it cannot safely represent the same key for multiple schools. The live key inventory contains exactly one row: `theme.colors` (`is_public=true`, `school_id IS NULL`). The theme query consumes this key for the public school website, and the existing permission migration grants `settings:view` and `settings:update` to `admin_sekolah`. This strongly indicates that theme colors are school-owned, not platform-wide. No other key is currently present in the inspected production table; future keys still require explicit classification.

Proposed key classification:
- `theme.colors`: school-owned.
- Other public website appearance/content configuration keys: school-owned only after key-by-key inventory.
- Platform runtime, security, billing, provider or orchestration keys (if present): platform-owned and never readable/writable through school admin permissions.

Do not infer ownership solely from `is_public`; public visibility and ownership are separate properties.

Possible schema direction (not yet approved for migration):
- use a surrogate row identity rather than `key` as the sole primary key;
- enforce one platform row per key with a partial unique index where `school_id IS NULL`;
- enforce one school row per key with a unique index on `(school_id, key)` where `school_id IS NOT NULL`;
- require every key to be registered in an ownership allowlist or represented in a typed settings model;
- separate platform settings access from school settings access in RLS, RPCs and server actions.

A separate `school_site_settings` table may be preferable if it makes platform/school access easier to reason about. Choose only after inventorying every key, write path and consumer.

## Required application changes before tenant cutover

- Change `getSchoolSettings` and `getSchoolProfile` to require a validated school context and include school identity in cache/query arguments.
- Change `getTheme` to resolve the school-owned theme key within the current school context.
- Update settings/profile/theme server actions and their RPCs to enforce `has_school_permission` for the exact school.
- Replace old global RLS policies; do not add permissive tenant policies alongside global policies and assume they override them.
- Keep platform settings on separate platform authorization paths.
- Remove global singleton fallback from tenant-facing requests.
- Preserve safe behavior for the legacy unassigned row until ownership mapping is reviewed and approved.

## Required tests

1. Seed two schools and prove each can have independent settings/profile/admissions rows.
2. Verify a duplicate `theme.colors` key is permitted across two schools but rejected twice within one school.
3. Verify a platform-owned key cannot be read or changed by a school administrator.
4. Verify public school A cannot read school B's profile, theme or admission settings.
5. Verify an unknown hostname has no fallback to the legacy global row.
6. Verify a missing school row does not silently select another school's row.
7. Verify caches cannot reuse A's settings for B.
8. Verify every legacy global policy and old direct-table route is removed or constrained at cutover.
9. Verify school profile media and admission uploads have same-school ownership checks.

## Release gates

No migration or production data update until:
- a complete key inventory and ownership map for `site_settings` is reviewed;
- the owner of each existing singleton row is confirmed from authoritative business records;
- all consumers, direct writes, RLS policies and RPCs are mapped;
- two-school regression tests pass;
- migration-ledger drift is reconciled only after fresh database + Storage backup and successful isolated restore proof;
- rollback is documented and tested.

## Safety statement

This PR records source/catalog observations and an ownership proposal only. It changes no production schema, data, RLS, grants, Storage, Auth settings, application code, domain mapping or tenant membership. It does not authorize mapping the existing singleton rows to a school.
