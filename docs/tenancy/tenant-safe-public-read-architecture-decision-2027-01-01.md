# Architecture decision: tenant-safe public reads — 2027-01-01

**Status:** Proposed; implementation and production activation are not authorized by this document.  
**Context:** shared Supabase project, Next.js 16 / OpenNext Cloudflare Worker, public school websites selected by verified hostname.

## Decision

Do not make the current anonymous, direct-table PostgREST public query pattern tenant-aware by adding a client-supplied `school_id` filter or by trusting an unverified forwarded-host header.

For the first implementation, evaluate a **narrow public-read database API** in which each public query resolves a verified hostname to exactly one active school inside the database, then returns only explicitly published content for that school. The caller may supply a hostname as a selector, but the database must resolve it through `school_domains` and must never accept a school UUID as authorization.

The public API must be an allowlist of read-only operations (for example departments, teachers, news list/detail, announcements, galleries, achievements, events and facilities). It must not expose arbitrary table names, arbitrary filters, private columns, drafts, unpublished rows, private admissions data, or cross-school joins.

This is a design direction, not permission to create or deploy the functions. The exact invocation model (public RPC vs server-only privileged RPC) must be selected after checking the deployed Data API, grants, function ACL conventions and the Cloudflare ingress contract.

## Why the current pattern is not sufficient

- `src/features/content/public-queries.ts` uses the anonymous Supabase client and direct table reads.
- These query functions do not accept a resolved school identity and do not filter by `school_id`.
- Existing public RLS policies filter publication state but not tenant identity.
- A tenant filter added only in Next.js is not a database security boundary: a caller can use PostgREST directly.
- A public RLS policy cannot safely infer the school from a caller-controlled query parameter. The application has not yet proven a trusted customer-hostname value reaches Postgres.
- Adding a new permissive policy without removing/constraining the old global policy does not fix the issue because permissive policies combine with OR semantics.

## Candidate API contract

Every operation must:

1. Normalize and validate the supplied hostname using the same canonical rules as the application.
2. Resolve exactly one active school through a verified, active `school_domains` mapping.
3. Return no rows / not-found for unknown, unverified, inactive, malformed, ambiguous or unmapped hostnames.
4. Scope every parent row with the resolved `school_id`.
5. Enforce same-school parent/child relationships (teacher-department, news-category, gallery-images) in the database query.
6. Preserve publication and date/expiry predicates; tenant scope is additive, not a replacement.
7. Return only explicitly selected public columns.
8. Never use a caller-provided `school_id`, user metadata, arbitrary JWT claim, or custom GUC as the authority for public tenant selection.
9. Keep staff/private reads and writes on a separate authenticated school-session + `has_school_permission` path.

If a SECURITY DEFINER implementation is selected, it must have an empty/fixed search path, fully qualified object references, a narrowly reviewed body, explicit EXECUTE grants, revoked PUBLIC defaults where applicable, and no dynamic SQL based on caller input. The function must be treated as a public API endpoint and reviewed accordingly.

## Cache and application integration

- Resolve the school from the verified hostname at the server boundary.
- Pass the canonical hostname (or a validated resolved-school value to a server-only adapter) as an explicit query/cache argument; do not use mutable ambient global state.
- Cache keys must include the school identity/hostname and every result-shaping argument.
- Public detail routes must return not-found when a slug is absent for the resolved school, even if the same slug exists in another school.
- Never fall back to a global slug lookup or default school.
- Keep the tenant request context opt-in until the deployed Cloudflare/OpenNext host contract is verified and the complete data boundary is ready.

## Settings cardinality is a separate decision

Do not fold `school_settings`, `school_profiles`, `admissions_settings` or `site_settings` into the public content API until their intended ownership is explicit.

For each setting, decide whether it is:
- school-owned (keyed by `school_id`, with a per-school uniqueness rule), or
- platform-wide (kept in a separate platform-owned model and accessible only through platform authorization).

The current singleton / global-key query assumptions must not be silently converted into per-school behavior.

## Required regression matrix

The isolated database suite should seed two active schools with verified domains and deliberately duplicate public slugs/keys.

| Case | Expected result |
|---|---|
| Anonymous request for school A hostname | Only A's published rows |
| Anonymous request for school B hostname | Only B's published rows |
| Same slug exists in A and B | Each hostname returns its own row |
| A hostname requests a B-only slug | Not-found |
| Unknown / unverified / inactive domain | Empty / not-found |
| Malformed or ambiguous hostname | Empty / not-found; no fallback |
| Draft, future, expired content | Never returned |
| Gallery image belongs to another school | Never nested under A's gallery |
| News category belongs to another school | Never joined into A's news |
| Teacher department belongs to another school | Never joined into A's teacher |
| Caller supplies a school UUID or forged forwarded header | Does not change resolved tenant |
| Direct anonymous table query | No global cross-school read path remains after cutover |
| Function ACL | Only intended roles can execute; no write side effects |
| Cache calls for A then B with same slug | No cross-school result reuse |

Test the exact PostgREST role and grants used in production, not only SQL executed as postgres. The test must fail if a legacy permissive public policy remains.

## Cutover and release gates

Do not merge an implementation migration or enable this design in production until:

- settings/profile/theme/PPDB cardinality is decided;
- the exact Cloudflare Worker hostname trust contract is observed in a preview/deployed test;
- two-school public read and direct PostgREST regression tests pass;
- old global public policies are deliberately replaced, not shadowed by additional permissive policies;
- operational RPC, direct-table writes and Storage tenant boundaries are separately ready;
- legacy records have an approved school ownership mapping;
- migration-ledger drift is reconciled only after a fresh database + Storage backup and successful isolated restore proof;
- rollback behavior is documented and verified.

## Rejected shortcuts

- Adding `.eq("school_id", schoolId)` only in application queries while leaving public RLS global.
- Accepting `school_id` from browser query parameters as a tenant boundary.
- Blindly preferring `x-forwarded-host` or `forwarded` without an edge overwrite guarantee.
- Making all tenant rows public or granting broad anonymous SELECT.
- Using a default school when hostname resolution fails.
- Creating school/domain/membership rows or backfilling production data as part of this work.

## Current baseline

As of 2027-01-01, the latest known main commit is `016f177ce182703778b0b63d9194b19a0020c52a` (PR #138). Existing audits document global public RLS, public query/cache assumptions, the unverified Worker ingress contract, Storage tenant blockers, operational RPC/write blockers and migration-ledger drift.

This document is a design record only. It changes no application code, SQL, production schema, data, policy, grant, Storage object, hostname configuration or tenant membership.
