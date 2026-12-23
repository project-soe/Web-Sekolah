# Application entry-point and tenant-context audit

**Updated:** 2026-12-23  
**Repository baseline:** `main` after PR #120 (merge commit `7f7987e63c1a9f1fc53b68153fe178f591a77c42`).  
**Scope:** Read-only source verification of Supabase clients, hostname resolution, school/platform sessions, admin route guard, public query/cache behavior, representative write actions, PPDB, and Storage. No production mutation was performed.

## Executive summary

The application has made partial progress since the 2026-12-19 baseline:

- A request-scoped hostname resolver exists.
- A school membership session exists and calls `my_school_access(school_id)`.
- A separate platform session exists and calls `my_platform_access()`.
- The isolated `/platform` layout uses `requirePlatformRole("super_admin")`.

However, **the operational application has not been cut over to tenant authorization**:

- `/admin` still calls legacy `requireAdmin()`, which uses global `my_access()`.
- Representative student and attendance write actions still use global `getSession()` and `can()`.
- Public query accessors remain tenant-agnostic and use React `cache()` without a school key.
- School settings, theme, and PPDB settings remain singleton/global assumptions.
- Tenant resolver and school session are explicitly opt-in; no active `src/proxy.ts` is present (`src/proxy.ts.off` remains inactive).
- Storage upload paths and authorization still need a tenant-aware design and two-school tests.

**Decision: do not activate tenant RLS, backfill operational `school_id`, select the first school, or switch production routes to tenant enforcement yet.** The source plumbing is useful groundwork, not proof that every query/write path is safe.

## 1. Current hostname and request context

Verified current source:

- `src/lib/tenancy/hostname.ts` normalizes the incoming hostname and intentionally reads only the `Host` header. Forwarded-host headers are ignored until a trusted proxy boundary is configured.
- `src/lib/tenancy/resolve-school.ts` calls `resolve_school_by_hostname` through the anonymous Supabase client, validates exactly one returned school, and fails closed on errors or malformed data.
- `src/lib/tenancy/request-context.ts` reads Next.js request headers and memoizes `getCurrentSchoolContext()` for the request/render.
- `src/proxy.ts.off` is not an active Next.js proxy entry point.

The resolver is documented in source as intentionally not wired into global routing until public queries, operational RLS, trusted-host deployment behavior, and legacy-host migration are ready. Hostname resolution selects a public school identity only; it does not grant membership.

## 2. Current session boundaries

### School session exists, but is not the admin default

`src/lib/auth/school-session.ts` implements:

- `getSchoolSession()`: resolves request school context, authenticates the user, calls `my_school_access(p_school_id)`, validates the returned school identity, and fails closed on missing/malformed access.
- `requireSchoolSession()` and `requireSchoolPermission(permission)`: require active school membership and membership-scoped permissions.
- The module explicitly states that platform roles and legacy global permissions do not bypass school membership.

### Platform session is separate

`src/lib/auth/platform-session.ts` calls `my_platform_access()` and exposes `requirePlatformRole(role)`. It does not fall back to school or legacy global RBAC.

`src/app/platform/layout.tsx` requires `super_admin` through that platform session. This is an isolated platform shell, not a completed school-management console.

### Legacy admin remains global

`src/lib/auth/session.ts` still implements `getSession()` using `my_access()`. `requireAdmin()`, `requireTeacher()`, `requireStudent()`, and `requirePermission()` still make decisions using the legacy global access object.

`src/app/admin/layout.tsx` still calls `requireAdmin()` and passes the global access object to `AdminShell`. This is the primary route-level cutover blocker.

## 3. Public query and cache findings verified on current main

The following current files were inspected:

- `src/features/content/public-queries.ts`: public department, teacher, news, announcement, event, gallery, achievement and facility accessors use `createPublicClient()`; the accessors accept no resolved school context and use React `cache()`.
- `src/features/school/queries.ts`: `getSchoolSettings()` reads the singleton `school_settings` relation with `maybeSingle()`.
- `src/features/school/profile-queries.ts`: `getSchoolProfile()` reads the singleton `school_profiles` relation with `maybeSingle()`.
- `src/features/settings/theme-queries.ts`: `getTheme()` reads `site_settings` by the global key `theme.colors`, using React `cache()`.

These accessors are not yet bound to a trusted school context. Published status is not a tenant boundary. Before multi-school public routing, each school-owned accessor must receive or derive a trusted request-scoped school identity, include it in any cache key, and be independently constrained by tenant-aware RLS.

## 4. Representative write paths still use legacy authorization

Current source examples:

- `src/features/students/student-actions.ts`: `saveStudent`, lifecycle, archive, and restore operations use `getSession()` and global `can()`; table writes/RPCs identify records by UUID without deriving a school session.
- `src/features/attendance/actions.ts`: attendance save/submit uses global `getSession()` and `can()`; the RPC arguments contain class/student identifiers but no server-derived school context.
- `src/features/settings/theme-actions.ts`: theme writes use global settings permission and upsert `site_settings` with `onConflict: "key"`.
- `src/features/school/image-actions.ts`: school logo/hero upload uses global school permission, singleton `school_settings`, and legacy media path generation.

These are examples confirmed from current source, not an exhaustive list. The same review must cover all content, school, teacher, student, attendance, invitation, user-management, and settings actions before cutover.

## 5. PPDB and Storage

`src/features/admissions/actions.ts` still uses legacy global session/permission checks for administrative actions. Public submission and document upload call PPDB RPCs without a server-resolved school context. The public intake flow uses application number and tracking token as capability inputs; these must become bound to the owning school's verified hostname and application row.

Storage calls currently use shared buckets such as `admission-docs` and `media`. The inspected school image path uses `randomObjectPath("school", ...)`; public media and school configuration remain global assumptions. A tenant-prefixed object path alone is insufficient: the path, parent row, tenant, membership, and Storage policy must agree. Existing objects must not be moved or deleted without a private reversible manifest and restore-tested procedure.

## 6. Required implementation order

1. Complete a repository-wide inventory of every server action, server component query, RPC, trigger, scheduled job, public route, Storage operation, and cache key.
2. Decide the trusted ingress contract for production hostnames and Cloudflare/proxy behavior; test spoofed `Host` and forwarded-host inputs.
3. Convert public queries and cache keys to trusted school context while preserving current single-school compatibility.
4. Migrate one bounded application module at a time to `requireSchoolPermission`, school-scoped queries, and database-enforced same-school relationships.
5. Make every RPC enforce school membership and same-school parent/child constraints inside the database; never rely only on UI or server-action checks.
6. Define per-school semantics and unique keys for settings, admissions, theme, and other singleton/global configuration.
7. Define tenant-aware Storage policies and object-path mapping; keep private admission documents private.
8. Add two-disposable-school positive and negative tests for SELECT, INSERT, UPDATE, DELETE, RPC, public pages, invitations, and Storage.
9. Only after owner approval, a private row-level mapping, backup/restore, and all cutover tests pass, plan a reversible backfill and coordinated RLS/route cutover.

## 7. Explicitly not done

This audit did not change application runtime, SQL migrations, production data, roles, memberships, domains, RLS, grants, RPCs, Storage objects, or school activation. It does not choose the first tenant. Existing legacy data remains unassigned until legal school ownership is explicitly approved.

**Current status:** hostname resolver and separate school/platform session helpers exist; platform shell is isolated; operational admin, public reads, write actions, PPDB, and Storage are not yet fully tenant-scoped. Production tenant cutover remains blocked.
