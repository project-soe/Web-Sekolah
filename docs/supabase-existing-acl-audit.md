# Audit ACL objek lama Supabase

Status: audit katalog read-only selesai; belum ada perubahan privilege production.
Tanggal pemeriksaan: 2026-12-05
Project: Web-Sekolah (`nofznzznzjsvnkrmzpwx`)

## Ruang lingkup

Audit mencakup ACL aktual untuk objek aplikasi pada schema `public`: relation (table/sequence/view), routine/function, column-level ACL, schema privileges, default privileges untuk role pembuat objek, serta role membership yang relevan. Schema bawaan Supabase (`auth`, `storage`, `realtime`, `extensions`, `graphql`, `graphql_public`, `vault`) turut diinventarisasi untuk memisahkan grant aplikasi dari grant yang dikelola platform.

Semua query terhadap production bersifat SELECT katalog / read-only. Tidak ada GRANT, REVOKE, DDL, perubahan data, Auth, Storage, konfigurasi, atau deployment.

## Ringkasan objek aplikasi

- 39 tabel public; semuanya RLS enabled (hasil audit RLS sebelumnya).
- 5 sequence public.
- 55 routine/function public.
- Tidak ditemukan type/domain/enum public dengan ACL eksplisit.
- Tidak ditemukan view/column privilege tambahan di luar daftar column ACL pada bagian berikut.
- 8 tabel tanpa policy RLS tetap tidak memiliki grant langsung kepada anon/authenticated; grant langsung hanya postgres dan service_role.

## ACL relation public

### anon

Hanya memiliki SELECT pada 13 tabel konten/konfigurasi publik:

`achievements`, `announcements`, `departments`, `events`, `facilities`, `galleries`, `gallery_images`, `news`, `news_categories`, `school_profiles`, `school_settings`, `site_settings`, `teachers`.

Tidak ditemukan grant table-level INSERT/UPDATE/DELETE untuk anon pada schema public. RLS tetap membatasi baris yang terlihat; daftar grant ini bukan bukti bahwa seluruh isi tabel dapat dibaca.

### authenticated

ACL table-level saat ini memberi:
- SELECT pada 30 tabel.
- INSERT pada 21 tabel.
- UPDATE pada 21 tabel.
- DELETE pada 22 tabel.
- MAINTAIN pada 12 tabel (privilege PostgreSQL 17; perlu dipertimbangkan terpisah karena bukan operasi CRUD aplikasi biasa).

Grant tersebut mencakup tabel CMS/RBAC serta beberapa tabel akademik/siswa/PPDB. Akses baris masih dikendalikan RLS dan beberapa kolom memiliki ACL khusus. Jangan mencabut grant secara massal sebelum memetakan query aplikasi dan policy.

### service_role

Memiliki privilege table-level penuh pada 39 tabel public. Pertahankan untuk jalur server terpercaya; pastikan service key tidak pernah masuk ke browser.

## Sequence public

Kelima sequence berikut memberi anon dan authenticated hak SELECT, UPDATE, USAGE (serta service_role):

- `admission_application_number_seq`
- `admission_status_events_id_seq`
- `attendance_entry_history_id_seq`
- `student_class_history_id_seq`
- `student_status_history_id_seq`

Hak sequence anon/authenticated ini lebih luas dari kebutuhan browser yang lazim. Migration hardening objek lama perlu menilai apakah sequence harus dibatasi ke service_role atau jalur RPC, khususnya sequence nomor pendaftaran. Jangan langsung revoke sebelum memastikan RPC/trigger yang membuat ID tetap berjalan.

## ACL function public

- 55 routine memiliki EXECUTE untuk service_role.
- 41 routine memiliki EXECUTE langsung untuk authenticated.
- 10 routine memiliki EXECUTE langsung untuk anon.
- 2 routine memiliki EXECUTE untuk PUBLIC.

### 10 routine yang dapat dipanggil anon

1. `submit_admission_application(...)` — endpoint PPDB publik yang disengaja.
2. `track_admission_application(text,text)` — endpoint pelacakan PPDB publik yang disengaja.
3. `validate_teacher_account_invitation(text,text)` — validasi undangan publik yang disengaja.
4. `create_admission_document_upload(...)` — penerbitan otorisasi upload publik yang disengaja.
5. `finalize_admission_document_upload(...)` — finalisasi upload publik yang disengaja.
6. `can_upload_admission_document(text)` — helper yang dipakai Storage policy.
7. `can_cleanup_admission_document_upload(text)` — helper yang dipakai Storage policy.
8. `has_permission(text)` — drift ACL: migration fondasi secara eksplisit revoke anon, tetapi ACL live memberi EXECUTE.
9. `rls_auto_enable()` — fungsi event trigger, bukan endpoint aplikasi; ACL PUBLIC/anon/authenticated tidak diperlukan untuk pemanggilan event trigger.
10. `set_updated_at()` — fungsi trigger generik; EXECUTE langsung dari API role tidak diperlukan untuk pemanggilan trigger.

### Dua routine dengan EXECUTE untuk PUBLIC

- `rls_auto_enable()`
- `set_updated_at()`

Keduanya tidak seharusnya menjadi RPC publik. Perlu migration granular untuk revoke PUBLIC dan role API; validasi trigger/event trigger wajib dilakukan setelahnya.

### Catatan SECURITY DEFINER

Fungsi aplikasi SECURITY DEFINER yang diperiksa memakai `search_path = ''`; pengecualian `rls_auto_enable()` menggunakan `pg_catalog`. Ini mengurangi risiko search_path hijacking, tetapi tidak menggantikan pemeriksaan permission pada body function. Grant EXECUTE tetap harus diperlakukan sebagai permukaan API yang terpisah dari RLS.

## Column-level ACL yang terdeteksi

Ada column ACL eksplisit pada:
- `admission_applications`: kolom status/review/admin notes dapat di-update oleh authenticated pada level kolom.
- `admissions_settings`: anon diberi SELECT kolom jadwal/pengaturan PPDB; authenticated diberi SELECT/UPDATE pada kolom konfigurasi tertentu dan UPDATE kolom `updated_by`.
- `student_class_enrollments.class_group_id`: UPDATE authenticated.
- `students`: SELECT/INSERT/UPDATE authenticated pada kolom-kolom tertentu; `students.id` memiliki INSERT saja.
- `users`: UPDATE authenticated pada kolom profil/status tertentu.

ACL kolom merupakan lapisan tambahan dan harus ikut dipertimbangkan saat menyusun REVOKE table-level/column-level. Jangan mengasumsikan grant tabel saja menjelaskan seluruh akses.

## Default privileges

Schema public memiliki default ACL untuk dua creator role, tetapi keduanya tidak dapat diperlakukan sama:

- `postgres`
  - functions: EXECUTE anon, authenticated, service_role.
  - tables: anon/authenticated DML (termasuk MAINTAIN), service_role full.
  - sequences: anon/authenticated/service_role SELECT, UPDATE, USAGE.
  - Default ACL milik role ini dapat diubah oleh role postgres itu sendiri.
- `supabase_admin`
  - functions: EXECUTE anon, authenticated, service_role.
  - tables: anon/authenticated/service_role full table privileges.
  - sequences: anon/authenticated/service_role SELECT, UPDATE, USAGE.
  - Default ACL ini dikelola platform. Production read-only check menunjukkan postgres bukan anggota supabase_admin (`pg_has_role(..., 'MEMBER') = false`). Supabase menjelaskan bahwa default privileges internal supabase_admin tidak dapat diubah oleh postgres: [Supabase KB — Can't change the default privileges of supabase_admin](https://supabase.com/kb/troubleshooting/cant-change-the-default-privileges-of-supabase_admin-in-the-public-schema-448af9).

Migration A hanya mengubah default privileges milik `postgres`. Default `supabase_admin` sengaja dibiarkan utuh; objek public yang dibuat oleh role internal tersebut tetap mengikuti grant platform. Migration aplikasi harus membuat objek public sebagai `postgres`, bukan `supabase_admin`.

Default ACL lain ditemukan pada schema yang dikelola platform, termasuk auth, storage, realtime, extensions, graphql, dan graphql_public. Jangan menerapkan hardening public secara membabi buta ke schema-schema platform tersebut.

## Schema dan role boundary

- Schema public memberi USAGE kepada anon/authenticated/service_role; tidak ditemukan CREATE untuk ketiga role API.
- Schema auth/extensions/storage/realtime dan GraphQL memiliki grant platform untuk role API. Itu tidak otomatis berarti objek dapat dibaca/ditulis: ACL objek dan RLS tetap berlaku.
- Role authenticator memiliki membership SET ROLE ke anon, authenticated, dan service_role sesuai arsitektur PostgREST. Jangan mengubah membership ini.
- Storage.objects dan tabel Storage lainnya memiliki grant API yang dikelola Supabase dan dipagari Storage RLS. Jangan mengubah ACL schema storage sebagai bagian dari migration aplikasi.

## Temuan prioritas

1. **P1 — sequence public:** anon dan authenticated mendapat SELECT/UPDATE/USAGE pada kelima sequence. Tinjau dan batasi per sequence berdasarkan pemakaian.
2. **P1 — function drift:** `has_permission(text)` mendapat EXECUTE anon meskipun migration fondasi mencabutnya.
3. **P1 — trigger/event functions:** `rls_auto_enable()` dan `set_updated_at()` masih EXECUTE untuk PUBLIC; hapus akses API yang tidak diperlukan setelah uji trigger.
4. **P2 — default ACL:** dua creator role memberi grant otomatis yang terlalu luas pada objek baru di public.
5. **P2 — authenticated MAINTAIN:** 12 tabel memiliki privilege MAINTAIN; evaluasi kebutuhan dan cabut jika tidak diperlukan.
6. **P2 — column ACL:** pertahankan izin kolom yang memang menjadi desain keamanan; periksa lagi setelah perubahan tabel.
7. **Platform-managed schemas:** inventarisasi selesai, tetapi bukan target revoke migration aplikasi. Storage, Realtime, Auth, dan Extensions harus dibiarkan sampai ada alasan dan rencana terpisah yang spesifik.

## Gerbang sebelum migration

- Cocokkan ACL objek lama dengan seluruh migration source dan penggunaan aplikasi.
- Buat daftar GRANT/REVOKE granular untuk sequence, routine, MAINTAIN, dan drift yang benar-benar tidak dibutuhkan.
- Uji default ACL di database restore lokal: buat objek sementara sebagai postgres dan supabase_admin, lalu periksa effective privileges.
- Pastikan lima endpoint PPDB/undangan dan dua helper Storage tetap berfungsi.
- Setelah migration A/B siap, lanjutkan uji lokal dan regression test sesuai urutan kerja. Production tetap menunggu persetujuan eksplisit.

## Kesimpulan

Audit katalog ACL objek aplikasi public telah dilakukan secara read-only dan menghasilkan inventaris relation, sequence, routine, column ACL, schema privileges, serta default ACL. Tidak ada perubahan production. Temuan paling nyata adalah grant sequence yang terlalu luas, drift EXECUTE `has_permission`, EXECUTE publik pada dua fungsi trigger/event, dan default ACL yang membuka grant otomatis untuk objek baru.

## Tindak lanjut ACL lama — migration C dan validasi CI (2026-12-05)

- Mapping sequence berdasarkan dependency identity dan hak INSERT tabel menunjukkan hanya `student_class_history_id_seq` dan `student_status_history_id_seq` yang memerlukan USAGE untuk authenticated. Tiga sequence lain server-managed: `admission_application_number_seq` dipakai SECURITY DEFINER RPC PPDB; `admission_status_events_id_seq` dan `attendance_entry_history_id_seq` dipakai jalur server/trigger.
- Migration C mencabut semua privilege anon dari kelima sequence; authenticated kehilangan semua privilege pada tiga sequence server-managed dan hanya USAGE pada dua identity sequence yang diperlukan. SELECT/UPDATE tidak dipertahankan. Grant service_role tidak diubah.
- Migration C juga mencabut MAINTAIN authenticated dari 12 tabel yang teridentifikasi pada audit live.
- CI PostgreSQL 17 ephemeral run #554 (commit `126227d8f3822980515e66f74c028d2793e79b2f`) lulus: database-tests (migration A/B/C, assertion ACL, regression, dua concurrency test), lint, typecheck, unit test, dan build.
- CI memakai fixture Supabase-compatible, bukan full restore production atau HTTP/PostgREST/Storage hosted. Production tetap belum diubah.
