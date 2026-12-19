# Production migration ledger reconciliation — tenant foundation

**Audit date:** 2026-12-19  
**Project:** Web-Sekolah (`nofznzznzjsvnkrmzpwx`)  
**Mode:** Read-only. No schema, data, Auth, Storage, or migration-history writes were performed.

## Finding

The production migration ledger and the merged repository migration files do not agree for the tenant foundation.

### Production migration ledger

A read-only query of `supabase_migrations.schema_migrations` returned these latest tenant-related entries:

| Version | Recorded name | Statement count |
|---|---|---:|
| `20261216092345` | `tenant_identity_membership` | 0 |
| `20261216092129` | `tenant_identity_membership` | 0 |

Both records also have `created_by = NULL` and `idempotency_key = NULL`. Nearby successful migrations in the same ledger have non-zero statement counts. These two rows therefore contain no recorded SQL statements, but the ledger alone does not establish who or what created them.

### Repository migrations

The merged `main` branch contains:

- `20261216092532_tenant_identity_membership.sql` — PR #85, merged.
- `20261216095246_tenant_context_helpers.sql` — PR #87, merged.

The two versions recorded in production (`20261216092129` and `20261216092345`) do not have matching migration files at those paths in the current repository.

### Live catalog verification

Read-only `to_regclass` / `to_regprocedure` checks against production returned NULL for all of the following:

- `public.schools`
- `public.school_domains`
- `public.school_memberships`
- `public.school_membership_roles`
- `public.platform_user_roles`
- `public.resolve_school_by_hostname(text)`
- `public.my_school_access(uuid)`
- `public.has_school_permission(uuid,text)`

This is consistent with the intended PR #85 and #87 migrations not having been applied to the live schema, despite the two differently versioned ledger rows carrying the same migration name.

## Interpretation and required response

The audit establishes a migration-ledger/schema/repository discrepancy. The two unexpected ledger rows have no recorded statements, creator, or idempotency key. Their origin remains unknown; they must not be assumed to represent a successful or failed execution of the tenant migrations.

Until reconciled:

1. Do not run `supabase db push`, `migration repair`, `db reset`, or manually insert/delete migration-history rows.
2. Do not apply tenant foundation migrations to production.
3. Preserve the current migration ledger and production schema as evidence.
4. Obtain a fresh database backup and separately back up required Storage objects before any repair or DDL.
5. Compare the remote migration history, repository migration directory, and deployed schema from a controlled environment.
6. Determine how the two empty ledger rows were created. Only then prepare a reviewed reconciliation plan.
7. After reconciliation, apply the intended additive tenant foundation in a controlled sequence and verify catalog objects, grants, RLS, and helper behavior before any application cutover.

## Backup gate

The successful restore CI run currently recorded for this project tested the encrypted **2026-12-01** archive. That archive predates the 2026-12-16 tenant audit and is not a current pre-migration backup.

Supabase Storage objects are not included in a database backup. Storage objects must be inventoried and backed up separately.

**Status: production tenant migration deployment remains blocked.** This document records findings only; it does not repair or mutate production.


## Full migration inventory comparison — 2026-12-19

A complete read-only comparison was performed using the recursive Git tree for the current `main` branch and the Supabase migration listing.

- Repository SQL migration files: **61**
- Production migration ledger entries: **61**
- Versions present in both: **59**
- Versions with a matching version but a different recorded name: **0**
- Repository-only versions: **2**
- Production-only versions: **2**

The two repository-only migrations are:

- `20261216092532_tenant_identity_membership.sql`
- `20261216095246_tenant_context_helpers.sql`

The two production-only ledger entries are:

- `20261216092129` / `tenant_identity_membership` — zero statements
- `20261216092345` / `tenant_identity_membership` — zero statements

All other 59 production versions have a corresponding repository SQL file with the same migration name. The inventory comparison found no duplicate version identifiers in either list.

This confirms the mismatch is isolated to the two unexpected empty production ledger entries and the two intended tenant migrations not yet recorded in production. It does **not** authorize deleting, repairing, or inserting ledger rows. Production remains unchanged and deployment remains blocked pending a fresh database plus Storage backup and a reviewed reconciliation procedure.
