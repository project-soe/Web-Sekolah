> **STATUS: ARSIP / ALTERNATIF TIDAK DIPILIH (2026-12-16).** Dokumen ini menganalisis shared-database multi-tenant, tetapi keputusan produk yang berlaku adalah **satu Supabase project + satu Cloudflare Worker per sekolah**. Jangan gunakan rekomendasi shared Supabase/tenant_id di bawah sebagai instruksi implementasi. Lihat [arsitektur operasional satu instalasi per sekolah](per-school-deployment-architecture.md).

# Rancangan SaaS Multi-Sekolah dan Peta Dampak Migrasi

> Status: dokumen analisis dan rancangan, bukan instruksi untuk langsung menjalankan SQL.
> Basis pemeriksaan: `main` pada commit `5cd399d57702844f801df2f80ff5643c79de2c97` (merge PR #59, 2026-11-30).
> Keputusan produk: satu platform SaaS bersama untuk banyak sekolah (arsitektur A), dengan isolasi data per tenant.
> Prinsip biaya: pertahankan stack dan layanan gratis yang tersedia; jangan mewajibkan domain berbayar, Supabase project tambahan, atau layanan berbayar.

## 1. Keputusan arsitektur

Gunakan **shared application + shared PostgreSQL/Supabase project + shared Storage**, dengan setiap sekolah direpresentasikan sebagai tenant. Setiap data milik sekolah wajib memiliki `tenant_id` dan kebijakan database yang membatasi akses berdasarkan keanggotaan tenant. Ini bukan sekadar menambahkan filter tenant di UI atau query Next.js.

- Satu akun Supabase Auth dapat menjadi anggota lebih dari satu sekolah.
- Identitas login tetap global; keanggotaan, peran, dan izin sekolah bersifat tenant-scoped.
- Satu sekolah tidak dapat membaca, mengubah, menghapus, mengekspor, atau memperoleh signed URL untuk data sekolah lain.
- Operator platform dipisahkan dari pemilik/admin sekolah. Hak operator platform tidak otomatis membuka data privat sekolah.
- Fitur yang telah ada dipertahankan. Migrasi mengubah batas kepemilikan data, bukan mengganti domain bisnis sekolah.

### 1.1 Identitas sekolah dan URL

Untuk tahap awal gunakan URL berbasis slug, misalnya `/s/{slug}` untuk situs publik dan tenant context yang sama pada area admin. Ini dapat berjalan di domain Cloudflare Workers yang sekarang tanpa membeli domain. Jalur URL final harus diselaraskan dengan routing Next.js yang ada sebelum implementasi.

Tahap berikutnya dapat menambahkan `tenant_domains` untuk custom domain milik sekolah (bring-your-own-domain). Domain sekolah harus diverifikasi sebelum diaktifkan. Jangan menjadikan custom domain berbayar sebagai prasyarat onboarding.

Resolver tenant harus berjalan di server sebelum query data sekolah. Jangan menerima `tenant_id` mentah dari form/client sebagai bukti otorisasi. Untuk sesi admin, tenant aktif harus diverifikasi terhadap keanggotaan user pada setiap request dan tetap divalidasi oleh RLS.

## 2. Inventaris skema saat ini

Inventaris berikut berasal dari pembacaan seluruh file SQL di `supabase/migrations/` pada commit basis di atas. Ini adalah inventaris repository, **bukan bukti bahwa seluruh migrasi telah diterapkan pada database production**.

### 2.1 Identitas, RBAC, dan audit

| Tabel | Kondisi sekarang | Perlakuan multi-tenant |
|---|---|---|
| `auth.users` | Identitas Supabase Auth | Tetap global; satu identitas dapat menjadi anggota banyak tenant |
| `public.users` | Profil aplikasi per Auth user | Tetap global; jangan gandakan akun per sekolah |
| `roles` | Slug unik global; berisi role sistem | Ubah menjadi definisi role tenant-scoped atau pisahkan role platform dan role tenant |
| `permissions` | Katalog permission global | Tetap global sebagai katalog kode izin |
| `role_permissions` | Relasi role-permission | Ikuti scope role; role tenant tidak boleh berbagi assignment lintas tenant |
| `user_roles` | Assignment global user-role | Wajib tenant-scoped; satu user dapat memiliki role berbeda di sekolah berbeda |
| `activity_logs` | Log global | Wajib `tenant_id`; log platform disimpan terpisah atau memiliki scope platform eksplisit |

### 2.2 Identitas dan konfigurasi sekolah

| Tabel | Kondisi sekarang | Perlakuan multi-tenant |
|---|---|---|
| `school_settings` | Singleton `id boolean = true` | Menjadi satu row per tenant; ganti singleton dengan PK UUID/tenant_id |
| `school_profiles` | Singleton `id boolean = true` | Menjadi satu row per tenant |
| `site_settings` | Key unik global | Tenant-scoped; unique `(tenant_id, key)`; pisahkan setting platform |

Semua query/update yang sekarang memakai `.eq("id", true)` atau `.maybeSingle()` tanpa konteks tenant harus diperbarui. Hal ini mencakup identitas sekolah, profil/visi-misi, tema, logo, gambar hero, legalitas, dan akreditasi.

### 2.3 CMS dan konten publik

| Tabel | Relasi utama | Perlakuan multi-tenant |
|---|---|---|
| `departments` | Referensi guru, siswa, kelas, pendaftar | Tenant-scoped |
| `teachers` | Departemen, wali kelas, tautan akun guru | Tenant-scoped |
| `news_categories` | Kategori berita | Tenant-scoped |
| `news` | Kategori, penulis, media | Tenant-scoped |
| `announcements` | Penulis, dokumen publik | Tenant-scoped |
| `galleries` | Album galeri | Tenant-scoped |
| `gallery_images` | Anak dari galeri | Tenant-scoped dan wajib cocok dengan tenant parent |
| `achievements` | Prestasi | Tenant-scoped |
| `events` | Agenda | Tenant-scoped |
| `facilities` | Fasilitas sekolah | Tenant-scoped |

Slug yang sekarang unik global harus menjadi unik per tenant, misalnya `unique (tenant_id, slug)`. Kategori berita dan nama kategori juga perlu keunikan per tenant. Relasi anak harus dijaga dengan composite foreign key, bukan hanya asumsi bahwa ID parent yang diterima berasal dari tenant yang sama.

### 2.4 Siswa, kelas, dan akun portal

| Tabel | Relasi utama | Perlakuan multi-tenant |
|---|---|---|
| `students` | Departemen, status/history, enrollment, portal | Tenant-scoped; NIS/NISN unik per tenant sesuai aturan sekolah |
| `student_status_history` | Siswa | Tenant-scoped dan parent-consistent |
| `academic_years` | Kelas dan enrollment | Tenant-scoped; satu tahun aktif per tenant, bukan global |
| `class_groups` | Tahun ajaran, departemen, wali kelas | Tenant-scoped; unique `(tenant_id, academic_year_id, name)` |
| `student_class_enrollments` | Siswa, tahun, kelas | Tenant-scoped; semua FK harus satu tenant |
| `student_class_history` | Enrollment, siswa, tahun, kelas lama/baru | Tenant-scoped dan parent-consistent |
| `student_portal_accounts` | User global ↔ siswa tenant | Tenant-scoped; user global dapat memiliki satu akun siswa pada tenant berbeda jika aturan produk mengizinkan |
| `student_portal_registration_requests` | User, permintaan registrasi | Tenant-scoped; tenant ditentukan dari konteks pendaftaran, bukan input bebas |
| `student_portal_invitations` | Siswa, pengundang, klaim | Tenant-scoped; token tetap hash dan terikat tenant |
| `teacher_user_links` | Guru ↔ user global | Tenant-scoped; user yang sama dapat mengajar di lebih dari satu tenant |
| `teacher_account_invitations` | Guru, email undangan, token | Tenant-scoped; claim memvalidasi tenant dan email |

**Catatan model identitas:** constraint unik global pada `teacher_user_links.user_id` dan `student_portal_accounts.user_id` perlu ditinjau. Bila produk mengizinkan akun yang sama berafiliasi dengan beberapa sekolah, keunikan harus menjadi `(tenant_id, user_id)`, sedangkan keunikan guru/siswa per tenant tetap ditegakkan. Jangan mengubahnya sebelum keputusan aturan akun lintas sekolah ditetapkan.

### 2.5 Absensi

| Tabel | Relasi utama | Perlakuan multi-tenant |
|---|---|---|
| `attendance_sessions` | Tahun ajaran, kelas | Tenant-scoped; unique `(tenant_id, class_group_id, attendance_date)` |
| `attendance_entries` | Sesi, siswa, enrollment | Tenant-scoped dan semua relasi satu tenant |
| `attendance_entry_history` | Entri absensi | Tenant-scoped; riwayat tidak boleh lintas tenant |

Semua RPC absensi harus memperoleh tenant dari sesi/kelas yang diotorisasi, lalu memeriksa membership dan permission tenant. Roster guru tetap mengikuti `teacher_user_links` dan wali kelas pada tenant yang sama. Aturan absensi saat ini (draft, submit, koreksi, lock/unlock, rekap bulanan, status terlambat terpisah) harus tetap dipertahankan.

### 2.6 PPDB/SPMB

| Tabel/objek | Perlakuan multi-tenant |
|---|---|
| `admissions_settings` | Satu konfigurasi per tenant; tidak lagi singleton global |
| `admission_applications` | Tenant-scoped; nomor pendaftaran unik per tenant/periode |
| `admission_documents` | Tenant-scoped dan terkait aplikasi pada tenant yang sama |
| `admission_status_events` | Tenant-scoped; history hanya milik aplikasi tenant |
| `admission_rate_limit_buckets` | Tambahkan tenant/scope; cegah counter antar sekolah saling mengganggu |
| `admission_document_upload_authorizations` | Tenant-scoped; path capability terikat ke aplikasi dan tenant |
| `admission_application_number_seq` | Sequence global saat ini; ganti generator nomor per tenant/periode atau tambahkan tenant-safe allocator |

RPC publik untuk submit, tracking, otorisasi upload, dan finalisasi dokumen harus mengikat nomor pendaftaran + token ke tenant yang telah di-resolve. Tidak boleh ada RPC yang menerima `tenant_id` bebas lalu mengembalikan data aplikasi tenant lain. Tracking tetap hanya mengembalikan data minimal; dokumen tetap privat.

### 2.7 Storage

Bucket yang ada: `media` (publik), `public-docs` (publik), dan `admission-docs` (privat). Path media saat ini dimulai dengan nama modul (mis. `teachers/...`, `galleries/...`), sedangkan dokumen PPDB memakai path aplikasi/UUID.

Rancangan path baru:

- `media/{tenant_uuid}/{module}/{random_file}`
- `public-docs/{tenant_uuid}/{module}/{random_file}`
- `admission-docs/{tenant_uuid}/{application_uuid}/{random_file}`

Policy Storage harus memeriksa tenant dari segmen path **dan** membership/permission tenant. Jangan mengandalkan pemeriksaan folder modul saja. Dokumen PPDB harus tetap privat dan signed URL hanya dibuat setelah verifikasi tenant + permission. Public media boleh dibaca melalui URL publik hanya jika memang ditautkan pada konten terbit; listing, upload, update, dan delete tetap tenant-scoped.

Migrasi objek Storage perlu inventaris objek dan referensi path lebih dulu. Salin objek ke prefix tenant, verifikasi hasil, perbarui semua kolom path/URL, lalu hapus objek lama hanya setelah validasi. Pertahankan compatibility untuk URL lama selama masa transisi. Backup PostgreSQL tidak berisi byte objek Storage; backup objek harus menjadi langkah terpisah.

## 3. Peta dampak kode aplikasi

Audit source pada commit basis menemukan beberapa titik global yang harus menjadi tenant-aware:

| Area | File/titik yang teridentifikasi | Perubahan yang diperlukan |
|---|---|---|
| RBAC/session | `src/lib/rbac/access.ts`, `src/lib/auth/session.ts`, RPC `my_access()` | Session memuat tenant aktif yang tervalidasi; role/permission dihitung dalam tenant tersebut |
| Identitas sekolah | `src/features/school/queries.ts`, `profile-queries.ts`, `actions.ts`, `profile-actions.ts`, `legal-actions.ts` | Query dan update menerima tenant context; hilangkan singleton `id=true` |
| Tema | `src/features/settings/theme-queries.ts`, `theme-actions.ts` | `site_settings` menggunakan key + tenant |
| CMS publik | `src/features/content/public-queries.ts` dan halaman publik berita, agenda, galeri, prestasi, fasilitas, guru, jurusan, pengumuman | Setiap query harus menerima tenant resolved; slug tidak global |
| CMS actions | `src/features/content/*-actions.ts` | Tenant ID diambil dari trusted server context; upload dan DB write konsisten pada tenant yang sama |
| Siswa/kelas | `src/features/students/*`, halaman `src/app/admin/siswa` dan `kelas` | Semua list/detail/action/RPC dan FK memvalidasi tenant |
| Portal siswa/guru | `src/features/auth/*`, `src/features/students/portal-actions.ts`, `src/app/auth/callback/route.ts` | Undangan/claim/approval harus tenant-bound; callback tidak boleh memilih tenant dari parameter tidak tepercaya |
| Absensi | `src/features/attendance/*`, halaman `src/app/admin/absensi`, `src/app/ruang-guru`, `src/app/portal` | Tenant diturunkan dari kelas/sesi/akun; rekap/export tidak lintas tenant |
| PPDB | `src/features/admissions/actions.ts`, `src/app/(public)/ppdb/*`, `src/app/admin/ppdb` | Submit/tracking/upload/admin review dibatasi pada tenant domain/slug |
| Activity log | `src/lib/activity/log.ts`, RPC `log_activity()` | Log harus menyertakan tenant aktif yang diverifikasi; platform logs terpisah |
| Storage URL | `src/lib/storage/buckets.ts`, `media-url.ts`, `urls.ts`, semua uploader | Path helper selalu membangun prefix tenant; jangan menerima path lintas tenant |
| Dashboard | `src/app/admin/page.tsx` dan query metrik | Semua count berdasarkan tenant aktif dan permission tenant |

Temuan penting:
- `getPublicNews()` dan query publik serupa saat ini tidak menerima tenant argument.
- `getSchoolSettings()` dan `getSchoolProfile()` memakai `maybeSingle()` tanpa tenant.
- Update identitas sekolah menggunakan `.eq("id", true)`.
- `my_access()` mengembalikan role/permission global saat ini.
- `site_settings.key`, slug CMS, NIS/NISN, tahun ajaran, dan nomor PPDB mengandung constraint unik yang harus dievaluasi ulang menjadi tenant-aware.
- `src/lib/storage/buckets.ts` mengatur bucket, tetapi prefix tenant belum menjadi kontrak path.
- `tests/database/bootstrap.sql` dan `tests/database/run.sql` menjalankan fixture PostgreSQL terisolasi dan mock permission melalui `test.permissions`; itu berguna untuk domain regression, tetapi bukan bukti penuh RLS Supabase hosted atau isolasi dua tenant.
- Jalur resolver tenant berbasis host/slug belum ditemukan sebagai fondasi yang konsisten pada source yang diperiksa. Implementasi harus dirancang bersama routing Next.js; jangan menambahkan resolver terpisah tanpa mengaudit seluruh route group dan cache.

## 4. Model tenant yang disarankan

Tabel fondasi baru (nama final dapat disesuaikan saat migration design):

1. `tenants`: `id`, `name`, `slug`, `status` (pending/active/suspended), timestamps.
2. `tenant_domains`: `id`, `tenant_id`, normalized hostname, verification state, primary flag, timestamps; unique hostname.
3. `tenant_memberships`: `id`, `tenant_id`, `user_id`, status, joined_at; unique `(tenant_id, user_id)`.
4. `tenant_invitations`: hash token, tenant, normalized email, intended role, expiry, claimed/revoked metadata; never store raw token.
5. `platform_roles` / `platform_user_roles` (atau struktur terpisah setara): akses operator platform yang tidak disamakan dengan role sekolah.

Untuk tabel tenant-owned, tambahkan `tenant_id uuid not null` setelah backfill. Terapkan:
- index `(tenant_id, ...)` pada semua kolom pencarian dan foreign key yang sering dipakai;
- unique constraint tenant-scoped;
- composite FK, misalnya child `(tenant_id, parent_id)` mereferensikan parent `(tenant_id, id)`;
- tenant-scoped RBAC: role unik `(tenant_id, slug)`, role_permissions untuk role tenant, user_roles minimal `(tenant_id, user_id, role_id)`;
- membership aktif sebagai prasyarat akses tenant;
- RLS default-deny untuk semua tabel tenant-owned.

Global yang tetap global: `auth.users`, `public.users`, katalog `permissions`, dan data platform yang memang bukan milik satu sekolah. Jangan membuat `tenant_id` palsu pada data identitas Auth global.

## 5. Pola otorisasi database

Rancangan helper (kontrak konseptual, belum SQL final):

- `current_tenant_id()`: mengembalikan tenant aktif dari konteks sesi yang telah divalidasi terhadap membership aktif; bukan sekadar membaca claim yang bisa dimanipulasi.
- `is_tenant_member(target_tenant)`: true hanya untuk user terautentikasi dengan membership aktif.
- `has_tenant_permission(target_tenant, permission_code)`: memeriksa permission role user pada tenant tersebut.
- `is_platform_operator()`: memeriksa role platform terpisah; tidak otomatis melewati seluruh RLS tenant.

Tenant context dapat dipilih dari URL/hostname oleh server, tetapi database tetap memvalidasi bahwa user adalah anggota tenant tersebut. Untuk operasi publik, resolver hostname/slug menentukan tenant yang boleh dibaca; RLS publik hanya membuka row terbit untuk tenant yang sama. Jangan mengandalkan header bebas yang dapat dikirim client tanpa validasi server dan database.

Setiap RPC SECURITY DEFINER yang saat ini membaca/mengubah banyak tabel harus ditinjau satu per satu: `my_access`, seluruh RPC portal, absensi, kenaikan/kelulusan/perpindahan siswa, PPDB submit/tracking/upload, activity logging, serta helper Storage. RPC harus menerima atau memperoleh tenant context yang tidak dapat dipalsukan dan memeriksa seluruh relasi berada pada tenant itu.

## 6. Alur onboarding sekolah dan password

Alur pelanggan yang disarankan:

1. Operator platform membuat tenant dengan status `pending` dan slug unik.
2. Sistem mengirim undangan owner ke email sekolah (token acak, yang disimpan hanya hash).
3. Calon owner membuka undangan dan menyelesaikan verifikasi email melalui Supabase Auth.
4. Owner sendiri menetapkan password di halaman Supabase Auth/website; developer/operator tidak pernah meminta, melihat, menyimpan, atau mengirim password.
5. Claim RPC mengikat user Auth ke membership tenant dan role `school_owner` hanya jika token, email terverifikasi, masa berlaku, status tenant, dan state akun valid.
6. Owner melengkapi identitas sekolah dan mengundang admin/editor/operator/guru melalui sistem.
7. Tenant diaktifkan setelah setup minimum selesai.

Jangan membuat endpoint signup publik yang langsung memberikan role owner. Satu email global boleh memiliki keanggotaan di banyak sekolah; proses berpindah sekolah menggunakan pemilih tenant dan membership yang sah.

## 7. Urutan migrasi aman (expand-and-contract)

### Tahap 0 — Pra-migrasi dan inventaris produksi
- [ ] Dapatkan migration history remote dan cocokkan satu per satu dengan file repository.
- [ ] Verifikasi backup PostgreSQL terbaru, checksum, dan uji restore ke database terpisah.
- [ ] Inventaris jumlah row, constraints, indexes, triggers, policies, functions, grants, Storage objects, dan referensi path aktual.
- [ ] Pastikan migration PPDB/attendance yang pernah diterapkan tidak diasumsikan hanya dari status GitHub.
- [ ] Buat daftar tenant pertama dan pemetaan data sekolah saat ini ke tenant tersebut.
- [ ] Inventaris objek Storage terpisah; dump PostgreSQL bukan backup byte file.

### Tahap 1 — Fondasi tenant tanpa memutus aplikasi lama
- [ ] Tambahkan `tenants`, `tenant_domains`, `tenant_memberships`, `tenant_invitations`, serta role platform.
- [ ] Seed satu tenant awal untuk seluruh data sekolah yang sudah ada.
- [ ] Tambahkan `tenant_id` nullable ke tabel tenant-owned.
- [ ] Tambahkan index dan constraint tenant-aware secara bertahap.
- [ ] Jangan hapus singleton/constraint lama sampai backfill dan seluruh query baru terbukti bekerja.

### Tahap 2 — Backfill dan integritas relasi
- [ ] Backfill semua row existing ke tenant awal dengan batch yang dapat diulang.
- [ ] Verifikasi tidak ada row tenant-owned yang NULL atau salah tenant.
- [ ] Tambahkan composite FK dan unique per tenant.
- [ ] Ubah singleton `school_settings`, `school_profiles`, `admissions_settings` menjadi satu row per tenant.
- [ ] Ganti sequence nomor PPDB dengan allocator tenant/periode yang aman dari race condition.
- [ ] Setelah semua terverifikasi, enforce `tenant_id NOT NULL`.

### Tahap 3 — RBAC dan RLS tenant
- [ ] Tambahkan membership dan role tenant-scoped tanpa mengubah katalog permission global.
- [ ] Backfill user_roles yang ada ke tenant awal.
- [ ] Buat helper tenant-aware dan migrasikan policy per tabel.
- [ ] Audit ulang RPC SECURITY DEFINER khusus untuk tenant boundary (bukan mengulang audit umum sebelumnya).
- [ ] Pertahankan operator platform terpisah dan least-privilege.
- [ ] Jangan drop policy lama sebelum policy baru dan jalur aplikasi baru diuji.

### Tahap 4 — Tenant resolver dan aplikasi
- [ ] Tentukan kontrak route slug/hostname dan tenant context server-side.
- [ ] Update semua query publik, admin, dashboard, action, route handler, callback Auth, RPC, dan cache.
- [ ] Pastikan cache key mencakup tenant; jangan cache output publik lintas tenant.
- [ ] Ubah seluruh unique slug dan pencarian berdasarkan NIS/nomor pendaftaran menjadi tenant-scoped.
- [ ] Uji direct URL/IDOR dengan ID tenant lain.

### Tahap 5 — Storage
- [ ] Migrasikan path object ke prefix tenant.
- [ ] Update upload, replace, cleanup, public URL, signed URL, dan delete.
- [ ] Uji akses folder tenant A oleh akun tenant B (read/list/insert/update/delete).
- [ ] Pertahankan bucket PPDB privat dan signed URL pendek.
- [ ] Hapus path legacy hanya setelah semua referensi tervalidasi dan backup objek tersedia.

### Tahap 6 — Onboarding owner dan billing-ready lifecycle
- [ ] Undangan owner dan claim satu kali, email-bound, expiry, revoke.
- [ ] Owner membuat password sendiri melalui Supabase Auth.
- [ ] Suspend/activate tenant tanpa menghapus data sekolah.
- [ ] Tambahkan batas paket/kuota hanya setelah model bisnis dan biaya aktual dihitung; jangan menambahkan billing provider berbayar pada tahap fondasi.
- [ ] Sediakan ekspor data tenant dan prosedur penghapusan sesuai kebijakan retensi.

### Tahap 7 — Verifikasi regresi dua tenant
- [ ] Seed Tenant A dan Tenant B, user berbeda dan user yang menjadi anggota keduanya.
- [ ] Uji select/insert/update/delete, join, FK, unique, RPC, exports, dashboard, portal, undangan, public routes, cache, dan Storage.
- [ ] Buktikan tenant A tidak dapat mengakses data tenant B, termasuk dengan menebak UUID, mengganti slug, memanggil RPC langsung, atau mengganti object path.
- [ ] Regression semua modul lama: CMS, legal/accreditation, guru, siswa, kelas, enrollment/history, portal, absensi, PPDB, dokumen, logs.
- [ ] Browser QA mobile Chrome; jangan menganggap CI menggantikan QA browser.
- [ ] Cutover hanya setelah rollback plan, backup restore, dan approval eksplisit.

## 8. Test plan minimum untuk membuktikan isolasi tenant

Gunakan dua tenant dengan dataset yang sengaja memiliki slug/NIS/nomor mirip agar tes menemukan kebocoran akibat constraint global. Minimal:

- User A hanya anggota Tenant A: semua row Tenant B harus tidak terlihat dan semua mutasi ditolak.
- User B hanya anggota Tenant B: kebalikannya.
- User AB anggota dua tenant: data Tenant A hanya terlihat saat context A; pindah ke B tidak boleh mencampur cache/session.
- Editor Tenant A tidak boleh memperoleh hak admin Tenant B walaupun role slug sama.
- Platform operator tidak boleh membaca PII/dokumen tenant tanpa grant dukungan yang eksplisit dan tercatat.
- Semua composite FK menolak relasi child Tenant A ke parent Tenant B.
- RPC dengan UUID valid milik Tenant B harus ditolak saat context A.
- Undangan owner/guru/siswa tidak dapat diklaim dengan email, tenant, atau token yang berbeda.
- Public page hanya menampilkan konten terbit milik slug/hostname yang diminta.
- Storage cross-tenant read/list/write/delete dan signed URL harus ditolak.
- Cache/CDN tidak boleh menyajikan halaman Tenant A pada URL Tenant B.
- Sequence/allocator nomor PPDB tidak boleh bentrok dan tracking token tidak boleh lintas tenant.

Database test runner saat ini memakai fixture PostgreSQL dan mock permission. Perlu suite isolasi multi-tenant yang menjalankan migrasi aktual, menggunakan role anon/authenticated, JWT claims, RLS, Storage policy, dan RPC nyata. Bila memungkinkan jalankan pula pada Supabase local stack; jangan menyatakan lolos hanya berdasarkan mock permission.

## 9. Risiko, keputusan yang masih terbuka, dan batas bukti

1. **Status production sudah diperiksa read-only pada 2026-12-01 melalui koneksi Supabase.** Terdapat 38 tabel public, seluruhnya RLS-enabled tetapi tidak ada yang FORCE RLS; belum ada tenant_id/school_id. Migration history remote berisi 48 versi yang cocok dengan inventaris repository. Hitungan row dan Storage dicatat pada bagian 13. Pemeriksaan ini tidak membuktikan backup dapat dipulihkan.
2. **Backup restore belum dibuktikan pada sesi ini.** Catatan backup yang pernah dibuat bukan bukti bahwa restore sudah diuji.
3. **Model akun lintas sekolah perlu diputuskan.** Apakah satu akun guru/siswa dapat terhubung ke beberapa tenant? Rancangan ini menyarankan ya untuk user global, tetapi membership dan link harus unik per tenant.
4. **Kepemilikan data PPDB:** pengajuan milik tenant berdasarkan host/slug tempat formulir dibuka; bukan berdasarkan pilihan program atau input tersembunyi.
5. **Operator platform:** tentukan prosedur support/break-glass dengan persetujuan, durasi, audit trail, dan akses minimum; jangan jadikan superadmin global sebagai jalan pintas.
6. **Domain dan routing:** slug adalah pilihan tahap awal yang hemat biaya. Custom domain menunggu kebutuhan pelanggan dan kemampuan platform.
7. **Paket/kuota dan retensi:** belum ditentukan; jangan menanam asumsi harga/limit dalam skema awal.
8. **Tidak ada perubahan database atau deployment dalam tahap analisis ini.**

## 10. Kriteria siap mulai implementasi

Implementasi migration tenant pertama baru boleh dimulai setelah:
- inventaris production dan status migrasi remote selesai;
- backup database dapat dipulihkan pada lingkungan terpisah dan objek Storage dicadangkan;
- seluruh tabel, FK, unique constraints, trigger, RPC, policies, dan path Storage memiliki mapping tenant;
- desain tenant context dan role platform disepakati;
- strategi rollback dan pengujian dua tenant tersedia.

**Langkah teknis berikutnya:** lengkapi inventory produksi (migration history, jumlah row, relasi dan objek Storage), kemudian buat migration fondasi tenant yang hanya menambah struktur dan melakukan seed tenant awal—tanpa mengubah policy lama atau memutus aplikasi berjalan.


## 11. Pemeriksaan source lebih rinci setelah PR #60

Pemeriksaan lanjutan dilakukan pada `main` setelah PR #60 di-merge, commit `5942f5469beab7db9454efaa597a9aefaf089acc`. Tree repository memuat 48 file migration SQL. Pemeriksaan ini tetap statis dan tidak mengakses Supabase production.

### 11.1 Daftar tabel yang ditemukan dalam migration repository

**Platform dan RBAC:** `users`, `roles`, `permissions`, `role_permissions`, `user_roles`, `activity_logs`.

**Konfigurasi sekolah:** `school_settings`, `school_profiles`, `site_settings`.

**CMS:** `departments`, `teachers`, `news_categories`, `news`, `announcements`, `galleries`, `gallery_images`, `achievements`, `events`, `facilities`.

**Siswa dan akademik:** `students`, `student_status_history`, `academic_years`, `class_groups`, `student_class_enrollments`, `student_class_history`.

**Akun portal:** `student_portal_accounts`, `student_portal_registration_requests`, `student_portal_invitations`, `teacher_user_links`, `teacher_account_invitations`.

**Absensi:** `attendance_sessions`, `attendance_entries`, `attendance_entry_history`.

**PPDB:** `admissions_settings`, `admission_applications`, `admission_documents`, `admission_status_events`, `admission_rate_limit_buckets`, `admission_document_upload_authorizations`.

Daftar di atas adalah tabel yang teridentifikasi melalui deklarasi migration repository; sebelum implementasi, tetap cocokkan dengan catalog database remote untuk menemukan tabel tambahan, objek lama, atau migration yang tidak sinkron.

### 11.2 Temuan konkret pada batas aplikasi

1. **Belum ada tenant resolver aktif.** Source tree memiliki `src/proxy.ts.off`, bukan `src/proxy.ts`; file tersebut tidak aktif sebagai Next.js proxy. Tidak ditemukan route tenant slug khusus pada daftar route saat ini. Artinya tenant resolver belum dapat dianggap sudah ada atau berjalan.
2. **Seluruh route publik saat ini bersifat global.** Halaman seperti `/berita`, `/agenda`, `/guru`, `/jurusan`, `/galeri`, `/fasilitas`, `/prestasi`, `/pengumuman`, profil, dan PPDB harus menerima tenant hasil resolusi sebelum query.
3. **Query publik menggunakan React `cache()` tanpa argumen tenant.** Contoh `getPublicNews()`, `getPublicTeachers()`, `getPublicDepartments()`, `getSchoolSettings()`, `getSchoolProfile()`, dan `getTheme()` tidak memiliki parameter tenant. Saat multi-tenant diterapkan, tenant harus menjadi argumen eksplisit cache/query atau cache lintas tenant dapat menghasilkan data yang salah.
4. **Identitas sekolah memakai `maybeSingle()` tanpa filter tenant.** `src/features/school/queries.ts` dan `profile-queries.ts` menganggap hanya ada satu row. Action identitas/profil yang telah dipetakan juga memakai singleton `id=true`.
5. **Tema global berdasarkan key.** `getTheme()` membaca `site_settings` dengan `key = theme.colors` dan `is_public = true`; tenant perlu menjadi bagian dari scope key.
6. **Sesi admin mengambil `my_access()` tanpa tenant.** `getSession()` menyimpan satu objek access yang berisi `is_super_admin`, `roles`, dan `permissions`. Kontrak ini harus berubah agar tenant aktif dan membership tervalidasi ikut menentukan permission.
7. **Semua server action/RPC perlu tenant binding.** Contoh nyata: attendance mengirim `class_group_id` ke RPC, portal siswa mengirim student/request ID, dan PPDB submit/tracking mengirim nomor/token. ID valid saja tidak cukup; RPC harus mengikat target ke tenant context yang benar.
8. **Public layout dan admin layout belum memilih tenant.** `src/app/(public)/layout.tsx` hanya merender header/footer; `src/app/admin/layout.tsx` memanggil `requireAdmin()` tanpa tenant argument.
9. **Supabase public client memakai anon key tanpa cookie.** Public data tetap harus dibatasi oleh resolver server dan policy publik tenant-scoped; jangan mengandalkan client tersebut untuk menentukan tenant dari data global.
10. **Tenant harus menjadi bagian cache dan invalidation.** `revalidatePath()` untuk rute global sekarang belum membedakan tenant. Jika memakai slug route, path dan tag revalidation harus spesifik tenant.

### 11.3 Area source yang masuk gelombang perubahan

- **Resolver dan routing:** `src/app/(public)/layout.tsx`, seluruh route `src/app/(public)/*`, `src/app/admin/layout.tsx`, `src/app/auth/callback/route.ts`, dan konfigurasi route/host. Putuskan kontrak URL slug sebelum mengubah halaman.
- **Sesi dan RBAC:** `src/lib/auth/session.ts`, `src/lib/rbac/access.ts`, `my_access()`, admin shell/nav, serta semua `requirePermission`.
- **Query publik:** `src/features/content/public-queries.ts`, `src/features/school/queries.ts`, `profile-queries.ts`, `settings/theme-queries.ts`, pencarian publik, dashboard counts.
- **Mutasi CMS dan identitas:** semua `src/features/content/*-actions.ts`, `src/features/school/*-actions.ts`, `src/features/settings/theme-actions.ts`.
- **Domain akademik:** `src/features/students/*-actions.ts`, `src/features/attendance/*`, admin/guru/portal pages dan export API.
- **PPDB:** `src/features/admissions/actions.ts`, halaman publik submit/tracking, admin PPDB, RPC upload/finalize, rate-limit.
- **Storage dan audit:** `src/lib/storage/*`, uploader tiap modul, `src/lib/activity/log.ts`, dan seluruh RPC/Storage policy yang memakai object path.

### 11.4 Catatan penting untuk desain migration

- Jangan menambahkan tenant ID pada `auth.users` atau `public.users`; identitas tetap global.
- Tabel link akun guru/siswa perlu constraint per tenant agar user global dapat memiliki relasi pada sekolah berbeda bila aturan produk mengizinkan.
- `admission_rate_limit_buckets` perlu strategi scope tenant + IP/identifier; tetap pertahankan digest identifier dan aturan privasi saat ini.
- Nomor aplikasi PPDB perlu generator tenant/periode yang aman terhadap concurrent request. Jangan sekadar menambahkan tenant_id pada tabel lalu mempertahankan sequence global tanpa definisi nomor yang disepakati.
- Query public yang memakai `cache()` harus menerima tenant key eksplisit; jangan menyelesaikan tenant dari global mutable state.
- `src/proxy.ts.off` jangan sekadar diganti nama sebagai solusi tenant. Desain resolver harus sesuai routing Next.js yang benar dan tetap memvalidasi membership di database.

## 12. Preflight production read-only

Ditambahkan skrip `supabase/diagnostics/tenant-migration-preflight-readonly.sql`. Skrip hanya menjalankan SELECT untuk mengumpulkan:
- keberadaan tabel migration history remote;
- tabel/kolom public, perkiraan jumlah row, dan status RLS;
- foreign key, primary/unique constraints, unique indexes;
- policies, triggers, dan daftar routine public (signature + SECURITY DEFINER/config);
- bucket Storage dan agregat jumlah objek berdasarkan bucket/segmen folder pertama;
- statistik tabel.

Skrip sengaja tidak menampilkan isi data siswa/pendaftar, email, token, nama file Storage, secret, atau password. Nilai `n_live_tup` merupakan estimasi statistik, bukan hitungan row pasti. Query migration history diberi instruksi terpisah dan hanya dijalankan bila relasinya tersedia.

**Cara menjalankan dari Android Chrome:** buka Supabase Dashboard proyek yang saat ini dipakai → SQL Editor → New query → buka file skrip di GitHub → salin seluruh SQL → tempel dan Run. Simpan/export hasil tiap result set untuk dianalisis. Bila Dashboard menolak query karena izin, catat pesan error; jangan membagikan service_role key atau kredensial database di chat. Jangan jalankan perintah selain skrip SELECT ini.

**Penting:** skrip manual tersebut tidak lagi menjadi prasyarat karena metadata produksi telah dibaca langsung melalui konektor Supabase pada 2026-12-01. Hasil dan batas buktinya dirangkum pada bagian 13. Jangan melakukan DDL, db push, migration repair, atau perubahan Storage pada tahap preflight.


## 13. Hasil pemeriksaan Supabase production (read-only, 2026-12-01)

Pemeriksaan dilakukan pada project Supabase `Web-Sekolah` (ref `nofznzznzjsvnkrmzpwx`) menggunakan operasi katalog dan agregasi SELECT. Tidak ada isi data pribadi yang diambil dan tidak ada perubahan database/Storage.

### 13.1 Rekonsiliasi migration history

- Project berstatus `ACTIVE_HEALTHY`, PostgreSQL `17.12.0`.
- Remote migration history berisi **48 versi**, dari `20261123091127_foundation_rbac` sampai `20261130120000_school_legal_accreditation`.
- Daftar versi dan nama migrasi yang dikembalikan Supabase cocok dengan daftar 48 migration SQL yang diperiksa di repository. Ini mengonfirmasi catatan migration history, bukan membuktikan setiap objek manual di luar migration history tidak ada.

### 13.2 Tabel dan RLS

- Ditemukan **38 base tables** pada schema `public`.
- Seluruh 38 tabel memiliki RLS enabled.
- Tidak satu pun dari 38 tabel memiliki FORCE ROW LEVEL SECURITY.
- Tidak ada tabel dengan kolom bernama `tenant_id` atau `school_id`.
- Artinya database belum memiliki key tenant eksplisit. RLS yang aktif saat ini mengatur izin global berbasis permission, bukan isolasi antar sekolah.

### 13.3 Hitungan row aktual (COUNT(*), bukan estimasi)

Hitungan dilakukan pada tabel yang relevan dan hanya mengembalikan angka agregat:

| Tabel | Row |
|---|---:|
| users | 3 |
| roles | 7 |
| user_roles | 3 |
| school_settings | 1 |
| school_profiles | 1 |
| admissions_settings | 1 |
| departments | 1 |
| teachers | 1 |
| students | 7 |
| academic_years | 1 |
| class_groups | 2 |
| news | 0 |
| announcements | 0 |
| achievements | 1 |
| events | 1 |
| facilities | 1 |
| admission_applications | 7 |
| attendance_sessions | 1 |
| attendance_entries | 2 |
| storage.objects (metadata) | 23 |

Jumlah di atas adalah snapshot saat query dilakukan; angka dapat berubah ketika aplikasi digunakan. Tidak ada nama, email, NIS, nomor pendaftaran, token, atau isi dokumen yang diambil.

### 13.4 Konfigurasi Storage

Terdapat tiga bucket:
- `media`: public, batas 3 MiB, MIME JPEG/PNG/WebP/AVIF.
- `public-docs`: public, batas 10 MiB, PDF.
- `admission-docs`: private, batas 2 MiB, PDF/JPEG/PNG/WebP.

Terdapat 23 metadata object pada `storage.objects`. Path objek belum dianggap tenant-scoped hanya karena bucket private/public; Storage policy dan seluruh jalur signed URL tetap harus ditinjau per tenant. Bucket dan object tidak dipindah atau diubah.

### 13.5 Relasi dan constraints yang mempengaruhi tenant

Foreign key saat ini memakai ID parent tunggal, misalnya:
- `admission_applications.department_id -> departments.id`;
- `class_groups.academic_year_id -> academic_years.id`, `department_id -> departments.id`, `homeroom_teacher_id -> teachers.id`;
- `attendance_sessions.class_group_id -> class_groups.id`, `academic_year_id -> academic_years.id`;
- `attendance_entries.session_id -> attendance_sessions.id`, `student_id -> students.id`, `enrollment_id -> student_class_enrollments.id`;
- portal student/teacher links dan invitations ke siswa/guru dan user global.

Saat tenant key ditambahkan, foreign key child→parent yang menyentuh data tenant harus dipertimbangkan sebagai composite FK `(tenant_id, parent_id)` menuju `(tenant_id, id)`. Ini mencegah record Tenant A menunjuk parent Tenant B meskipun UUID diketahui. Foreign key ke identitas global `users` tetap global.

Constraint unik global yang terdeteksi antara lain `academic_years.name`, `achievements.slug`, `admission_applications.application_number`, dan `admission_documents.object_path`. Sebagian harus berubah menjadi unik dalam lingkup tenant setelah aturan nomor/slug disepakati; jangan mengubah constraint global tanpa backfill dan collision check.

### 13.6 Fungsi privileged

Katalog menemukan sejumlah fungsi `SECURITY DEFINER` di schema `public`; beberapa signature mengizinkan EXECUTE oleh `anon` dan/atau `authenticated`. Contoh jalur sensitif yang harus ditinjau: `submit_admission_application`, `track_admission_application`, `validate_teacher_account_invitation`, `submit_student_portal_registration`, `my_access`, `my_student_portal_profile`, fungsi absensi, dan transisi lifecycle siswa.

EXECUTE privilege saja bukan bukti eksploitasi; beberapa fungsi memang endpoint publik yang sengaja dibuat. Namun, setiap function body harus mengikat operasi ke tenant yang berasal dari resolver/host atau membership tervalidasi, bukan menerima tenant ID/UUID target dari klien sebagai otoritas. Untuk fungsi privileged, evaluasi pemindahan ke schema non-exposed, hak EXECUTE minimum, `auth.uid()` check bila relevan, search_path kosong/aman, serta validasi tenant di setiap query internal. Jangan mengubah semua function sekaligus secara mekanis.

### 13.7 Rencana migrasi berbasis bukti

**Gelombang 0 — safety gate**
1. Buat backup PostgreSQL baru dan backup terpisah untuk 23 objek Storage; simpan di perangkat/penyimpanan privat.
2. Uji restore backup database pada database terpisah. Belum ada bukti restore berhasil pada pemeriksaan ini.
3. Simpan snapshot migration history, constraint, policy, trigger, function signatures, dan row counts sebagai baseline.

**Gelombang 1 — tenant foundation additive**
1. Buat tabel `tenants` dan `tenant_memberships`; identitas Auth dan `public.users` tetap global.
2. Tambahkan satu tenant awal untuk sekolah yang sekarang dan pertahankan user/role existing melalui mapping membership.
3. Tentukan slug unik dan strategi resolusi host/slug. Jangan mengaktifkan tenant routing sebelum kontrak URL dan resolver diuji.
4. Seed membership admin existing ke tenant pertama tanpa mengubah password, email Auth, atau sesi secara langsung.

**Gelombang 2 — nullable tenant key + backfill**
1. Tambahkan `tenant_id` nullable ke tabel milik sekolah (CMS, konfigurasi, akademik, siswa, portal, absensi, PPDB, logs, rate limit, invitations, dan dokumen).
2. Backfill semua row existing ke tenant pertama. Tabel `users`/identitas Auth tidak mendapat tenant_id.
3. Untuk `school_settings`, `school_profiles`, `admissions_settings`, dan `site_settings`, ganti asumsi singleton menjadi unique per tenant secara bertahap.
4. Tambahkan index dan unique pair `(tenant_id,id)` pada parent yang dibutuhkan composite FK. Tambahkan composite FK secara NOT VALID lalu validasi setelah pemeriksaan orphan/cross-tenant.

**Gelombang 3 — tenant RBAC dan database enforcement**
1. Pindahkan role assignment ke `tenant_memberships` atau tabel tenant-scoped yang ekuivalen; definisi permission dapat tetap menjadi katalog global.
2. Revisi helper `has_permission`/fungsi akses agar mengecek user + tenant aktif + membership aktif, bukan global user role.
3. Terapkan RLS tenant-scoped untuk anon public read dan authenticated operations; uji USING dan WITH CHECK, serta jalur bypass SECURITY DEFINER.
4. Ubah RPC absensi, siswa/portal, PPDB, upload authorization, tracking, invitation claim, dan log agar parent ID/token selalu dicocokkan dalam tenant yang benar.

**Gelombang 4 — aplikasi, cache, dan Storage**
1. Implementasikan resolver tenant dari slug/host dan membership server-side; tenant dari URL adalah selector, bukan bukti hak akses.
2. Jadikan tenant key argumen eksplisit React `cache()`, query, invalidation tag/path, dashboard count, dan export.
3. Terapkan prefix Storage `<tenant_id>/...` untuk objek baru; buat aturan transisi untuk 23 objek lama dan verifikasi signed URL. Jangan mengubah objek lama sebelum pemetaan path selesai.
4. Cutover per modul setelah test dua tenant; pertahankan compatibility layer sampai semua server action dan route lama sudah tenant-aware.

**Rollback:** selama fase additive, rollback berarti menghentikan fitur tenant dan mempertahankan kolom nullable/backfill tanpa drop. Setelah policy/cutover, rollback perlu migration forward yang mengembalikan resolver/policy kompatibel; jangan menghapus tenant key atau membership jika sudah ada tenant kedua. Pemulihan backup adalah opsi terakhir dan harus diuji terpisah.

### 13.8 Hal yang belum diverifikasi

- Restore test backup database dan pemulihan objek Storage.
- Isi detail seluruh function body, seluruh Storage policies, trigger dan unique index dalam review implementasi per modul.
- Verifikasi dua tenant nyata memakai anon/authenticated role dan Supabase Storage.
- Data Auth global dan daftar user sengaja tidak diekspor; pemetaan membership harus dibuat melalui query agregat/ID internal yang dibatasi.
- Tidak ada DDL, migration, policy, bucket, object, secret, Auth user, atau deployment yang diubah pada sesi ini.
