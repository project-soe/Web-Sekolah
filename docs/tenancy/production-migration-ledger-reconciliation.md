# Production migration ledger reconciliation — tenant foundation

**Audit and execution date:** 2026-12-19  
**Project:** Web-Sekolah (`nofznzznzjsvnkrmzpwx`)

## Backup and restore gate

The current production backup and restore workflow completed successfully in GitHub Actions:

- Workflow run: `50470742624` (run #5).
- Database custom-format dump: successful.
- Storage inventory and download: successful (23 objects).
- Database and Storage encryption/checksum: successful.
- Decryption, archive validation, isolated PostgreSQL restore, and post-restore verification: successful.
- Encrypted artifact: `web-sekolah-production-backup-50470742624`, retained until 2027-01-18.

This is the first verified current production DB + Storage backup accepted for the tenant migration work. The older 2026-12-01 archive is historical only.

## Initial migration inventory finding

At the start of this reconciliation, GitHub `main` had 61 SQL migration files and production had 61 ledger entries. There were 59 exact version/name matches, two repository-only tenant migration files, and two production-only ledger rows. The two unexpected rows had zero statements, NULL creator, and NULL idempotency key. The repository also contained the expected empty migration file `20261123134224_school_identity.sql`, which remains matched to its production ledger entry.

Live catalog checks confirmed that none of the planned tenant tables or helper functions existed before the work below. The legacy RBAC tables and data remained present.

## Migration-history reconciliation

After verifying the empty rows and confirming the associated tenant schema objects were absent, only these two orphan ledger rows were removed:

- `20261216092129 / tenant_identity_membership` — zero statements.
- `20261216092345 / tenant_identity_membership` — zero statements.

The empty `20261123134224_school_identity` row was retained because it has a matching empty repository migration file.

After reconciliation, production had 59 migration records, 59 unique versions, and one expected empty statement record. No legacy application data, Auth records, Storage objects, or RBAC rows were changed by the ledger cleanup.

## Tenant foundation deployed

The following additive migrations were then applied to production:

| Production version | Migration | Purpose |
|---|---|---|
| `20261219093344` | `tenant_identity_membership` | Adds schools, domains, memberships, school roles, platform roles, trigger, and RLS enablement. |
| `20261219093359` | `tenant_context_helpers` | Adds verified-hostname resolution and membership-scoped access/permission helpers. |
| `20261219093521` | `tenant_hostname_validation_hardening` | Corrects consecutive-dot hostname validation in the table constraint and resolver. |

The first two migrations were applied additively. They did not backfill legacy `user_roles`, change existing global authorization, or move operational records. The third migration was added after a live SQL check found the original escaped regex did not reject consecutive dots; the corrected constraint and resolver were applied and tested.

## Production verification

- All five tenant tables exist and have RLS enabled.
- `resolve_school_by_hostname(text)` is executable by `anon`, `authenticated`, and `service_role`; it returns only an active school for a verified hostname.
- `my_school_access(uuid)` and `has_school_permission(uuid,text)` are executable by `authenticated` and `service_role`, not `anon`.
- The trigger function that blocks platform-wide roles from school memberships is not executable by `anon` or `authenticated`.
- A transaction-scoped live test verified valid hostname resolution, rejection of pending and malformed hostnames, active-member access, denial for non-members, tenant-scoped permission checks, and rejection of platform-role assignment. The test transaction was rolled back; no fixture rows remain.
- Legacy RBAC remains intact: `users`, `roles`, `permissions`, `role_permissions`, and `user_roles` are present with their existing data.

The public hostname resolver is intentionally a `SECURITY DEFINER` function because the tenant tables have no direct anon read grants or policies. Its search path is empty and it exposes only the public identity of an active tenant mapped to a verified hostname. Supabase Security Advisor reports this expected public resolver among its generic SECURITY DEFINER findings; existing PPDB and invitation RPC findings are separate pre-existing items and require their own review.

## Current boundary and next stage

**Stage 1A/1C schema foundation is now deployed. Application cutover and data backfill are NOT complete.**

Do not yet:
- create or activate the first production school tenant;
- infer verified domain ownership from the `school_settings.website` field;
- bulk-copy legacy global roles into school memberships;
- add tenant_id columns/backfill operational records;
- switch existing RPCs, routes, sessions, Storage policies, or RLS to tenant enforcement.

Next work is a read-only row-level mapping manifest for existing accounts and operational records, plus the application call-site audit. The candidate identity from the prior dry run was SMK Negeri 4 OKU (NPSN 10604742), but that remains a candidate until the mapping and owner confirmation gates are completed.

The migration filenames in GitHub must match the actual production versions listed above. The migration tests are updated to apply those exact files and include regression coverage for malformed hostnames.


## Follow-up ledger synchronization — 2026-12-20

A fresh read-only comparison after the platform access RPC deployment found 66 SQL migration files in GitHub `main` and 66 production ledger entries. There were no repository-only or production-only migration names. The expected empty `20261123134224_school_identity.sql` file remains paired with its empty production ledger entry.

Four migrations had been applied to production through the Supabase migration API, which recorded the actual application timestamp as the ledger version rather than the earlier local filename timestamp. Their SQL contents were already deployed and verified; **do not reapply them**. The repository filenames are being aligned to the exact production ledger versions without changing SQL contents:

| Previous repository filename version | Production ledger version | Migration |
|---|---|---|
| `20261219093600` | `20261219135048` | `additive_school_scope_columns` |
| `20261219093610` | `20261219141052` | `tenant_composite_identity_keys` |
| `20261219093700` | `20261220061446` | `tenant_composite_foreign_keys` |
| `20261220100000` | `20261220130334` | `platform_access_rpc` |

This is a repository filename/documentation synchronization only. It does not execute SQL, alter production schema/data, repair or rewrite the production migration ledger, or activate any tenant. The earlier `school_identity` pair remains exact: the non-empty `20261123133817` migration and the expected empty `20261123134224` migration both have matching production entries.

After this change is merged, rerun the migration inventory and confirm exact version/name parity before any subsequent schema deployment.

---

## Superseding production-state verification — 2026-12-26

**Important:** The 2026-12-19 and 2026-12-20 sections above are historical records, not the current production migration state. A fresh read-only audit on 2026-12-26 supersedes their migration-parity and ledger-cleanup conclusions. See `docs/tenancy/production-state-and-migration-ledger-drift-audit-2026-12-26.md`.

The live comparison on 2026-12-26 found:

- 66 SQL migration files on GitHub `main`.
- 68 production migration-ledger rows.
- 62 exact version matches.
- Four GitHub-only versions: `20261219135048`, `20261219141052`, `20261220061446`, and `20261220130334`.
- Six production-only versions: `20261216092129`, `20261216092345`, `20261216092532`, `20261216095246`, `20261219093600`, and `20261219093610`.

The four `20261216...` production-only rows are still present in the live ledger. A direct read-only query on 2026-12-26 found all four have empty `statements`, NULL `created_by`, and NULL `idempotency_key`. This directly contradicts the historical statement above that the first two rows had been removed. Do not attempt another cleanup based on the historical section.

The two production-only `20261219093600` and `20261219093610` rows contain the SQL for the additive school-scope and composite-identity migrations. Their SQL content matches the purpose and content of the current GitHub files under versions `20261219135048` and `20261219141052`; this is a version-history mismatch, not evidence that those schema changes are missing. The four GitHub-only migrations also have corresponding live catalog effects. Do not reapply them.

### Backup evidence boundary

The 2026-12-19 backup/restore result recorded above remains historical evidence that run `50470742624` completed its DB + Storage backup and isolated restore checks at that time. On 2026-12-26, the GitHub Actions artifact-list API request for that run returned HTTP 404, so the artifact could not be independently re-opened through the available integration during this audit. More importantly, the recorded snapshot predates subsequent production changes and therefore is not a fresh backup of the 2026-12-26 state. Obtain and verify a new DB + Storage backup and restore before any production ledger repair or schema deployment.

### Current safety decision

- Treat the 2026-12-26 audit as the authoritative current ledger inventory.
- Do not run `supabase db push`, reapply GitHub-only migrations, manually edit migration-ledger rows, or rename migrations again.
- Do not create/activate tenants, backfill `school_id`, assign memberships/platform roles, change tenant RLS/Storage policies, or replace operational RPCs.
- Continue read-only source/catalog comparison and application-side design work until the ledger discrepancy is explained and a fresh restore-verified backup exists.

This addendum is documentation only. It does not modify production schema, data, Auth, Storage, or migration history.
