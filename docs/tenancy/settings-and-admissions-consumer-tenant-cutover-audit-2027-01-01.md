# Settings and Admissions Consumer Tenant Cutover Audit

Date: 2027-01-01  
Base: `main` after PR #140

## Scope and method

Read-only source review of the school identity, school profile, theme, and PPDB settings consumers. This document complements the settings ownership/cardinality decision in [school-and-platform-settings-cardinality-decision-2027-01-01.md](./school-and-platform-settings-cardinality-decision-2027-01-01.md).

No production values were read by this source review. No application source, SQL migration, production data, RLS policy, grant, Storage object, Auth setting, or hostname configuration was changed.

## Consumer inventory

| Area | Read path | Write path | Current tenant gap |
|---|---|---|---|
| School identity | `src/features/school/queries.ts` → `getSchoolSettings()` | `src/features/school/actions.ts` → `saveSchoolIdentity()` | Public anonymous `.maybeSingle()` has no school selector. Writer uses legacy `getSession()` + global `can(..., "school:update")`; update filters only `id = true`. |
| School profile | `src/features/school/profile-queries.ts` → `getSchoolProfile()` | `src/features/school/profile-actions.ts` → `saveSchoolProfile()` | Public anonymous `.maybeSingle()` has no school selector. Writer uses legacy global session/permission and filters only `id = true`. |
| Theme | `src/features/settings/theme-queries.ts` → `getTheme()` | `src/features/settings/theme-actions.ts` → `saveTheme()`, `resetTheme()` | Public read selects global `theme.colors` by key and `is_public`; writer uses legacy global session/permission, upserts/deletes by key only. |
| Public PPDB settings | `src/app/(public)/ppdb/page.tsx` | `src/features/admissions/actions.ts` → `saveAdmissionsSettings()` | Public read selects singleton row by `id = true`; writer uses legacy global session/permission and updates by `id = true`. |
| Admin PPDB settings and applications | `src/app/admin/ppdb/page.tsx` | Same actions module | Page uses `requirePermission("admissions:view")` (legacy global auth), reads settings by singleton ID and lists applications/documents without a school selector. Related signed URL generation inherits the global application list. |

## Detailed findings

### Identity and profile

- `getSchoolSettings()` and `getSchoolProfile()` are React-cached zero-argument functions. Their underlying anonymous queries do not resolve a hostname or include `school_id`.
- `saveSchoolIdentity()` and `saveSchoolProfile()` both authorize through legacy `getSession()` and global permission `can()`, then update the singleton row using only `id = true`.
- The form components consume these actions but do not add a tenant boundary. Changing only the form or adding a client-supplied school ID would not establish authorization.
- The public PPDB page imports `getSchoolSettings()`, so its school name and contact details share the same global singleton assumption.

### Theme

- `getTheme()` is also a zero-argument cached query. It reads the one public `theme.colors` key without tenant identity.
- `saveTheme()` upserts on conflict `key`; `resetTheme()` deletes by `key`. Both authorize through the legacy global session.
- PR #140 records that the live key inventory contains only `theme.colors`, currently public and unassigned (`school_id IS NULL`). This does not prove which school, if any, owns the current value. Do not backfill it to a guessed school.
- The UI text says theme changes apply to both public site and dashboard, which supports school-level branding as the intended product behavior but must be confirmed in the ownership decision before migration.

### Admissions / PPDB

- The public PPDB page reads `admissions_settings` by `id = true` alongside global school identity and public departments. It has no resolved school context.
- `saveAdmissionsSettings()` uses legacy global `getSession()` and `can(..., "admissions:update")`, then updates the singleton by `id = true`.
- `src/app/admin/ppdb/page.tsx` uses `requirePermission()` and direct unscoped reads of `admissions_settings`, `admission_applications`, and `admission_documents`. Signed URLs are generated for every returned document.
- The same actions module contains status update, staff upload and delete paths. Those paths also use legacy global permissions and unscoped application/document IDs. They must be migrated together with the corresponding RPC/RLS/Storage authorization, not just the settings row.
- Public applicant submission/tracking is capability/token-based through RPCs. Preserve the existing tracking-token, rate-limit, one-time upload authorization, and private-document semantics when introducing school scope. A caller-provided school ID must not become authority.

## Required implementation sequence

1. Resolve verified hostname to a school in trusted server request context; do not use an arbitrary form/query school ID or untrusted forwarded header.
2. Add a typed school session and school permission checks to the identity, profile, theme, and admin PPDB server actions/pages. Platform-wide administration, if needed, must be a separate explicit platform permission path.
3. Pass trusted school context into public query functions and their cache keys. Scope every public and authenticated read by school ID; keep parent/child joins within the same school.
4. Convert settings tables according to PR #140: school-owned singleton identity/profile/admissions rows and key-by-key ownership for `site_settings`. Replace global singleton primary-key assumptions with constraints that support one row per school. Preserve platform-owned rows separately where needed.
5. Migrate PPDB applications, documents, upload authorizations, rate-limit/tracking RPCs, and Storage policies as one coherent boundary. Ensure application, document, object path, and actor all resolve to the same school.
6. Replace old permissive RLS policies rather than adding tenant policies beside them: PostgreSQL permissive policies combine with OR and an old broad policy can keep cross-tenant access open.
7. Add two-school tests for anonymous public reads, admin reads/writes, cross-school IDs, theme reset/upsert, PPDB lifecycle, document listing/signed URLs, and applicant token flows.
8. Before production deployment, resolve migration-ledger drift and require a fresh database + Storage backup with successful isolated restore proof. No backfill of current unassigned settings until ownership is explicitly mapped.

## Test matrix

| Scenario | Expected result |
|---|---|
| School A hostname reads identity/profile/theme/PPDB settings | Only School A rows and public fields are returned |
| School B hostname reads same endpoints | Only School B rows are returned |
| School A admin updates identity/profile/theme/admissions settings | Only School A row changes |
| School A submits School B row/application/document ID | Denied or not found without revealing cross-school existence |
| School A admin lists PPDB applications and signed URLs | Only School A applications/documents are visible |
| Applicant tracking token for School A is used against School B context | No cross-school disclosure or mutation |
| Missing/unverified hostname | Fail closed; no global singleton fallback |
| Existing unassigned settings row | Remains unassigned until an approved ownership mapping is applied |

## Release status

This is a source audit and implementation plan only. It does not claim that current production data is cross-tenant exposed: the live tenant cutover is not activated and no school mapping has been selected. It does establish that these source consumers are not ready to serve multiple school tenants concurrently.

Production migration and activation remain blocked by the previously documented migration-ledger discrepancy and missing fresh backup/restore evidence.
