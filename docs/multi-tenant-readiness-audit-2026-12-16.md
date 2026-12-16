# Audit kesiapan multi-sekolah (shared Supabase)

Tanggal: 2026-12-16  
Status: audit source repository; belum ada perubahan aplikasi atau database production.

## Keputusan produk

Gunakan satu aplikasi Web Sekolah dan satu Supabase project bersama untuk banyak sekolah. Setiap sekolah adalah tenant dengan batas data yang ditegakkan di database (RLS, constraint, foreign key, dan fungsi/RPC), bukan hanya filter di UI.

## Ringkasan temuan

Repository saat ini masih merupakan aplikasi **single-school**. Belum aman menerima sekolah kedua pada Supabase yang sama.

Temuan source yang terkonfirmasi:

1. Migration 20261123133817_school_identity.sql membuat school_settings dan school_profiles sebagai singleton dengan primary key boolean (id = true). Kedua tabel di-seed satu baris global. Query getSchoolSettings() memanggil maybeSingle() tanpa konteks sekolah.
2. site_settings memakai key sebagai primary key global; belum ada tenant scope.
3. Fondasi RBAC (20261123091127_foundation_rbac.sql) memakai users global dan user_roles dengan primary key (user_id, role_id). roles.slug unik global. Fungsi is_super_admin() dan has_permission(text) menghitung akses global, bukan keanggotaan sekolah aktif.
4. src/lib/auth/session.ts mengambil akses melalui RPC my_access() dan menyimpan daftar role/permission tanpa tenant aktif.
5. src/lib/storage/buckets.ts mendefinisikan bucket global media, public-docs, dan admission-docs. Migration Storage memakai folder resource seperti school, teachers, news, dan admission-docs; belum ada prefix tenant yang menjadi bagian dari otorisasi.
6. Callback Auth dan alur undangan siswa/guru memanggil RPC claim tanpa tenant context eksplisit yang berasal dari resolver domain/slug.
7. Audit ACL terdahulu mencatat 39 tabel public dan semuanya RLS-enabled pada saat audit 2026-12-05. Ini bukan bukti isolasi tenant: policy RLS yang ada dibuat untuk satu sekolah dan belum membatasi baris menurut tenant.
8. Repository memiliki supabase/diagnostics/tenant-migration-preflight-readonly.sql untuk inventaris production secara read-only. Hasil query preflight terbaru belum disertakan dalam audit ini; jangan mengasumsikan katalog production sama persis dengan migration source.

## Risiko utama

- Data sekolah dapat tercampur karena banyak tabel belum memiliki tenant_id atau relasi tenant.
- Peran dan permission saat ini global; user yang punya role dapat memperoleh hak pada seluruh instalasi jika hanya menambahkan tenant filter di UI.
- Tabel identitas/config sekolah singleton tidak dapat menyimpan banyak sekolah.
- Unique constraint global (misalnya email/slug/kode tertentu) perlu ditinjau apakah harus menjadi unik per tenant.
- Foreign key antar tabel belum menjamin parent dan child berasal dari tenant yang sama.
- RPC SECURITY DEFINER, Server Actions, API routes, export, laporan, dan background jobs dapat melewati asumsi filter UI.
- Storage public URL dan signed URL memerlukan desain tenant-aware; prefix folder saja tidak cukup tanpa policy yang memvalidasi membership.
- Domain/slug harus di-resolve di server dan tidak boleh dipercaya dari input form atau metadata user yang dapat dimanipulasi.

## Prinsip target

- Satu Supabase project, satu Auth, satu Storage untuk seluruh sekolah.
- Tabel katalog global (misalnya permissions) tetap global jika memang bukan data sekolah.
- Data operasional dan konten sekolah wajib memiliki tenant key.
- Gunakan tabel schools sebagai sumber identitas tenant dan tabel membership yang menghubungkan Auth user ke sekolah.
- User boleh menjadi anggota lebih dari satu sekolah; role/permission diberikan pada membership atau scope tenant, bukan role global.
- Tenant aktif berasal dari host/domain atau slug yang telah diverifikasi server, lalu dicocokkan dengan membership. RLS tetap memeriksa membership pada setiap operasi.
- Gunakan composite foreign key/unique constraint untuk memastikan relasi tidak dapat menyeberang tenant.
- Public pages hanya membaca konten tenant yang sesuai host/slug.
- Storage path dan policy mengikat setiap objek ke tenant; dokumen PPDB tetap privat.
- Platform operator dipisahkan dari admin sekolah dan akses support harus eksplisit serta diaudit.

## Tahapan aman

### Tahap 0 — baseline dan preflight (read-only)
- Ambil backup database dan Storage yang dapat diverifikasi.
- Jalankan supabase/diagnostics/tenant-migration-preflight-readonly.sql pada project production melalui SQL Editor.
- Simpan hasil tabel, kolom, FK, unique index, policy, trigger, RPC, bucket, dan agregat Storage.
- Bandingkan schema live dengan seluruh migration source dan histori migration.
- Tidak menjalankan db push, repair, DDL, UPDATE, atau perubahan Auth/Storage selama tahap ini.

### Tahap 1 — desain model tenant dan test harness
- Tetapkan model schools, membership, tenant roles, tenant resolver, dan platform operator.
- Buat fixture dua sekolah dan dua user (termasuk satu user lintas sekolah).
- Tetapkan daftar tabel global vs tenant-scoped.
- Rancang kebijakan RLS deny-by-default dan test negatif lintas tenant.

### Tahap 2 — migrasi schema kompatibel
- Tambahkan struktur tenant secara additive terlebih dahulu.
- Backfill data sekolah yang sudah ada ke satu tenant default tanpa mengubah isi bisnis.
- Tambahkan indeks, unique constraint tenant-scoped, dan composite FK setelah pemeriksaan duplikasi/orphan.
- Pertahankan jalur kompatibilitas sampai seluruh kode memakai tenant context.

### Tahap 3 — otorisasi dan aplikasi
- Tenant resolver server-side dari host/domain atau slug.
- Ubah RPC akses agar mengembalikan membership dan permission tenant aktif.
- Audit dan ubah seluruh query, Server Actions, route handlers, export, laporan, undangan, callback Auth, dan cron/background tasks.
- Terapkan RLS tenant-aware pada semua tabel terkait.
- Terapkan Storage policy tenant-aware dan validasi signed URL.

### Tahap 4 — verifikasi sebelum rilis
- Uji dua tenant: read/write/update/delete/export dan file access lintas tenant harus ditolak.
- Uji user multi-sekolah dan pergantian tenant.
- Uji undangan guru/siswa, login, OTP/callback, PPDB, absensi, dashboard, CMS, dan seluruh RPC.
- Uji restore dan backup per tenant atau strategi backup shared-project yang disepakati.
- Deploy hanya setelah CI, staging, backup, dan persetujuan eksplisit.

## Gerbang keselamatan

Dokumen ini adalah audit dan rencana, bukan izin menjalankan migrasi. Jangan menerapkan migration ke Supabase production, mengubah Auth/Storage/RLS, mengubah DNS/domain, atau deploy sebelum hasil preflight, backup terverifikasi, regression test dua tenant, dan persetujuan eksplisit tersedia.

## Referensi source

- supabase/migrations/20261123091127_foundation_rbac.sql
- supabase/migrations/20261123133817_school_identity.sql
- supabase/migrations/20261123101642_storage_and_activity_logs.sql
- src/lib/auth/session.ts
- src/lib/rbac/access.ts
- src/features/school/queries.ts
- src/lib/storage/buckets.ts
- src/app/auth/callback/route.ts
- supabase/diagnostics/tenant-migration-preflight-readonly.sql
- docs/supabase-existing-acl-audit.md


## Hasil pemeriksaan langsung Supabase production (2026-12-16)

Project yang diperiksa: `Web-Sekolah` (`nofznzznzjsvnkrmzpwx`), status `ACTIVE_HEALTHY`. Pemeriksaan katalog dan migration history dilakukan secara read-only.

### Baseline database

- 59 migration tercatat pada Supabase production.
- 39 tabel pada schema `public`; 39 mengaktifkan RLS.
- 0 dari 39 tabel memiliki kolom `tenant_id`.
- 99 policy RLS tercatat pada audit katalog.
- 0 tabel menggunakan FORCE ROW LEVEL SECURITY.
- 53 fungsi `SECURITY DEFINER`.
- 7 fungsi `SECURITY DEFINER` dapat dieksekusi role `anon`; 40 dapat dieksekusi role `authenticated`.
- Bucket Storage: `admission-docs` private, `media` public, dan `public-docs` public.
- Supabase Security Advisor juga menandai 8 tabel RLS tanpa policy dan fitur leaked-password protection Auth yang belum aktif.

Angka-angka ini adalah inventaris, bukan bukti bahwa semua objek rentan. Beberapa tabel tanpa policy mungkin memang sengaja hanya diakses melalui RPC/service role; beberapa fungsi publik diperlukan untuk PPDB dan validasi undangan. Setiap fungsi, grant, policy, dan pemanggilannya tetap harus ditinjau satu per satu sebelum tenant boundary diterapkan.

### Rekonsiliasi migration history

Pemeriksaan awal menemukan 59 file migrasi lokal dan 59 catatan production. Lima migrasi memiliki nama semantik yang sama tetapi timestamp file lokal berbeda dari versi yang tercatat di production. Hal ini berpotensi membuat Supabase CLI menganggap migrasi yang sudah diterapkan sebagai migrasi pending.

Perbaikan repository dilakukan melalui PR #81 dan telah digabung setelah kedua pemeriksaan CI (`database-tests` dan `check`) lulus. Lima nama file dan referensi test sekarang mengikuti versi production. Pemeriksaan ulang setelah merge menunjukkan:

- 59 file migrasi lokal dan 59 catatan production.
- 0 versi production yang hilang dari repository.
- 0 versi lokal tambahan yang tidak tercatat di production.

Tidak ada migration repair, DDL, atau perubahan data production yang dilakukan dalam rekonsiliasi ini. File `20261123134224_school_identity.sql` yang kosong tetap dipertahankan karena versinya memang tercatat di production.

### Implikasi untuk multi-tenancy

RLS aktif pada semua tabel tidak sama dengan isolasi antar sekolah. Karena belum ada `tenant_id`, RBAC saat ini masih global, dan sejumlah RPC `SECURITY DEFINER` mengakses data tanpa konteks tenant, database belum siap menerima sekolah kedua. Fungsi PPDB publik, undangan guru/siswa, absensi, laporan, serta Storage harus masuk dalam inventaris tenant-boundary sebelum skema tenant diterapkan.

### Langkah berikutnya

1. Klasifikasikan 39 tabel menjadi global atau tenant-scoped.
2. Petakan seluruh 53 fungsi `SECURITY DEFINER`, termasuk grants, pemanggil, dan dependensi RLS/Storage.
3. Petakan 8 tabel RLS tanpa policy terhadap privilege table dan akses RPC/service role.
4. Audit seluruh foreign key, unique constraint/index, trigger, view, Server Action, route, job, dan Storage path.
5. Rancang migrasi additive serta fixture dua sekolah; jangan backfill atau mengubah production sebelum hasil uji lintas tenant lulus.
