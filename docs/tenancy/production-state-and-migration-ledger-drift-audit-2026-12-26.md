# Production state and migration-ledger drift audit — 2026-12-26

**Audit date:** 2026-12-26  
**Repository:** `project-soe/Web-Sekolah`  
**Supabase project:** `nofznzznzjsvnkrmzpwx`  
**Scope:** Read-only comparison of GitHub migration filenames, the live Supabase migration ledger, and selected live catalog objects.

## Executive summary

The migration-parity statement in the 2026-12-20 follow-up section of this document is no longer supported by the live production ledger queried on 2026-12-26.

The inventory captured during the 2026-12-26 audit (before PR #127 was merged) was:

| Source | Count |
|---|---:|
| SQL migration files on GitHub `main` | 66 |
| Rows in `supabase_migrations.schema_migrations` | 68 |
| Exact version matches | 62 |
| GitHub-only versions | 4 |
| Production-only versions | 6 |

There are no duplicate production versions. The live production ledger's latest version is `20261219093610`.

This is a migration-history drift, not proof that the corresponding DDL is absent. The live catalog independently confirms the effects associated with the four GitHub-only migration files. Do not reapply those files merely because their versions are missing from the ledger.

## Exact version differences

### GitHub-only versions

| Version | Migration |
|---|---|
| `20261219135048` | `additive_school_scope_columns` |
| `20261219141052` | `tenant_composite_identity_keys` |
| `20261220061446` | `tenant_composite_foreign_keys` |
| `20261220130334` | `platform_access_rpc` |

### Production-only versions

| Version | Ledger name |
|---|---|
| `20261216092129` | `tenant_identity_membership` |
| `20261216092345` | `tenant_identity_membership` |
| `20261216092532` | `tenant_identity_membership` |
| `20261216095246` | `tenant_context_helpers` |
| `20261219093600` | `additive_school_scope_columns` |
| `20261219093610` | `tenant_composite_identity_keys` |

The first four production-only rows have no matching migration file on current `main`. Earlier documentation described two of the rows as orphaned empty ledger entries that had been removed; the live ledger still contains them. Their statements, creator, and idempotency metadata must be inspected before any repair decision.

The last two production-only rows are the former repository filename versions for the additive school-scope and composite identity migrations. Current `main` uses the four later versions listed above.

## Live catalog verification

Read-only catalog queries on 2026-12-26 confirmed:

- 33 operational tables have nullable UUID `school_id` columns.
- 28 tenant composite unique constraints named `*_school_id_id_key` exist.
- 30 tenant composite foreign keys named `*_tenant_fkey` exist.
- `public.resolve_school_by_hostname(text)` exists.
- `public.my_school_access(uuid)` exists.
- `public.my_platform_access()` exists.

These observations show that the database contains the schema effects associated with the four GitHub-only migration files. The migration ledger does not record those four versions under the filenames currently committed to `main`.

The following live data counts were also confirmed:

| Item | Count |
|---|---:|
| `schools` | 0 |
| `school_memberships` | 0 |
| `platform_user_roles` | 0 |
| Students with NULL `school_id` | 8 |
| Teachers with NULL `school_id` | 3 |
| Admission applications with NULL `school_id` | 7 |

No tenant has been created or activated. Legacy operational data remains unassigned.

## Security-advisor snapshot

The Supabase Security Advisor returned these findings at the time of this audit:

- 13 public tables have RLS enabled but no policies.
- 8 SECURITY DEFINER functions are executable by `anon`.
- 44 SECURITY DEFINER functions are executable by `authenticated`.
- Leaked-password protection is disabled.

These are review queues, not instructions to apply blanket ACL changes. In particular, the public hostname resolver and capability-token-based PPDB/invitation RPCs need function-by-function review. Tables with RLS enabled and no policies may intentionally be inaccessible directly; verify intended access paths before adding policies.

## Application state observations

Current `main` already contains parallel server-side helpers:

- `getCurrentSchoolContext()`
- `getSchoolSession()` and `requireSchoolSession()`
- `requireSchoolPermission()`
- `getPlatformSession()` and `requirePlatformRole()`

The legacy global `getSession()` and permission guards remain in place for compatibility. The new helpers are intentionally opt-in and are not evidence that operational routes, RPCs, RLS, or Storage have completed tenant cutover.

Unit tests already cover school access payload validation, cross-school response mismatch, platform-role separation, and canonical Host-header resolution. Continue from these existing implementations rather than recreating Stage 1B or the tenant session foundation.

## Required safe reconciliation procedure

1. Preserve the current live ledger output and catalog inventory as audit evidence.
2. Inspect the SQL statement counts, creator, and idempotency metadata for the six production-only versions, especially the four `20261216...` entries.
3. Compare the exact SQL contents of each GitHub-only migration against the live catalog definitions and constraints, not only object counts.
4. Confirm whether the four GitHub-only changes were applied manually, via a migration API that did not record the expected versions, or through another deployment path.
5. Obtain and verify a fresh production database and Storage backup, including restore validation, before changing migration metadata.
6. Prepare a reviewed, reversible migration-history repair plan using the supported Supabase CLI migration-repair workflow. Do not directly edit `supabase_migrations.schema_migrations` with ad hoc SQL.
7. After repair, rerun both `supabase migration list` and direct read-only ledger/catalog queries. Require exact version/name parity before any new schema migration is pushed.

## Explicit safety prohibitions

Until the discrepancy is explained and reconciled:

- Do not run `supabase db push` against production.
- Do not reapply the four GitHub-only migration files.
- Do not delete or rewrite production migration-ledger rows manually.
- Do not rename migration files again based on assumptions.
- Do not create or activate a school tenant.
- Do not backfill any operational `school_id`.
- Do not create memberships or assign platform roles.
- Do not enable blanket tenant RLS or change Storage policies.
- Do not replace production RPCs or cut over legacy routes.

## Next implementation priority after reconciliation

Continue with the trusted tenant-context contract for server actions and database RPCs, then implement module-by-module tenant-aware read/write paths with two-school positive and negative tests. The current RPC audit documents that several business RPCs still rely on legacy global permissions and do not enforce a trusted school scope internally.

**Status:** production migration metadata is not reconciled; tenant schema foundations exist; operational tenant cutover remains blocked.

## Follow-up hostname validation defect — 2026-12-26

A further read-only production inspection found that the live definitions of both `public.resolve_school_by_hostname(text)` and the `school_domains_hostname_format` CHECK constraint contain an over-escaped consecutive-dot regex. Testing the exact two-backslash pattern against `a..b` showed it does **not** match the malformed hostname; the corresponding negated check therefore permits it. This contradicts the earlier assumption that the hostname hardening migration was effective in production.

The repository migration `20261219093521_tenant_hostname_validation_hardening.sql` expresses the intended one-backslash pattern, but the stored production migration statement and live catalog definition show the over-escaped form. The discrepancy is consistent with SQL text being escaped during the earlier deployment path. The production `school_domains` table currently contains zero rows, so no existing hostname rows need cleanup based on the read-only count.

A forward-only repository fix was added in `20261226170000_tenant_hostname_regex_escape_fix.sql` and merged in PR [#127](https://github.com/project-soe/Web-Sekolah/pull/127) on 2026-12-26. It uses the escape-free regex character class `[.][.]`, checks for any existing malformed rows before changing the constraint, and applies the same predicate in the resolver. The PR's CI completed successfully: the `check` job passed dependency installation, lint, typecheck, unit tests, and build; the `database-tests` job passed migration application and database assertions. These are repository CI results, not evidence that the migration has been applied to production.

**Deployment remains blocked.** This migration must not be applied to production until migration-ledger reconciliation is complete and a fresh DB + Storage backup has passed restore validation. No production object or data was changed during this follow-up inspection. The GitHub migration-file count is now one higher than the pre-PR inventory above; the ledger counts and drift observations remain a dated production snapshot and must be re-queried before reconciliation.


## Re-query after PR #127 merge — 2026-12-26

A fresh read-only comparison was performed after the hostname fix entered GitHub `main`. The current repository inventory and production ledger are:

| Source | Count |
|---|---:|
| SQL migration files on GitHub `main` | 67 |
| Rows in production `supabase_migrations.schema_migrations` | 68 |
| Exact version matches | 62 |
| GitHub-only versions | 5 |
| Production-only versions | 6 |

### Current GitHub-only versions

| Version | Migration |
|---|---|
| `20261219135048` | `additive_school_scope_columns` |
| `20261219141052` | `tenant_composite_identity_keys` |
| `20261220061446` | `tenant_composite_foreign_keys` |
| `20261220130334` | `platform_access_rpc` |
| `20261226170000` | `tenant_hostname_regex_escape_fix` |

### Current production-only versions

| Version | Ledger name |
|---|---|
| `20261216092129` | `tenant_identity_membership` |
| `20261216092345` | `tenant_identity_membership` |
| `20261216092532` | `tenant_identity_membership` |
| `20261216095246` | `tenant_context_helpers` |
| `20261219093600` | `additive_school_scope_columns` |
| `20261219093610` | `tenant_composite_identity_keys` |

The latest production ledger version remains `20261219093610`. The four empty 20261216 entries were re-queried and still have zero statements, NULL `created_by`, and NULL `idempotency_key`. The two 20261219 rows still have 3 and 1 statements respectively. The production-only rows have not been changed.

A fresh read-only count confirms `schools=0`, `school_memberships=0`, `platform_user_roles=0`, `school_domains=0`, and zero consecutive-dot hostnames. The new hostname fix is present in GitHub `main`, but is not recorded in production and has not been applied there.

**Decision unchanged:** do not push migrations, repair ledger metadata, create tenants, or backfill `school_id`. First obtain a fresh database and Storage backup and verify restoration; then reconcile the migration history using the supported workflow after exact SQL/catalog comparison.
