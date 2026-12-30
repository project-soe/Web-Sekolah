# Public query, cache-key, and hostname ingress audit — 2026-12-30

**Baseline:** `main` after PR #137. **Method:** read-only source review of public data accessors, request hostname resolution, and inactive proxy entrypoint. No runtime or production changes.

## Executive summary

Public content access remains globally shaped. The inspected query accessors use the anonymous Supabase client and select published rows, but they do not accept or derive a resolved school ID and do not add a `school_id` predicate. School profile/settings and theme are also modeled as global singleton/key lookups. The hostname resolver and request-context helpers exist but are deliberately not connected to these public queries or global routing.

This means multi-school public routing must not be enabled yet. Publication status is a content-visibility condition, not a tenant boundary.

## 1. Public content accessors

File: `src/features/content/public-queries.ts`

Inspected accessors:
- Departments and teachers.
- News list/detail.
- Announcements list/detail.
- Galleries list/detail, including nested gallery images.
- Achievements list/detail.
- Events list/detail.
- Facilities.

Observed query shape:
- Uses `createPublicClient()` (anonymous key, no user cookie).
- Filters publication state and publication dates where applicable.
- Detail accessors select by slug.
- No accessor accepts a school ID or a trusted resolved-school object.
- No accessor adds a `school_id` filter.
- Related rows (teacher department, news category, gallery images) are selected without an explicit same-school condition in application query code.

Required design:
1. Resolve the hostname through the verified-domain database resolver at the trusted ingress boundary.
2. Pass the resolved school ID explicitly to every school-owned public query, or expose a narrow request-scoped query facade that requires it.
3. Filter parent rows by that school ID; enforce same-school relations in database constraints/RLS, not only nested PostgREST selection.
4. Keep public visibility conditions in addition to tenant scoping.
5. Ensure slug uniqueness is defined per school where the product allows the same slug in different schools.
6. Return not-found for a slug outside the resolved school; never fall back to a global slug lookup.

## 2. Cache and singleton behavior

Files:
- `src/features/content/public-queries.ts`
- `src/features/school/queries.ts`
- `src/features/school/profile-queries.ts`
- `src/features/settings/theme-queries.ts`

Observed:
- Public content accessors use React `cache()` with no school argument.
- `getSchoolSettings()` and `getSchoolProfile()` use `maybeSingle()` without a tenant key.
- `getTheme()` selects the global `site_settings` key `theme.colors`.
- The current schema and query assumptions represent these settings as global/singleton data.

Important nuance: this audit does not claim React `cache()` persists across independent requests. The issue is that the function signatures and database queries have no tenant identity, so they cannot safely distinguish schools when the accessors are reused in a multi-school request/render architecture.

Required design:
- Make tenant identity an explicit query input and cache argument (e.g. `getPublicNews(schoolId)`), not a mutable ambient global.
- Do not accept arbitrary client-provided school IDs. The server must obtain the ID from verified hostname resolution.
- Define whether school settings, profile, theme, and PPDB settings are per-school or platform-wide before changing schemas.
- If a setting is per-school, add tenant identity to its row key/uniqueness and query predicate.
- Keep platform-wide settings behind separate platform authorization and an explicit platform data model.
- Add tests proving same slug/key in two schools returns distinct results and that cache memoization cannot cross tenant arguments.

## 3. Hostname and trusted ingress

Files:
- `src/lib/tenancy/hostname.ts`
- `src/lib/tenancy/resolve-school.ts`
- `src/lib/tenancy/request-context.ts`
- `src/proxy.ts.off`

Observed:
- Hostname normalization reads the raw `Host` value, validates syntax, lowercases, normalizes IDNs through URL parsing, strips a trailing dot, and permits an optional port.
- `schoolHostnameFromHeaders()` reads only `Host`; forwarded-host headers are intentionally ignored.
- `resolveSchoolByHostname()` calls the verified-domain resolver and validates a single returned school.
- `getCurrentSchoolContext()` is request-memoized and opt-in.
- `src/proxy.ts.off` is inactive; it is not a Next.js proxy entrypoint.
- Source comments explicitly prohibit global routing activation before RLS, public queries, trusted-host deployment behavior, and legacy-host migration are ready.

Required deployment verification:
- Establish which Cloudflare/Worker header is authoritative for the original customer hostname and whether the origin can be reached directly.
- Verify that the host value used by Next.js is not caller-spoofable at the deployed boundary.
- Test forged `Host`, `X-Forwarded-Host`, `Forwarded`, mixed-case, trailing-dot, IDN, port, malformed label, and unverified-domain cases.
- Do not begin trusting forwarded headers merely because they exist; only accept a header whose provenance is enforced by the configured proxy.
- Preserve fail-closed behavior when resolution returns zero, multiple, malformed, or inactive school records.

The code-level normalizer is not proof of the production proxy contract. A deployed integration test is required before activating tenant resolution globally.

## 4. Database policy dependency

The separate operational RLS audit found that public SELECT policies on tenant-scoped content tables do not include a school predicate. Several policy definitions are broad public-read expressions. Therefore adding `.eq("school_id", schoolId)` to application queries alone is not a complete security boundary: direct PostgREST requests can bypass application query code.

Required database work (not performed):
- Replace old global permissive public SELECT policies with tenant-aware predicates.
- Verify that permissive-policy OR semantics do not leave a legacy global path open.
- Enforce same-school ownership for nested related rows.
- Test direct anonymous API requests for school A and school B, including guessed UUIDs and duplicate slugs.

## 5. Safe implementation sequence

1. Decide per-school vs platform-wide semantics for settings/profile/theme/PPDB configuration.
2. Confirm Cloudflare-to-Worker hostname trust and test it in a preview deployment.
3. Add two-school schema fixtures and tests before enabling any school.
4. Introduce explicit school ID parameters to public query functions, with ID obtained only from trusted request context.
5. Update all public page/list/detail callers and ensure slug collisions are tenant-safe.
6. Replace public RLS policies and verify direct anonymous PostgREST access cannot cross tenants.
7. Validate cache behavior with identical slugs/settings in two schools.
8. Keep tenant resolution opt-in until all public read paths and operational write paths are ready for coordinated cutover.

## Safety

No application source, SQL migration, production data, RLS policy, grant, RPC, Storage object/policy, Auth setting, hostname configuration, or school membership was changed. No tenant was created or activated. Production migration-ledger drift and fresh DB + Storage backup/isolated-restore gates remain unchanged.
