# Rencana hardening privilege Supabase

Status: rancangan untuk review; **belum diterapkan ke production**.

Project: `Web-Sekolah` (`nofznzznzjsvnkrmzpwx`). Dasar rancangan: audit katalog PostgreSQL live pada 2026-12-04, migration source di repository, dan pemeriksaan definisi RPC. Seluruh query production yang dilakukan untuk audit bersifat read-only.

## Ringkasan temuan yang terkonfirmasi

1. Default privileges schema `public` untuk creator `postgres` dan internal `supabase_admin` sama-sama luas, tetapi hanya milik `postgres` yang dapat diubah oleh migration aplikasi. Hosted Supabase tidak memberi role `postgres` membership ke `supabase_admin`; default role internal itu dikelola platform. Lihat [Supabase KB](https://supabase.com/kb/troubleshooting/cant-change-the-default-privileges-of-supabase_admin-in-the-public-schema-448af9).
   - EXECUTE fungsi baru kepada `anon`, `authenticated`, dan `service_role`;
   - hak DML tabel baru kepada `anon` dan `authenticated` (ACL `arwdm`), serta `service_role`;
   - hak sequence baru kepada `anon`, `authenticated`, dan `service_role` (ACL `rwU`).
2. Migration `20261123091127_foundation_rbac.sql` secara eksplisit mencabut EXECUTE `public.has_permission(text)` dari `anon`, tetapi ACL live kembali memberi EXECUTE kepada `anon`. Ini adalah privilege drift terkonfirmasi.
3. Lima endpoint PPDB/undangan memang dirancang untuk publik dan harus tetap bisa dipanggil oleh `anon`: submit aplikasi, tracking aplikasi, validasi undangan guru, pembuatan otorisasi upload, dan finalisasi upload.
4. Dua helper Storage (`can_upload_admission_document(text)` dan `can_cleanup_admission_document_upload(text)`) saat ini diberi EXECUTE kepada `anon` oleh migration karena dipakai Storage RLS policy. Jangan mencabut grant ini tanpa mendesain ulang policy dan menguji upload/delete.
5. `rls_auto_enable()` adalah fungsi event trigger, bukan RPC aplikasi. Ia tidak semestinya dapat dieksekusi oleh role API publik.
6. Delapan tabel RLS tanpa policy tidak memiliki grant langsung kepada `anon`/`authenticated`; ACL-nya hanya `postgres` dan `service_role`. Pertahankan desain privat ini.
7. Tidak ada bukti dari audit definisi RPC bahwa fungsi mutasi yang diperiksa dapat dilewati tanpa permission/validasi. Namun ini belum menggantikan pengujian HTTP/PostgREST dengan akun nyata.

## Rencana migration bertahap

### Tahap A — rapikan default privileges untuk objek baru

Buat migration baru untuk creator role aplikasi **`postgres` saja** pada schema `public`. Jangan mengubah default privileges `supabase_admin`; migration hosted akan gagal karena role `postgres` bukan anggota role internal tersebut.

```sql
-- Fungsi baru: jangan otomatis menjadi RPC untuk PUBLIC/anon/authenticated.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated;

-- Tabel baru: grant harus diberikan eksplisit oleh migration pemilik fitur.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON TABLES FROM anon, authenticated;

-- Sequence baru: grant harus diberikan eksplisit bila memang dibutuhkan.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON SEQUENCES FROM anon, authenticated;
```

Jangan mencabut default grant `service_role` dalam tahap ini. Setelah migration, semua migration fitur baru wajib memberi grant minimal secara eksplisit. Catatan: default privileges hanya mengatur objek yang dibuat setelah perubahan; ini tidak otomatis mengubah ACL objek yang sudah ada.

### Tahap B — perbaiki privilege drift fungsi yang sudah ada

Migration terpisah perlu:
- `REVOKE ALL ON FUNCTION public.has_permission(text) FROM PUBLIC, anon;`
- Pastikan `authenticated` dan `service_role` tetap memiliki EXECUTE sesuai migration fondasi.
- `REVOKE ALL ON FUNCTION public.rls_auto_enable() FROM PUBLIC, anon, authenticated;` (fungsi event trigger tetap dijalankan oleh mekanisme event trigger; uji pemasangan dan eksekusi event trigger).\n- `REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC, anon, authenticated;` (fungsi trigger generik; trigger existing harus tetap berjalan).
- Jangan mengubah grant lima endpoint publik PPDB/undangan.
- Jangan mencabut dua helper Storage dari `anon` sampai alternatif policy diuji; pilihan jangka menengah adalah memindah helper ke schema non-exposed yang dapat dipanggil policy, tetapi ini perlu pembuktian di Supabase Storage.

Tahap B harus mengecek overload/signature tepat, bukan hanya nama fungsi.

### Audit ACL objek lama (prasyarat sebelum A/B)

Default privilege baru tidak memperbaiki grant berlebih yang sudah melekat pada tabel, sequence, atau fungsi lama. Sebelum perubahan massal:
- inventarisasi seluruh ACL aktual untuk 39 tabel, 5 sequence, dan 55 fungsi;
- cocokkan setiap grant `anon`/`authenticated` dengan migration dan kebutuhan aplikasi;
- pertahankan SELECT publik hanya pada konten yang memang publik dan DML authenticated hanya pada modul CMS/RBAC yang memang memerlukannya;
- pertahankan akses `service_role` yang dibutuhkan backend;
- jangan jalankan `REVOKE ALL ON ALL TABLES/SEQUENCES/FUNCTIONS` secara membabi buta karena dapat memutus fitur.

Tahap C menghasilkan migration granular per objek/kelompok fitur, bukan satu revoke global.

## Pengujian wajib sebelum production

1. Terapkan migration A dan B terlebih dahulu pada database restore lokal/branch validation yang mencerminkan ACL, lalu jalankan `tests/database/run.sql` dan seluruh regression test.
2. Verifikasi katalog default ACL untuk creator `postgres`: tidak ada default EXECUTE ke PUBLIC/anon/authenticated dan tidak ada default table/sequence grant ke anon/authenticated; service_role tetap sesuai rancangan. Pastikan default `supabase_admin` tetap tidak berubah dan objek probe yang dibuat olehnya masih mencerminkan grant platform.
3. Verifikasi `has_permission(text)`: anon tidak dapat EXECUTE; authenticated dapat; perilaku RBAC tetap benar.
4. Verifikasi fungsi event trigger tetap terpasang dan migration yang membuat tabel baru tetap berhasil.
5. Smoke test HTTP/PostgREST: halaman publik, CMS admin/editor, Portal Siswa/Guru, absensi, PPDB submit/tracking, dan upload/cleanup dokumen privat.
6. Uji Storage dengan anon: hanya exact path yang diterbitkan dapat diunggah; file lain ditolak; finalisasi sekali pakai; cleanup hanya path yang diotorisasi. Uji bucket private tetap tidak dapat dibaca publik.
7. Catat hasil dan rollback plan. Production hanya boleh diubah setelah review dan persetujuan eksplisit.

## Hal yang belum diputuskan

- Apakah helper Storage dipertahankan sebagai RPC anon atau dipindah ke schema non-exposed.
- Apakah finalisasi database harus memvalidasi pasangan ekstensi/MIME secara mandiri. Aplikasi saat ini memvalidasi signature byte dan mengirim ekstensi/MIME yang konsisten, tetapi finalisasi SQL tidak menegakkan pasangan itu sendiri.
- Apakah header IP yang digunakan PPDB sudah dinormalisasi oleh ingress Supabase. Perlu uji request HTTP nyata; jangan menganggap `x-forwarded-for` dari klien selalu tepercaya.

## Batas tindakan

Dokumen ini hanya rencana. Tidak ada perubahan production, migration baru, ACL, policy, data, Auth, Storage, konfigurasi, atau deployment yang dilakukan saat menyusunnya.


## Hasil langkah 1 — audit ACL objek lama selesai (2026-12-05)

Audit katalog read-only telah selesai dan dicatat pada [docs/supabase-existing-acl-audit.md](supabase-existing-acl-audit.md).

Temuan tambahan yang harus masuk ke desain migration granular:
- Lima sequence public memberi anon dan authenticated SELECT/UPDATE/USAGE.
- Dua routine public (`rls_auto_enable()` dan `set_updated_at()`) memiliki EXECUTE untuk PUBLIC; keduanya adalah fungsi event-trigger/trigger, bukan RPC aplikasi.
- Sepuluh routine memiliki EXECUTE anon: lima endpoint PPDB/undangan yang disengaja, dua helper Storage yang dipakai policy, `has_permission(text)` yang drift, serta dua fungsi trigger/event.
- 12 tabel memberi authenticated privilege MAINTAIN (PostgreSQL 17); evaluasi dan uji sebelum revoke.
- Ada column-level ACL eksplisit pada admission_applications, admissions_settings, student_class_enrollments, students, dan users; ACL ini harus diperiksa saat perubahan table-level.
- Schema dan default ACL Supabase-managed (auth/storage/realtime/extensions/graphql) tidak menjadi target revoke migration aplikasi.

Inventaris aplikasi public: 39 tabel, 5 sequence, 55 routine; semua tabel RLS enabled. Rencana A/B tetap dipisah: default ACL objek baru (A), lalu drift routine yang sudah ada (B). Hardening ACL lama yang granular harus didasarkan pada mapping pemakaian dan tidak boleh berupa REVOKE massal.


## Draft migration A/B (langkah 2 — persiapan)

Dua draft SQL disimpan pada branch `security/supabase-privilege-hardening`:
- [Draft A — default privileges](sql-drafts/20261205_harden_public_default_privileges.sql)
- [Draft B — routine ACL](sql-drafts/20261205_harden_public_routine_acl.sql)

Draft A membatasi default privilege untuk objek baru pada schema public bagi creator `postgres` saja; default `supabase_admin` dikelola platform dan tidak dapat diubah, dengan tetap mempertahankan default grant `service_role`. Draft B memperbaiki drift `has_permission(text)` dan mencabut EXECUTE API yang tidak diperlukan dari `rls_auto_enable()` serta `set_updated_at()`. Lima endpoint PPDB/undangan dan dua helper Storage sengaja dipertahankan.

File di atas masih berupa draft dokumentasi, bukan migration yang diterapkan. Nama migration resmi harus dibuat memakai `supabase migration new` di lingkungan CLI project; setelah itu isi draft disalin ke file timestamp yang dihasilkan. Sebelum dinyatakan siap, wajib diuji pada database restore lokal, termasuk effective default ACL untuk objek baru yang dibuat sebagai creator `postgres` saja, event trigger, dan trigger `set_updated_at`.


## Catatan penting migration A — cakupan default EXECUTE PUBLIC

PostgreSQL memberi EXECUTE kepada PUBLIC secara global sebagai default untuk function. REVOKE pada default privileges tingkat schema tidak dapat membatalkan grant global tersebut. Karena itu migration A mencabut default EXECUTE PUBLIC secara global untuk creator role `postgres` saja, lalu mencabut grant khusus anon/authenticated pada schema public.

Dampak ini hanya untuk function baru yang dibuat oleh role `postgres` setelah migration; function yang sudah ada tidak berubah. Function yang dibuat oleh `supabase_admin` tetap mengikuti default platform dan migration aplikasi tidak boleh membuat objek public menggunakan role tersebut. Namun cakupan creator-role-wide dapat memengaruhi function baru di schema lain apabila kelak dibuat oleh role `postgres` saja. Sebelum merge, audit dan uji harus memastikan migration Supabase/platform yang membuat function di schema non-public tidak bergantung pada default EXECUTE PUBLIC. Jangan menganggap migration A sepenuhnya terbatas ke schema public.


### Validasi dampak default EXECUTE lintas schema

Katalog production menunjukkan routine non-public yang dimiliki creator role:
- `extensions`: postgres 49 routine (48 EXECUTE PUBLIC), supabase_admin 41 (41 EXECUTE PUBLIC).
- `graphql_public`: supabase_admin 1 routine (EXECUTE PUBLIC).
- `pgbouncer`: supabase_admin 1 routine (tidak EXECUTE PUBLIC).
- `vault`: supabase_admin 5 routine (tidak EXECUTE PUBLIC).

Karena migration A mencabut global default EXECUTE PUBLIC untuk menutup default RPC di public, migration mengembalikan default EXECUTE PUBLIC hanya pada schema `extensions` untuk creator `postgres`, mengikuti pola ACL yang ada. Default `extensions` dan `graphql_public` milik `supabase_admin` tidak disentuh. Tidak ada perubahan ACL pada function yang sudah ada. Default function di `pgbouncer` dan `vault` tetap tidak diberi PUBLIC. Ini diverifikasi melalui test lokal.

## Tahap C — ACL objek lama (migration disiapkan dan CI lulus)

Migration `20261205160200_harden_legacy_relation_acl.sql` melengkapi A/B:
- Cabut PostgreSQL 17 `MAINTAIN` dari 12 tabel public yang terkonfirmasi pada audit.
- Cabut SELECT/UPDATE/USAGE sequence untuk anon dari lima sequence.
- Cabut semua privilege sequence authenticated pada tiga sequence server-managed; untuk dua sequence identity yang mendukung INSERT authenticated, pertahankan USAGE saja.
- Tidak mengubah grant service_role.

Assertion test mencakup privilege minimal untuk anon/authenticated, pelestarian grant service_role, dan tidak adanya MAINTAIN pada 12 tabel. PostgreSQL 17 ephemeral CI run #554 lulus untuk migration A/B/C, regression database, concurrency tests, lint, typecheck, unit tests, dan build.

Batas validasi: CI bukan full restore production dan belum menguji request HTTP/PostgREST/Storage terhadap hosted Supabase. Jangan merge atau menerapkan migration ke production sebelum review akhir, backup/rollback plan, smoke test hosted, dan persetujuan eksplisit.

Rollback validation:
- Manual rollback draft `docs/sql-drafts/20261205_harden_public_acl_rollback.sql` is exercised in CI against disposable PostgreSQL 17. CI checks restoration of the audited pre-hardening relation/routine/default ACL state, then reapplies A/B/C and reruns hardening assertions.
- GitHub Actions run #574 passed both database-tests and application checks (lint, typecheck, unit tests, build). This validates the rollback SQL against the test fixture, not against hosted production.
