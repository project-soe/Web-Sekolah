# Public read-path, RLS, cache, and Storage tenant audit — 2026-12-20

## Scope and safety

This is a read-only audit of the application source on `main` at merge commit `ccb46308caa80d7bdaa8c4439e18e3dbd492432d` and the live Supabase production catalog for project `Web-Sekolah`.

No production schema, data, RLS policy, grant, Storage object, bucket setting, application code, or tenant activation was changed. This document records findings and a safe implementation plan only.

The project architecture remains one shared Supabase project/database with tenant isolation by `school_id`, verified hostname, school membership, and tenant-scoped permissions. No school has been selected or activated as the first tenant.

## Executive findings

1. All 44 ordinary tables in the exposed `public` schema have RLS enabled. This is a useful baseline, but it does not yet provide tenant isolation.
2. Existing content policies generally use global publication predicates for `anon` and global `has_permission(...)` checks for staff. They do not bind rows to a verified school context.
3. Several singleton/global settings policies and queries remain intentionally global in the legacy app. Their tenant/platform semantics must be decided before routing them by hostname.
4. The current public read queries do not resolve a school or filter by `school_id`.
5. React `cache()` is used for request-time memoization in the inspected query modules. No persistent cross-request Next.js cache primitive was found in this scope. Any future persistent cache must include the tenant identity in its key and invalidation scope.
6. Storage bucket access is not tenant-scoped yet. Public buckets are publicly readable by design; current authenticated management policies use global permissions and category folders.
7. Private PPDB document policies identify an application by UUID/path and global permission. They must prove that the application, document, upload authorization, and object all belong to the same school before tenant activation.

## 1. Live public-schema RLS inventory

Production catalog inspection found 44 ordinary tables in schema `public`; all 44 have `relrowsecurity = true`. None of the 44 currently has `FORCE ROW LEVEL SECURITY`. This means RLS is active for ordinary roles, while table owners and privileged service paths still require separate review.

The following 13 tables currently have zero policies and therefore remain deny-by-default to roles subject to RLS through direct table access:

- `admission_document_upload_authorizations`
- `admission_rate_limit_buckets`
- `admission_status_events`
- `attendance_entries`
- `attendance_entry_history`
- `attendance_sessions`
- `platform_user_roles`
- `school_domains`
- `school_membership_roles`
- `school_memberships`
- `schools`
- `teacher_account_invitations`
- `teacher_user_links`

Do not add broad direct-table policies to these tables merely to make queries work. Their intended access paths must be reviewed individually, especially security-definer RPCs and server-side/service-role callers.

### Existing policy families that need tenant scope

The current production policy catalog confirms these patterns:

- Public content policies on `achievements`, `announcements`, `departments`, `events`, `facilities`, `galleries`, `gallery_images`, `news`, `news_categories`, and `teachers` rely on publication/status and parent-row checks, not a school boundary.
- Staff policies on these tables call global `has_permission(...)`; that helper checks the legacy global `user_roles`/role-permission model and super-admin status, not a school membership.
- `academic_years`, `class_groups`, and `students` use global permission checks.
- `school_settings` and `school_profiles` currently have public SELECT policies with `USING (true)`; they are legacy singleton-style records, not safe multi-school reads.
- `admissions_settings` has public SELECT access with `USING (true)` and a global permission check for updates.
- `site_settings` reads rows where `is_public` is true or the caller has global settings permission. Theme settings are keyed globally by `theme.colors`.
- PPDB staff policies use global admission permissions. Admission document and Storage policies also look up application/document rows without a school predicate.

**Important PostgreSQL behavior:** policies are permissive by default and permissive policies are combined with OR. Adding a new tenant-filtered permissive policy beside an old global permissive policy does not close the old path. The cutover must replace or safely constrain the old policies, or use a deliberately designed restrictive tenant guard with complete coverage for every role and operation. Do not assume that merely adding `school_id = ...` to one new policy makes the table tenant-safe.

## 2. Application public read-path audit

The inspected source confirms these server-side public query modules use the anonymous Supabase client without resolving or filtering the current school:

- `src/features/content/public-queries.ts`: departments, teachers, news, announcements, galleries and images, achievements, events, facilities, and related public detail-by-slug queries.
- `src/features/school/queries.ts`: `getSchoolSettings()` selects the legacy singleton row from `school_settings` with `maybeSingle()`.
- `src/features/school/profile-queries.ts`: `getSchoolProfile()` selects the legacy singleton row from `school_profiles`.
- `src/features/settings/theme-queries.ts`: `getTheme()` reads the public `site_settings` row for `theme.colors`.

These are not safe to reuse unchanged after multiple schools share the database. Tenant routing must be introduced consistently for list queries, detail-by-slug queries, joined relations, profile/settings/theme, search, navigation, metadata, and any sitemap or feed generation.

A slug is not a tenant boundary. A query by `slug` must also be constrained by the verified school context. Related rows (for example gallery images, news categories, teacher departments, and PPDB departments) must be constrained through a same-school parent/foreign-key relationship.

### Hostname resolver status

The application already contains:

- `src/lib/tenancy/hostname.ts`: canonicalizes the `Host` header and intentionally ignores forwarded-host headers.
- `src/lib/tenancy/resolve-school.ts`: calls `resolve_school_by_hostname` through the public client and validates the returned school identity.
- `src/lib/tenancy/request-context.ts`: request-scoped `getCurrentSchoolContext()` helper using React `cache()`.

The resolver is explicitly opt-in and is not wired into public routes or data queries. It identifies public school identity only; it does not grant school membership or staff permissions. Keep it that way until query, RLS, proxy trust, and legacy-host cutover behavior are ready together.

## 3. Cache behavior

The inspected public query functions use React `cache()` with zero-argument wrappers (except detail queries whose slug is an argument). React cache here is request/render memoization, not evidence of a persistent cross-request cache shared between different hostnames.

No `unstable_cache`, Next.js `"use cache"`, or other persistent cache primitive was identified in the inspected public query and tenancy files. This is a scoped source audit, not a claim that no caching exists anywhere in the repository or at the Cloudflare edge.

Requirements before introducing persistent caching:

- Include canonical school identity (prefer immutable `school_id`, not only a mutable hostname) in every tenant-specific cache key.
- Include all query dimensions such as slug, pagination, filters, locale, and publication view.
- Invalidation must be scoped to the affected school; a change in one school must not evict or expose another school's content accidentally.
- Hostname-to-school mapping changes, domain verification/revocation, and school suspension must invalidate relevant routing/cache entries.
- Never cache a tenant result under a global key such as `school-settings`, `theme.colors`, or `news:<slug>` once those values become tenant-specific.

## 4. Live Storage inventory and policies

Production currently has three buckets:

| Bucket | Public | Objects | Current first-folder pattern |
| --- | --- | ---: | --- |
| `media` | yes | 4 | `school` (2), `achievements` (1), `facilities` (1) |
| `public-docs` | yes | 0 | no objects |
| `admission-docs` | no | 19 | application UUID folders |

Current `media` RLS policies call `can_manage_media_folder(folder)`, which maps category names such as `school`, `teachers`, `departments`, `news`, `galleries`, and `achievements` to global `has_permission()` checks. They do not establish a school boundary. The public bucket permits public object retrieval independently of those authenticated management policies.

Current `public-docs` management policies call `can_manage_public_docs()`, which uses global permissions. The bucket is public even though the current object count is zero.

Current `admission-docs` policies include:
- applicant upload/cleanup predicates backed by `admission_document_upload_authorizations`;
- staff insert checks that require a UUID first folder and an `admission_applications.id` match;
- staff SELECT/DELETE checks that use global admission permission and an `admission_documents.object_path` match.

These predicates do not yet prove that the current school context, application, document row, upload authorization, and Storage object all share the same `school_id`. The 19 existing objects are legacy application-UUID paths; do not rename or move them until a verified mapping and rollback plan exist.

Application code also constructs public media URLs directly from bucket and object path. School image upload currently uses category path `school/<random-object>` and updates the singleton `school_settings` row. Other media actions follow the same category-folder model. These paths and singleton writes must become tenant-aware as part of the coordinated application/Storage cutover.

### Storage path direction

Adopt a stable tenant namespace for new tenant-owned objects, for example:

- `schools/<school_id>/media/<category>/<object>`
- `schools/<school_id>/public-docs/<category>/<object>`
- `schools/<school_id>/admissions/<application_id>/<document-object>`

The exact layout should be standardized once across upload, read, delete, signed/public URL, cleanup, and backup/restore code. Do not implement a new prefix while existing policy helpers still assume category or application UUID is the first folder.

Public bucket choice is a product decision, not a substitute for tenant authorization. Public assets may remain anonymously retrievable if intended, but management, listing, replacement, deletion, and metadata association must be scoped to the same school. Private PPDB documents must remain private and should be served only after tenant-aware authorization, preferably via short-lived signed URLs generated by a trusted server path.

Supabase Storage documentation confirms object access is governed by RLS policies on `storage.objects`; an upsert additionally needs SELECT and UPDATE policy coverage. Keep this in mind when designing replacement/upload policies.

## 5. Tenant-safe target behavior

Before enabling multiple live school domains, the following must all be true:

1. Resolve the request hostname only from a trusted ingress boundary. Keep the current rule that untrusted `x-forwarded-host` input is ignored unless Cloudflare/Worker proxy behavior is explicitly configured and tested.
2. Resolve only active schools with verified domains. Unknown, pending, revoked, malformed, and suspended hosts must fail closed.
3. Carry immutable `school_id` through all public query, server action, RPC, settings, theme, media, and PPDB operations. A browser-supplied school ID is not proof of tenant context.
4. Replace global content/publication policies with school-scoped predicates. Ensure existing permissive policies cannot continue to OR-open cross-school rows.
5. Scope staff authorization through active `school_memberships` and school membership roles. Keep platform super-admin access as a separately designed platform-level path.
6. Ensure every joined relation and composite foreign key enforces same-school ownership, not merely matching UUIDs.
7. Make singleton-style records explicit: `school_settings`, `school_profiles`, and `admissions_settings` should have one row per school; `site_settings` should be classified into tenant settings versus truly platform-global settings.
8. Scope Storage object paths and all `storage.objects` policies, plus the database rows that reference those paths.
9. Include school identity in any persistent cache key and invalidate by school.
10. Keep the global PPDB rate-limit bucket global where intended for platform-wide abuse protection; do not accidentally turn it into a tenant bypass or allow one tenant to disable global abuse controls.

## 6. Required cross-tenant test matrix

Use two disposable schools A and B, each with separate verified hostnames and separate users/memberships. Do not use production legacy records as test fixtures.

| Area | Positive test | Negative test |
| --- | --- | --- |
| Public content | Host A sees only A's published content | Host A cannot list or fetch B's slug/UUID |
| Detail routes | A detail slug resolves within A | Duplicate slug in B never shadows or leaks to A |
| Joined data | A gallery includes only A images | A cannot attach B image/category/department |
| Settings/theme | A sees A profile, settings, admissions config and theme | A never receives B singleton/config values |
| Staff RLS | A staff member manages A rows with A permission | Same user cannot read/write B rows absent B membership |
| Membership | A member resolves A roles and permissions | Suspended/non-member user gets no A or B access |
| PPDB | A applicant can track/upload only A application docs | A token/path cannot read, replace, delete, or finalize B documents |
| Storage media | A editor manages A prefixed objects | A editor cannot list, overwrite, or delete B objects |
| Public assets | Public A assets render from A site | Private objects remain inaccessible; B asset metadata is never returned by A queries |
| Cache | Repeated A requests reuse A result | B request never receives A cached result and vice versa |
| Host routing | Verified active hostname resolves expected school | Unknown/pending/revoked host fails closed |
| Platform admin | Explicit platform role follows audited platform path | School-level role cannot inherit platform-wide access |

Also test policy OR behavior explicitly: a legacy permissive policy must not make a cross-tenant row visible after the new tenant policy is added.

## 7. Recommended implementation order

1. Finish schema semantics for singleton settings and user-to-school membership cardinality.
2. Define trusted request context propagation from Cloudflare ingress to Next.js server code and database access. Do not trust browser-supplied `school_id`.
3. Convert public read queries and server actions to explicit school context, including every joined/detail path.
4. Design tenant-scoped RLS policies and test them with two schools. Replace/retire legacy permissive policies in the same controlled cutover.
5. Convert Storage path generation, authorization helpers, and object-to-row references; preserve legacy objects until mapping and rollback are verified.
6. Add persistent cache only after tenant identity is in every key and invalidation path.
7. Backfill legacy records only after the school mapping is explicitly approved and all required relations have deterministic ownership.
8. Run cross-tenant negative tests, production backup/restore verification, migration-ledger checks, and staged deployment before activating any school domain.

## 8. Explicitly deferred

This audit does not authorize or perform:
- tenant creation or activation;
- `school_id` backfill;
- changes to RLS policies, grants, Storage buckets, object paths, or public/private bucket settings;
- validation of the existing composite foreign keys;
- dropping or relaxing legacy unique constraints;
- changing global platform roles or migrating legacy users to school memberships;
- selecting the first school tenant.

These remain gated on explicit legacy mapping, application cutover, tests, backup verification, and a reviewed migration plan.
