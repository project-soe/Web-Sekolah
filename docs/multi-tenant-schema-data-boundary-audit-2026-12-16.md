# Audit Batas Data dan Skema Multi-Tenant — 2026-12-16

## Ruang lingkup dan keselamatan

Audit ini membandingkan skema Supabase production `Web-Sekolah` dengan implementasi aplikasi pada branch `main`. Pemeriksaan database hanya menggunakan SELECT/katalog. Tidak ada DDL, DML, migration repair, perubahan Auth, Storage, atau deployment.

Database production **berisi data aktif** pada beberapa domain aplikasi (siswa, guru, absensi, PPDB, dokumen, dan log). Karena itu, migrasi tenant wajib mempertahankan semua relasi dan file; database tidak boleh diperlakukan sebagai instalasi kosong.

## Ringkasan baseline production

- 39 tabel pada schema `public`; seluruhnya mengaktifkan RLS.
- Tidak ada satu pun tabel `public` yang memiliki kolom `tenant_id`.
- 99 policy RLS tercatat.
- Tidak ada tabel yang menggunakan FORCE ROW LEVEL SECURITY.
- 65 foreign key; 0 composite foreign key.
- 27 unique constraints (di luar primary key); banyak unique index masih bersifat global.
- 53 fungsi `SECURITY DEFINER`; 7 dapat dipanggil oleh role `anon`.
- 8 tabel RLS tidak memiliki policy dan juga tidak memberikan privilege tabel kepada `anon` maupun `authenticated`. Aksesnya saat ini hanya melalui fungsi tepercaya/trigger.
- Tidak ditemukan view pada schema `public`.
- Tidak ada tabel pemetaan domain sekolah.

Inventaris ini bukan bukti bahwa setiap fungsi atau policy rentan. Risiko utamanya adalah belum ada batas sekolah di model data dan otorisasi.

## Inventaris tabel dan klasifikasi target

### Identitas dan katalog platform

| Tabel saat ini | Target | Catatan |
|---|---|---|
| `users` | Global | Satu identitas Auth per orang; email dan profil akun tidak boleh diduplikasi per sekolah. |
| `roles` | Katalog global / template | Role template sistem dapat tetap global. Role platform operator harus dipisahkan dari role sekolah. |
| `permissions` | Global | Katalog permission. |
| `role_permissions` | Global untuk template | Pemetaan permission pada role template; penugasan role ke pengguna harus pindah ke membership sekolah. |
| `user_roles` | Diganti | Saat ini role diberikan global pada user. Ganti dengan `school_membership_roles` atau relasi ekuivalen yang terikat membership. |

### Konfigurasi dan konten sekolah

Seluruh tabel berikut harus menjadi tenant-scoped:

- `school_settings` — saat ini singleton dengan primary key boolean `id = true`.
- `school_profiles` — saat ini singleton dengan primary key boolean `id = true`.
- `site_settings` — saat ini key global; tema situs seperti `theme.colors` harus memiliki scope sekolah.
- `departments`, `teachers`, `news_categories`, `news`, `announcements`, `galleries`, `gallery_images`, `achievements`, `events`, `facilities`.

### Data akademik dan pengguna sekolah

Seluruh tabel berikut harus menjadi tenant-scoped:

- `academic_years`, `class_groups`, `students`, `student_class_enrollments`, `student_class_history`, `student_status_history`.
- `teacher_user_links`, `teacher_account_invitations`.
- `student_portal_accounts`, `student_portal_invitations`, `student_portal_registration_requests`.
- `attendance_sessions`, `attendance_entries`, `attendance_entry_history`.
- `activity_logs` — log operasional harus mempunyai `school_id`; log operator platform perlu dipisahkan atau diberi scope platform yang eksplisit.

### PPDB

Seluruh tabel berikut harus menjadi tenant-scoped:

- `admissions_settings` — saat ini singleton boolean.
- `admission_applications`, `admission_documents`, `admission_status_events`, `admission_document_upload_authorizations`.
- `admission_rate_limit_buckets` — perlu strategi hybrid: counter abuse platform dapat tetap global, tetapi counter yang terkait pendaftaran sekolah harus menyertakan scope sekolah agar satu sekolah tidak memengaruhi kuota sekolah lain.

### Domain dan membership baru

Belum ada model domain atau membership sekolah. Tambahkan setidaknya:

- `schools`: identitas tenant dan status layanan.
- `school_domains`: domain terverifikasi, normalisasi host, primary/canonical flag, status verifikasi dan keunikan domain.
- `school_memberships`: relasi user–school, status dan metadata membership.
- `school_membership_roles`: role yang diberikan pada membership, bukan pada user secara global.
- `platform_user_roles` (atau model platform operator terpisah): super-admin/support platform tidak boleh disamakan dengan admin sekolah.
- Audit support access: siapa membuka tenant, alasan, waktu, dan tindakan yang dilakukan.

Role dan permission global boleh dipertahankan sebagai template. Otorisasi aktual harus dihitung dari membership sekolah yang sedang diakses.

## Risiko integritas relasi

Tidak ada composite foreign key pada skema saat ini. Foreign key hanya menunjuk ID parent, tanpa memastikan parent dan child berasal dari sekolah yang sama.

Setelah penambahan `school_id`, setiap relasi parent-child tenant-scoped harus menggunakan composite FK, dengan unique key pendamping `(school_id, id)` pada parent. Contoh relasi yang perlu diperkuat:

- `teachers.department_id` dan `students.department_id` → `departments`.
- `class_groups.academic_year_id`, `class_groups.department_id`, `class_groups.homeroom_teacher_id`.
- `student_class_enrollments` → siswa, tahun ajaran, dan rombel.
- `student_class_history` → enrollment, siswa, tahun ajaran, dan rombel.
- `attendance_sessions` → tahun ajaran dan rombel.
- `attendance_entries` → sesi, enrollment, dan siswa.
- `gallery_images.gallery_id` → galeri.
- `admission_applications.department_id` → jurusan.
- `admission_documents`, `admission_status_events`, dan `admission_document_upload_authorizations` → aplikasi PPDB.
- `teacher_user_links` dan `teacher_account_invitations` → profil guru.

Foreign key ke `users` tetap dapat menunjuk identitas global. Namun setiap aksi oleh user tetap harus divalidasi terhadap membership sekolah yang relevan.

## Unique constraint dan indeks yang harus ditinjau

Unique constraint global yang saat ini melekat pada data sekolah harus diubah menjadi unik per sekolah jika domain bisnisnya memang per sekolah:

- Slug pada berita, pengumuman, galeri, prestasi, agenda, fasilitas, guru, dan jurusan → umumnya `(school_id, slug)`.
- NIS dan NISN siswa → `(school_id, nis)` dan `(school_id, nisn)`.
- Nama tahun ajaran → `(school_id, name)`; indeks satu tahun aktif → unik per `school_id`.
- Nama rombel → `(school_id, academic_year_id, name)`.
- Enrollment siswa per tahun → `(school_id, student_id, academic_year_id)`.
- Sesi absensi → `(school_id, class_group_id, attendance_date)`.
- `site_settings` → primary/unique key `(school_id, key)`.
- Singleton sekolah dan PPDB → satu baris per `school_id`, bukan boolean global.

Nomor aplikasi PPDB, hash token, UUID object path, dan key teknis global harus ditinjau terpisah; tidak semua unique index harus diubah. Jangan menghapus constraint sebelum query duplikasi dan orphan dijalankan terhadap data production.

## RBAC, RLS, dan fungsi database

### RBAC

Fungsi `is_super_admin()`, `has_permission(text)`, `has_any_permission(text[])`, dan `my_access()` membaca role global dari `user_roles`. Ini tidak cukup untuk user yang memiliki membership pada beberapa sekolah.

Fungsi `admin_assign_user_role` dan `admin_remove_user_role` juga mengubah role global berdasarkan user dan role ID, tanpa parameter atau validasi school membership. Model baru harus memeriksa actor dan target dalam school yang sama serta mengelola membership role.

### RLS

Policy operasional saat ini umumnya hanya memeriksa `has_permission('module:action')`; tidak ada predikat tenant. Policy konten publik umumnya hanya memeriksa status publikasi. Setelah migrasi, semua operasi tenant harus memeriksa `school_id` dan permission dari membership yang sesuai.

Delapan tabel tanpa policy dan tanpa privilege tabel untuk role aplikasi saat ini:

- `admission_document_upload_authorizations`
- `admission_rate_limit_buckets`
- `admission_status_events`
- `attendance_entries`
- `attendance_entry_history`
- `attendance_sessions`
- `teacher_account_invitations`
- `teacher_user_links`

Kondisi tanpa policy ini saat ini merupakan pembatasan akses langsung, bukan alasan untuk memberi grant/policy generik. Fungsi `SECURITY DEFINER` dan trigger yang mengakses tabel-tabel tersebut harus memvalidasi school context secara eksplisit.

### SECURITY DEFINER

Seluruh 53 fungsi perlu inventaris fungsi-ke-tabel, grant, caller, dan validasi tenant. Perhatian khusus:

- Fungsi PPDB publik: `submit_admission_application`, `track_admission_application`, `create_admission_document_upload`, `finalize_admission_document_upload`, `can_upload_admission_document`, `can_cleanup_admission_document_upload`.
- Validasi/claim undangan: `validate_teacher_account_invitation`, `claim_teacher_account_invitation`, `claim_student_portal_invitation`.
- Absensi: `my_teacher_attendance_roster`, `save_class_attendance`, `submit_class_attendance`, `correct_attendance_entry`, `set_attendance_session_lock`, `my_student_attendance`.
- Mutasi siswa/kelas: `archive_student`, `restore_archived_student`, `transition_student_status`, `promote_class_students`, `graduate_class_students`.
- RBAC dan log: `my_access`, `has_permission`, `has_any_permission`, `admin_assign_user_role`, `admin_remove_user_role`, `log_activity`.

Tujuh fungsi yang dapat dipanggil oleh `anon` adalah jalur PPDB publik dan validasi undangan guru. Jangan mencabut grant secara massal: fungsi PPDB memang diperlukan untuk alur publik. Sebaliknya, setiap fungsi harus dibuktikan hanya dapat mengakses tenant yang ditentukan dan tidak dapat menerima school ID yang dipalsukan.

## Storage

Bucket saat ini:

- `media` — public.
- `public-docs` — public.
- `admission-docs` — private.

Path `media` masih diawali folder resource seperti `school/`, `teachers/`, `departments/`, dan `achievements/`, bukan school ID. Dokumen PPDB berada pada path `application_uuid/file_uuid.ext`. Policy Storage menggunakan permission global; dokumen PPDB juga menggunakan fungsi kapabilitas upload tanpa tenant context.

Target path yang disarankan:

- Media/public docs: `{school_id}/{resource}/{object_id}/{file_id}.{ext}`.
- Dokumen PPDB private: `{school_id}/admissions/{application_id}/{file_id}.{ext}`.

Perubahan path harus disertai rencana pemindahan object, pembaruan path di row terkait, verifikasi checksum/metadata, dan rollback. Jangan menghapus bucket atau object lama selama cutover.

## Temuan source code aplikasi

- `src/lib/auth/session.ts` memanggil `my_access()` tanpa school context; `getSession()` meng-cache access tanpa dimensi tenant.
- `src/lib/rbac/access.ts` memeriksa permission global dari array hasil `my_access()`.
- `src/features/school/queries.ts` membaca `school_settings` dengan `.maybeSingle()`; `profile-queries.ts` melakukan hal serupa pada `school_profiles`.
- `src/features/settings/theme-actions.ts` dan `theme-queries.ts` menggunakan key global `theme.colors`.
- `src/features/content/public-queries.ts` mengambil konten publik tanpa filter school.
- Server actions pada fitur sekolah, konten, siswa, kelas, absensi, guru, dan PPDB memeriksa permission global lalu menjalankan query/RPC tanpa school context.
- Auth/OTP dan alur claim undangan siswa/guru belum membawa school context.
- `src/lib/storage/buckets.ts` mendefinisikan bucket tetapi tidak menyediakan tenant-aware path builder.

Semua route, Server Action, query, export, cron/job, RPC, dan Auth callback harus masuk inventaris implementasi; menambah kolom `school_id` saja tidak membuat aplikasi multi-tenant.

## Rancangan tenant context

1. Resolve host dari request server-side, normalisasi hostname, lalu cari hanya domain yang statusnya verified/active di `school_domains`.
2. Jangan menerima school ID atau slug dari form/query string sebagai bukti tenant.
3. Untuk pengguna terautentikasi, RLS memeriksa membership aktif terhadap `school_id` pada row; permission harus dihitung dari membership itu.
4. User dengan beberapa membership boleh mengakses sekolah yang memang menjadi anggotanya; UI dan query harus memakai school context aktif.
5. Platform operator memiliki jalur akses terpisah, least-privilege, dan audit log.
6. Untuk halaman publik, server harus memfilter konten berdasarkan sekolah yang di-resolve dari host. Konten terbit memang publik, tetapi SSR tidak boleh mencampur konten sekolah lain. Jika akses Data API publik lintas tenant harus dicegah sepenuhnya, gunakan jalur server-side tepercaya atau token konteks bertanda tangan; jangan percaya header buatan client sebagai otorisasi.
7. PPDB publik harus mengikat submission, tracking token, rate limit, upload capability, dokumen, dan status history pada school context yang sama.

## Urutan implementasi yang direkomendasikan

1. **Stage 0 — safety baseline:** backup terverifikasi, migration parity, hitung row/duplikasi/orphan, inventaris object Storage, serta rencana restore.
2. **Stage 1 — model dan harness:** `schools`, `school_domains`, `school_memberships`, membership roles, platform roles; fixture dua sekolah dan multi-school user.
3. **Stage 2 — additive schema:** tambah nullable `school_id` ke tabel tenant, backfill semua data existing ke tenant pertama, validasi tidak ada NULL/duplikasi/orphan, lalu set NOT NULL dan composite keys/FKs.
4. **Stage 3 — authorization:** tenant resolver, membership-aware session/RBAC, semua RLS, SECURITY DEFINER/RPC, Auth callback/invitation, server actions, queries, jobs, exports.
5. **Stage 4 — Storage:** tenant path, policy, object migration, PPDB private file tests.
6. **Stage 5 — regression/cutover:** dua sekolah dengan data identik, uji negatif cross-tenant untuk setiap operasi, multi-school user, login/OTP/invitation/PPDB/absensi/CMS, backup-restore, observability, dan staged release.

## Acceptance criteria sebelum sekolah kedua diaktifkan

- Tidak ada tenant row tanpa school ID setelah backfill.
- Tidak ada cross-school FK atau relasi yang lolos.
- Setiap query/RPC/action membuktikan school membership dan permission.
- Dua tenant tidak dapat membaca, mengubah, menghapus, mengunduh, atau mengunggah data tenant lain.
- Undangan, PPDB, token tracking, dokumen, dan rate limit terikat pada tenant.
- Satu user dapat memiliki membership dan role berbeda pada beberapa sekolah tanpa role global bocor.
- Platform operator terpisah dan seluruh akses support tercatat.
- Restore diuji dan seluruh migrasi production memiliki pasangan source di repository.

**Status:** audit ini read-only. Belum ada perubahan skema/data production dan belum ada sekolah kedua yang boleh diaktifkan.
