# Tenant RPC security-boundary audit — 2026-12-23

## Scope

Source-level review of the RPC definitions currently found for attendance, student lifecycle, class promotion/graduation, and monthly attendance reporting. Reviewed migrations:
- `20261128110000_harden_attendance_rpc_payload.sql`
- `20261128090000_student_attendance_monthly_summary.sql`
- `20261127320000_student_archive.sql`
- `20261124330000_student_transfer_withdrawal.sql`
- `20261124310000_bulk_student_graduation.sql`
- `20261124300000_bulk_class_promotion.sql`
- `20261219093359_tenant_context_helpers.sql`
- `20261219141052_tenant_composite_identity_keys.sql`
- `20261220061446_tenant_composite_foreign_keys.sql`

This is a targeted audit, not a complete review of every SQL function, trigger, policy, or grant in the repository.

## Executive result

**The reviewed business RPCs are not yet tenant-authorized.** Their permission checks use the legacy global `public.has_permission(...)` helper, and their queries do not derive and enforce a school ID from trusted request context. Several functions are `SECURITY DEFINER`, so their internal queries can bypass caller RLS. The application currently calls them through legacy global session paths as documented in the server-entrypoint inventory.

This does not mean the new tenant foundation is ineffective: hostname resolution, school membership helpers, composite identity keys, and additive same-school foreign keys exist. It means those primitives have not yet been connected to these operational RPC contracts.

## Findings by RPC family

| RPC | Security mode | Existing guard | Tenant gap / required action |
|---|---|---|---|
| `save_class_attendance(uuid,date,jsonb)` | SECURITY DEFINER | global `has_permission('attendance:take')`; homeroom link or global view-all; validates class, active enrollment, payload | Must require active school membership/permission and derive school from trusted context; constrain class, student, enrollment, and session to that school. |
| `admin_attendance_monthly_summary(date)` | SECURITY DEFINER | global `has_permission('attendance:view_all')`; month validation | No school argument or derived tenant filter; summary can aggregate across all visible operational rows. Must become school-scoped and verify membership before returning results. |
| `archive_student(uuid)`, `restore_archived_student(uuid)` | SECURITY DEFINER | global students permission; lifecycle guards | Student lookup/update is by ID only. Require school permission and match student.school_id to active school. |
| `transition_student_status(uuid,text)` | SECURITY DEFINER | global class/student permissions; closes active-year placements | Student and enrollment updates lack explicit school scope. Require school membership, constrain student and active academic year, and verify all linked placements belong to the same school. |
| `promote_class_students(uuid,uuid)` | SECURITY INVOKER | global class/student permissions; validates grade/year and placement conflicts | Source and target classes/years are independently looked up by ID. Explicitly require both classes and years to belong to the active school and validate same-school student placements. |
| `graduate_class_students(uuid,date)` | SECURITY INVOKER in the cited migration | global class/student permissions; active-year and grade-XII checks | Source class and student update are not explicitly tenant-filtered. Add school-scoped permission and class/student/year checks. Confirm no later migration overrides this function before implementation. |

## Structural protections already present — and their limit

1. Tenant composite unique keys `(school_id,id)` have been added to tenant-owned tables.
2. Composite same-school foreign keys were added as `NOT VALID`, preserving legacy rows while enforcing applicable new writes/updates.
3. These composite foreign keys use the default `MATCH SIMPLE` behavior, and the migration explicitly documents that `school_id IS NULL` is allowed for pre-tenant rows.
4. Therefore, a nullable `school_id` and a composite FK do not independently prove that an existing legacy row belongs to the current school. RPC authorization and trusted tenant derivation remain necessary.
5. The tenant helper `has_school_permission(school_id, permission)` exists, but the reviewed operational RPCs still call legacy `has_permission(permission)`.

## Required implementation contract

For each school-admin RPC:
- Derive the active school from a trusted server-side context; do not accept a caller-supplied school ID as authorization.
- Check `has_school_permission(v_school_id, required_permission)` and require an active membership.
- Validate every referenced row against `school_id = v_school_id`, including source/target classes, academic years, students, enrollments, attendance sessions, and entries.
- For `SECURITY DEFINER` functions, keep `search_path = ''`, fully qualify object names, revoke broad execute grants, and explicitly enforce membership/tenant checks inside the function.
- For `SECURITY INVOKER` functions, retain RLS/grants but do not rely on them alone unless the tenant RLS policies are proven active and tenant-correct for the target tables.
- Preserve existing payload, date-window, lifecycle, and concurrency protections.
- Add two-school positive and negative tests, including cross-school UUID injection and a tenant-A caller targeting tenant-B records.

## Safe migration sequence

1. Implement school-aware application session and pass a trusted context that the database can validate; do not trust a client-provided school ID.
2. Define a secure DB-side tenant-context contract suitable for PostgREST RPC execution (including transaction/request scoping and reset behavior); test connection pooling and nested calls.
3. Add versioned tenant-aware RPC definitions and grants with compatibility tests; do not replace existing production signatures until all callers are migrated.
4. Build two disposable schools with distinct members and records; prove same-school success and cross-school denial.
5. Review SECURITY DEFINER ownership, function grants, RLS interaction, and migration rollback/forward-recovery.
6. Only then plan production rollout, with backup/restore evidence and explicit owner approval for operational data mapping or backfill.

## Explicit non-goals / safety

- Do not infer tenant identity from a UUID, legacy global role, or hostname alone.
- Do not assign all existing records to the first school or bulk-copy global roles into memberships.
- Do not enable tenant enforcement on production routes/RPCs while production school memberships and verified domains remain unconfigured.
- Do not backfill operational `school_id` values until ownership is independently verified and a reversible private mapping is approved.
- This audit changes documentation only; no SQL, application code, grants, production data, or Storage objects are changed.
