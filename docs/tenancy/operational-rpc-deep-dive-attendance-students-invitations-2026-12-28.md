# Operational RPC deep-dive — attendance, student lifecycle, and invitations

**Audit date:** 2026-12-28  
**Source:** live PostgreSQL `pg_get_functiondef` output; read-only.  
**Related inventory:** [SECURITY DEFINER RPC tenant-cutover inventory](security-definer-rpc-tenant-cutover-inventory-2026-12-28.md).

## Scope and caution

This review inspected 14 operational RPC definitions. Findings below describe their current SQL body and what must change before tenant cutover. They are not a claim that every function is exploitable in the current single-school deployment. The current production database has no school rows, memberships, platform roles, or domains, and existing student/teacher rows remain unassigned.

All listed functions are `SECURITY DEFINER` with an empty `search_path`. That is good hardening, but it does not replace row ownership and tenant authorization inside the function.

## Highest-priority tenant-cutover blockers

| RPC | Live authorization / target lookup | Tenant gap |
|---|---|---|
| `correct_attendance_entry(uuid,text,text,text)` | Legacy `has_permission('attendance:correct')`; entry selected by ID; session selected by entry.session_id. | No active school membership/permission; no school match between entry, session, student, class, or history. |
| `set_attendance_session_lock(uuid,boolean,text)` | Legacy `attendance:lock`; session selected by ID; history inserted by session ID. | No school authorization or scope on session/entries/history. |
| `submit_class_attendance(uuid)` | Legacy `attendance:submit`; class teacher link or global `attendance:view_all`; session selected by ID. | No active membership; teacher link, class, session, enrollments, students, and entries are not required to share one school. |
| `my_teacher_attendance_roster(date)` | Legacy own-class/global-view permissions; teacher link or global view-all. | Class, enrollments, students, sessions, and entries are not joined by school_id. A school-aware teacher link must be checked against the same school. |
| `admin_attendance_monthly_summary(date)` | Legacy global `attendance:view_all`; aggregates all submitted/locked sessions. | No school selector or tenant filter; global permission exposes aggregate data across all schools after tenant activation. |
| `transition_student_status(uuid,text)` | Legacy class/student permissions; student selected by ID; enrollment closure by student/year. | No school membership or school filter for student, active year, or enrollment. |
| `graduate_class_students(uuid,date)` | Legacy class/student permissions; class selected by ID; updates enrolled students by class/year. | No school membership or school match across class, year, enrollment, and student. |
| `approve_student_portal_registration(uuid)` | Legacy student permissions; request selected by ID; student matched globally by normalized NIS, birth date, and name. | No school context on request or student match. Same identity fields in different schools can create ambiguity; request and student must be bound to one school before account linking. |
| `reject_student_portal_registration(uuid)` | Legacy student permissions; request updated by ID and pending status. | No school membership or school-scoped request selection. |
| `create_student_portal_invitation(uuid)` | Legacy student view/update; student selected by ID. | Invitation inherits student_id but does not verify caller's active membership in that student's school. |
| `create_teacher_account_invitation(uuid)` | Legacy teacher_accounts:manage; teacher selected by ID. | Invitation inherits teacher_id but does not verify caller's active membership/permission in the teacher's school. |
| `revoke_teacher_account_invitation(uuid)` | Legacy teacher_accounts:manage; invitation rows updated by teacher_id. | No school-scoped teacher ownership or invitation update predicate. |

## Account-bound portal reads

The following functions bind rows to `auth.uid()`, which is an important control:

- `my_student_portal_profile()` joins `student_portal_accounts.user_id = auth.uid()` and requires `student_portal:view`.
- `my_student_attendance()` uses the same account binding and permission.

However, their joins do not enforce same-school identity across portal account, student, enrollment, class, attendance session, and entry. The tenant cutover should add those same-school join predicates and verify that the linked account's school matches the resolved/authorized school context. Do not replace the account-to-student binding with a caller-supplied student ID.

## Business invariants to preserve

- Attendance correction is only for submitted, not locked sessions; correction reason must be 5–500 characters and every correction creates history.
- Session locking only accepts submitted sessions; unlocking requires a reason and records history for all session entries.
- Attendance submission only accepts draft sessions and requires an entry for every currently active, non-archived enrolled student.
- Teacher roster date window and teacher-to-homeroom-class assignment must remain enforced, but scoped to the same school.
- Student status transition only allows `transferred` or `withdrawn` and closes current-year enrollments atomically.
- Mass graduation only applies to grade XII in the active academic year.
- Student portal invitation remains one-time, email-bound, token-hash-only, and expires after seven days.
- Teacher invitation remains one-time, email-bound, token-hash-only, and expires after 24 hours.
- Portal registration approval must preserve inactive-account checks, identity matching, uniqueness of user/student link, and transactional role assignment.

## Required replacement shape

For school-owned RPCs:
1. Add `p_school_id uuid` as a selector supplied by trusted server-side school context; never treat it as authority.
2. Require `auth.uid()` and `has_school_permission(p_school_id, '<exact permission>')` for the exact operation.
3. Scope every select/update/delete/insert to `school_id = p_school_id`, including dependent/history tables.
4. Check teacher assignment and all related IDs against the same `school_id`.
5. Add two-school regression tests for every path: allowed same-school, denied cross-school IDs, denied non-member/inactive member, denied wrong permission, and mismatched dependent row. Assert no partial writes on failure.
6. Preserve existing EXECUTE grants; no broad PUBLIC/anon grants. Review any function overloads separately.

For portal account-bound reads, retain `auth.uid()` ownership and add same-school joins; never allow an account to resolve a different school's student by a caller-provided ID.

## Not included in this pass

The audit did not yet inspect every one of the 44 functions. Platform-wide role management, media/gallery, public admissions/token RPCs, teacher/student invitation claim functions, and activity logging need separate contracts. Do not mass-edit functions based on a substring scan.

## Deployment gate

No function has been changed. Do not apply tenant RPC migrations, create a school, assign memberships, or backfill `school_id` until:
- the migration ledger is reconciled using a supported, verified process; and
- a fresh DB + Storage backup has passed isolated restore validation.

No production SQL or data was modified during this audit.
