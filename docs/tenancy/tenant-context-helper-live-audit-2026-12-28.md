# Tenant context helper live-definition audit — 2026-12-28

**Scope:** final read-only verification of the three tenant context/authorization helpers in the 44-function authenticated/public SECURITY DEFINER inventory.

## 1. `has_school_permission(uuid,text)`

Live definition requires all of the following:
- The selected school exists and is `active`.
- The caller has an `active` membership in that school.
- The linked global user exists, is active, and is not soft-deleted.
- A role assignment exists for that exact membership and school.
- That role has the requested permission code.
- The requested permission code is non-null and non-empty.

The role join is constrained by both `mr.school_id = m.school_id` and `mr.membership_id = m.id`, which is the correct relationship shape for school-specific role permissions.

**Assessment:** this helper implements a sound baseline membership + permission predicate. It is still only a boolean check: callers must scope every read/write and related row by the same school. A function must not accept `p_school_id` as authority without calling this helper (or an equivalent explicit membership check) for the exact operation.

## 2. `my_school_access(uuid)`

Live definition returns only the calling user's school identity, membership ID, role slugs, and permission codes. It requires:
- An active school.
- An active membership in the selected school.
- A linked active, non-deleted global user.
- Role and permission aggregation constrained by the exact school ID and membership ID.

No caller-supplied user ID is accepted; the function binds to `auth.uid()`.

**Assessment:** this is suitable as a school-session lookup, provided server code still verifies the returned `school_id` against the hostname-resolved context and does not treat a user-supplied school selector as authorization. The helper does not grant membership, assign roles, or make other operational RPCs tenant-safe.

## 3. `resolve_school_by_hostname(text)`

Live production definition:
- Is executable by `anon`, `authenticated`, and `service_role`.
- Returns only school ID, slug, and name.
- Requires a normalized lowercase hostname, a verified domain with `verified_at`, and an active school.
- Rejects URL delimiters and constrains hostname length and characters.
- Currently contains the over-escaped consecutive-dot regex `p_hostname !~ '\\\\.\\\\.'`.

The last condition is the known production defect: it does not reliably reject a hostname containing consecutive literal dots. The escape-safe correction using `[.][.]` is present in migration `20261226170000_tenant_hostname_regex_escape_fix.sql` and PR #127, but that migration is GitHub-only and has not been deployed to production because the migration-ledger reconciliation gate is still unresolved.

**Impact assessment:** production currently has zero `school_domains` rows and zero schools, so this does not currently route a live school tenant. It must be corrected and verified before any school domain is activated.

**Important:** hostname resolution selects a school; it does not prove user membership. Application code must continue to require `my_school_access(resolved_school_id)` for authenticated school routes. Public pages may resolve the verified hostname without receiving staff permissions.

## 4. Cross-cutting conclusions

1. The tenant authorization helper pair is internally consistent: school and membership must be active, and role assignments are bound to the exact membership.
2. These helpers do not automatically protect any existing RPC, table policy, Storage policy, route, or server action. The earlier RPC and Storage audits remain applicable.
3. The resolver's consecutive-dot regex correction is pending production deployment. Do not bypass the migration-ledger safety gate to apply it.
4. Do not create the first school/domain or backfill any `school_id` until the owner mapping, migration history, fresh DB + Storage backup, and isolated restore evidence are complete.

## Production safety

Read-only catalog inspection only. No schema, data, function, ACL, Auth, Storage, or policy changes were made. The known resolver correction remains unapplied in production.
