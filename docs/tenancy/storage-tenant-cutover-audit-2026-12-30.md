# Storage tenant cutover audit — 2026-12-30

**Scope:** read-only production inspection of Storage buckets, object inventory, `storage.objects` RLS policies, and the SECURITY DEFINER helpers called by those policies.  
**Purpose:** identify cross-school access risks before activating a second school in the shared Supabase project.

## Executive summary

The current Storage policy model is still based on legacy global permissions and folder names, not school membership. It is not tenant-safe for multiple active schools.

Three buckets exist:
- `admission-docs`: private; 2 MiB limit; PDF/JPEG/PNG/WebP.
- `media`: public; 3 MiB limit; JPEG/PNG/WebP/AVIF.
- `public-docs`: public; 10 MiB limit; PDF only.

There are currently 23 objects: 19 in `admission-docs`, four in `media`, and none in `public-docs`. All 23 have a non-null `owner_id`. The four media objects are in the `achievements`, `facilities`, and `school` folders. Admission document object paths use four UUID top-level folders (6, 1, 6, and 6 objects). The UUIDs are intentionally not reproduced here.

## 1. Live Storage policy inventory

All listed policies apply to `storage.objects`.

| Policy | Role / operation | Current authorization | Tenant issue |
|---|---|---|---|
| `media_select` | authenticated SELECT | `can_manage_media_folder(folder)` | Global permission check; also note the bucket itself is public, so object downloads do not depend on this SELECT policy. |
| `media_insert` | authenticated INSERT | `can_manage_media_folder(folder)` | Folder category grants legacy global permission, not active school membership. |
| `media_update` | authenticated UPDATE | Same helper in USING and WITH CHECK | No school boundary; path/folder reassignment can cross schools if a future path convention is not enforced. |
| `media_delete` | authenticated DELETE | Same helper | Global permission can authorize deletion across all schools' media. |
| `public_docs_select` | authenticated SELECT | `can_manage_public_docs()` | Global document/announcement permissions, no school scope. Bucket is public. |
| `public_docs_insert` | authenticated INSERT | Same helper | No school membership or school-specific path check. |
| `public_docs_update` | authenticated UPDATE | Same helper in USING and WITH CHECK | No school boundary or immutable tenant path check. |
| `public_docs_delete` | authenticated DELETE | Same helper | Global permission can delete any school's object. |
| `admission_docs_select` | authenticated SELECT | Global `admissions:documents` plus matching `admission_documents.object_path` | Does not prove the document and application belong to the caller's school. |
| `admission_docs_insert` | authenticated INSERT | Global `admissions:documents`, UUID first folder, application exists by ID | Does not prove application belongs to the same school as the caller or object. |
| `admission_docs_delete` | authenticated DELETE | Global `admissions:delete` plus matching document metadata | No school membership/same-school predicate. |
| `admission_docs_applicant_insert` | anon, authenticated INSERT | One-time upload authorization for exact object path; size 1–2 MiB; allowed MIME | Token/capability based; preserve this narrow path, but validate authorization is tied to the correct application and school. |
| `admission_docs_applicant_cleanup` | anon, authenticated DELETE | Unused authorization for exact object path | Exact-path capability; helper currently checks `used_at IS NULL` but does not check expiry. Review lifecycle semantics before changing it. |

## 2. Helper function findings

### `can_manage_media_folder(text)`

This SECURITY DEFINER helper maps the first path segment to legacy global permissions, for example:
- `school` → `school:update`
- `teachers` → any of `teachers:create/update/delete`
- `departments` → any of `departments:create/update/delete`
- `facilities`, `news`, `pages`, `galleries`, `achievements`, `extracurriculars`, `events`, `homepage`, and `users` → their corresponding global permission sets.

It does not accept or derive a school ID, check active school membership, or verify that a folder's parent record belongs to the same school. Folder names are categories, not tenant boundaries.

**Cutover requirement:** define and enforce a canonical object key containing the school identity (or a non-guessable school namespace), then validate the caller's active membership and exact permission for that school. The policy must bind the object key to the same school as any referenced database row. Do not treat a UUID-looking folder as proof of school ownership.

### `can_manage_public_docs()`

This SECURITY DEFINER helper checks global `documents:create/update` or `announcements:create/update`. It has no school selector or school membership validation.

**Cutover requirement:** split or parameterize the capability by the resolved school context and operation, then check active membership + school permission in the database. INSERT, UPDATE, and DELETE must enforce the same school boundary; UPDATE needs both USING and WITH CHECK.

### Applicant upload helpers

- `can_upload_admission_document(path)` checks for an unused authorization matching the exact object path and an expiry later than now.
- `can_cleanup_admission_document_upload(path)` checks an unused authorization for the exact object path, but does not check expiry.

These helpers are capability-based and are not interchangeable with staff authorization. Keep the exact-object-path restriction and the one-time upload/finalize lifecycle. Verify the authorization row binds the same school and application as the uploaded object. The cleanup helper's expiry behavior needs an explicit product decision and regression test; do not change it by assumption.

## 3. Public bucket behavior

The `media` and `public-docs` buckets are marked public. Public object retrieval is intentionally available by URL and is not restricted by the authenticated SELECT policy. Therefore:
- RLS on `storage.objects` controls listing/metadata operations and mutations, but it is not a confidentiality boundary for downloads from a public bucket.
- A public object URL is effectively shareable. Sensitive admission documents must remain in the private `admission-docs` bucket and must never be copied into a public bucket.
- Public media from different schools may coexist in one bucket, but application rendering and object management must use school-scoped metadata and trusted hostname context. Guess-resistant paths alone are not authorization.
- If public-docs contains files that must not be public, bucket visibility must be reconsidered before multi-school use; it currently has no objects.

## 4. Production object inventory

| Bucket | Visibility | Objects | Ownerless objects |
|---|---|---:|---:|
| `admission-docs` | Private | 19 | 0 |
| `media` | Public | 4 | 0 |
| `public-docs` | Public | 0 | 0 |

No object names, applicant IDs, or paths are included in this audit. No object was downloaded, modified, or deleted.

## 5. Required tenant Storage design

1. Establish a canonical key layout, e.g. `<school-id>/<resource-type>/<record-id>/<object-name>`, and validate each segment against trusted database ownership. Never infer authorization solely from the path.
2. For private school files, check active membership and exact school permission in a database helper/policy. Ensure every object references a parent row whose `school_id` equals the same selected school.
3. For public media, treat public download as intentional publication. Keep uploads/mutations tenant-authorized and ensure the associated metadata row is school-scoped.
4. For admission uploads, preserve the capability token and exact object path, but bind upload authorization, application, document metadata, and school identity together.
5. For UPDATE, enforce both USING and WITH CHECK. Prevent changing an object key from school A's prefix to school B's prefix.
6. Preserve private-bucket access for admission documents; signed URL generation must be authorized against the caller's school and the parent application. Any custom signed-token implementation must follow current expiry requirements.
7. Keep `service_role` credentials server-only. Do not add broad anon/authenticated grants or policies to work around tenant checks.
8. Review object cleanup, orphan detection, and delete cascades so a school-scoped record deletion cannot remove another school's file.

## 6. Two-school regression matrix

For each bucket and each operation (SELECT/list, INSERT, UPDATE/upsert, DELETE, signed URL):
- School A member with the correct permission can access only A's objects.
- School A member cannot list, overwrite, delete, or sign a URL for school B's object, even when they know its exact path.
- An inactive member, non-member, or member lacking the specific permission is denied.
- Public URL retrieval works only for intentionally public media; private admission documents cannot be retrieved without an authorized signed URL.
- An applicant capability can upload only the exact authorized object path, only once, within the expiry window, and only for its bound application and school.
- A cross-school parent record/object path mismatch is rejected without partial metadata or Storage writes.
- UPDATE cannot move an object between school prefixes.
- Object cleanup is limited to the same school and parent record.

## 7. Release blockers and safety

This audit was read-only. No bucket configuration, object, Storage policy, SQL function, grant, Auth setting, table, or migration was changed.

The production migration ledger is still unreconciled (67 SQL migration files in GitHub versus 68 production ledger entries; 62 exact matches, five GitHub-only, six production-only). The hostname regex fix remains undeployed. There are no schools, domains, or memberships in production, and legacy rows remain unassigned.

Do not implement or deploy Storage policy changes, move objects, change bucket visibility, create school prefixes, or activate tenants until:
- a fresh production database and Storage backup is captured;
- both are restored and verified in an isolated environment;
- migration-ledger discrepancies are explained and reconciled through the supported workflow;
- legacy object-to-school ownership is mapped explicitly.

**Conclusion:** Storage is another confirmed tenant-cutover blocker. The existing folder helpers are global-permission based, and public bucket visibility means download privacy must be designed separately from RLS.
