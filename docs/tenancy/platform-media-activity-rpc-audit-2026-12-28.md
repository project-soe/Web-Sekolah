# Platform, media, and activity RPC tenant audit — 2026-12-28

**Scope:** read-only review of 13 additional live `SECURITY DEFINER` function definitions, their ACLs, relevant table columns, and current gallery/media policies. This is a continuation of the 44-function inventory and the attendance/student/invitation deep dive.

## Executive summary

This pass inspected:

- Platform/legacy account administration: `admin_activate_user_account(uuid)`, `admin_assign_user_role(uuid,uuid)`, `admin_remove_user_role(uuid,uuid)`, `has_permission(text)`, `has_any_permission(text[])`, `is_super_admin()`, `my_access()`, `my_platform_access()`, `role_assignable(uuid)`.
- Media/public content authorization: `can_manage_gallery_images(uuid)`, `can_manage_media()`, `can_manage_media_folder(text)`, `can_manage_public_docs()`.
- Activity logging: `log_activity(text,text,text,text,text,jsonb)`.

All 13 are owned by `postgres`, are `SECURITY DEFINER`, and have an empty `search_path`. The live ACLs shown by `proacl` grant `EXECUTE` to `authenticated` and `service_role`, but not `anon` or `PUBLIC` explicitly. This hardening does not replace authorization and row ownership checks in each function.

No production data, schema, function, ACL, Storage object, or policy was changed.

## 1. Platform and legacy user administration

### Legacy permission model

The live `has_permission(text)` implementation returns true when either:
1. `is_super_admin()` returns true; or
2. the active, non-deleted caller has the requested permission through global `user_roles` → `role_permissions` → `permissions`.

It does not inspect `school_memberships`, `school_membership_roles`, or `platform_user_roles`. `has_any_permission(text[])` follows the same global role model.

The current production role-permission query returned no rows for `users:assign_roles` or `users:update`. Therefore, in the current snapshot, the two admin-management permission checks fall through to the super-admin branch. This is a point-in-time observation, not a durable guarantee: future permission grants could broaden access without changing these functions.

### Account administration functions

| Function | Current behavior | Tenant cutover requirement |
|---|---|---|
| `admin_assign_user_role(uuid,uuid)` | Checks global `users:assign_roles`; assigns one of `admin_sekolah`, `editor`, `operator_ppdb` in global `user_roles`. Rejects deleted/unconfirmed accounts and student-role accounts. | Separate platform operator assignment from school membership/role assignment. A school administrator must not be able to assign a role globally or to a different school. |
| `admin_activate_user_account(uuid)` | Checks global `users:update`; activates a confirmed, non-deleted account only if it already has an allowed admin role. | Define whether activation is platform-wide or school-membership-specific. Do not let a school-scoped permission toggle the global user account. |
| `admin_remove_user_role(uuid,uuid)` | Checks global `users:assign_roles`; removes one of the three admin roles from global `user_roles`; deactivates the user if no global role remains. | Must not deactivate a global identity merely because one school's membership role was removed. Use a school-membership role lifecycle and a separate platform role lifecycle. |

The source migration comments describe these operations as “Superadmin-only”. The live SQL uses `has_permission(...)`, not a direct explicit `is_super_admin()` predicate. In the current production snapshot, no ordinary role has either relevant permission, so the effective path is super-admin-only. Preserve this distinction in tests and future permission seeding.

**Design boundary:** `users` and `auth.users` are global identities. `user_roles` is the legacy global role system. `platform_user_roles` is a separate platform role table, and `school_memberships` / `school_membership_roles` are the school boundary. The current `my_platform_access()` correctly returns only the caller's own platform role codes and does not itself grant school membership. Do not merge these three authorization domains.

### Read-only access helpers

- `is_super_admin()` checks the caller's active global `users` record and global `user_roles` for the `super_admin` slug.
- `my_access()` returns the caller's legacy global roles and permissions. It is not a school session and must not be used as school authorization after tenant cutover.
- `my_platform_access()` returns only the calling active user's platform role codes from `platform_user_roles`; this is the appropriate separate platform-session lookup.
- `role_assignable(uuid)` allows ordinary roles and allows the `super_admin` role only when the caller is already a super admin. It is still based on global role semantics and must not be treated as a school-role validator.

**Required implementation direction:** platform administration must use explicit platform-role checks. School membership/role management must take a trusted server-selected school context and independently require active membership plus the precise school permission, then constrain every membership/role write by that school. Keep account activation, platform access, and school membership as distinct operations.

## 2. Media and gallery authorization

The following helpers use global legacy permissions rather than tenant membership:

- `can_manage_media()` aggregates global permissions for school settings, teachers, departments, facilities, news, pages, galleries, achievements, extracurriculars, events, announcements, homepage, social links, and users.
- `can_manage_media_folder(text)` maps legacy first-level Storage folder names (for example `school`, `teachers`, `galleries`, `events`) to global `has_permission` / `has_any_permission` calls.
- `can_manage_public_docs()` uses global document/announcement permissions.
- `can_manage_gallery_images(uuid)` checks whether the target gallery is unpublished or the caller has global `galleries:publish`. The gallery-image table policies separately require global `galleries:update` or `galleries:delete`; this helper alone is not an authorization grant.

Live gallery policies confirm that staff SELECT, INSERT, UPDATE, and DELETE checks are global permission checks. The `gallery_images` write policies also call `can_manage_gallery_images`. The Storage `media_{select,insert,update,delete}` policies call `can_manage_media_folder` using the first path segment. The `public_docs_*` policies call `can_manage_public_docs()`.

These checks do not prove that the actor belongs to the school owning the gallery, media row, or object. This matches the prior Storage audit: legacy media paths and singleton school-settings references have not been assigned an approved tenant owner. Existing public media and legacy paths must not be bulk-moved or assigned based on folder names.

**Cutover requirements:**
1. Resolve each database record and Storage object to an explicitly approved school owner or a documented platform/legacy-public namespace.
2. Make the database row and object path agree on the same school.
3. Replace legacy permissive policies as part of one coordinated cutover. PostgreSQL permissive policies combine with OR; appending a tenant policy does not neutralize an old global policy.
4. Test SELECT, INSERT, UPDATE/overwrite, DELETE, and object move/copy behavior across two schools, plus public reads.
5. Preserve the applicant capability path for private admissions documents; it needs application-bound authorization, not a generic staff-membership replacement.

## 3. Activity logging

The live `activity_logs` table has a nullable `school_id` column. The current `log_activity(...)` function omits `school_id` from its INSERT, so records created through this RPC receive NULL for that column.

The function:
- Requires an authenticated, active, non-deleted user with at least one global role.
- Derives a permission from caller-supplied `p_module` and `p_action`, then checks legacy global `has_permission`.
- Accepts caller-supplied action, module, summary, entity type/id, and JSON changes.
- Removes a list of sensitive keys from the top level of `changes` only; nested keys are not recursively scrubbed.

The application wrapper `src/lib/activity/log.ts` invokes this RPC without a school identifier. It documents that callers must send only non-sensitive data and treats logging as best-effort.

**Tenant cutover requirements:**
- Resolve school context on the trusted server side; never accept an arbitrary client-provided `school_id` as proof of authority.
- For school activity, verify the caller's active membership and exact permission in that school, then insert `school_id` and validate any referenced entity belongs to the same school.
- Define a separate platform activity path for platform-wide actions; do not mislabel it as school activity.
- Keep auth login/logout logging separate if it legitimately has no school context.
- Add tests that logs cannot be attributed to another school and that cross-school entity IDs are rejected.
- Consider recursive sensitive-field filtering or a strict allowlist for `changes`; do not assume the current shallow key removal protects nested payloads.

## 4. Cross-cutting observations

1. The 13 functions inspected are still part of the 44 authenticated-callable `SECURITY DEFINER` inventory; the scan is not a proof that all are unsafe.
2. Global role functions must not become a fallback authorization path for school-owned data once tenants are activated.
3. Platform authorization, school membership authorization, public/token capabilities, and global identity state must remain separate.
4. Storage and gallery authorization need database-row ownership and object-path ownership checks, not only permission names.
5. Activity logs currently have a tenant column but this RPC does not populate it.

## 5. Recommended next sequence

1. Finish the remaining public admissions/token and invitation claim RPC review, including function ACLs and token entropy/expiry/one-time-use guarantees.
2. Inspect every route/server action that calls the reviewed admin/media/activity helpers and map it to its intended platform or school context.
3. Draft a single authorization contract for global identity, platform roles, school membership roles, and legacy role deprecation.
4. Add two-school database tests before changing any RPC or policy.
5. Keep all production deployment blocked until the migration ledger discrepancy is reconciled with verified fresh DB + Storage backup and isolated restore evidence.

## Production safety snapshot

This pass was read-only. It did not create schools or memberships, assign platform roles, backfill `school_id`, modify ACLs, change Storage policies, or apply migrations. The existing migration-ledger and backup/restore gates remain unchanged.
