# Tenant Storage Ownership and Access Audit — 2026-12-20

## Scope and safety

Read-only audit of production Supabase Storage metadata, object-to-row references, and current `storage.objects` RLS policies for the Web-Sekolah tenant rollout.

This document records aggregate counts and policy definitions only. It does not include object names, applicant data, file contents, tokens, or personal identifiers.

No Storage objects, buckets, policies, functions, database rows, grants, or application code were changed. No school, domain, or membership was created; no `school_id` was assigned; no tenant was activated.

## Production inventory

| Bucket | Public | Objects | Path shape |
|---|---:|---:|---|
| `media` | yes | 4 | 4 nested paths under legacy category folders |
| `public-docs` | yes | 0 | empty |
| `admission-docs` | no | 19 | 19 nested paths whose first segment is an application UUID |

All 19 private admission objects resolve to an existing `admission_applications` row through the first path segment. All 19 also match an `admission_documents.object_path` row. They span 4 distinct applications. Eighteen object paths match an upload-authorization row; the remaining object does not currently have a matching authorization row, which is consistent with authorization rows being lifecycle records rather than a permanent object manifest. Do not infer that an object is orphaned from the missing authorization alone.

The 4 public media objects all match a current database reference:
- 1 `achievements.image_path`
- 1 `facilities.image_path`
- 2 `school_settings` references (`logo_path` and `hero_image_path`)

No current media object was unmatched by those references. The two school-settings references are legacy singleton configuration and must remain unassigned until the legacy school ownership decision is approved.

## Current Storage policy boundary

The current policies on `storage.objects` are permissive. Relevant policy families:

- `media_{select,insert,update,delete}` call `can_manage_media_folder(folder)`.
- `public_docs_{select,insert,update,delete}` call `can_manage_public_docs()`.
- `admission_docs_insert` uses global `has_permission('admissions:documents')` plus an application UUID existence check.
- `admission_docs_select` and `admission_docs_delete` use global permission checks and an `admission_documents.object_path` lookup.
- Applicant upload and cleanup policies use `can_upload_admission_document(path)` and `can_cleanup_admission_document_upload(path)`, which check upload-authorization rows by path and lifecycle fields.

The media helper maps folder names to global `has_permission` / `has_any_permission` checks. The public-documents helper also uses global permissions. These checks do not establish that the actor is a member of the school that owns the object.

The admission policies establish application/path relationships but do not yet establish that the application, document, upload authorization, and actor all belong to the same school. The applicant capability flow is a separate access path and must be preserved with explicit application-scoped authorization; do not replace it with a generic staff-membership check.

Because PostgreSQL permissive policies combine with OR, adding a new permissive school-scoped policy will not neutralize these legacy global policies. A tenant cutover must deliberately replace or otherwise safely constrain the old permissive policies, and test every operation (SELECT, INSERT, UPDATE, DELETE) for both staff and applicant flows.

## Tenant-aware target design

Recommended future object layout:

- Public media: `schools/<school_id>/media/<category>/<object>`
- Public documents: `schools/<school_id>/public-docs/<category>/<object>`
- Private admissions: `schools/<school_id>/admissions/<application_id>/<document-object>`

The path prefix is a routing/ownership hint, not authorization by itself. Every operation must verify:
1. The school exists and is active.
2. The request hostname or authenticated membership resolves to the same `school_id`.
3. The referenced database row belongs to that same school.
4. For admission documents, the application and document/upload authorization agree on the same school and application.
5. Applicant capability access is limited to the specific application and permitted operation, without exposing other applications in the same school.

Legacy objects must not be moved or renamed until each owner is approved, a row-level mapping is recorded in a restricted operational artifact, a fresh backup is verified, and rollback/reconciliation procedures are tested. Public documentation must not contain raw object paths.

## Required implementation and release gates

1. Approve the legal school identity and explicit owner mapping for each legacy root record; do not infer ownership from names, URLs, folder labels, or current data shape.
2. Build a private object manifest mapping each object to its exact database reference and approved school owner. Keep ambiguous objects unassigned.
3. Decide whether legacy media and singleton settings stay in a platform/legacy namespace or are assigned to the approved school.
4. Implement school-aware media/public-doc authorization and application-aware admission authorization. Keep global abuse-rate controls global.
5. Replace legacy permissive Storage policies as part of a coordinated cutover; do not merely append permissive tenant policies.
6. Add two-school positive and negative tests for cross-school read, upload, overwrite, move, and delete; include applicant upload, tracking, and document retrieval tests.
7. Verify public bucket reads separately from authenticated management operations.
8. Back up and verify all Storage objects before any path migration; retain a reversible manifest and test rollback.
9. Verify bucket privacy, object counts, database references, RLS policies, and end-to-end flows after deployment.

## Conclusion

The current Storage inventory is small and its existing objects are database-referenced: 4/4 public media objects and 19/19 private admission objects. However, current staff authorization is global rather than tenant-scoped, and the applicant capability policies are not yet tied to a school boundary. Storage tenant migration is therefore **not ready**. No production change is authorized by this audit.

## Evidence

Production read-only aggregate queries and `pg_policies` / `pg_get_functiondef` inspection performed on 2026-12-20. Counts are point-in-time observations and should be rechecked immediately before any future migration.
