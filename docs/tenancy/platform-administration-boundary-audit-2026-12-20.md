# Platform administration boundary audit — 2026-12-20

## Purpose

Record the current separation between the legacy school-admin surface and the new platform identity/session foundation before introducing a platform console or migrating any role assignments.

This is a read-only audit. It does not change production data, permissions, routes, migrations, school records, or user roles.

## Current application boundaries

### Existing school administration

- `src/app/admin/layout.tsx` calls `requireAdmin()` from `src/lib/auth/session.ts`.
- `requireAdmin()` obtains the legacy `my_access()` payload and applies legacy role redirects.
- `src/components/layout/admin/admin-shell.tsx` and `admin-nav.tsx` render the school-admin shell and navigation using the legacy `Access` object.
- School-admin pages, including `/admin/pengguna`, continue to use legacy permission checks.
- Do not replace this layout with `requirePlatformRole()`: school administrators and platform operators are different principals with different scopes.

### Existing user/role administration

- `src/app/admin/pengguna/page.tsx` reads the global `users`, `roles`, and `user_roles` tables.
- The page exposes only `admin_sekolah`, `editor`, and `operator_ppdb` as assignable admin roles.
- The page explicitly says Super Admin cannot be added or removed there.
- Mutations are performed through `admin_assign_user_role`, `admin_remove_user_role`, and `admin_activate_user_account`, after legacy `requirePermission()` checks.
- This page is not a tenant-scoped school-membership manager. It must be redesigned before multiple schools use it as their school-level user-management interface.

### New platform identity

- `getPlatformSession()` uses `auth.getUser()` and `my_platform_access()`; it does not infer platform access from school membership or legacy global RBAC.
- `requirePlatformRole(role)` fails closed and checks the exact requested platform role.
- The isolated platform console is now present under `src/app/platform/` (PR #118, merged 2026-12-20). Its layout calls `requirePlatformRole("super_admin")`; the guard reads `my_platform_access()` through `getPlatformSession()` and checks the exact requested role.
- The overview page is a shell only. School/tenant management, platform account management, and service monitoring remain marked "Belum tersedia".
- The console explicitly states that `platform_support` does not inherit super-admin access, and platform access does not imply school membership.
- Keep `super_admin` and `platform_support` distinct. A support role must not inherit super-admin authority, and neither role implies school membership.

## Current implementation status (2026-12-23)

- PR #118 added the isolated `/platform` super-admin console shell and was merged into `main`.
- `src/app/platform/layout.tsx` enforces `requirePlatformRole("super_admin")`; the overview page is informational and contains no tenant mutation controls.
- The legacy `/admin` surface remains school administration and still uses the legacy global session. It has not been switched to tenant membership.
- A fresh read-only production query on 2026-12-23 returned 0 rows in `platform_user_roles`, `schools`, `school_domains`, `school_memberships`, and `school_membership_roles`. No platform bootstrap or school activation has occurred.
- Therefore, the route shell is implemented, but platform operator bootstrap and operational platform modules remain pending. The existence of the route does not mean a production operator has been assigned.

## Production inventory snapshot

Read-only queries against production project `nofznzznzjsvnkrmzpwx` on 2026-12-20 found:

| Item | Count / state |
| --- | ---: |
| Legacy `user_roles` assignments with slug `super_admin` | 1 |
| Active, non-deleted account behind that legacy assignment | 1 |
| Rows in `platform_user_roles` | 0 |
| Rows in `schools` | 0 |
| Rows in `school_memberships` | 0 |

The role catalog also contains both `super_admin` and `superadmin` slugs. The new `platform_user_roles.role_code` check currently accepts `super_admin`, `superadmin`, and `platform_support`.

No user identifiers or email addresses are recorded in this audit.

## Recommended target design

1. **Keep the current `/admin` surface as school administration** during the transition. Do not attach a platform guard to it.
2. **Create a separate platform console**, preferably under `/platform`, with its own layout, shell, navigation, and server-side guard. The super-admin area should require `requirePlatformRole("super_admin")`; support pages should require `requirePlatformRole("platform_support")` and expose only explicitly approved support operations.
3. **Keep platform role assignment separate from school roles.** Platform roles belong only in `platform_user_roles`; school roles belong in `school_membership_roles`. Never represent platform authority as a school membership.
4. **Choose one canonical platform role code.** Prefer `super_admin` to match the existing role catalog and legacy assignment. Treat `superadmin` as a compatibility alias only until a reviewed cleanup migration can safely remove it. Do not create new assignments using the alias.
5. **Bootstrap the first platform administrator through a reviewed, auditable one-time operation.** Before writing anything, verify the exact legacy `super_admin` account identity and active/deleted status with the project owner. Add the canonical platform role without creating a school or school membership. Retain the legacy role during a defined rollback window; remove it only after the new platform console and authorization path are verified.
6. **Do not expose self-service platform-role assignment before bootstrap.** After bootstrap, add dedicated server actions/RPCs guarded by the platform super-admin role, with audit logging, last-super-admin protection, active-account checks, and explicit role allowlists.
7. **Split global user management from tenant user management.** Platform operators may need a carefully limited global account/support view. Each school's user-management page must operate only on that school's memberships and role assignments.
8. **Keep the migration staged.** Do not migrate legacy school users into memberships, select/activate a school, backfill `school_id`, change RLS, or route production traffic as part of this platform-console work.

## Safe next implementation sequence

1. Add platform console route skeleton and a dedicated server-rendered shell, protected by `requirePlatformRole("super_admin")`; keep it inaccessible until bootstrap is explicitly approved.
2. Add tests proving school-only users cannot enter platform routes, `platform_support` cannot enter super-admin pages, and platform roles do not grant school access.
3. Implement the one-time bootstrap only after the exact legacy account is reviewed and approved.
4. Add guarded platform role-management RPCs/actions and audit events.
5. Separately redesign `/admin/pengguna` around school memberships before tenant activation.

## Explicitly not done

- No role was copied from `user_roles` to `platform_user_roles`.
- No legacy role was removed or modified.
- No platform role was assigned.
- No school or school membership was created.
- No route guard, RLS policy, Storage policy, hostname resolver, or production migration was changed.
