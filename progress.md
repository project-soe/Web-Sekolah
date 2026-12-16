## 2026-12-16 — Tetapkan arsitektur operasional satu instalasi per sekolah

- Audit GitHub `main` pada commit `4507c0e168f30e35db9f10c03b98c48ea2e957da`, daftar PR terbuka, `src/lib/env.ts`, `src/lib/supabase/server.ts`, `wrangler.jsonc`, dan `open-next.config.ts`.
- Meluruskan keputusan arsitektur: produk menggunakan satu repository kode, satu Supabase project, satu Cloudflare Worker, satu domain/configuration set, serta backup database dan Storage per sekolah. Ini mengikuti keputusan produk yang telah disepakati; bukan shared-database multi-tenant.
- Source saat ini memvalidasi `NEXT_PUBLIC_SUPABASE_URL` dan `NEXT_PUBLIC_SUPABASE_ANON_KEY`; Supabase server client menggunakan env tersebut. `wrangler.jsonc` masih memakai Worker name statis `web-sekolah`. Nilai `NEXT_PUBLIC_*` berpotensi di-inline saat build, sehingga build terpisah per sekolah menjadi baseline aman sampai runtime-binding OpenNext dibuktikan.
- Menambahkan `docs/per-school-deployment-architecture.md` berisi batas isolasi, provisioning, rilis, backup/restore, tahapan implementasi, dan safety gate.
- Menandai `docs/saas-multitenant-architecture.md` sebagai arsip alternatif yang tidak dipilih; isi analisis dipertahankan agar riwayat teknis tidak hilang.
- Dokumentasi-only: tidak ada perubahan kode aplikasi, migration, Supabase production, Auth, Storage, secrets, DNS, Cloudflare Worker, atau deployment.
- PR terbuka yang terlihat pada audit: #73 rekonsiliasi nama migration; #74 sinkronisasi checklist QA; #78 intro Susa.Sosa. Status dan CI perlu diperiksa sebelum merge.
- Langkah berikutnya: audit hardcoded school identity/URLs, Auth callback, Storage path, Worker/deployment workflow, lalu rancang template config per sekolah. Jangan mulai provisioning atau deploy production sebelum target dan backup diverifikasi.

---

- PR #77 `fix(rbac): allow school admins to publish school content` merged ke `main` pada commit `6df977e3c6ffa82b5ee9977d44d22992bc028a48`. CI #661 sukses penuh: database-tests (termasuk concurrent academic-year/class-capacity tests), lint, typecheck, unit tests, dan build.
- Production migration publikasi jurusan (`20261207010535`) serta guru/fasilitas (`20261207015711`) sudah tercatat di Supabase. RLS smoke test untuk guru dan fasilitas sukses dalam transaksi ROLLBACK. UI sudah memakai permission yang kini aktif; deployment Cloudflare push-to-main tetap perlu diverifikasi terpisah.
## 2026-12-07 — Audit kewenangan Admin Sekolah untuk konten sekolah

- Audit seluruh role permission production terhadap modul yang memang ditetapkan untuk Admin Sekolah pada migration RBAC dasar: seluruh CRUD untuk `school`, `teachers`, `students`, `alumni`, `departments`, `classes`, `subjects`, `facilities`, `social`, `homepage`, dan `messages` sudah terpasang; `settings:view/update`, pengelolaan undangan akun Guru, serta permission absensi juga tersedia.
- Menemukan dua permission publikasi yang belum ditautkan ke role Admin Sekolah: `teachers:publish` dan `facilities:publish`. Keduanya sudah ada di katalog permission dan dipakai oleh Server Action serta RLS, tetapi role hanya menerima CRUD dasarnya. Inilah sebab checkbox visibilitas guru/fasilitas terkunci dan update row terbit ditolak.
- Modul berita, pengumuman, galeri, prestasi, agenda, halaman, dan dokumen memang secara eksplisit ditetapkan untuk role `editor` pada migration RBAC dasar; tidak dialihkan ke Admin Sekolah. PPDB, pengelolaan role/user, backup, dan log sistem juga tetap di luar kewenangan ini.
- Menambahkan migration forward-only `20261207160000_grant_admin_school_teacher_facility_publication.sql` yang memberi hanya `teachers:publish` dan `facilities:publish` ke role `admin_sekolah`. Permission publish jurusan sudah ditangani migration sebelumnya.
- Regression test baru memastikan dua permission publikasi tersedia dan memastikan role Admin Sekolah tidak memperoleh permission publish modul Editor, `users:assign_roles`, atau `backup:run`. Perbaikan test PR #77 juga menghapus assertion yang keliru terhadap `departments:update` karena fixture minimal tidak memuat permission dasar tersebut.
- Migration diterapkan ke Supabase production dan tercatat sebagai versi `20261207015711`. Production RLS smoke test menggunakan akun Admin Sekolah berhasil membuat draft lalu memublikasikan record sintetis guru dan fasilitas dalam transaksi ROLLBACK; tidak ada data uji yang tertinggal atau konten asli yang diubah.
- Verifikasi akun penguji menunjukkan akun tersebut memiliki empat role (`admin_sekolah`, `editor`, `guru`, `operator_ppdb`). Karena permission pengguna merupakan gabungan semua role, permission berita/pengumuman/galeri yang tampak pada `has_permission` berasal dari role `editor`, bukan tambahan pada role `admin_sekolah`. Pemeriksaan langsung `role_permissions` memastikan migration baru hanya menambah dua permission ke Admin Sekolah.
- GitHub CI run #653 sebelumnya gagal karena regression test jurusan mengasumsikan fixture minimal telah menyiapkan `departments:update`; fixture tersebut memang hanya menguji permission khusus publikasi. Assertion yang tidak relevan telah dihapus. CI ulang #654–#657 sedang berjalan; tunggu hasil final sebelum menyatakan PR lulus.
- Tidak mengubah konten guru/fasilitas yang ada, tidak mempublikasikan record apa pun, dan tidak mengubah role akun individual.
## 2026-12-07 — Perbaiki publikasi jurusan oleh Admin Sekolah

- Audit production menemukan akar masalah: role `admin_sekolah` memiliki `departments:view/create/update/delete`, tetapi tidak diberi permission khusus `departments:publish`. UI editor karena itu menonaktifkan checkbox “Tampilkan pada website publik”; Server Action dan RLS juga menolak perubahan status publikasi.
- Migration `20261207150000_grant_admin_school_department_publication.sql` menambahkan hanya `departments:publish` ke role `admin_sekolah`. Tidak memberikan permission publikasi modul lain atau akses Super Admin.
- Regression test memverifikasi role Admin Sekolah memiliki permission khusus tersebut, draft dapat dibuat, publikasi tanpa permission ditolak, dan publikasi berhasil setelah permission diberikan.
- Production saat audit: jurusan `Teknik Kendaraan Bermotor` (`tkr`) masih `is_published=false`; `Teknik Komputer dan Jaringan` (`tkj`) sudah `is_published=true`. Migration memberi kemampuan publish kepada Admin Sekolah; tidak otomatis mempublikasikan data jurusan yang ada.
- Public page membaca `departments` dengan filter `is_published=true`; RLS anon juga hanya mengizinkan row terbit. Setelah status diubah melalui editor, halaman `/jurusan` memiliki ISR 300 detik.
- Migration telah diterapkan ke Supabase production dan tercatat sebagai versi `20261207010535`. Verifikasi JWT akun `salsasofi412@gmail.com` menunjukkan `departments:view/create/update/publish/delete=true`, sedangkan `users:assign_roles=false` dan `backup:run=false`.
- Production RLS smoke test memakai JWT akun tersebut berhasil membuat draft lalu mengubahnya menjadi `is_published=true` dalam transaksi yang diakhiri ROLLBACK; tidak ada jurusan uji yang tertinggal dan data jurusan asli tidak diubah.
- PR #77 dibuat dari branch `fix/admin-school-department-publication`; CI sedang berjalan saat pembaruan ini.
- CI database-tests pertama menemukan kekurangan fixture lokal (bootstrap tidak membuat role sistem `admin_sekolah` maupun permission `departments:publish`); runner kemudian menyiapkan role/permission minimum.
- Menyesuaikan regression test agar hanya memakai kolom `departments` yang tersedia pada fixture minimal CI (`id`, `name`, `is_published`), tanpa bergantung pada kolom tambahan schema production. CI final dijalankan ulang.
- Tidak mengubah status publikasi jurusan production, gambar, atau konten sekolah tanpa tindakan eksplisit dari Admin Sekolah.

## 2026-12-07 — Perbaiki akses Pengaturan untuk Admin Sekolah

- Temuan source + production RBAC: halaman `/admin/pengaturan` memanggil `requirePermission('settings:update')`, tetapi role sistem `admin_sekolah` hanya menerima permission modul `school` dan belum memiliki `settings:view/update`. Menu juga belum memiliki mapping permission sehingga item dapat tampil walau route akan menolak akses.
- Menambahkan migration forward-only `20261207120000_grant_admin_school_settings_permissions.sql` untuk memberikan hanya `settings:view` dan `settings:update` kepada `admin_sekolah`; tidak memberikan `users:assign_roles`, `roles:*`, `backup:*`, atau izin Super Admin.
- Menambahkan mapping `/admin/pengaturan` → `settings:update` pada navigasi agar visibilitas menu konsisten dengan otorisasi halaman.
- Menambahkan regression SQL yang memastikan kedua permission terpasang dan memasukkannya ke database test runner. GitHub Actions CI #642 sukses: database-tests, lint, typecheck, unit tests, dan build.
- Migration diterapkan ke Supabase production dan tercatat sebagai versi `20261207005839`. Verifikasi dengan JWT user target menunjukkan `settings:view=true` dan `settings:update=true`, sementara `users:assign_roles=false` dan `backup:run=false`; tidak ada permission sistem sensitif yang ikut diberikan.
- Smoke test production RLS dengan JWT akun target berhasil melakukan INSERT/UPSERT dan DELETE pada key tema sintetis `theme.permission_smoke_test`; transaksi diakhiri ROLLBACK sehingga tidak ada row uji yang tertinggal. Pengaturan tema sebenarnya tidak diubah.
- Audit multi-sekolah: source architecture doc dan production catalog mengonfirmasi aplikasi masih single-school. Tabel sekolah memakai singleton; tidak ada `school_id`/`tenant_id`, tenant membership/resolver, maupun RLS tenant-scoped. Karena itu deployment/database bersama belum aman untuk banyak sekolah; tenant SaaS memerlukan implementasi terpisah dan pengujian dua tenant.
- Audit kesiapan: belum layak dipasarkan sebagai SaaS multi-sekolah. Untuk satu sekolah/per-instance, masih ada browser QA dan operasional produksi (backup restore, monitoring, notifikasi, Auth hardening) yang harus ditutup sebelum klaim siap produksi.
- PR #76 merged ke `main` pada commit `b13d30a77d9e32ee2b849b43cedf0c5392994318`; CI #641 sukses penuh (database-tests, lint, typecheck, unit tests, build). Migration production `20261207005839` telah diverifikasi live. Deployment Cloudflare dari push merge perlu dipantau terpisah; browser mobile belum diuji.

### PR #75 merged — Guru dapat memiliki role admin tambahan

- PR #75 `fix(admin): allow teachers to hold additional admin roles` merged ke `main` pada commit `8715889249a331fcda78eb8480f65b198d8c49a2`.
- GitHub Actions PR run #639 SUCCESS seluruhnya: database-tests, lint, typecheck, unit tests, dan build. Database regression membuktikan akun Guru dapat menerima role admin tambahan tanpa kehilangan role `guru`; akun Siswa tetap ditolak.
- Migration `allow_teacher_admin_membership` berhasil diterapkan ke Supabase production project `nofznzznzjsvnkrmzpwx`; migration runner mencatat versi aktual `20261207003448`. Fungsi `admin_assign_user_role(uuid,uuid)` tetap SECURITY DEFINER, `search_path = ''`, permission check `users:assign_roles`, email verification, row lock, allowlist tiga role admin, dan ACL EXECUTE authenticated-only (anon=false).
- Hosted production smoke test dalam transaksi ROLLBACK memakai actor Super Admin production: assignment ke akun Guru berhasil; assignment ke akun Siswa ditolak; seluruh perubahan uji di-ROLLBACK. Tidak ada perubahan permanen dari tes.
- Setelah migration diterapkan, role `admin_sekolah` benar-benar ditambahkan ke satu akun Guru terverifikasi melalui RPC resmi dengan actor Super Admin; verifikasi read-after-write menunjukkan akun aktif dan tetap memiliki role `guru` serta tambahan `admin_sekolah`. Tidak ada password/Auth profile/Storage yang diubah.
- PR CI #639 lulus; GitHub Actions push-to-main run #640 sedang berjalan saat pembaruan ini. Deployment Cloudflare/browser smoke test belum dinyatakan selesai.
- UI `/admin/pengguna` kini menjelaskan bahwa role Guru tetap berasal dari undangan Guru dan dapat memiliki role admin tambahan. Role Siswa dan Super Admin tetap tidak bisa ditetapkan dari halaman ini.

## 2026-12-07 — Izinkan akun Guru memiliki role admin tambahan

- Temuan production: RPC `admin_assign_user_role` menolak akun dengan role `guru` maupun `siswa`, padahal kebutuhan operasional mengizinkan Guru yang ditunjuk memegang role admin tambahan. Akun Siswa tetap harus dikecualikan.
- Menyiapkan migration forward-only `20261207130000_allow_teacher_admin_membership.sql`: hanya guard `siswa` yang dipertahankan; akun Guru dapat diberi `admin_sekolah`, `editor`, atau `operator_ppdb` oleh actor dengan permission `users:assign_roles`. Verifikasi email, akun tidak terhapus, row lock, SECURITY DEFINER, empty search_path, daftar role yang diizinkan, dan ACL RPC tidak diubah. Assignment tidak mengaktifkan akun.
- Memperbarui regression test agar membuktikan akun Guru memperoleh role admin tambahan sekaligus tetap memiliki role `guru`; akun Siswa tetap ditolak. Test runner menerapkan migration baru setelah migration role-separation lama untuk menguji upgrade path nyata.
- Memperjelas petunjuk halaman `/admin/pengguna`: role dasar Guru tetap berasal dari undangan Guru, tetapi role admin tambahan dapat diberikan oleh Super Admin.
- Perubahan dibuat pada branch `fix/allow-teacher-admin-membership`; PR dan hasil CI dicatat setelah dibuat. Production migration belum diterapkan pada saat pencatatan awal.
- Tidak mengubah membership akun production, Auth, Storage, atau konfigurasi deployment dalam perubahan kode ini.

## 2026-12-04 — Rencana hardening privilege Supabase (belum diterapkan)

- Menambahkan rancangan `docs/supabase-privilege-hardening-plan.md` berdasarkan audit katalog production read-only dan migration source.
- Temuan tambahan default ACL live: untuk creator `postgres` dan `supabase_admin`, fungsi baru otomatis memberi EXECUTE ke anon/authenticated/service_role; tabel baru memberi DML ke anon/authenticated/service_role; sequence baru memberi hak ke anon/authenticated/service_role.
- Rencana memisahkan (A) pengetatan default privileges objek baru, (B) perbaikan drift EXECUTE `has_permission(text)` dan event trigger `rls_auto_enable()`, serta (C) audit ACL granular objek lama. Tidak merekomendasikan revoke massal tanpa inventarisasi karena berisiko memutus fitur.
- Lima endpoint PPDB/undangan publik dipertahankan; dua helper Storage tidak dicabut sebelum policy upload/delete diuji atau desain pengganti dibuktikan. Delapan tabel RLS tanpa policy tetap privat.
- Menambahkan daftar pengujian lokal/branch dan smoke test HTTP/PostgREST/Storage yang wajib sebelum perubahan production.
- Tidak ada perubahan production, migration SQL baru, ACL, policy, data, Auth, Storage, konfigurasi, atau deployment. Semua tindakan production tetap memerlukan persetujuan eksplisit.

## 2026-12-04 — Audit definisi RPC mutasi, undangan, absensi, dan PPDB (read-only)

- Memeriksa definisi live `pg_get_functiondef` untuk RPC siswa, absensi, pendaftaran Portal Siswa, undangan guru, serta endpoint PPDB. Seluruh fungsi yang diperiksa menggunakan `search_path = ''`.
- RPC absensi: `save_class_attendance` memerlukan `attendance:take` dan membatasi guru pada rombel wali kelas yang ditautkan ke akun; `submit_class_attendance` memerlukan `attendance:submit`, memeriksa kepemilikan rombel, dan menolak submit jika jumlah entri belum mencakup seluruh siswa aktif; koreksi hanya menerima sesi `submitted` dan mencatat histori; lock/unlock memerlukan `attendance:lock`.
- RPC siswa/portal: arsip menolak siswa yang masih memiliki akun portal, undangan aktif, atau enrollment aktif; pemulihan memerlukan `students:update`. Transisi pindah/mengundurkan diri memerlukan permission kelas+siswa dan menutup enrollment pada tahun ajaran aktif. Approval portal mencocokkan NIS/nama/tanggal lahir dan status siswa serta memeriksa akun belum aktif; klaim undangan siswa/guru memvalidasi token sekali pakai, email target, status akun, dan duplikasi tautan/role.
- Undangan guru: pembuatan/pencabutan memerlukan `teacher_accounts:manage`; token disimpan sebagai hash, berlaku 24 jam, email harus terverifikasi dan cocok, dan klaim menolak akun yang sudah punya role atau tautan guru.
- Endpoint PPDB: submit memvalidasi field, jadwal buka, token, dan rate limit jaringan/nomor wali; tracking memerlukan nomor aplikasi+token dan membatasi percobaan; upload memakai otorisasi path acak sekali pakai, masa berlaku, batas ukuran/MIME, serta finalisasi yang memeriksa metadata objek Storage sebelum mencatat dokumen.
- Hal yang masih perlu diverifikasi, bukan dinyatakan sebagai celah terkonfirmasi: `admission_request_ip()` mengambil `x-real-ip` atau item pertama `x-forwarded-for` dari `request.headers`. Keamanan rate limit IP bergantung pada apakah ingress Supabase menormalisasi/mengunci header tersebut; perlu validasi lewat request HTTP nyata tanpa mengubah produksi. Finalisasi upload juga belum mengikat ekstensi path ke MIME type; perlu diputuskan apakah konsistensi itu diwajibkan.
- Helper Storage `can_upload_admission_document` hanya memeriksa otorisasi yang belum digunakan dan belum kedaluwarsa; `can_cleanup_admission_document_upload` hanya memeriksa otorisasi belum digunakan (tanpa expiry), tetapi policy membatasi operasi ke bucket `admission-docs` dan path yang cocok. Keduanya masih terekspos sebagai RPC anon dan tetap menjadi kandidat untuk dipindahkan/ditutup dari API publik setelah desain grant policy diuji.
- Tidak ditemukan bukti bypass izin langsung dari definisi yang ditinjau. Ini bukan pengganti pengujian HTTP/PostgREST dengan akun nyata atau regression test negatif. Tidak ada perubahan ACL, fungsi, policy, row, Auth, Storage, migration, konfigurasi, maupun deployment production.
- Langkah berikutnya: validasi ingress IP dan upload path/MIME, cocokkan temuan dengan migration source, lalu susun migration hardening bertahap untuk drift `has_permission` dan default EXECUTE privileges. Jangan terapkan ke production sebelum review dan persetujuan eksplisit.

## 2026-12-04 — Pendalaman privilege RPC dan verifikasi helper Storage (read-only)

- Koreksi hitungan pada catatan audit sebelumnya: terdapat **5** SECURITY DEFINER RPC yang dapat dipanggil anon dan tampak memang merupakan endpoint publik berdasarkan migration: `submit_admission_application`, `track_admission_application`, `validate_teacher_account_invitation`, `create_admission_document_upload`, dan `finalize_admission_document_upload`. Dua helper Storage (`can_upload_admission_document`, `can_cleanup_admission_document_upload`), `has_permission`, dan `rls_auto_enable` melengkapi 9 temuan anon dari Security Advisor.
- Tes read-only dalam transaksi ROLLBACK dengan role anon menghasilkan: `has_permission('students:view') = false`; path acak untuk kedua helper Storage tidak terotorisasi; token/email undangan guru sintetis tidak valid. Ini tidak membuktikan seluruh input/path aman, tetapi tidak menunjukkan bypass pada input negatif tersebut.
- Rekonsiliasi privilege delapan tabel tanpa policy: seluruhnya RLS enabled dan ACL tabel hanya memberikan akses kepada `postgres` serta `service_role`; tidak ada SELECT langsung untuk anon/authenticated. Kondisi tanpa policy tersebut sesuai desain tabel internal/privat, bukan temuan kebocoran langsung.
- Katalog live menunjukkan ACL efektif anon untuk `has_permission(text)`, meskipun migration fondasi secara eksplisit mencabut akses anon dan hanya memberi authenticated/service_role. Ini adalah drift yang perlu ditelusuri dan diperbaiki melalui migration setelah review.
- Default privileges fungsi di schema public untuk creator role `postgres` dan `supabase_admin` memberikan EXECUTE kepada anon, authenticated, dan service_role. Fungsi baru yang dibuat oleh role tersebut dapat otomatis menjadi RPC publik; perlu migration hardening default privileges dan grant eksplisit untuk endpoint yang memang diperlukan.
- Fungsi SECURITY DEFINER yang diperiksa menggunakan `search_path = ''`, kecuali event-trigger function `rls_auto_enable()` yang menggunakan `pg_catalog`. Semua fungsi tetap perlu review authorization internal; 38 fungsi juga diperingatkan advisor sebagai executable oleh authenticated, tetapi warning ini tidak otomatis berarti bypass karena banyak RPC memang melakukan permission check internal.
- Supabase Security Advisor menyatakan 8 tabel tanpa policy, 9 anon SECURITY DEFINER functions, 38 authenticated SECURITY DEFINER functions, dan Auth Leaked Password Protection belum aktif. Belum ada perubahan ACL, function, default privileges, Auth settings, schema, migration, atau deployment.
- Tidak ada operasi tulis pada Supabase production. Semua tes sesi ini read-only atau dibungkus transaksi yang diakhiri ROLLBACK.
- Langkah berikutnya: review semua 9 anon-executable functions dan privilege default sebelum menyiapkan migration hardening. Khusus helper Storage, pertimbangkan memindahkannya ke schema non-exposed sambil mempertahankan akses fungsi dari policy Storage. Jangan menerapkan perubahan produksi sebelum rencana diuji dan disetujui.

## 2026-12-04 — Preferensi workflow dan audit RLS/RPC/SECURITY DEFINER

- Menambahkan `docs/assistant-workflow-preferences.md` sebagai catatan permanen preferensi kerja: inspeksi dan tes langsung melalui GitHub/Supabase dilakukan proaktif bila tersedia; utamakan pemeriksaan read-only/non-destruktif; minta output Android/Termux hanya untuk kondisi lokal yang tidak dapat diakses; tindakan produksi yang berisiko tetap memerlukan persetujuan eksplisit.
- Preferensi juga menetapkan bahwa setiap perubahan langsung pada GitHub harus disertai pembaruan `progress.md` dalam sesi yang sama, menggunakan versi dan blob SHA terbaru.
- Audit langsung Supabase production (SELECT/catalog + Supabase Security Advisor) menemukan 9 SECURITY DEFINER functions yang dapat dieksekusi anon menurut advisor; 4 fungsi PPDB/portal memiliki akses publik yang tampak memang disengaja berdasarkan migrasi (submit aplikasi, tracking, validasi undangan guru, create/finalize upload), sedangkan helper Storage `can_upload_admission_document(text)` dan `can_cleanup_admission_document_upload(text)` juga dapat dipanggil langsung melalui RPC meski dirancang sebagai helper policy Storage. `has_permission(text)` dan event-trigger function `rls_auto_enable()` turut muncul pada daftar advisor; perlu rekonsiliasi ACL katalog aktual terhadap migration.
- Seluruh SECURITY DEFINER public functions yang diperiksa memakai `search_path = ''`, kecuali `rls_auto_enable()` yang memakai `pg_catalog`; ini mengurangi risiko search_path hijacking. Tetap perlu audit otorisasi internal setiap RPC yang dapat dipanggil authenticated.
- Supabase Security Advisor juga melaporkan 8 tabel dengan RLS aktif tanpa policy: `admission_document_upload_authorizations`, `admission_rate_limit_buckets`, `admission_status_events`, `attendance_entries`, `attendance_entry_history`, `attendance_sessions`, `teacher_account_invitations`, dan `teacher_user_links`. Kondisi ini dapat disengaja untuk tabel privat selama tidak ada grant akses langsung; perlu verifikasi table grants dan dependensi RPC.
- Advisor melaporkan Leaked Password Protection Auth belum aktif. Catat sebagai rekomendasi konfigurasi, belum diubah.
- Dokumentasi Supabase terbaru menyatakan SECURITY DEFINER harus memakai search_path aman dan hak EXECUTE harus dibatasi sesuai fungsi; fungsi publik memang tidak dilindungi RLS sehingga privilege EXECUTE menjadi batas akses utama.
- Tidak ada DDL, perubahan ACL/policy, migration, row data, Auth, Storage, konfigurasi, atau deployment production. Semua pemeriksaan database bersifat read-only; tidak ada secret/backup/PII yang disimpan ke repository.
- Commit dokumentasi preferensi: `b783aa5d4ec7d6378402c2bac33ae742e09a852d`.
- Langkah berikutnya: selesaikan rekonsiliasi ACL efektif vs migration untuk fungsi SECURITY DEFINER dan table grants pada delapan tabel tanpa policy; uji apakah helper Storage yang terekspos dapat memberi informasi berlebih. Jangan mengubah production sebelum rencana perbaikan ditinjau dan disetujui.

## 2026-12-04 — Rekonsiliasi restore backup dengan GitHub dan Supabase production (read-only)

- Membandingkan `main` repository, README, dokumen arsitektur SaaS, migration SQL, dan metadata Supabase production `nofznzznzjsvnkrmzpwx` tanpa mengubah database.
- Riwayat migration production berisi 48 versi sampai `20261130120000_school_legal_accreditation`; cocok dengan 48 file migration yang menjadi sumber repository. Tidak ditemukan alasan untuk mengulang pemeriksaan daftar migration.
- Katalog production saat pemeriksaan: 39 tabel `public`, 27 tabel `auth`, 10 tabel `storage`; seluruh 39 tabel `public` mengaktifkan RLS; 99 policy public, 32 trigger public, 55 fungsi public. Catatan lama 38 tabel public perlu dianggap stale sampai direkonsiliasi; daftar live memuat 39 nama tabel.
- Konfirmasi dependensi restore dari database live dan migration: role `anon`, `authenticated`, `service_role` serta role admin Supabase tersedia; `public.handle_new_user()` adalah SECURITY DEFINER dan dipanggil trigger `auth.users`; 28 fungsi public merujuk `auth.uid()`, 3 merujuk `auth.users`, dan 1 merujuk `storage.objects`. `storage.objects` mempunyai trigger `protect_delete` dan `update_updated_at_column`; policy Storage memerlukan fungsi seperti `storage.foldername` dan helper public.
- Extension production mencakup `pg_stat_statements`, `pg_trgm`, `pgcrypto`, `supabase_vault`, `unaccent`, dan `uuid-ossp` (selain plpgsql). Target Termux PG18.7 sebelumnya hanya menyediakan lima extension non-core tersebut; `supabase_vault` tidak tersedia. Production adalah PostgreSQL 17.12 dan memakai schema/role Supabase terkelola (`auth`, `storage`, `realtime`, `vault`, dll.).
- Tiga bucket production terkonfirmasi: `media` publik (3 MiB), `public-docs` publik (10 MiB), dan `admission-docs` privat (2 MiB). Metadata bucket sesuai batas yang didokumentasikan di migration; Storage memiliki 23 objek.
- Kesimpulan: backup valid untuk melanjutkan uji pemulihan, tetapi full-fidelity restore Supabase tidak dapat dinyatakan siap pada PostgreSQL Termux polos karena komponen managed Supabase/`supabase_vault` tidak tersedia. Jalur aman berikutnya adalah uji restore aplikasi terisolasi dengan compatibility bootstrap yang eksplisit (roles, `auth.uid()`, tabel referensi Auth/Storage minimum) atau target Supabase-compatible; jangan menjalankan full restore membabi buta.
- Semua pemeriksaan Supabase sesi ini SELECT-only/metadata. Tidak ada DDL, migration, perubahan row, Auth, Storage, secret, atau deployment. Backup dan objek Storage tetap lokal; tidak ada file backup/data sensitif di repository.

## 2026-12-04 — Inventaris kompatibilitas ekstensi restore lokal

- Inventaris pg_available_extensions pada PostgreSQL Termux 18.7 menunjukkan lima ekstensi arsip tersedia (pg_stat_statements, pg_trgm, pgcrypto, unaccent, uuid-ossp), sedangkan supabase_vault tidak tersedia.
- TOC backup berisi schema terkelola Supabase (auth, extensions, graphql, graphql_public, pgbouncer, realtime, storage, supabase_migrations, vault) serta 980 entri. Target lokal bukan lingkungan Supabase dan tidak memiliki seluruh komponen/role terkelola.
- Keputusan keselamatan: tidak menjalankan full restore secara membabi buta. Tahap berikutnya memetakan objek schema public dan dependensi ke helper/role Supabase, lalu memilih uji restore lokal terisolasi yang batas keberhasilannya dinyatakan jelas. Full restore Supabase hanya dapat dibuktikan pada target kompatibel Supabase.
- Tidak ada perubahan pada database production, migration, Storage, Auth, atau deployment. Backup tetap lokal dan tidak dimasukkan ke repository.

## 2026-12-04 — Persiapan uji pemulihan backup PostgreSQL lokal

- Melanjutkan prosedur backup/restore yang sebelumnya didokumentasikan; pemeriksaan dilakukan pada PostgreSQL lokal native Termux, bukan pada Supabase production.
- Cluster PostgreSQL lokal versi 18 sudah berjalan pada port 55432 dengan `listen_addresses=''` dan Unix socket khusus di `$HOME/pg-restore-test/socket`; server menerima koneksi melalui socket.
- Daftar database lokal berhasil diperiksa. Database yang tersedia: `postgres`, `restore_validation`, `template0`, dan `template1`.
- Koneksi ke database `restore_validation` berhasil dikonfirmasi dengan `current_database() = restore_validation` dan `current_user = postgres`.
- Pemeriksaan struktur `restore_validation` selesai: query `pg_class`/`pg_namespace` hanya menampilkan objek internal `pg_toast` (39 indeks dan 39 tabel TOAST); tidak ditemukan schema/tabel aplikasi non-sistem. Database target dinyatakan kosong dari objek aplikasi dan siap menjadi target restore terisolasi.
- Pemeriksaan awal daftar TOC backup selesai: arsip berformat CUSTOM memiliki 980 entri, dibuat dari PostgreSQL 17.12 dengan pg_dump 18.6. Daftar awal menunjukkan schema Supabase terkelola (`auth`, `realtime`, `storage`, `graphql`, `vault`, dan lainnya), extension termasuk `supabase_vault`, serta fungsi yang bergantung pada helper Supabase. Karena target lokal PostgreSQL 18.7 bukan lingkungan Supabase, restore belum dijalankan; langkah berikutnya inventarisasi extension yang tersedia lokal dan kebutuhan extension/role pada arsip sebelum memilih strategi restore yang aman.
- Backup database produksi yang digunakan berada di penyimpanan lokal bersama Android: `Download/web-sekolah-restore/production-backup.dump`. Arsip sebelumnya telah lolos `pg_restore --list` dan pembacaan ke `/dev/null`; uji restore nyata masih menunggu.
- Backup file Storage terpisah telah diverifikasi sebelumnya (23 objek; seluruh checksum file objek valid). Backup database dan Storage tetap lokal dan tidak dimasukkan ke repository.
- Tidak ada koneksi tulis, DDL, migration, perubahan data, Storage, Auth, atau deployment pada Supabase production dalam tahap ini.
- Langkah berikutnya: tinjau daftar objek/extension pada arsip, lalu lakukan restore terisolasi ke `restore_validation` dengan `pg_restore --exit-on-error` dan simpan log serta exit code. Jika ada error terkait extension/komponen khusus Supabase, analisis log sebelum menentukan apakah restore dianggap berhasil.
- Batas keselamatan: jangan menjalankan restore ke production; jangan menghapus database lokal sebelum memeriksa isinya; jangan memasukkan connection string, password, token, atau data pribadi ke progress/repository.
 
## 2026-12-01 — Pemeriksaan Supabase production read-only dan peta migrasi tenant

- Koneksi langsung ke project Supabase `Web-Sekolah` (ref `nofznzznzjsvnkrmzpwx`), status ACTIVE_HEALTHY, PostgreSQL 17.12.0.
- Remote migration history berisi 48 versi sampai `20261130120000_school_legal_accreditation`; seluruh versi/nama cocok dengan 48 migration SQL yang diperiksa di repository.
- Catalog: 38 base tables public; seluruhnya RLS enabled, tidak ada FORCE RLS, dan belum ada kolom tenant_id/school_id.
- COUNT(*) agregat: users 3, roles 7, user_roles 3, school_settings 1, school_profiles 1, admissions_settings 1, departments 1, teachers 1, students 7, academic_years 1, class_groups 2, admission_applications 7, attendance_sessions 1, attendance_entries 2, storage.objects 23; hitungan lain dicatat di dokumen arsitektur.
- Storage: bucket media/public-docs public dan admission-docs private; tidak ada perubahan object/bucket. Fungsi SECURITY DEFINER dan FK global perlu tenant review per jalur.
- Memperbarui bagian 13 `docs/saas-multitenant-architecture.md` dengan bukti production, jumlah row, bucket, FK, risiko privileged RPC, urutan migrasi additive, safety gate, rollback, dan batas bukti.
- Seluruh operasi Supabase sesi ini read-only. Tidak ada DDL, migration, RLS/policy, Storage, Auth user, secret, data pribadi, atau deployment yang diubah. Backup restore belum diverifikasi.
- PR #61 tetap menjadi wadah dokumentasi/preflight; update ini menambah temuan produksi. Langkah berikutnya setelah review/merge: backup+restore test, detail audit function/policy/storage, lalu siapkan migration tenant foundation sebagai PR terpisah—belum diterapkan ke production.
 
## 2026-12-01 — Preflight produksi read-only dan pendalaman tenant impact

- PR #60 sudah dikonfirmasi pengguna merged. Pemeriksaan lanjutan memakai `main` commit `5942f5469beab7db945a9aefaf089acc` (merge commit PR #60).
- Memeriksa 48 file migration SQL pada tree repository dan memperjelas daftar tabel tenant-owned serta area domain: RBAC/platform, identitas sekolah, CMS, siswa/akademik, portal, absensi, PPDB, Storage.
- Memeriksa source query/session/layout/action secara lebih spesifik. Temuan penting: belum ada tenant resolver aktif (yang ditemukan `src/proxy.ts.off`), route publik masih global, query React `cache()` belum menerima tenant key, `getSchoolSettings/getSchoolProfile/getTheme` belum tenant-scoped, dan `my_access()`/session belum menerima tenant context.
- Menambahkan `supabase/diagnostics/tenant-migration-preflight-readonly.sql`: skrip SELECT-only untuk migration history presence, tabel/kolom, estimasi row, RLS, FK, unique constraints/index, policies, triggers, routine signatures, Storage buckets, dan agregat jumlah objek per folder awal. Tidak mengambil row PII, token, nama file, atau secret.
- Memperbarui `docs/saas-multitenant-architecture.md` dengan inventaris konkret, source impact, cache/routing implications, serta instruksi menjalankan preflight lewat Supabase Dashboard dari Android Chrome.
- Tidak ada query yang dijalankan terhadap Supabase production; tidak ada DDL, migration, data, Storage, secret, atau deployment yang diubah. Preflight harus dijalankan pengguna di Dashboard dan hasilnya diperiksa sebelum migration tenant dibuat.
- Langkah berikutnya: pengguna menjalankan skrip read-only dan mengirim hasil result set (boleh ekspor CSV atau salin teks). Dari hasil tersebut susun mapping produksi final, migration additive/backfill, serta rollback dan estimasi dampak.

## 2026-12-01 — Analisis kesiapan SaaS multi-sekolah (arsitektur A)

- Melanjutkan keputusan arsitektur A: satu aplikasi, satu backend Supabase bersama, dan banyak tenant sekolah dengan isolasi data di PostgreSQL RLS/Storage. Analisis didokumentasikan di `docs/saas-multitenant-architecture.md`.
- Basis pemeriksaan repository: `main` commit `5cd399d57702844f801df2f80ff5643c79de2c97` (merge PR #59, 2026-11-30). Inventaris membaca seluruh file SQL migration yang ada serta titik utama session/RBAC, query publik/sekolah, Storage, fitur sekolah/siswa/kelas/absensi/PPDB, dan database test fixture.
- Temuan skema utama: identitas sekolah dan PPDB masih singleton (`id=true`); RBAC role/user_role dan activity log masih global; CMS, siswa/kelas/enrollment, portal siswa/guru, absensi, PPDB, dokumen dan rate limit belum memiliki tenant key; beberapa slug/NIS/nomor aplikasi memakai unique global; Storage media masih memakai prefix modul tanpa tenant.
- Dokumen mencatat inventory tabel dan relasi, peta dampak source code, desain tenant/membership/domain/invitation, role platform terpisah, pola helper RLS konseptual, onboarding owner dengan password ditetapkan sendiri, strategi Storage prefix, urutan expand-and-contract, rollback gate, serta test plan dua tenant.
- Catatan batas bukti: inspeksi ini hanya repository GitHub. Migration history remote, row count production, mapping user aktual, objek Storage, backup restore, dan status deploy tiap migration **belum diverifikasi**. Database test runner saat ini memakai fixture dan mock permission; belum membuktikan isolasi dua tenant di Supabase hosted.
- Tidak ada perubahan kode aplikasi, SQL migration aktif, Supabase production, Storage, secret, atau deployment. Tidak ada migration tenant yang dibuat/dijalankan.
- Langkah berikutnya: inventaris production read-only dan rekonsiliasi migration history/backup/Storage, setelah itu desain migration fondasi tenant additive dan backfill satu sekolah existing. Jangan menghapus policy lama atau melakukan cutover sebelum suite dua tenant, rollback, backup restore, dan approval.

## 2026-11-29 — PPDB: retensi dan pembersihan counter rate limit
- Menambahkan fungsi cleanup yang hanya menghapus bucket rate-limit yang tidak aktif lebih dari 48 jam, maksimal 5.000 baris per eksekusi (batas parameter 20.000), memakai row locking SKIP LOCKED agar aman saat ada pemanggilan bersamaan.
- Eksekusi dibatasi ke role service_role; anon/authenticated tidak dapat memanggil fungsi.
- Menambahkan skrip operasional idempotent untuk menjadwalkan cleanup tiap jam melalui pg_cron. Skrip ini harus dijalankan operator setelah extension pg_cron tersedia; migration tidak otomatis mengaktifkan extension atau membuat jadwal.
- Regression database tests mencakup retention cutoff, batas batch, dan permission. Belum ada deployment migration atau pengaturan scheduler ke Supabase production; rekonsiliasi migration history, backup, dan persetujuan eksplisit tetap wajib.

## 2026-11-29 — PPDB: pembatasan percobaan publik
- Menambahkan fixed-window rate limit di database untuk submit (maks. 5/jam per alamat jaringan dan 3/jam per nomor wali) serta tracking (maks. 30/menit per jaringan dan 10/menit per nomor pendaftaran).
- RPC memperoleh IP dari header ingress PostgREST (x-real-ip, fallback x-forwarded-for); jika konteks jaringan hilang/tidak valid, request ditolak. Identifier jaringan, nomor kontak, dan nomor pendaftaran tidak disimpan mentah pada tabel counter—hanya digest SHA-256; tabel dan helper tidak dapat diakses role publik.
- Regression database tests mencakup batas IP/nomor wali/nomor pendaftaran, penolakan tanpa IP ingress, dan privasi counter. UI menampilkan pesan saat percobaan tracking dibatasi.
- Belum ada deployment Supabase production. Bucket lama masih memerlukan kebijakan retensi/pembersihan terjadwal sebelum trafik publik skala besar; jangan deploy tanpa rekonsiliasi migration history, backup, dan persetujuan eksplisit.

## 2026-11-29 — PPDB: riwayat perubahan status pendaftaran\n- Menambahkan tabel riwayat status privat yang mencatat status awal dan setiap transisi status melalui trigger database; data bersifat append-only dari jalur aplikasi dan tidak memuat PII/catatan internal.\n- RPC pelacakan dengan token rahasia kini mengembalikan riwayat status minimal agar pendaftar dapat melihat perkembangan pengajuan, tanpa membuka akses tabel riwayat secara langsung.\n- Menambahkan regression coverage migration, hak akses, dan urutan status. Tidak ada provider email/notifikasi eksternal dan tidak ada perubahan Supabase production.\n- Browser QA halaman pelacakan menunggu preview deployment.\n\n## 2026-11-29 — PPDB: pelacakan status mandiri dengan token privat
- Menambahkan kredensial pelacakan acak 256-bit untuk setiap pengajuan; token mentah hanya tampil sekali di halaman konfirmasi, disimpan di URL fragment sementara, lalu dihapus dari address bar setelah dibaca browser.
- Database hanya menyimpan SHA-256 digest token; RPC pelacakan publik memverifikasi nomor+token dan hanya mengembalikan nomor pendaftaran, status, serta timestamp tanpa nama, kontak wali, alamat, atau catatan internal.
- Menambahkan halaman publik `/ppdb/lacak` dengan input token bertipe password dan hasil status yang hanya dirender setelah RPC berhasil; status tidak dapat dipalsukan melalui query URL.
- Menambahkan migration dan regression tests database/unit. Tidak ada perubahan Supabase production; migration tetap menunggu jalur deployment resmi.
- Browser QA belum dilakukan dan tetap menjadi verifikasi setelah PR.

## 2026-11-29 — PPDB: regression coverage database dan guard alur status
- Audit setelah PR #48 menemukan migration intake PPDB belum tercantum pada `tests/database/run.sql`; CI database sebelumnya belum benar-benar menerapkan migration tersebut.
- Menambahkan migration PPDB dan migration guard status ke database test runner, serta melengkapi fixture `departments.is_published` agar sesuai kontrak migration aplikasi.
- Regression assertions mencakup status tertutup secara default, submit publik hanya melalui RPC, privasi tabel pendaftar, hak verifikasi terpisah dari keputusan akhir, urutan submitted → verified → accepted/rejected/waitlisted, dan larangan mengubah status terminal.
- Tidak ada perubahan Supabase production. Browser QA buka/tutup pendaftaran, submit publik, daftar admin, dan perubahan status tetap menunggu konfirmasi pengguna.

## 2026-11-28 — PR #47 merged; PPDB online intake tahap pertama
- PR #47 regression tests penanganan count dashboard sudah merged setelah pengguna mengonfirmasi CI hijau.
- Tahap berikutnya membangun intake PPDB/SPMB: pendaftaran publik tertutup secara default, dibuka melalui pengaturan petugas, data privat hanya dapat dibaca petugas berizin, dan status pengajuan dikelola dari dashboard.
- Formulir awal mengumpulkan identitas calon siswa, asal sekolah, pilihan program, dan kontak wali. Belum ada unggah dokumen atau pelacakan status publik.
- Migration hanya ditambahkan ke repository/PR; belum diterapkan ke Supabase production. Perlu rekonsiliasi migration history, backup, dan persetujuan eksplisit sebelum deploy database.

## 2026-11-28 — PR #46 merged dan browser QA dashboard/halaman publik
- PR #46 sudah merged ke `main`; pengguna mengonfirmasi CI hijau dan browser QA untuk dashboard admin serta halaman publik Siswa/PPDB berjalan normal.
- Dashboard menampilkan statistik sesuai permission, membedakan hasil nol dari error query, dan menyediakan akses cepat. Halaman publik `/siswa` dan `/ppdb` sudah tersedia; PPDB masih berupa halaman informasi, belum menerima formulir pendaftaran.
- Tahap lanjutan: regression test untuk penanganan count dashboard (hasil sukses, nol, error Supabase, dan exception saat query dibuat/dijalankan).
- Tidak ada perubahan migrasi atau database production.

## 2026-11-28 — Penanganan kegagalan pemuatan riwayat absensi siswa
- Audit menemukan halaman Portal Siswa mengubah hasil RPC `my_student_attendance()` yang gagal menjadi array kosong, sehingga gangguan database/RPC tampil seolah-olah siswa memang belum memiliki riwayat.
- Menambahkan pemodelan hasil yang membedakan kondisi error, kosong yang sah, dan data tersedia; halaman menampilkan pesan gagal muat khusus saat RPC error.
- Regression tests mencakup ketiga kondisi tersebut.
- Tidak ada perubahan migrasi atau database production. CI dan browser QA menunggu.

## 2026-11-28 — Validasi tanggal kalender modul absensi
- Audit menemukan filter tanggal harian admin hanya memeriksa pola teks, sehingga tanggal mustahil seperti `2026-02-31` dapat diteruskan ke RPC.
- Menambahkan helper kalender bersama yang memvalidasi tanggal nyata, menolak tahun `0000`, dan tetap menangani tahun empat digit awal seperti `0001`.
- Halaman admin, halaman Ruang Guru, dan server action guru memakai helper yang sama; regression tests mencakup tahun kabisat, tanggal tidak valid, batas tahun, dan format malformed.
- PR #42 sudah dikonfirmasi hijau, merged, dan uji browser login guru normal oleh pengguna. PR perbaikan tanggal absensi ini menunggu CI.
- Tidak ada migrasi atau akses/perubahan database production. Browser QA absensi tetap terpisah dari CI.

## 2026-11-28 — Validasi tahun pada filter rekap absensi
- Filter bulan rekap dan endpoint ekspor menolak tahun `0000`, yang lolos format kalender JavaScript tetapi tidak valid untuk tipe tanggal PostgreSQL.
- Regression route tests mencakup `0000-01` dan `0000-12`; halaman admin memakai fallback bulan berjalan untuk parameter tidak valid.
- Tidak ada perubahan migrasi atau database production.

## 2026-11-28 — Hardening formula injection CSV dengan Unicode whitespace
- Audit ekspor CSV menemukan mitigasi formula injection hanya mengenali whitespace/control ASCII di awal nilai.
- Guard kini memakai whitespace Unicode JavaScript (`\\s`) agar prefix formula setelah NBSP, ideographic space, atau BOM juga dinetralkan.
- Regression unit tests menambahkan ketiga karakter tersebut; belum mengklaim CI atau browser QA sebelum hasil pipeline/unduhan diverifikasi.

## 2026-11-28 — Validasi payload RPC absensi pada database
- RPC `save_class_attendance` kini menolak payload NULL/non-array, elemen non-object, ID siswa kosong, siswa duplikat, status di luar domain, dan catatan lebih dari 500 karakter.
- Regression database tests memanggil RPC secara langsung untuk membuktikan validasi tidak bergantung pada server action/UI.
- Perubahan menggunakan migration baru yang mempertahankan signature RPC; belum diterapkan ke Supabase production dan memerlukan pemeriksaan migration history, backup, serta persetujuan eksplisit.

## 2026-11-28 — Hardening input server action absensi guru
- Audit menemukan server action guru hanya memeriksa pola tanggal, mengabaikan ID siswa malformed, dan menyerahkan status/catatan tanpa validasi bentuk di boundary aplikasi.
- Server action kini memvalidasi tanggal kalender nyata, status yang diizinkan, UUID siswa, duplikasi field siswa, serta batas catatan 500 karakter sebelum akses database.
- Regression test baru mencakup validasi, autentikasi/permission, payload draft, dan urutan save-then-submit.
- Tidak ada perubahan skema, migrasi, atau akses database production. CI PR akan menjadi bukti verifikasi otomatis; browser QA tetap terpisah.

## 2026-11-28 — Validasi input lock/unlock absensi
- Audit menemukan server action menganggap setiap nilai `locked` selain `true` sebagai perintah unlock. Server kini hanya menerima nilai eksplisit `true` atau `false`.
- Alasan unlock dibatasi 5–500 karakter; alasan lock opsional tetapi juga dibatasi maksimal 500 karakter.
- Regression test menolak nilai state tidak dikenal dan alasan terlalu panjang. Perubahan kode produksi terbatas pada validasi server-side; tidak ada migrasi atau akses database production.
- PR dan hasil CI masih menunggu.

## 2026-11-28 — Regression test aksi admin absensi
- Menambahkan `tests/unit/attendance-admin-actions.test.ts` untuk menguji validasi UUID/status/alasan, autentikasi, permission `attendance:correct` dan `attendance:lock`, payload RPC koreksi, normalisasi note/reason, serta alur lock/unlock.
- Perubahan hanya berupa regression tests dan dokumentasi; tidak ada perubahan kode produksi, migrasi, atau akses database production.
- CI PR masih menunggu. Browser QA koreksi dengan alasan dan lock/unlock tetap harus dilakukan terpisah.

## 2026-11-28 — PR #31 merged; regression coverage ekspor CSV
- PR #31 tes isolasi riwayat absensi Portal Siswa sudah merged ke `main`; merge commit `6a2b08df11521eb524aa86325570ee3cafedb244`. Pengguna mengonfirmasi PR sukses.
- Test memastikan akun siswa hanya membaca riwayatnya sendiri dan hanya sesi `submitted`/`locked`, bukan `draft`.
- Pekerjaan berikutnya pada PR #32: unit test route ekspor CSV untuk autentikasi, permission `attendance:view_all`, validasi bulan, pemanggilan RPC sesuai bulan, header unduhan, dan penanganan error yang tidak membocorkan detail database.
- PR #32 hanya menambah test dan dokumentasi; tidak ada migrasi atau perubahan Supabase production.

# Progress Pengembangan Website Sekolah

> Dokumen serah terima kerja. Baca sebelum melanjutkan dan perbarui setiap kali ada perubahan kode, database, konfigurasi, keputusan arsitektur, atau hasil pengujian.

## Status saat ini

## 2026-11-28 — PR #30 merged; student attendance history regression coverage
- PR #30 sudah merged ke `main` dengan merge commit `ca05bf06d12fb2199ec5885b982bc47deaac570f`; pengguna mengonfirmasi PR sukses.
- Rekap bulanan kini memiliki regression assertion bahwa sesi draft tidak dihitung; distribusi status dan persentase tetap berasal dari sesi final.
- Tindak lanjut: uji RPC riwayat absensi Portal Siswa agar hanya menampilkan sesi submitted/locked milik akun siswa yang terhubung; tidak ada migrasi atau perubahan Supabase production.


## 2026-11-28 — PR #29 merged: attendance RPC lifecycle tests
- PR #29 sudah merged ke `main` dengan merge commit `f45800aeff56e0ca512f9cabd7b506ea1090cad6`; pengguna mengonfirmasi CI #427 hijau sebelum merge.
- Database integration tests sekarang mencakup roster wali kelas, draft parsial yang tidak dapat dikirim, submit lengkap, larangan edit guru setelah submit, koreksi admin beserta audit nilai lama/baru dan alasan, serta lock/unlock dan larangan koreksi saat terkunci.
- Perubahan PR #29 hanya tests dan dokumentasi; tidak ada migrasi baru, akses/perubahan Supabase production, atau deployment database.
- Tindak lanjut berikutnya: tambah regression assertion bahwa rekap bulanan mengabaikan sesi draft; browser QA koreksi/lock, riwayat Portal Siswa, rekap bulanan, dan CSV tetap menunggu.


- **Tanggal pembaruan:** 2026-11-28.
- Browser QA happy-path undangan guru dikonfirmasi pengguna: undangan dibuat, OTP berhasil diverifikasi, dan akun berhasil masuk ke `/ruang-guru`. PR #27 memperbaiki kontrol tanggal absensi guru dan petunjuk penugasan wali kelas. PR #28 sudah merged; pengguna mengonfirmasi seluruh browser test untuk form penempatan siswa dan tampilan menu Kelas berhasil.
- PR #17 ekspor CSV absensi bulanan sudah merged (merge commit `081527840df3ac1229af7fdffe1b7d42e031ea5d`); pengguna mengonfirmasi CI hijau. Browser QA unduhan masih tertunda.
- PR #18 regression test lifecycle withdrawn sudah merged (merge commit `42b884b39db0b2c4a94ccf540edd36c1f7954d9d`); CI #393 sukses. Browser QA alur withdrawn masih tertunda.
- **Branch utama:** `main`; PR #12 (modul absensi), PR #13 (pemilihan tanggal absensi guru), PR #14 (idempotensi migrasi arsip siswa), PR #15 (pembaruan dokumentasi QA), dan PR #16 (rekap bulanan absensi), PR #17 (ekspor CSV), dan PR #18 (regression test lifecycle withdrawn) sudah merged. Merge commit PR #13: `db742ce0f6ba4b3ab546435f0826dfa40cd6c7b3`; PR #14: `01d3b0a3171c333a5c97b88cc222c6f9c511a3e5`.
- **CI:** PR #12 (run #367), PR #13 (termasuk run #371), dan PR #14 (run #370) dikonfirmasi pengguna seluruhnya hijau sebelum merge.
- **Tahap fungsional:** website publik/CMS, administrasi siswa/kelas/tahun ajaran/lifecycle, onboarding Portal Siswa, dan tahap pertama Modul Absensi Siswa. Browser QA admin pada 2026-11-28 mengonfirmasi tab Absensi tampil dan rekap harian termuat; koreksi serta lock/unlock belum diuji. Pengguna mengonfirmasi PR #16 sudah merged dan migrasi rekap bulanan sudah dideploy.
- **Portal Siswa:** pengguna mengonfirmasi simulasi pendaftaran berhasil dan akun dapat login pada 2026-11-27. Item pengujian pendaftaran Portal Siswa dihapus dari daftar deferred; cakupan konfirmasi tidak berarti seluruh edge-case sudah diuji.
- **Modul Absensi:** migrasi `20261127330000_student_daily_attendance.sql`, UI guru, rekap/koreksi admin, dan tampilan riwayat Portal Siswa sudah masuk main. Browser QA guru/admin/siswa masih tertunda.
- **Perbaikan lanjutan absensi:** pemilih tanggal guru (hari ini hingga 7 hari kalender sebelumnya), validasi server, dan retensi tanggal setelah submit/error sudah merged melalui PR #13.
- **Rancangan dan keputusan domain:** `docs/attendance-module-design.md`.
- **Daftar tertunda:** `docs/known-issues-and-deferred.md`.
- **Database production:** status migrasi dasar absensi perlu direkonsiliasi dengan migration history remote; pengguna sudah mengonfirmasi migrasi rekap bulanan deployed. Jangan jalankan SQL/db push tanpa pemeriksaan history, backup, dan persetujuan eksplisit. Jangan sentuh project Supabase kedua.
- **Deployment aplikasi:** Cloudflare Workers/OpenNext (`wrangler.jsonc`).
- **Aturan kerja:** jangan mengklaim build/typecheck/test/migrasi/browser QA berhasil tanpa bukti.

## Ringkasan arsitektur

- Next.js App Router + TypeScript + Tailwind CSS 4.
- Supabase PostgreSQL/Auth/Storage dengan Row Level Security (RLS) dan Role-Based Access Control (RBAC).
- Query publik berada di `src/features/content/public-queries.ts` dan menggunakan `createPublicClient()` dengan anon key.
- Route website publik berada di `src/app/(public)/`; route administrasi berada di `src/app/admin/`.
- Fitur/domain berada di `src/features/`; integrasi Supabase, autentikasi, RBAC, dan storage berada di `src/lib/`.
- Migrasi database ditambahkan sebagai file baru dan diterapkan berurutan. Jangan mengubah migrasi lama yang mungkin sudah diterapkan.

## Pekerjaan selesai

### Fondasi dan keamanan
- Fondasi RBAC, role, permission, user profile, dan RLS tersedia melalui migrasi.
- Storage buckets dan activity log tersedia melalui migrasi.
- Identitas sekolah dan profil sekolah memiliki alur pengelolaan.
- Pengujian fase 3D sebelumnya dilaporkan lulus: 6 skenario lolos, 0 gagal.
- Prinsip keamanan: query publik menggunakan anon client; data tulis harus dilindungi RLS dan permission, bukan hanya disembunyikan di UI.

### Website publik
- Beranda dinamis, profil sekolah, kontak, metadata publik, dan robots.
- Halaman Guru dan Jurusan.
- Berita dan detail berita: `/berita`, `/berita/[slug]`.
- Pengumuman dan detail pengumuman: `/pengumuman`, `/pengumuman/[slug]`.
- Galeri dan detail album: `/galeri`, `/galeri/[slug]`.
- Prestasi dan detail: `/prestasi`, `/prestasi/[slug]`.
- Agenda mendatang/berlangsung dan detail: `/agenda`, `/agenda/[slug]`.
- Halaman daftar menyediakan empty state ketika belum ada konten publik.
- Agenda publik menampilkan kegiatan yang belum berakhir (akan datang atau sedang berlangsung), statusnya published, dan waktu publikasinya sudah tiba. Waktu detail ditampilkan dalam zona Asia/Jakarta.

### Fondasi konten database

| Migrasi | Isi | Status penerapan |
|---|---|---|
| `20261124100000_public_content_foundation.sql` | departments, teachers, news_categories, news, announcements | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124110000_default_teacher_unpublished.sql` | Default guru tidak langsung tampil | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124120000_public_galleries.sql` | galleries, gallery_images | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124130000_public_achievements.sql` | achievements + permission publish | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124140000_public_events.sql` | events + permission events:publish | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124150000_content_publication_guard.sql` | Penguatan RLS publish News, Announcements, dan Galleries | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124160000_announcement_publish_permission.sql` | Mendaftarkan permission `announcements:publish` yang dipakai policy RLS | Pending — belum diterapkan |

Semua konten publik mengikuti status publikasi dan waktu tayang. Operasi tulis harus mengikuti permission RBAC masing-masing modul.

## Audit struktur proyek — 2026-11-24

- README dan progress diperiksa terhadap branch `main`, termasuk tree route, konfigurasi package, navigasi, query publik, dan migrasi.
- Struktur domain dan pemisahan route publik/admin sudah terbentuk dan konsisten.
- Temuan awal: navigasi admin mencantumkan banyak modul yang belum memiliki route. Setelah tahap CMS Berita, route admin yang tersedia adalah `/admin`, `/admin/identitas`, `/admin/profil`, `/admin/pengaturan`, dan `/admin/berita`. Menu yang belum memiliki route kini disembunyikan dari sidebar.
- `publicNav` mencantumkan Siswa dan PPDB/SPMB, sementara route publik untuk beberapa menu itu belum terlihat di tree saat audit.
- README sebelumnya belum menyebut migrasi Galeri, Prestasi, dan Agenda; ringkasan database sudah diperbarui.
- Catatan progress lama memuat langkah yang sudah kedaluwarsa dan baris literal `\\n`; dokumen ini menggantinya dengan status yang diselaraskan terhadap tree terbaru.

## Perubahan terbaru

### 2026-11-24 — Agenda Sekolah
- Menambahkan migrasi `20261124140000_public_events.sql` untuk tabel `events`, indeks publikasi, trigger `updated_at`, validasi waktu mulai/selesai, URL pendaftaran HTTPS, serta RLS publik/staf.
- Menambahkan permission `events:publish`; create/update/delete dan publikasi dilindungi permission RBAC.
- Menambahkan tipe `PublicEvent`, `getPublicEvents`, dan `getPublicEventBySlug` di `src/features/content/public-queries.ts`.
- Menambahkan `/agenda` untuk agenda mendatang dan `/agenda/[slug]` untuk detail kegiatan.
- Detail agenda memuat waktu, lokasi, gambar, deskripsi, dan tautan pendaftaran bila tersedia.
- Waktu detail diformat dengan zona `Asia/Jakarta`.
- Commit migrasi: `16b4e96`; query: `071ebcb`; filter agenda mendatang: `dc62218`; daftar publik: `066a739`; detail: `272e96d`; format zona waktu: `3475d54`.
- README diperbarui pada commit `1048ba7`.
- Pengujian typecheck/lint/test setelah perubahan Agenda belum dijalankan atau dikonfirmasi. Migrasi Agenda belum dikonfirmasi diterapkan ke Supabase.

### 2026-11-24 — Prestasi Sekolah
- Menambahkan migrasi `20261124130000_public_achievements.sql` untuk tabel `achievements`, indeks, trigger, validasi tingkat/status/tanggal, serta RLS.
- Menambahkan permission `achievements:publish`; operasi tulis mengikuti permission RBAC.
- Menambahkan query publik daftar dan detail prestasi.
- Menambahkan `/prestasi` dan `/prestasi/[slug]`.
- Commit migrasi: `8caa738`; query: `c409ca0`; daftar: `d379a61`; detail: `79f8fef`.
- Pengguna mengonfirmasi `pnpm typecheck`, `pnpm lint`, dan `pnpm test` lolos setelah tahap ini.

### 2026-11-24 — Perbaikan query Galeri
- Menghapus blok import duplikat `server-only`, `cache`, dan `createPublicClient` pada `src/features/content/public-queries.ts`.
- Commit perbaikan: `952f32e`; catatan dokumentasi sebelumnya: `42c6789`.

### 2026-11-24 — Galeri Sekolah
- Menambahkan migrasi `20261124120000_public_galleries.sql` untuk `galleries` dan `gallery_images`, termasuk RLS dan permission.
- Menambahkan query publik album dan detail album.
- Menambahkan `/galeri` dan `/galeri/[slug]`.
- Commit migrasi: `260909f`; query: `a287b3f`; daftar: `cd89db6`; detail: `aa70729`; catatan progress: `ff91217`.

### 2026-11-24 — Berita dan Pengumuman
- Menambahkan query publik dan halaman daftar/detail berita serta pengumuman.
- Commit query: `648f858`; berita: `dd92fdf`, `776e8bb`; pengumuman: `673f491`, `eab72bb`.

### 2026-11-24 — Guru dan Jurusan
- Menambahkan query publik dan halaman `/guru`, `/jurusan`.
- Menambahkan migrasi default guru tidak dipublikasikan.
- Commit query: `b91180c`; Guru: `d900580`; Jurusan: `2596efd`; migrasi default: `baa74fe`; perapian kartu: `d00f30b`.

## Temuan dan tindak lanjut

1. Lanjutkan CMS Pengumuman; pertahankan pola validasi, server permission, activity log, RLS, dan dokumentasi progress.
2. Terapkan migrasi Supabase secara berurutan dan konfirmasi hasilnya. Verifikasi RLS menggunakan sesi anon dan akun dengan permission berbeda.
3. Setelah CMS Berita lolos, implementasikan CMS Pengumuman, Galeri, Prestasi, Agenda, Guru, dan Jurusan secara bertahap.
4. Audit serta sinkronkan menu publik yang belum memiliki route (misalnya Siswa dan PPDB/SPMB) sebelum dianggap siap.
5. Lakukan build Cloudflare/OpenNext dan pengujian browser responsif serta aksesibilitas setelah rangkaian halaman publik dan admin stabil.

## Catatan yang belum diverifikasi

- Penerapan migrasi konten, Galeri, Prestasi, Agenda, dan penguatan RLS publikasi pada Supabase aktif.
- Typecheck/lint/test setelah perubahan Agenda.
- Build Cloudflare/OpenNext.
- Pengujian browser untuk responsivitas, aksesibilitas, dan perilaku seluruh tautan navigasi.
- Ketersediaan data konten produksi dan validasi alur publikasi dari panel admin.


## 2026-11-24 — Tahap Admin CRUD dan Publikasi (modul pertama: Berita)

- Pengguna mengonfirmasi seluruh pemeriksaan Agenda sebelumnya lolos.
- Audit menemukan halaman admin yang tersedia masih terbatas dan sebagian besar tautan navigasi admin belum memiliki route.
- Audit keamanan menemukan kebijakan RLS News dan Announcements lama belum mensyaratkan permission `:publish` saat status diubah menjadi `published`; kebijakan insert Galeri juga belum mensyaratkan permission publikasi.
- Menambahkan migrasi `20261124150000_content_publication_guard.sql` untuk memperketat RLS News, Announcements, dan Galeri. Commit: `6acb18a`.
- Menambahkan validasi berita (Zod), server actions create/update/delete, pemeriksaan permission pada server, pencatatan activity log, dan revalidasi route. Commit schema: `ff25c16`; actions: `881dcfe`.
- Menambahkan editor berita dengan dukungan draft, publish, arsip, serta penjadwalan waktu Asia/Jakarta. Commit: `27fc102`.
- Menambahkan halaman daftar berita, tambah berita, edit berita, dan kontrol hapus dengan konfirmasi. Commit: `aa335c4`, `0204365`, `4a6cf5d`, `1a2f6ff`.
- Menambahkan penyaringan navigasi admin berdasarkan permission dan menyembunyikan modul yang belum memiliki route admin aktif agar tidak ada tautan mati. Commit: `2e99797`, `98e38ce`, `2dd1b04`, `884ecac`, `1972285`.
- Menambahkan unit test validasi schema berita. Commit: `ebfe419`.
- Perbaikan import tak terpakai pada halaman daftar berita: `d13e3d9`.
- Status pengujian perubahan CMS ini: pengguna mengonfirmasi `pnpm typecheck`, `pnpm lint`, dan `pnpm test` semuanya lolos (2026-11-24). Asisten tidak menjalankan tes secara lokal.
- Status migrasi `20261124150000_content_publication_guard.sql`: belum dikonfirmasi diterapkan ke Supabase.
- Modul Berita dinyatakan lolos pemeriksaan oleh pengguna. Tahap selanjutnya: gunakan pola yang sama untuk Pengumuman, kemudian Galeri, Prestasi, Agenda, Guru, dan Jurusan. Jangan menambahkan menu admin baru sebelum route dan permission guard modul tersedia.


## Panduan penerapan migrasi Supabase (belum dijalankan/dikonfirmasi)

Pengguna belum pernah mengonfirmasi penerapan migrasi konten. Status semua migrasi di tabel di atas tetap **Belum dikonfirmasi**. Tes aplikasi yang lolos tidak membuktikan migrasi database sudah diterapkan.

### Jalur yang direkomendasikan: Supabase CLI

1. Pastikan proyek Supabase yang benar dipilih dan pengguna memiliki akses.
2. Dari root repository, login CLI: `pnpm dlx supabase login` (atau gunakan instalasi Supabase CLI yang sudah tersedia).
3. Hubungkan folder proyek ke project Supabase yang benar: `pnpm dlx supabase link --project-ref <PROJECT_REF>`. Project ref dapat dilihat di Dashboard Supabase → Project Settings → General. Jangan menaruh access token atau database password di Git.
4. Periksa riwayat migrasi pada proyek Supabase remote (bukan local stack): `pnpm dlx supabase migration list --remote`. Tanpa `--remote`, CLI mencoba menghubungi database lokal di `127.0.0.1:54322` dan dapat gagal bila Docker/local stack tidak berjalan.
5. Jika riwayat remote cocok dan belum ada migrasi tertunda yang tidak dikenal, jalankan `pnpm dlx supabase db push`.
6. Periksa output CLI. Jika ada perbedaan riwayat, migrasi yang sudah pernah dijalankan secara manual, atau error, **berhenti** dan audit dahulu; jangan menjalankan ulang SQL secara membabi buta dan jangan memakai `migration repair` tanpa memastikan keadaan database.
7. Setelah berhasil, jalankan kembali tes integrasi yang relevan dan konfirmasi tanggal, project ref (boleh disamarkan), serta daftar migrasi yang berhasil. Baru ubah status migrasi di dokumen ini menjadi diterapkan.

**Penting:** jangan menjalankan seluruh file SQL secara manual di SQL Editor jika nanti akan mengelola migrasi dengan CLI, karena eksekusi manual tidak otomatis mencatat versi tersebut pada tabel riwayat migrasi CLI. Jika migrasi sebelumnya memang sudah dijalankan manual, hentikan dulu sebelum `db push`; kita perlu menyelaraskan riwayat secara hati-hati.

### Urutan migrasi konten yang harus diperiksa

- `20261124100000_public_content_foundation.sql`
- `20261124110000_default_teacher_unpublished.sql`
- `20261124120000_public_galleries.sql`
- `20261124130000_public_achievements.sql`
- `20261124140000_public_events.sql`
- `20261124150000_content_publication_guard.sql`

Migrasi fondasi sebelumnya (RBAC, akses, storage/activity log, identitas sekolah) juga harus tercatat pada database target. Jangan menganggap daftar di atas sebagai keseluruhan migrasi proyek.


### Bukti pemeriksaan migrasi remote — 2026-11-24

Pengguna menjalankan `pnpm dlx supabase migration list --remote` pada proyek production `Web-Sekolah` (project ref `nofznzznzjsvnkrmzpwx`). Output menunjukkan:

- Lima migrasi fondasi tercatat sama pada Local dan Remote: `20261123091127`, `20261123100631`, `20261123101642`, `20261123133817`, `20261123134224`.
- Enam migrasi konten belum memiliki timestamp Remote: `20261124100000`, `20261124110000`, `20261124120000`, `20261124130000`, `20261124140000`, `20261124150000`.
- Kesimpulan: enam migrasi tersebut pending berdasarkan riwayat CLI remote. Belum ada bukti bahwa skema konten telah dibuat di production.
- CLI melewati `.gitkeep` karena bukan file migrasi SQL; ini aman diabaikan.
- Peringatan pnpm native binary dan pemberitahuan versi CLI lebih baru bukan penyebab kegagalan; perintah remote berhasil terhubung.
- Langkah berikutnya: sebelum `supabase db push`, tinjau keenam file SQL, pastikan target project benar dan lakukan backup database production. Setelah itu jalankan push secara sadar, tinjau output, lalu ulangi `pnpm dlx supabase migration list --remote` untuk memastikan semua versi tercatat.

### Review SQL migrasi pending — 2026-11-24

- Keenam file migrasi pending (`20261124100000` sampai `20261124150000`) dibaca dari branch `main`.
- Isi utama: membuat tabel konten dan akademik, indeks, trigger `updated_at`, grants, RLS policies, menambah permission publikasi, mengubah default `teachers.is_published`, dan memperketat policy publikasi.
- Tidak ditemukan perintah `drop table`, `truncate`, atau penghapusan massal data pada keenam file yang ditinjau.
- Migrasi `20261124150000` menggunakan `drop policy if exists` untuk mengganti policy RLS; ini menghapus policy bernama tersebut lalu membuat policy penggantinya, bukan menghapus tabel/data.
- Review isi SQL bukan pengganti backup atau verifikasi skema live. Sebelum push ke production, lakukan backup dan preview migrasi jika CLI mendukung `--dry-run`; jangan lanjut jika preview menampilkan versi yang tidak diharapkan.

### Dry-run penerapan migrasi production — 2026-11-24

- Pengguna menjalankan `pnpm dlx supabase db push --remote --dry-run` terhadap project production `nofznzznzjsvnkrmzpwx`.
- Dry-run berhasil dan menampilkan tepat enam migrasi pending yang diharapkan: `20261124100000_public_content_foundation.sql`, `20261124110000_default_teacher_unpublished.sql`, `20261124120000_public_galleries.sql`, `20261124130000_public_achievements.sql`, `20261124140000_public_events.sql`, `20261124150000_content_publication_guard.sql`.
- Output secara eksplisit menyatakan migrasi tidak didorong ke database. Jadi sampai bukti push aktual tersedia, keenam migrasi tetap berstatus pending/belum diterapkan.
- Langkah aman berikutnya: pastikan backup database production tersedia/selesai, kemudian pengguna dapat menyetujui dan menjalankan `pnpm dlx supabase db push --remote`; setelah itu periksa ulang `pnpm dlx supabase migration list --remote`.

### Keputusan backup database — 2026-11-24

- Pengguna memilih tetap menggunakan paket Supabase gratis dan tidak melakukan upgrade berbayar hanya untuk fitur backup Dashboard.
- Backup otomatis/point-in-time dari Dashboard tidak tersedia pada paket saat ini; karena itu belum ada backup production yang terkonfirmasi.- Keenam migrasi konten sudah ditinjau dan dry-run hanya menampilkan enam file yang diharapkan. Tidak ditemukan `drop table`, `truncate`, atau penghapusan massal data, tetapi ini tidak menghilangkan risiko kegagalan SQL atau perubahan policy.
- **Jangan menyebut database sudah dibackup dan jangan menganggap migrasi sudah diterapkan.** Status keenam migrasi tetap pending.
- Opsi backup tanpa upgrade yang dapat dipertimbangkan: gunakan PostgreSQL `pg_dump` dari mesin pengguna dengan connection string database Supabase (secret disimpan lokal, tidak dikirim ke chat atau Git). Untuk backup yang lebih lengkap, gunakan custom-format dump yang mencakup schema dan data, lalu verifikasi file dump. Alternatif ekspor CSV per tabel dari Dashboard hanya mencadangkan data tabel yang dipilih dan bukan pengganti backup penuh.
- Sebelum memberi perintah backup yang spesifik, pastikan metode koneksi database yang tersedia (direct connection atau session pooler) dan apakah `pg_dump` terpasang. Jangan meminta pengguna menempelkan database password/connection string rahasia ke percakapan.
- Langkah berikutnya: siapkan dan verifikasi backup lokal gratis terlebih dahulu. Setelah itu pengguna dapat memutuskan apakah akan menjalankan `pnpm dlx supabase db push --remote`. Jika pengguna memilih tetap tanpa backup, jelaskan risiko production secara eksplisit dan minta persetujuan sadar sebelum memberi langkah push.

### Lingkungan backup lokal — 2026-11-24

- Pengguna mengonfirmasi lingkungan terminal: Kali Linux ARM64 (aarch64) pada kernel Android 14, hostname localhost, direktori kerja ~/web-sekolah.
- Rencana backup gratis menggunakan PostgreSQL pg_dump dari lingkungan Linux tersebut; belum ada perintah backup dijalankan dan belum ada file dump terverifikasi.
- Langkah pemeriksaan awal: command -v pg_dump dan pg_dump --version. Setelah hasil diketahui, tentukan apakah perlu memasang client PostgreSQL yang sesuai sebelum koneksi ke Supabase.
- Jangan meminta atau mencatat database password/connection string rahasia di chat maupun repository.

### Pemeriksaan pg_dump — 2026-11-24

- Pengguna menjalankan command -v pg_dump dan pg_dump --version pada Kali Linux ARM64; executable tersedia di /usr/bin/pg_dump, versi PostgreSQL 18.6 (Debian 18.6-3).
- Tidak perlu memasang PostgreSQL client tambahan pada tahap ini. Belum ada koneksi database atau backup yang dijalankan.
- Langkah berikutnya: ambil URI koneksi database dari Supabase Dashboard secara lokal, simpan secara aman sebagai environment variable tanpa menempelkannya ke chat/repository, lalu uji koneksi dan jalankan dump custom-format schema + data. Pastikan host/port sesuai mode koneksi Supabase dan jaringan IPv4/IPv6 lingkungan pengguna.


### 2026-11-24 — Mulai menyiapkan backup PostgreSQL dari Proot Kali/Termux

- Pengguna meminta pendampingan langkah demi langkah untuk membuat backup Supabase melalui PostgreSQL Direct Connection dari Proot Kali Linux di Termux Android, tetap pada paket gratis.
- Sebelum melanjutkan, README.md dan progress.md branch main dibaca ulang; commit terbaru yang terlihat saat audit adalah `2e9133e9fe3f0ccc77959c6a57b816cf152ca217` (`docs: record pg_dump availability`). README menegaskan stack Next.js 16.4.6, React 19, Tailwind CSS 4, Supabase PostgreSQL/Auth/RLS/Storage, Cloudflare Workers/OpenNext, dan kewajiban membaca serta memperbarui progress.md.
- progress.md mengonfirmasi enam migrasi konten `20261124100000`–`20261124150000` masih pending pada remote; dry-run sebelumnya hanya mem-preview keenam migrasi dan tidak mengubah database. Jangan jalankan `db push` sebelum backup selesai diverifikasi dan pengguna menyetujui langkah berikutnya.
- Lingkungan pengguna: Proot Kali Linux pada Termux/Android, ARM64/aarch64; `pg_dump` tersedia di `/usr/bin/pg_dump`, versi PostgreSQL 18.6.
- Dokumentasi resmi Supabase yang diperiksa (2026-11-24): untuk `pg_dump`/backup gunakan Direct Connection bila jaringan mendukung IPv6; jika tidak, gunakan Shared Pooler Session Mode (port 5432, IPv4). Jangan gunakan Transaction Pooler (port 6543) untuk backup. Connection string harus disalin dari Dashboard → Connect, bukan merakit host pooler sendiri. Direct connection Supabase Free menggunakan IPv6; session pooler tersedia melalui IPv4.
- Referensi resmi: https://supabase.com/docs/guides/database/connecting-to-postgres dan https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore.
- Tahap berikutnya: periksa kemampuan IPv6/DNS/TLS dari Proot, lalu pilih direct connection atau session pooler sesuai hasil; uji koneksi tanpa menampilkan password; jalankan custom-format `pg_dump` dengan schema + data; verifikasi file menggunakan `pg_restore --list` dan ukuran/checksum. Secret hanya boleh dimasukkan secara lokal, tidak di chat atau Git.
- Status saat catatan ini dibuat: belum ada koneksi PostgreSQL yang diuji, belum ada file backup, dan keenam migrasi konten tetap pending.


### 2026-11-24 — Pengguna melaporkan koneksi Session Pooler berhasil

- Pengguna melaporkan sudah berhasil masuk/terhubung ke PostgreSQL Supabase menggunakan Session Pooler.
- Tahap berikutnya adalah menjalankan `pg_dump` dari shell Proot Kali (bukan dari prompt interaktif SQL `postgres=>`). Jika masih berada di psql, keluar dengan `\\q` terlebih dahulu.
- Disiapkan folder backup privat di luar repository: `$HOME/db-backups` dengan permission direktori `700`.
- Belum ada bukti bahwa `pg_dump` sudah dijalankan atau file dump sudah terbentuk. Jangan menandai backup selesai sebelum arsip diverifikasi dengan `pg_restore --list` dan checksum.
- Untuk menyusun perintah yang tepat, perlu mengetahui host pooler dan username persis dari Dashboard → Connect (bukan password); port Session Pooler umumnya 5432 dan database umumnya postgres, tetapi nilai aktual harus mengikuti connection string proyek.
- Tetap jangan menjalankan migrasi production sampai backup diverifikasi dan pengguna menyetujui.


## 2026-11-24 — Session Pooler details confirmed for database backup
- User supplied the Session Pooler endpoint shown in Supabase Dashboard: host `aws-1-ap-northeast-2.pooler.supabase.com`, username `postgres.nofznzznzjsvnkrmzpwx`.
- Backup connection parameters to use: port `5432`, database `postgres`, Session Pooler host and username above.
- `pg_dump` has not yet been executed; no backup file or checksum has been verified. Do not run pending production migrations until a backup archive is created and validated.
- Keep the backup outside the Git repository in `$HOME/db-backups` with directory permissions `700`; prompt for the database password interactively rather than placing it in shell history or sharing it in chat.


## 2026-11-24 — Production database backup created and archive validated
- User successfully ran `pg_dump` against the Supabase Session Pooler and created `/home/kali/db-backups/web-sekolah-20261124-003809.dump`.
- Reported file size: 497 KB. Archive metadata: CUSTOM format, gzip compression, 769 TOC entries; source PostgreSQL 17.12; client `pg_dump` 18.6.
- `pg_restore --list "$BACKUP_FILE" | head -n 30` returned archive metadata and schema entries without a reported error, establishing that the archive is readable/listable. This is not a full restore test.
- Reported SHA-256: `c4eeda6de6efb3aeb853a0e401d8dfb2cb0cb5fd9f7cf4e71901459948ae8fd2`.
- File was stored outside the repository under `/home/kali/db-backups`; displayed mode was `-rw-rw----` and the containing directory was previously set to mode `700`. Recommend tightening the archive file itself to mode `600` with `chmod 600 "$BACKUP_FILE"`.
- The six reviewed content migrations remain pending production application. Do not claim a restore test or migration execution occurred. Before applying, confirm the backup file and checksum remain available, then run the previously reviewed migration push and verify remote migration status.


## 2026-11-24 — Migrasi konten production diterapkan (konfirmasi pengguna)
- Pengguna mengonfirmasi bahwa perintah `pnpm dlx supabase db push --remote` dan verifikasi `pnpm dlx supabase migration list --remote` sudah dijalankan tanpa masalah.
- Berdasarkan konfirmasi pengguna, keenam migrasi konten yang sebelumnya pending telah diterapkan ke Supabase production: `20261124100000`, `20261124110000`, `20261124120000`, `20261124130000`, `20261124140000`, dan `20261124150000`.
- Catatan evidensi: output terminal lengkap tidak ditempel ulang pada percakapan ini; status dicatat sebagai konfirmasi langsung pengguna, bukan verifikasi independen oleh asisten.
- Dampak skema yang diharapkan: fondasi tabel konten/akademik, Galeri, Prestasi, Agenda, default guru unpublished, permission publikasi, dan penguatan policy RLS publikasi.
- Langkah berikutnya: audit implementasi CMS Pengumuman dan pola CMS Berita terkini pada branch `main`, lalu implementasikan Pengumuman dengan validasi, server-side permission checks, activity log, RLS, UI draft/publish/archive/scheduling, test, dan pembaruan progress.


## 2026-11-24 — Implementasi CMS Pengumuman (kode awal)
- Menambahkan schema validasi Zod untuk judul, slug, ringkasan, isi, status, waktu publikasi, masa berlaku, dan path lampiran: `src/features/content/announcement-schema.ts`.
- Menambahkan server actions create/update/delete di `src/features/content/announcement-actions.ts`. Semua operasi memeriksa sesi dan permission di server; publikasi memerlukan `announcements:publish`; perubahan dicatat melalui activity log; route publik dan admin direvalidasi.
- Waktu input `datetime-local` dikonversi secara eksplisit dari Asia/Jakarta (UTC+7), termasuk validasi kalender; tanggal kedaluwarsa wajib setelah waktu publikasi.
- Menambahkan editor, daftar admin, halaman tambah/edit, konfirmasi hapus, dan unit test schema.
- Mengaktifkan tautan `/admin/pengumuman` pada navigasi admin dengan permission `announcements:view`. Route lain yang belum diimplementasikan tetap disembunyikan.
- Lampiran saat ini menerima path objek Storage pada bucket `public-docs`; unggah file langsung dari editor belum diimplementasikan dan perlu tahap terpisah.
- Audit menemukan policy RLS pada migrasi `20261124150000_content_publication_guard.sql` sudah memeriksa `announcements:publish`, tetapi permission tersebut belum didaftarkan oleh migrasi sebelumnya. Menambahkan migrasi baru `20261124160000_announcement_publish_permission.sql` untuk mendaftarkan permission tersebut. Migrasi baru ini **belum diterapkan** ke Supabase production.
- Commit implementasi: schema `5d4d0c2`; actions `2da25f9`; editor `e21ef7b`; delete form `66011fa`; daftar admin `fee57e2`; halaman tambah `5c206a4`; halaman edit `f048c3c`; unit test `a21cb9e`; migrasi permission `ec876e5`; navigasi `4c8caa1`; validasi kalender `ed5ff8b`.
- **Status pengujian:** belum dijalankan oleh asisten (tidak tersedia checkout lokal repository). Pengguna perlu menarik commit terbaru lalu menjalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`. Jangan anggap CMS siap produksi sebelum hasil pemeriksaan dikonfirmasi.
- **Langkah berikutnya:** review diff lengkap, jalankan pemeriksaan lokal, perbaiki semua error, preview migrasi `20261124160000`, terapkan ke production setelah konfirmasi, lalu uji alur draft/publish/schedule/expiry dan RLS dengan akun berpermission berbeda.


## 2026-11-24 — Dry-run migrasi permission Pengumuman production (konfirmasi pengguna)
- Pengguna mengonfirmasi dry-run terakhir untuk migrasi production berhasil tanpa error.
- Migrasi tambahan yang menunggu penerapan berdasarkan status proyek adalah `20261124160000_announcement_publish_permission.sql`, yang mendaftarkan permission `announcements:publish` agar konsisten dengan RLS publication guard yang sudah diterapkan pada migrasi `20261124150000`.
- Migrasi ini hanya menjalankan `INSERT ... ON CONFLICT (code) DO NOTHING`; tidak menghapus atau mengubah data konten yang sudah ada.
- Status migrasi `20261124160000` tetap **Pending** sampai `pnpm dlx supabase db push --remote` berhasil dan `pnpm dlx supabase migration list --remote` menunjukkan versi tersebut tercatat di Remote.
- Backup production yang telah diverifikasi sebelumnya: `/home/kali/db-backups/web-sekolah-20261124-003809.dump`; SHA-256 `c4eeda6de6efb3aeb853a0e401d8dfb2cb0cb5fd9f7cf4e71901459948ae8fd2`. Ini adalah validasi arsip dengan `pg_restore --list`, bukan uji restore penuh.
- Langkah berikutnya: terapkan migrasi tersebut ke project ref `nofznzznzjsvnkrmzpwx`, lalu verifikasi riwayat migrasi remote. Jangan tandai selesai sebelum hasil terminal dikonfirmasi.


## 2026-11-24 — Migrasi permission Pengumuman production berhasil diverifikasi
- Pengguna mengonfirmasi `pnpm dlx supabase db push --remote` selesai tanpa error.
- Output `pnpm dlx supabase migration list --remote` yang dibagikan pengguna menunjukkan migrasi `20261124160000` tercatat sama pada kolom Local dan Remote dengan waktu UTC `2026-11-24 16:00:00`.
- Dengan demikian seluruh migrasi sampai `20261124160000_announcement_publish_permission.sql` sudah tercatat diterapkan pada Supabase production project `nofznzznzjsvnkrmzpwx`.
- Catatan CLI: pesan pnpm tentang native binary/build scripts dan notifikasi versi Supabase CLI lebih baru muncul sebagai peringatan/informasi; tidak menghalangi push maupun pembacaan daftar migrasi pada sesi ini.
- Langkah berikutnya: lanjutkan validasi aplikasi CMS Pengumuman di lokal (typecheck, lint, unit test), kemudian uji permission/RLS dengan akun yang memiliki dan tidak memiliki `announcements:publish`. Jangan menganggap pengujian aplikasi sudah lulus sebelum hasilnya dikonfirmasi.


## 2026-11-24 — Validasi CMS Pengumuman lulus
- Pengguna mengonfirmasi pemeriksaan lokal setelah implementasi CMS Pengumuman: `pnpm typecheck`, `pnpm lint`, dan `pnpm test` semuanya **lolos**.
- Konfirmasi ini mencakup pemeriksaan statis dan unit test yang dijalankan pengguna pada checkout lokal; asisten tidak menjalankan perintah tersebut secara independen.
- Migrasi `20261124160000_announcement_publish_permission.sql` sudah tercatat sama pada Local dan Remote berdasarkan output `supabase migration list --remote` yang sebelumnya dibagikan pengguna.
- Status CMS Pengumuman: implementasi awal dan pemeriksaan otomatis lulus. Pengujian fungsional UI, alur draft/publikasi/penjadwalan/kedaluwarsa, serta verifikasi RLS menggunakan akun dengan permission berbeda masih perlu dilakukan.
- Catatan koreksi terhadap bagian historis di atas: beberapa paragraf lama masih menyebut migrasi konten dan permission Pengumuman berstatus pending, serta menyebut CMS Pengumuman belum diimplementasikan. Itu adalah status pada saat catatan lama dibuat dan **sudah digantikan** oleh bukti konfirmasi yang lebih baru pada bagian ini.
- Langkah berikutnya: audit skema dan pola UI Galeri yang sudah ada, kemudian implementasikan CMS Galeri dengan server-side permission checks, validasi, activity log, RLS, dan pengelolaan gambar yang aman. Jangan mengubah migrasi yang sudah diterapkan; buat migrasi baru hanya jika audit membuktikan memang diperlukan.


## 2026-11-24 — Implementasi awal CMS Galeri
- Audit branch `main`: halaman publik `/galeri` dan `/galeri/[slug]`, query publik, tabel `galleries` dan `gallery_images`, serta bucket Storage publik `media` sudah tersedia. Route admin Galeri sebelumnya belum tersedia.
- Menambahkan schema Zod `src/features/content/gallery-schema.ts` dan unit test `tests/unit/gallery-schema.test.ts`.
- Menambahkan server actions `src/features/content/gallery-actions.ts` untuk create/update album, upload foto ke bucket `media`, hapus foto, hapus album, revalidasi halaman publik/admin, dan activity log. Upload memvalidasi signature byte, MIME, dan ukuran menggunakan helper `validateUpload`; path objek dibuat acak di folder `galleries/`.
- Menambahkan editor album dengan upload multi-foto (maksimal 20 file per submit, maksimal 3 MB per file), preview foto, status draft/published/archived, penjadwalan Asia/Jakarta, urutan album, dan kontrol hapus foto.
- Menambahkan halaman admin daftar/tambah/edit Galeri dan mengaktifkan route `/admin/galeri` pada sidebar. Permission server-side mengikuti `galleries:view/create/update/delete/publish`; RLS tetap menjadi lapisan keamanan database dan Storage.
- Mengatur batas body Server Actions Next.js menjadi 64 MB agar pengiriman foto tidak terhenti pada batas default 1 MB; tiap file tetap dibatasi helper Storage pada 3 MB dan jumlah file dibatasi 20.
- Audit menemukan policy lama `gallery_images_insert` meminta permission `galleries:create` DAN `galleries:update`, sehingga pemilik permission update saja tidak dapat menambah foto. Menambahkan migrasi baru `20261124170000_gallery_image_update_permission.sql` yang menyelaraskan insert foto dengan `galleries:update`. Migrasi ini **belum diterapkan ke production**.
- Commit implementasi: schema `448f35e`; test `e5431f5`; actions `1ba871f`; delete forms `94c4236`, `5f3db31`; editor `dca191c`; halaman admin `5dafbc7`, `f112b59`, `ba97db6`; navigasi `0fa1f0f`; konfigurasi batas upload `e1467a3`; migrasi policy `9f05c46`.
- **Status pengujian CMS Galeri:** belum dijalankan/dikonfirmasi. Pengguna perlu menarik commit terbaru lalu menjalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`. Asisten tidak memiliki checkout lokal untuk menjalankan perintah tersebut.
- **Status database:** migrasi sampai `20261124160000` sudah dikonfirmasi diterapkan pengguna. Migrasi baru `20261124170000` masih pending; jangan menjalankan fitur uji tulis Galeri terhadap production sampai migrasi ini diterapkan. Lakukan dry-run dan verifikasi daftar migrasi sebelum push.
- Catatan koreksi: bagian status migrasi dan tindak lanjut lama di atas adalah catatan historis. Bukti yang lebih baru pada entri ini dan entri validasi CMS Pengumuman menjadi acuan status saat ini.
- Langkah berikutnya: jalankan pemeriksaan otomatis lokal; perbaiki temuan; preview dan terapkan migrasi `20261124170000` setelah review; lalu uji create/edit album, upload file valid/invalid, hapus foto/album, publikasi terjadwal, serta akses RLS dengan role yang memiliki dan tidak memiliki permission Galeri.


### Review keamanan lanjutan CMS Galeri — 2026-11-24
- Menutup celah pada penghapusan foto: server action sekarang memeriksa status album induk dan mensyaratkan `galleries:publish` bila foto dihapus dari album yang sudah published. Ini mencegah pengguna dengan `galleries:update` saja mengubah konten album terbit melalui action langsung.
- Audit Storage menemukan helper `can_manage_media()` sebelumnya tidak mencakup `galleries:delete`. Tanpa izin tersebut, penghapusan album/foto dapat menghapus row database tetapi gagal membersihkan objek Storage. Menambahkan migrasi `20261124180000_gallery_storage_delete_permission.sql` untuk memasukkan permission tersebut.
- Migrasi Galeri yang sekarang menunggu penerapan: `20261124170000_gallery_image_update_permission.sql` dan `20261124180000_gallery_storage_delete_permission.sql`. Keduanya **belum diterapkan ke production**; jangan tandai selesai sebelum dry-run, push, dan daftar remote dikonfirmasi pengguna.
- Commit review keamanan: `2dae8d0`; migrasi Storage: `315ea61`.
- Status tes tetap belum dijalankan setelah perubahan Galeri. Jalankan kembali typecheck, lint, dan unit test setelah menarik commit terbaru.

- Perapian tambahan: urutan foto baru sekarang dimulai setelah `sort_order` tertinggi yang sudah ada, sehingga penambahan foto pada album lama tidak menimpa urutan foto sebelumnya. Commit: `9f09a78`.


## 2026-11-24 — Validasi kode CMS Galeri lulus
- Pengguna mengonfirmasi bahwa pemeriksaan setelah implementasi awal CMS Galeri berjalan tanpa error. Dicatat sebagai konfirmasi pengguna untuk `pnpm typecheck`, `pnpm lint`, dan `pnpm test` pada checkout lokal.
- Pemeriksaan ini dilakukan setelah implementasi Galeri, termasuk review keamanan penghapusan foto dan penambahan migrasi policy Storage. Asisten tidak menjalankan perintah lokal secara independen.
- Status migrasi production tetap **belum terkonfirmasi diterapkan**: pengguna belum memberikan output `supabase migration list --remote` yang menunjukkan versi `20261124170000` dan `20261124180000`. Tidak boleh menganggap migrasi sudah diterapkan hanya dari hasil tes kode.
- Tindakan operasional berikutnya: jalankan `pnpm dlx supabase db push --remote`, lalu `pnpm dlx supabase migration list --remote`; pastikan dua versi Galeri tersebut muncul pada daftar Local dan Remote. Setelah itu lakukan uji fungsional upload, penghapusan, dan permission dengan akun berbeda.


## 2026-11-24 — CMS Galeri: migrasi dan hardening action
- Pengguna mengonfirmasi langkah penerapan migrasi Galeri berjalan aman/tanpa masalah. Berdasarkan konfirmasi tersebut, migrasi `20261124170000_gallery_image_update_permission.sql` dan `20261124180000_gallery_storage_delete_permission.sql` dicatat telah diterapkan ke Supabase production. Output lengkap daftar migrasi tidak ditempel pada pesan konfirmasi ini, sehingga status merupakan konfirmasi pengguna, bukan verifikasi independen.
- Pengguna sebelumnya juga mengonfirmasi `pnpm typecheck`, `pnpm lint`, dan `pnpm test` lolos untuk implementasi CMS Galeri. Pemeriksaan tersebut dilakukan pada checkout lokal pengguna.
- Audit lanjutan menemukan celah pada `saveGallery`: pengguna yang memiliki `galleries:update` tetapi tidak `galleries:publish` berpotensi mengubah metadata atau menurunkan status album yang sudah published melalui pemanggilan Server Action langsung, meskipun halaman edit sudah membatasi UI.
- Memperbaiki `src/features/content/gallery-actions.ts`: saat update, action sekarang membaca status album yang ada dan mewajibkan `galleries:publish` jika album lama sudah published atau status baru akan published. Pemeriksaan dilakukan di server sebelum update database. Commit: `d767753977fe06e8dcc72c0e90683d5977b66a66`.
- Status pengujian setelah hardening terakhir: belum dikonfirmasi. Jalankan ulang `pnpm typecheck`, `pnpm lint`, dan `pnpm test` setelah `git pull`.
- Tindak lanjut: uji alur CRUD album, upload foto, hapus foto/album, dan pastikan akun tanpa `galleries:publish` tidak dapat mengubah album terbit melalui UI maupun Server Action; lalu verifikasi objek Storage benar-benar terhapus dan halaman publik ter-revalidate.


## 2026-11-24 — Validasi hardening CMS Galeri lulus
- Pengguna mengonfirmasi pemeriksaan lokal setelah commit hardening Galeri `d767753` aman/tanpa error. Dicatat sebagai konfirmasi pengguna bahwa `pnpm typecheck`, `pnpm lint`, dan `pnpm test` kembali lolos.
- Konfirmasi tersebut berlaku setelah penambahan pemeriksaan status album lama pada `saveGallery`; asisten tidak menjalankan pemeriksaan secara independen.
- Tindak lanjut: lanjutkan CMS Prestasi dengan pola validasi schema, server actions, RBAC/RLS, activity log, halaman admin, unit test, dan pembaruan dokumen ini.


## 2026-11-24 — Implementasi CMS Prestasi (tahap awal)
- Pengguna mengonfirmasi pemeriksaan hardening Galeri sebelumnya aman. Konfirmasi hasil pemeriksaan Galeri dicatat pada entri tepat di atas.
- Menambahkan schema Zod dan unit test untuk data prestasi: judul, slug, deskripsi, penerima, tingkat, tanggal pencapaian, status publikasi, waktu publikasi, dan urutan.
- Menambahkan Server Actions create/update/delete dengan pemeriksaan sesi dan permission server-side, validasi tanggal dan waktu Asia/Jakarta, upload gambar ke bucket `media` memakai validasi signature/MIME/ukuran dan object path acak, activity log, serta revalidasi halaman publik/admin.
- Menambahkan editor prestasi, preview gambar, halaman admin daftar/tambah/edit, konfirmasi penghapusan, dan mengaktifkan menu `/admin/prestasi`.
- Audit RLS menemukan update row prestasi published sebelumnya hanya memeriksa permission `achievements:update` pada row lama dan hanya mensyaratkan `achievements:publish` bila row baru berstatus published. Ini memungkinkan pengeditan isi prestasi terbit oleh pengguna tanpa permission publish. Migrasi baru `20261124190000_achievement_publication_storage_guard.sql` memperketat USING dan WITH CHECK agar perubahan row published memerlukan permission publish.
- Migrasi 1900 juga menambahkan `achievements:delete` ke helper `can_manage_media()`, agar penghapusan prestasi dapat membersihkan gambar di Storage. Migrasi ini **belum diterapkan ke production**.
- Commit utama: schema `809eb33`; unit test `fdb142a`; actions `edd12b6`; delete form `738e5be`; editor `8a1f9d3`; daftar admin `2418fc6`; tambah `fa6181b`; edit `66fd99a`; migrasi RLS/Storage `ea5f70b`; navigasi `f146c53`.
- **Status pengujian CMS Prestasi:** belum dijalankan/dikonfirmasi oleh pengguna. Setelah menarik commit terbaru, jalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`; perbaiki setiap error sebelum menguji alur UI.
- **Status database:** migrasi `20261124190000` masih pending. Lakukan dry-run, pastikan backup production tersedia, terapkan setelah review, lalu verifikasi Local dan Remote pada `supabase migration list --remote`.
- Tindak lanjut pengujian fungsional: buat/edit/hapus prestasi; upload gambar valid dan tolak file invalid; jadwalkan publikasi; uji akun tanpa `achievements:publish` tidak dapat membuat atau mengubah prestasi terbit; pastikan gambar Storage ikut dibersihkan saat penghapusan.


## 2026-11-24 — Validasi awal CMS Prestasi dan migrasi production
- Pengguna mengonfirmasi `pnpm typecheck`, `pnpm lint`, dan `pnpm test` lolos setelah implementasi awal CMS Prestasi.
- Pengguna menjalankan dry-run `pnpm dlx supabase db push --remote --dry-run`; output hanya menampilkan satu migrasi yang akan didorong: `20261124190000_achievement_publication_storage_guard.sql`. Tidak ada migrasi lain yang tertunda.
- Output `pnpm dlx supabase migration list --remote` yang dibagikan pengguna menunjukkan `20261124190000` tercatat sama pada kolom Local dan Remote dengan waktu UTC `2026-11-24 19:00:00`. Ini mengonfirmasi migrasi guard publikasi dan Storage Prestasi telah tercatat diterapkan pada production project `nofznzznzjsvnkrmzpwx`.
- Pesan CLI tentang pnpm native binary, file `.gitkeep`, dan versi Supabase CLI baru merupakan peringatan/informasi; tidak menghalangi daftar migrasi.
- Status: pemeriksaan otomatis kode dan riwayat migrasi production terkonfirmasi oleh pengguna. Asisten tidak menjalankan tes atau mengakses database secara independen.
- Berikutnya: uji fungsional CMS Prestasi dan otorisasi menggunakan akun berbeda: create/edit draft, upload gambar valid/invalid, penjadwalan publikasi, pembatasan perubahan konten published untuk akun tanpa `achievements:publish`, penghapusan prestasi, dan verifikasi objek Storage benar-benar terhapus. Periksa juga halaman publik `/prestasi` dan detailnya.


## 2026-11-24 — Kompresi gambar otomatis CMS Prestasi
- Menambahkan komponen client-side `src/features/content/compressed-image-input.tsx` dan mengintegrasikannya ke editor CMS Prestasi.
- Sebelum form dikirim, gambar diproses di browser: orientasi mengikuti decoder browser, dimensi maksimum 1920 px, metadata gambar tidak ikut disalin oleh proses canvas, dan hasil dikodekan ulang ke WebP (fallback JPEG).
- Kompresi mencoba beberapa tingkat kualitas dan pengurangan dimensi hingga target sekitar 2,7 MB; batas hasil akhir tetap 3 MB sesuai kebijakan bucket `media`.
- Ukuran sumber dibatasi 25 MB dan jumlah piksel dibatasi 40 juta untuk mengurangi risiko konsumsi memori berlebihan pada perangkat pengguna. Jika pemrosesan gagal, input dikosongkan dan pengguna mendapat pesan; file asli tidak otomatis dikirim.
- Keamanan server tidak dilonggarkan: `achievement-actions.ts` tetap menjalankan `validateUpload` terhadap ukuran, signature byte, MIME aktual, serta MIME yang dideklarasikan, dan tetap menggunakan object path acak. Kompresi browser bukan pengganti validasi server dan dapat dilewati oleh pemanggil yang memanipulasi request.
- Tidak ada migrasi database atau perubahan policy Storage pada pekerjaan ini.
- Commit komponen: `589aa90`; integrasi editor: `a5ab64c`; perapian tipe event: `da846fa`.
- Status: perubahan sudah di-commit ke `main`; pemeriksaan typecheck/lint/test belum dijalankan setelah perubahan. Pengguna perlu `git pull` lalu menjalankan seluruh pemeriksaan.
- Catatan diagnosis: kegagalan unggah sebelumnya belum dapat dipastikan hanya karena ukuran. Jika kompresi berhasil tetapi upload tetap gagal, catat pesan error di UI dan kode/detail server log `admin_achievement_upload_failed`; penyebab lain dapat berupa sesi/permission, policy Storage, jaringan, atau batas request.


## 2026-11-24 — Implementasi awal CMS Agenda Sekolah
- Mengimplementasikan area admin Agenda pada `/admin/agenda`, halaman tambah, halaman edit, editor, dan konfirmasi hapus.
- Menambahkan schema Zod `event-schema.ts` serta unit test `event-schema.test.ts` untuk judul, slug, ringkasan, deskripsi, lokasi, URL HTTPS, waktu mulai/selesai, status publikasi, dan urutan.
- Server Actions `event-actions.ts` memeriksa sesi dan permission `events:create/update/delete/publish` di server; memvalidasi tanggal/waktu lokal Asia/Jakarta, rentang waktu, URL pendaftaran HTTPS, file melalui `validateUpload`, dan object path acak; mencatat activity log; membersihkan gambar lama atau upload baru yang gagal disimpan; serta me-revalidate route publik/admin.
- Editor Agenda mendukung draft, published, archived, penjadwalan publikasi, gambar dengan kompresi browser melalui komponen yang sama seperti Prestasi, waktu mulai/selesai, lokasi, ringkasan, deskripsi, dan tautan pendaftaran.
- Mengaktifkan menu Agenda di sidebar hanya setelah route admin tersedia. Pemeriksaan route tetap disaring dengan permission `events:view`.
- Review keamanan menemukan policy RLS `events_update` sebelumnya hanya mensyaratkan `events:publish` pada row baru berstatus published. Hal itu belum melindungi isi row lama yang sudah published. Migrasi baru `20261124200000_event_publication_storage_guard.sql` memperketat USING dan WITH CHECK, serta menambahkan `events:delete` ke helper Storage `can_manage_media()` agar gambar dapat dibersihkan ketika agenda dihapus.
- File utama: `src/features/content/event-schema.ts`, `event-actions.ts`, `event-editor.tsx`, `delete-event-form.tsx`; route `src/app/admin/agenda/**`; test `tests/unit/event-schema.test.ts`; migrasi `supabase/migrations/20261124200000_event_publication_storage_guard.sql`.
- Commit implementasi schema: `d0e40cb6a73a53f1ddaa4a378ce1bee3b567aea9`; test: `8abf40de1f0fdd190dfced9542df7d22ba51aff3`; actions: `00337ee4ff27f2971735c481828e61534a394673`; delete form: `37c95ebed50df688f589a2b39f73b23b7e3305da`; editor: `b6d5e84515bdeb1032e5586d1f98ea06f7566105`; daftar: `2b0e1c02e6448a3acf61397e5e200434f3409bfc`; tambah: `1ff325eff70e135920d1d90b5530434b018aa41f`; edit: `18e53ba600d882bc5706121f17b87cc7b60cad61`; migrasi: `463651b467d4df4f1d9401c1c2b788c45a4e9c82`; navigasi: `c1d28769cdc511339c448e0fea4258e2b411293c`.
- **Status pemeriksaan:** belum dijalankan setelah implementasi Agenda. Jangan menganggap typecheck, lint, unit test, build, atau uji browser berhasil sebelum pengguna mengonfirmasi hasilnya.
- **Status migrasi:** `20261124200000_event_publication_storage_guard.sql` baru ditambahkan dan belum dikonfirmasi diterapkan ke Supabase production. Lakukan dry-run, tinjau bahwa hanya migrasi ini yang pending (atau tinjau semua yang tampil), lalu push dan verifikasi `supabase migration list --remote`.
- Tindak lanjut: jalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`; perbaiki error bila ada. Setelah lolos, uji create/edit/delete agenda, upload gambar, jadwal publikasi, halaman publik `/agenda` dan detail, serta akun tanpa `events:publish` yang mencoba mengubah agenda terbit melalui UI dan pemanggilan Server Action langsung.

## 2026-11-24 — Migrasi guard CMS Agenda diterapkan ke production
- Pengguna mengonfirmasi menjalankan `pnpm dlx supabase db push --remote` pada project production `Web-Sekolah` (project ref `nofznzznzjsvnkrmzpwx`). CLI menerapkan tepat satu migrasi: `20261124200000_event_publication_storage_guard.sql`; output berakhir dengan `Finished supabase db push.`- Pengguna kemudian menjalankan `pnpm dlx supabase migration list --remote`. Versi `20261124200000` tercatat sama pada kolom Local dan Remote dengan waktu UTC `2026-11-24 20:00:00`. Ini mengonfirmasi migrasi guard publikasi Agenda dan permission penghapusan media Agenda sudah tercatat diterapkan pada production.- Tidak ada migrasi lain yang tertunda pada daftar yang dibagikan: semua versi dari `20261123091127` sampai `20261124200000` tercatat sinkron Local/Remote.- Peringatan pnpm tentang native binary/build scripts, pesan melewati `.gitkeep`, dan notifikasi Supabase CLI versi baru tidak menghalangi operasi; push dan pembacaan daftar migrasi selesai tanpa error.
- Konfirmasi ini hanya membuktikan penerapan dan pencatatan migrasi. Pemeriksaan `pnpm typecheck`, `pnpm lint`, `pnpm test` setelah implementasi CMS Agenda serta uji fungsional/RLS masih belum dikonfirmasi.
- Langkah berikutnya: pengguna menjalankan typecheck, lint, dan unit test; setelah lolos, uji CRUD Agenda, upload gambar, penjadwalan, halaman publik, dan pembatasan perubahan Agenda terbit untuk akun tanpa `events:publish`.


## 2026-11-24 — Validasi kode CMS Agenda lulus
- Pengguna mengonfirmasi setelah menarik perubahan CMS Agenda dan menerapkan migrasi production bahwa `pnpm typecheck`, `pnpm lint`, dan `pnpm test` semuanya berhasil tanpa error.
- Konfirmasi berlaku untuk checkout lokal pengguna setelah implementasi awal CMS Agenda dan migrasi guard `20261124200000_event_publication_storage_guard.sql` diterapkan serta tercatat sinkron pada Local/Remote.
- Asisten tidak menjalankan tes secara independen. Build Cloudflare/OpenNext dan pengujian browser/fungsional masih belum diverifikasi.
- Tahap admin berikutnya dipilih: CMS Guru, menggunakan tabel `teachers` yang sudah tersedia. Audit awal menunjukkan permission CRUD dasar dan policy RLS telah ada; perlu menambahkan kontrol publikasi yang aman untuk row guru terbit serta memastikan permission Storage saat mengganti/menghapus foto. Tidak perlu membuat ulang tabel guru.


## 2026-11-24 — Implementasi awal CMS Guru
- Pengguna mengonfirmasi `pnpm typecheck`, `pnpm lint`, dan `pnpm test` setelah CMS Agenda semuanya lolos tanpa error. Konfirmasi tersebut dicatat sebelum memulai modul berikutnya.
- Audit database: tabel `teachers` sudah tersedia dari fondasi konten; kolom mencakup nama, slug, nomor pegawai, jabatan, relasi jurusan/unit, pendidikan, biografi, foto, email, urutan, dan `is_published`. Migrasi `20261124110000_default_teacher_unpublished.sql` sudah mengubah default publikasi menjadi false. Tidak membuat ulang tabel atau mengubah migrasi lama.
- Menambahkan schema Zod `src/features/content/teacher-schema.ts` dan unit test `tests/unit/teacher-schema.test.ts`.
- Menambahkan Server Actions `src/features/content/teacher-actions.ts` untuk create/update/delete dengan pemeriksaan sesi dan permission server-side (`teachers:create/update/delete/publish`), validasi data, validasi signature/MIME/ukuran foto melalui `validateUpload`, object path acak di bucket `media`, pembersihan foto lama/upload gagal, activity log, dan revalidasi halaman `/guru` serta admin.
- Menambahkan editor `teacher-editor.tsx` dengan profil guru, nomor pegawai, jabatan, jurusan/unit, pendidikan, email dinas (tidak ditampilkan publik), biografi, urutan, status tampil, dan foto terkompresi otomatis melalui komponen `CompressedImageInput` yang sama dengan Prestasi/Agenda.
- Menambahkan route admin daftar, tambah, dan edit pada `src/app/admin/guru/**`, konfirmasi hapus, serta mengaktifkan menu Guru pada sidebar.
- Keamanan: RLS lama untuk guru hanya memeriksa permission update/create tanpa permission publikasi khusus. Menambahkan migrasi `20261124210000_teacher_publication_storage_guard.sql` untuk mendaftarkan `teachers:publish`, mewajibkan permission tersebut saat membuat/mengubah row yang tampil, dan menambahkan `teachers:delete` serta `events:delete` ke daftar permission yang dapat mengelola objek media Storage. Policy RLS melindungi pemanggilan langsung di luar UI.
- File/commit: schema `ba78f8e`; test `d99f772`; actions `4855a68`; delete form `54f99aa`; editor `905e42d` dan perbaikan permission checkbox `3db6d84`; daftar `02fb661`; tambah `5548bd1`; edit `17b716e`; migrasi `1656a03`; navigasi `9601b66`.
- Tidak ada perubahan query publik `getPublicTeachers`; halaman publik `/guru` tetap memakai field publik yang tidak mencakup nomor pegawai atau email.
- **Status pengujian CMS Guru:** belum dijalankan setelah implementasi. Pengguna perlu menarik commit terbaru dan menjalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`. Asisten tidak menjalankan tes secara independen.
- **Status migrasi:** `20261124210000_teacher_publication_storage_guard.sql` baru ditambahkan dan belum diterapkan ke production. Lakukan dry-run, tinjau bahwa hanya migrasi ini yang pending, pastikan backup tersedia, kemudian push dan verifikasi Local/Remote pada `supabase migration list --remote`.
- Langkah uji fungsional setelah pemeriksaan otomatis: buat/edit/hapus profil guru; upload foto valid dan tolak file invalid; pastikan akun tanpa `teachers:publish` tidak dapat membuat atau mengubah profil tampil melalui UI maupun Server Action langsung; uji foto lama terhapus dari Storage setelah diganti/dihapus; cek `/guru` hanya menampilkan profil terbit.


## 2026-11-24 — Implementasi CMS Jurusan
- Pengguna mengonfirmasi seluruh tes setelah CMS Guru hijau: `pnpm typecheck`, `pnpm lint`, dan `pnpm test`. Konfirmasi berasal dari pengguna; asisten tidak menjalankan tes secara independen.
- Audit skema memastikan tabel `departments` sudah tersedia pada migrasi fondasi `20261124100000_public_content_foundation.sql`, dengan kolom `name`, `slug`, `description`, `image_path`, `sort_order`, dan `is_published`. Halaman publik `/jurusan` dan query `getPublicDepartments` juga sudah tersedia; tidak membuat tabel baru atau mengubah query publik.
- Menambahkan schema Zod `src/features/content/department-schema.ts` dan unit test `tests/unit/department-schema.test.ts`.
- Menambahkan Server Actions `department-actions.ts` untuk create/update/delete dengan pemeriksaan sesi dan permission server-side (`departments:create/update/delete/publish`), validasi data, validasi signature/MIME/ukuran gambar melalui `validateUpload`, object path acak pada bucket `media`, pembersihan gambar lama/upload yang gagal, activity log, dan revalidasi `/jurusan`, `/guru`, serta route admin terkait.
- Menambahkan editor jurusan dengan nama, slug, deskripsi, gambar terkompresi otomatis, urutan tampil, dan kontrol publikasi; menambahkan halaman admin daftar/tambah/edit serta konfirmasi penghapusan.
- Mengaktifkan menu `/admin/jurusan` setelah route tersedia; menu tetap dibatasi permission `departments:view`.
- Audit RLS menemukan policy awal departments insert/update hanya memerlukan permission create/update dan belum mensyaratkan permission publish pada row yang tampil. Migrasi baru `20261124220000_department_publication_storage_guard.sql` mendaftarkan `departments:publish`, memperketat policy insert/update agar draft dapat dikelola editor tetapi row published hanya dapat diubah publisher, serta menambahkan `departments:delete` ke helper Storage `can_manage_media()` untuk pembersihan gambar.
- Commit: schema `253c2626ccdc4a5c8dc586c7917f20b2f47fc610`; unit test `9860e9a0d4312be50435a3a99805148fc87c8b81`; actions `0b1fa66a991b27f1f98db73eed2230207ce4944d`; delete form `e81119cafdf799264f80c71bc6e023a3263c1744`; editor `60fd3f210f27f2642a11419bb9c03169f611dadc`; daftar `d3d9da4907e5598cca114a03426ce5c47e526298`; tambah `7dcc848491223256d2bd4e3a0ffb28904f7e2dc4`; edit `b99b2183a6301eba6c194f3af13bcab0745b39fe`; migrasi `5d2e9bcfb15c67d2951ab35a9c0c78b0cc05c41d`; navigasi diperbarui setelahnya.
- Status pengujian CMS Jurusan: belum dijalankan setelah implementasi. Pengguna perlu `git pull origin main`, lalu `pnpm typecheck`, `pnpm lint`, dan `pnpm test`. Asisten tidak menjalankan tes secara independen.
- Status migrasi: `20261124220000_department_publication_storage_guard.sql` baru ditambahkan dan belum dikonfirmasi diterapkan ke Supabase production. Sebelum push, tinjau dry-run dan pastikan hanya migrasi yang diharapkan pending; setelah push, verifikasi dengan `pnpm dlx supabase migration list --remote`.
- Status migrasi CMS Guru `20261124210000_teacher_publication_storage_guard.sql`: belum ada konfirmasi eksplisit pada percakapan ini bahwa migrasi sudah diterapkan ke production. Jangan menganggap hasil tes kode membuktikan migrasi database telah diterapkan.
- Tindak lanjut: jalankan pemeriksaan otomatis CMS Jurusan, tinjau dry-run migrasi Guru dan Jurusan secara berurutan, lalu uji CRUD, upload gambar valid/invalid, publikasi draft/published, serta RLS/Storage dengan akun yang memiliki dan tidak memiliki permission terkait.


## 2026-11-24 — Implementasi CMS Fasilitas Sekolah

- Pengguna mengonfirmasi seluruh pemeriksaan CMS Jurusan (pnpm typecheck, pnpm lint, pnpm test) hijau. Konfirmasi ini mendahului implementasi Fasilitas; pemeriksaan setelah perubahan Fasilitas belum dilakukan.
- Audit struktur branch main: belum ada tabel facilities, query publik fasilitas, halaman publik /fasilitas, atau route admin fasilitas. Menu fasilitas sudah tercantum di konfigurasi navigasi, tetapi sebelumnya disembunyikan karena route admin belum aktif.
- Menambahkan migrasi baru 20261124230000_public_facilities.sql: tabel fasilitas dengan nama/slug, jenis (gedung, ruang, laboratorium, olahraga, ibadah, lainnya), deskripsi, lokasi, kapasitas opsional, foto, urutan, status publikasi, timestamp, indeks dan trigger. RLS membatasi pembacaan publik pada data terbit; create/update/delete dan publikasi memerlukan permission masing-masing.
- Migrasi mendaftarkan permission facilities:view/create/update/delete/publish dan memperbarui can_manage_media() agar penghapusan foto fasilitas di bucket media dapat dilakukan oleh pemegang permission fasilitas yang sesuai. Migrasi ini belum diterapkan ke production.
- Menambahkan schema Zod dan unit test fasilitas; Server Actions create/update/delete memeriksa sesi dan permission di server, validasi file melalui validateUpload, object path acak, pembersihan foto lama/upload gagal, activity log, serta revalidasi route.
- Menambahkan editor fasilitas dengan kompresi gambar client-side melalui komponen bersama CompressedImageInput; validasi server tetap aktif. Field meliputi jenis, lokasi, kapasitas, deskripsi, urutan, foto, dan publikasi.
- Menambahkan halaman admin daftar/tambah/edit dan konfirmasi hapus pada /admin/fasilitas; mengaktifkan menu admin dan tautan navigasi publik /fasilitas. Komponen konfirmasi hapus ditandai client-side dan memakai onSubmit agar pembatalan konfirmasi menghentikan pengiriman form.
- Menambahkan query anon getPublicFacilities yang hanya membaca baris terbit, serta halaman publik fasilitas dengan kartu dan statistik jumlah per jenis yang dihitung otomatis dari data yang tampil.
- Memperbarui README agar tabel facilities dan statistik fasilitas tercatat dalam dokumentasi.
- Commit implementasi: migrasi 398abac95a70d4a8be9eae76789016c3f7cbf974; schema 43a9ebfb4612c72e049a790abe10cd2f20990eec dan penyesuaian schema f264023b17af7b697e3a2df236e2dc3a07dafdc3; test 3cd8bd1660d7ceda0d4c3857c8d3328b958804d8; actions ed3493698d367d5057ac701ec5e4a3aea4b2466f; editor 4e375355c1be55930a1f4cddd24816731a372c17; delete form 162e30f131f591a146378e16ef833820186375f7; admin list cc80cbf1383bd4c581a9bfbd608fbc72f76d0abc; create 5c74a4c474557a7e7ca187be999a9496c838132f; edit 7ae8b87a3b191c3764243e14b33e8ccfdcd7820d; public page fe03fa7c045f3e1117921076a31a49b1e939531f; public query 58029a782cc74358bff0375509c41c92f5e5fb57; admin nav 6f5e7abdee8674da62d0c4a5332cccfd74c5c720; public nav 22801b13af4e2dcc21267a51a8453eabaa3e3720; README 052dc8566889e552e8ea6fc387f95410e22ef2ef.
- Status pengujian: pengguna mengonfirmasi pnpm typecheck, pnpm lint, dan pnpm test semuanya hijau setelah menarik implementasi CMS Fasilitas (2026-11-24). Asisten tidak menjalankan tes secara independen.
- Status migrasi: 20261124230000_public_facilities.sql diterapkan ke Supabase production project nofznzznzjsvnkrmzpwx; pengguna mengonfirmasi pnpm dlx supabase db push --remote selesai dan seluruh daftar pnpm dlx supabase migration list --remote sesuai/sinkron pada 2026-11-24.
- Tindak lanjut fungsional: uji tambah/edit/hapus, upload gambar valid/invalid, draft/publish, akun tanpa facilities:publish tidak dapat mengubah baris terbit, serta statistik publik yang berubah sesuai jumlah fasilitas terbit.


## 2026-11-24 — Backup production dan penerapan CMS Fasilitas

- Dry-run pnpm dlx supabase db push --remote --dry-run pada project production nofznzznzjsvnkrmzpwx menampilkan tepat satu migrasi pending: 20261124230000_public_facilities.sql.
- Sebelum penerapan, pengguna membuat backup production melalui Supabase Session Pooler (host aws-1-ap-northeast-2.pooler.supabase.com, port 5432) menggunakan pg_dump --format=custom --no-owner --no-acl. Password tidak disimpan dalam dokumentasi.
- Arsip backup: /home/kali/db-backups/web-sekolah-20261124-before-facilities.dump; ukuran 464 KB; format CUSTOM; 654 TOC entries; database source PostgreSQL 17.12; dibuat dengan pg_dump 18.6. pg_restore --list berhasil membaca arsip.
- SHA-256 backup: ca15cc96c925a2343c822a7cf5820212b3c487d7f888303fda42b070443d7fa6.
- Pengguna mengonfirmasi pnpm dlx supabase db push --remote berhasil dan seluruh daftar pnpm dlx supabase migration list --remote sudah sesuai. Dengan demikian migrasi 20261124230000_public_facilities.sql tercatat diterapkan pada production dan sinkron Local/Remote.
- Status tes kode CMS Fasilitas: pengguna mengonfirmasi pnpm typecheck, pnpm lint, dan pnpm test semuanya hijau sebelum migrasi production.
- Belum ada konfirmasi uji fungsional langsung pada production. Tindak lanjut: uji CRUD fasilitas, upload gambar valid/invalid, pembersihan foto lama, akses draft oleh staf berizin, visibilitas publik hanya untuk fasilitas terbit, serta pembatasan publikasi oleh permission facilities:publish. Pastikan uji dilakukan dengan akun/role yang sesuai dan jangan menguji penghapusan data penting.


## 2026-11-24 — Perbaikan alur publikasi CMS Fasilitas

- Berdasarkan laporan uji browser pengguna, fasilitas berhasil disimpan tetapi tidak muncul pada halaman publik; pengguna mengonfirmasi tidak menemukan tombol publikasi.
- Audit kode menemukan halaman daftar admin hanya menyediakan Edit dan Hapus. Kontrol publikasi sebelumnya hanya berupa checkbox pada editor, dan checkbox tersebut nonaktif untuk akun tanpa permission `facilities:publish`; tidak tersedia tindakan publikasi khusus pada daftar fasilitas.
- Menambahkan Server Action `publishFacility` untuk memublikasikan fasilitas Draft yang sudah ada. Action memvalidasi UUID, sesi, permission `facilities:update` dan `facilities:publish`, status data, hasil update Supabase, activity log, serta revalidasi `/fasilitas` dan `/admin/fasilitas`. RLS tabel tetap menjadi lapisan perlindungan database; tidak ada perubahan migrasi.
- Menambahkan tombol **Publikasikan** pada baris fasilitas berstatus Draft. Tombol hanya ditampilkan bagi akun yang memiliki kedua permission yang diperlukan; fasilitas berstatus Tampil tidak menampilkan tombol tersebut.
- Commit perbaikan: Server Action `5c647401b9b781d102ecdf992c20255f2342a4e0`, UI tombol publikasi `f6be8de1731634ea3e2bae81817bf7b71bc3520d`, pemeriksaan hasil update `35c6525a727fdbaeb371147469247087795165bc`.
- **Status pemeriksaan:** belum dijalankan setelah perbaikan. Pengguna perlu menarik `main`, menjalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`, lalu menguji tombol Publikasikan dengan akun yang memiliki permission `facilities:update` dan `facilities:publish`.
- **Catatan:** akun tanpa permission publikasi memang tidak akan melihat tombol. Jika tombol tetap tidak muncul pada akun administrator, periksa assignment permission akun tersebut; jangan melemahkan pemeriksaan RBAC atau RLS sebagai jalan pintas.


## 2026-11-24 — Konfirmasi halaman publik Fasilitas dan langkah lanjutan

- Pengguna mengonfirmasi bahwa hasil pembaruan fasilitas sekarang sudah dapat dilihat pada halaman publik.
- Ini mengonfirmasi alur data fasilitas terbit ke halaman publik berfungsi pada kondisi production saat ini. Penyebab teknis/perubahan spesifik yang menyelesaikan kendala akses sebelumnya belum dikonfirmasi, sehingga catatan ini tidak mengatribusikannya pada GRANT atau perubahan policy tertentu.
- Tidak ada migrasi baru yang dibuat atau diklaim diterapkan pada sesi konfirmasi ini.
- Langkah berikutnya: audit konsistensi RLS dan Storage lintas modul (terutama izin baca publik, pemisahan draft/published, validasi upload, dan hak hapus objek), lalu verifikasi build Cloudflare/OpenNext dan pengujian browser responsif/aksesibilitas.
- Catatan status: implementasi tombol Publikasikan Fasilitas sebelumnya belum memiliki konfirmasi terpisah bahwa typecheck/lint/test dijalankan setelah commit perbaikannya. Konfirmasi tampilnya data publik bukan pengganti pemeriksaan otomatis.


## 2026-11-24 — Audit dan hardening RLS/Storage (migration disiapkan)

- Pengguna memberikan hasil audit policy production untuk tabel konten, `gallery_images`, dan `storage.objects`, serta definisi aktif fungsi `has_permission`, `has_any_permission`, `is_super_admin`, `can_manage_media`, dan `can_manage_public_docs`.
- Konfirmasi ACL terbaru: `has_permission(text)` memiliki EXECUTE untuk `anon`; definisinya memeriksa `auth.uid()`, akun aktif/tidak terhapus, dan permission. Untuk sesi anon tanpa UID, pemeriksaan permission staf menghasilkan false. Temuan error EXECUTE anon sebelumnya tidak lagi berlaku untuk keadaan ACL terbaru.
- Temuan policy: SELECT publik dan staf masih digabung pada sejumlah tabel; News, Announcements, dan Galleries memiliki celah transisi unpublish karena USING tidak mensyaratkan permission publish pada row lama; policy `gallery_images` belum mengikat mutasi pada status publikasi album; helper `can_manage_media()` menggabungkan permission banyak modul untuk seluruh folder bucket media.
- Menambahkan migration baru `20261124240000_security_rls_storage_hardening.sql` untuk memisahkan policy SELECT anon/staf pada News, kategori berita, Guru, Jurusan, Fasilitas, dan Pengumuman; mensyaratkan permission publish untuk mengubah row terbit; mengikat mutasi gambar galeri pada permission dan status publikasi album; serta mengganti policy bucket media agar permission diperiksa berdasarkan folder objek.
- Helper `can_manage_gallery_images(uuid)` hanya memeriksa keberadaan album dan izin publikasi; permission operasi tetap diperiksa terpisah di masing-masing policy (update memerlukan `galleries:update`, delete memerlukan `galleries:update` atau `galleries:delete`). Helper `can_manage_media_folder(text)` menggunakan allowlist folder yang sudah tercantum pada policy insert sebelumnya dan permission modul terkait.
- Commit migration awal: `ab92490d81789cf1f122b917e06369bdb64e1dce`; perbaikan pemisahan permission update/delete gambar galeri: `9c02a6edd8bf8ecd0ca9a21b3a396d9156df56cf`.
- **Status penting:** migration baru hanya committed ke branch `main`; belum diterapkan ke Supabase production dan belum diuji dengan dry-run. Jangan jalankan `db push` sebelum memeriksa urutan migration, membuat backup terbaru, dan meninjau SQL.
- **Status pengujian:** belum ada typecheck/lint/test/build atau pengujian RLS/Storage setelah perubahan ini. Uji wajib mencakup anon, staf tanpa permission publish, publisher, serta akun dengan permission hanya satu modul untuk memastikan tidak dapat mengelola folder media modul lain.
- **Catatan risiko tersisa:** bucket `media` tetap public. Pada Supabase public bucket, objek dapat diunduh oleh siapa pun yang mengetahui URL; policy SELECT Storage bukan kontrol kerahasiaan untuk objek public. Jangan simpan dokumen sensitif atau file draft yang harus benar-benar privat di bucket ini.
- Langkah berikutnya: tinjau SQL dan dry-run migration; verifikasi permission code yang benar-benar terdaftar (terutama `news:delete` dan `announcements:delete`); pastikan backup production terbaru tersedia; baru rencanakan penerapan dan tes regresi.


## 2026-11-24 — Verifikasi akhir sebelum penerapan hardening RLS/Storage

- Pengguna mengonfirmasi hasil query permission menunjukkan `news:delete`, `announcements:delete`, dan `galleries:publish` tersedia; dry-run Supabase dilaporkan aman.
- Pemeriksaan kode upload fasilitas memastikan object path menggunakan folder `facilities/`. Pemeriksaan migration sebelumnya menunjukkan policy insert media yang ada memakai allowlist folder tetap dan tidak mencantumkan `announcements`; untuk menghindari perluasan hak akses yang tidak diminta, cabang folder `announcements` dihapus dari helper `can_manage_media_folder(text)`. Folder lain tetap mengikuti allowlist lama.
- Migration `20261124240000_security_rls_storage_hardening.sql` diperbarui sebelum penerapan; commit penyesuaian tercatat pada GitHub setelah pemeriksaan akhir.
- **Status:** migration tetap belum diterapkan. Dry-run yang dilaporkan pengguna dilakukan sebelum penyesuaian kecil ini, sehingga wajib jalankan ulang `git pull origin main`, `pnpm dlx supabase migration list --remote`, dan `pnpm dlx supabase db push --remote --dry-run`.
- Backup production terbaru masih wajib dibuat sebelum `db push`; backup yang tersedia dibuat sebelum migration Fasilitas dan tidak mencakup keadaan database terkini.
- Setelah backup terverifikasi dan dry-run ulang hanya menampilkan migration hardening yang diharapkan, pengguna dapat menjalankan `pnpm dlx supabase db push --remote`, lalu memverifikasi `pnpm dlx supabase migration list --remote`.
- Pengujian RLS/Storage dengan anon, editor tanpa publish, publisher, serta pemegang permission lintas folder tetap menjadi tindak lanjut wajib. Belum ada klaim migration production diterapkan atau tes regresi lulus.


## 2026-11-24 — Verifikasi penerapan hardening RLS/Storage production

- Pengguna mengonfirmasi hasil `pnpm dlx supabase migration list --remote`: migration `20261124240000` tercatat sama pada Local dan Remote; dry-run dilaporkan aman. Ini menunjukkan migration sudah tercatat diterapkan pada project production `nofznzznzjsvnkrmzpwx`.
- Backup sebelum hardening dibuat di `/home/kali/db-backups/web-sekolah-20261124-before-security-hardening.dump`, ukuran 471 KB, format CUSTOM, 665 TOC entries. `pg_restore --list` berhasil membaca arsip. SHA-256: `b901c58673f1da87f0c158ba2a17d756e3bfd918b85a88ead65d2bdee4200422`.
- Pengguna mengirim verifikasi `pg_policies`: policy SELECT publik/staf terpisah pada News, kategori berita, Guru, Jurusan, Fasilitas, Pengumuman, Galeri, dan gambar galeri; policy update/insert/delete tetap ada. Policy Storage `media_insert/select/update/delete` kini memanggil `can_manage_media_folder((storage.foldername(name))[1])`.
- Pengguna mengonfirmasi kedua helper `can_manage_gallery_images(uuid)` dan `can_manage_media_folder(text)` tersedia sebagai SECURITY DEFINER dengan `search_path` kosong; EXECUTE tidak diberikan kepada anon dan tersedia untuk authenticated.
- **Batas verifikasi:** hasil `pg_policies` yang dikirim baru memuat nama, command, dan role untuk tabel publik; ekspresi `qual`/`with_check` policy tabel belum dikirim. Belum ada uji sesi anon/editor/publisher atau uji akses folder Storage lintas modul. Jangan menyatakan seluruh skenario RLS sudah lolos sebelum pengujian tersebut.
- Tindak lanjut: periksa ekspresi policy UPDATE/INSERT untuk News, Pengumuman, Galeri, dan gallery_images; lalu uji dengan JWT role/akun terpisah bahwa anon hanya membaca konten terbit, editor tanpa permission publish tidak dapat mengubah/unpublish konten terbit atau album terbit, publisher dapat melakukan aksi yang diizinkan, serta permission fasilitas tidak dapat mengelola folder media modul lain.


## 2026-11-24 — Uji awal RLS menggunakan role anon

- Pengguna menjalankan transaksi read-only dengan `SET LOCAL ROLE anon` untuk menghitung baris yang terlihat pada sembilan tabel konten.
- Hasil: `news=0`, `announcements=0`, `galleries=0`, `gallery_images=0`, `achievements=1`, `events=0`, `teachers=0`, `departments=0`, `facilities=1`.
- Tidak ada error permission/RLS yang dilaporkan. Hasil ini konsisten dengan policy SELECT yang mengizinkan role anon membaca data publik; dua modul memiliki masing-masing satu baris yang terlihat.
- **Batas bukti:** hitungan nol tidak membuktikan draft tersembunyi jika tabel memang tidak memiliki draft/row lain. Hitungan positif juga belum memeriksa kolom/status/waktu publikasi pada baris yang terlihat. Karena itu, ini merupakan smoke test anon, bukan bukti lengkap seluruh skenario RLS.
- Pemeriksaan sebelumnya telah mengonfirmasi ekspresi policy UPDATE untuk News, Announcements, Galleries, serta policy mutasi `gallery_images`: editor memerlukan permission modul, dan operasi pada konten/album terbit memerlukan permission publish.
- **Tindak lanjut audit:** lakukan pengujian terkontrol memakai sesi akun editor tanpa permission publish dan publisher; uji transisi draft/published tanpa mengubah data penting (gunakan fixture/test row bila memungkinkan). Lanjutkan pengujian Storage lintas-folder: akun dengan permission fasilitas tidak boleh mengelola folder media modul lain. Setelah itu jalankan build Cloudflare/OpenNext dan uji responsivitas/aksesibilitas.
- Tidak ada perubahan kode atau database pada langkah pengujian ini. Catatan ini hanya mendokumentasikan hasil yang dilaporkan pengguna.


## 2026-11-24 — Pengujian akun editor dan Storage lintas-folder dilaporkan selesai

- Pengguna mengonfirmasi pengujian akun editor dan permission Storage lintas-folder telah selesai dilakukan setelah smoke test anon serta pemeriksaan ekspresi policy UPDATE/`gallery_images`.
- **Batas bukti:** pesan konfirmasi belum menyertakan skenario, hasil aktual (diizinkan/ditolak), akun/role yang dipakai, atau output SQL. Karena itu dokumentasi mencatat pengujian telah dilakukan berdasarkan laporan pengguna, tetapi tidak mengklaim seluruh skenario lulus. Lengkapi hasil pass/fail bila tersedia.
- Query agregasi role/permission yang dikirim pengguna menghasilkan: `super_admin` memiliki 1 akun aktif; role `editor`, `admin_sekolah`, `guru`, `operator_ppdb`, dan `superadmin` masing-masing 0 akun aktif. Role `editor` tetap memiliki daftar permission termasuk `news:publish`, `announcements:publish`, dan `galleries:publish`, tetapi tidak ada assignment user aktif ke role tersebut pada saat query dijalankan. Jangan menyamakan daftar permission role dengan bukti bahwa akun editor aktif benar-benar memakai role itu.
- Query role hanya membaca metadata RBAC; tidak mengubah data. Untuk mengulang pengujian akun, verifikasi assignment role aktual dan hindari menambah/mengubah akun production hanya demi tes tanpa rencana dan persetujuan.
- Smoke test anon sebelumnya: `news=0`, `announcements=0`, `galleries=0`, `gallery_images=0`, `achievements=1`, `events=0`, `teachers=0`, `departments=0`, `facilities=1`. Ini hanya hitungan visibilitas, bukan pemeriksaan isi/status tiap row.
- Ekspresi policy UPDATE News/Announcements/Galleries mensyaratkan permission `:update` serta permission `:publish` untuk row terbit; mutasi `gallery_images` memakai helper `can_manage_gallery_images(gallery_id)`.
- Konfigurasi build: `package.json` menyediakan script `pnpm cf:build` = `opennextjs-cloudflare build`; konfigurasi ada pada `open-next.config.ts` dan `wrangler.jsonc`. Script `pnpm build` menjalankan `next build`, bukan build Cloudflare.
- **Langkah berikutnya:** jalankan `git pull origin main`, pastikan working tree bersih, lalu `pnpm cf:build`. Simpan output lengkap jika gagal; jangan menganggap build sukses sebelum ada hasil terminal. Setelah build berhasil, lanjutkan smoke test preview/deployment dan uji browser responsif, keyboard, label form, kontras, serta tautan navigasi.
- **Commit rujukan sebelum catatan ini:** `187b166c1128b129cb8dc248b495ff887a96eac9` (`docs: record anon RLS smoke test results`).

## 2026-11-24 — Konfirmasi build Cloudflare/OpenNext

- Pengguna mengonfirmasi perintah `pnpm cf:build` selesai tanpa error pada lingkungan Kali/Termux.
- Pengguna memeriksa direktori `.open-next/`; artefak build tersedia, termasuk `worker.js`, `assets/`, `server-functions/`, `middleware/`, `cloudflare/`, dan direktori runtime lainnya.
- Konfigurasi yang diperiksa pada branch `main`: script `cf:build` menjalankan `opennextjs-cloudflare build`; `wrangler.jsonc` menunjuk `.open-next/worker.js` sebagai entry point dan `.open-next/assets` sebagai asset binding `ASSETS`; compatibility flags mencakup `nodejs_compat` dan `global_fetch_strictly_public`.
- **Kesimpulan:** build artefak Cloudflare/OpenNext berhasil menurut output pengguna. Ini belum membuktikan Worker berhasil berjalan, ter-deploy, terhubung ke binding/environment production, atau seluruh halaman lolos browser QA.
- **Langkah berikutnya:** jalankan preview lokal Worker dengan `pnpm exec wrangler dev` setelah build. Buka URL localhost yang dicetak Wrangler dan lakukan smoke test halaman publik serta admin. Jangan jalankan `wrangler deploy` dahulu; deployment production dilakukan setelah preview, binding, dan QA diperiksa.
- Checklist browser: halaman beranda, berita, pengumuman, galeri, prestasi, agenda, guru, jurusan, fasilitas; navigasi mobile/desktop; login dan route admin; form; upload gambar; konsol browser/network; keyboard focus dan label form. Pastikan environment variable/binding yang diperlukan tersedia tanpa menyalin secret ke chat atau Git.
- **Batas pengujian:** pengguna belum melaporkan hasil `wrangler dev` atau pengujian browser. Jangan menyatakan preview/deployment/QA berhasil sebelum ada outputnya.

## 2026-11-24 — Kendala preview lokal Wrangler pada Termux/Proot

- Pengguna menjalankan `pnpm exec wrangler dev` setelah build OpenNext berhasil. Wrangler 4.166.0 membaca `.env.local` dan menampilkan binding `ASSETS`, `NEXT_PUBLIC_SUPABASE_URL`, serta `NEXT_PUBLIC_SUPABASE_ANON_KEY`.
- Proses runtime lokal kemudian gagal saat memulai `ProxyWorker/InspectorProxyWorker`: TCMalloc gagal melakukan `MmapAligned()` untuk region 1 GiB dan menyatakan asumsi virtual address space 48-bit tidak terpenuhi; proses berakhir dengan fatal allocator error, lalu Wrangler melaporkan `write EPIPE`.
- Log terlampir tidak menunjukkan error aplikasi, Supabase, atau kegagalan artefak build. Kegagalan terjadi pada runtime `workerd` yang dipakai Wrangler untuk local dev. Ini konsisten dengan known limitation upstream Cloudflare workerd pada Termux/Android/PRoot dan beberapa kernel ARM64 dengan virtual address space 39-bit (lihat workerd issue #5020 dan workers-sdk issue #10878).
- Dokumentasi Cloudflare menyebut `wrangler dev --remote` sebagai mode legacy remote development: kode Worker diunggah ke preview Cloudflare dan dieksekusi di infrastruktur Cloudflare; seluruh binding menggunakan resource remote. Mode ini menghindari eksekusi workerd lokal, tetapi berarti harus memperlakukan environment/backend yang terhubung sebagai remote/berpotensi production.
- **Jangan** menganggap menaikkan RAM, mengganti versi Node, atau meng-upgrade Wrangler pasti menyelesaikan masalah; laporan upstream menunjukkan akar masalah allocator/virtual address space, bukan sekadar heap Node.
- **Jangan** memasang binary workerd pihak ketiga yang tidak cocok versinya secara langsung. Ada build komunitas tanpa TCMalloc untuk ARM64/39-bit, tetapi perlu verifikasi kecocokan versi workerd dengan Wrangler yang terpasang serta sumber binary sebelum dipakai.
- **Langkah aman berikutnya:** bila pengguna setuju memakai remote preview, jalankan `pnpm exec wrangler dev --remote` hanya setelah memahami bahwa kode dan konfigurasi akan dikirim ke Cloudflare dan semua binding akan mengarah ke resource remote. Untuk uji awal, batasi pada halaman publik/read-only; jangan login admin, submit form, upload, atau menjalankan aksi mutasi yang dapat mengubah Supabase production. Alternatif paling aman untuk QA penuh adalah preview di staging terpisah atau menjalankan local preview pada Linux desktop/server yang didukung.
- **Status:** build `pnpm cf:build` berhasil; local `wrangler dev` gagal karena kompatibilitas runtime pada lingkungan saat ini; remote preview dan browser QA belum dijalankan.

## 2026-11-24 — Menyiapkan konfigurasi Cloudflare Worker Previews

- Pengguna mencoba `pnpm dlx wrangler@4.167.0 preview --name web-sekolah-audit`. Wrangler berhasil melewati autentikasi, tetapi menolak konfigurasi karena `wrangler.jsonc` belum memiliki blok `previews`.
- Dokumentasi Cloudflare menyatakan Worker Previews memerlukan Wrangler 4.135.0 atau lebih baru dan blok `previews` pada konfigurasi; blok boleh kosong jika tidak ada pengaturan Preview khusus.
- Menambahkan `"previews": {}` ke `wrangler.jsonc`. Pengaturan top-level produksi, entry point OpenNext, compatibility flags, dan asset binding tidak diubah.
- Status: perubahan konfigurasi sudah dicommit ke `main`; pengguna perlu menarik perubahan, lalu mencoba kembali `pnpm dlx wrangler@4.167.0 preview --name web-sekolah-audit`.
- Peringatan keamanan: Worker Preview memiliki URL publik secara default dan konfigurasi Preview tidak otomatis mewarisi variabel/secret produksi. Namun, nilai `NEXT_PUBLIC_*` dapat tertanam ke bundle ketika `pnpm cf:build` dijalankan. Build sebelumnya dilakukan saat `.env.local` memuat konfigurasi Supabase produksi; karena itu Preview harus diperlakukan sebagai terhubung ke Supabase produksi sampai dibuktikan sebaliknya. Batasi pengujian pada GET halaman publik; jangan login admin, submit form, upload, atau menjalankan Server Action yang mengubah data.
- Belum ada URL Preview atau hasil browser QA. Jangan menyatakan Preview berhasil sebelum output Wrangler dan uji browser diterima.

## 2026-11-24 — Browser QA Worker Preview (laporan pengguna)

- Pengguna membuka Worker Preview `https://web-sekolah-audit-web-sekolah.soegenglz7.workers.dev` dan melaporkan halaman-halaman yang sudah tersedia dapat dibuka dengan normal, tanpa error.
- Pengguna juga menguji tautan/route PPDB/SPMB dan Siswa; keduanya masih menampilkan halaman tidak ditemukan (404).
- Ini bukan kegagalan runtime Preview berdasarkan laporan yang tersedia. Audit struktur sebelumnya memang mencatat navigasi publik Siswa dan PPDB/SPMB belum memiliki route/implementasi halaman.
- **Status QA:** smoke test browser untuk halaman publik yang sudah diimplementasikan dilaporkan aman oleh pengguna. Route PPDB/SPMB dan Siswa belum lulus QA karena belum dibuat. Tidak ada klaim pengujian admin, form, upload, atau operasi tulis.
- **Tindak lanjut:** rancang dan implementasikan modul Siswa serta PPDB/SPMB secara terpisah; tentukan terlebih dahulu kebutuhan data, alur pendaftaran, akses orang tua/calon siswa, role/permission, dan kebijakan privasi sebelum menambah tabel, route, atau form. Setelah implementasi, jalankan typecheck/lint/test/build dan QA pada environment staging yang aman.


## 2026-11-24 — Awal implementasi Modul Siswa

### Keputusan arsitektur
- Modul Siswa adalah sistem internal sekolah; data induk dan data pribadi siswa tidak ditampilkan di website publik.
- Rencana bertahap: database dan keamanan → Admin Siswa (CRUD/pencarian) → pengelolaan kelas/tahun ajaran → Portal Siswa → integrasi PPDB/SPMB.
- Calon siswa PPDB tetap berada pada domain pendaftaran; hanya pendaftar yang diterima dan menyelesaikan daftar ulang yang dikonversi menjadi data induk siswa.
- Penghapusan bukan alur operasional utama. Status `graduated`, `transferred`, dan `withdrawn` dipakai untuk mempertahankan riwayat.

### Perubahan yang sudah di-commit- `supabase/migrations/20261124250000_students_foundation.sql` (awal: `89cb2278bae75187ad3d02d05751b91761924080`; perbaikan: `4fc518b75ad2ee77acada41826cbbaeaf7beb2a6`):
  - Membuat tabel privat `students` dengan NIS, NISN opsional, nama, jenis kelamin, tempat/tanggal lahir, alamat, wali, kontak wali, jurusan, tahun masuk, status, tanggal lulus, dan catatan.
  - Menambahkan indeks pencarian nama, status, jurusan, dan tahun masuk.
  - Membuat `student_status_history`; trigger otomatis mencatat status awal dan setiap perubahan status, termasuk user yang melakukan perubahan.
  - Review SQL lanjutan menghapus CHECK berbasis `current_date` (fungsi non-immutable untuk CHECK PostgreSQL) dan grant sequence yang tidak diperlukan oleh pengguna aplikasi.
  - Mengaktifkan RLS. Tidak ada policy untuk `anon`; akses authenticated mensyaratkan permission `students:view/create/update/delete`.
  - Permission dasar `students:* ` sudah didefinisikan oleh migrasi RBAC fondasi; role `admin_sekolah` sudah mendapat permission modul students.
- `src/app/admin/siswa/page.tsx` (commit `9d9c9b0047ec0ebdb3c616b3b7c781b4e7220620`):
  - Menambahkan halaman daftar siswa yang memanggil `requirePermission("students:view")`.
  - Menampilkan data minimum yang dibutuhkan pada daftar; tidak menampilkan alamat, tanggal lahir, atau kontak wali.
  - Menyediakan empty/error state. Form tambah/edit dan pencarian belum dibuat.
- `src/components/layout/admin/admin-nav.tsx` (commit `b4eaa9e8ac2d6e27843005e488599206a3fcb3ca`):
  - Mengaktifkan menu Siswa hanya untuk route yang sudah tersedia dan akun dengan permission `students:view`.

### Status dan batas verifikasi
- Ketiga perubahan di atas sudah tersimpan di branch `main`.
- Migrasi `20261124250000_students_foundation.sql` **belum diterapkan ke Supabase**. Jangan menganggap route daftar sudah dapat membaca tabel sebelum migrasi diterapkan.
- Typecheck, lint, test, build, dan pengujian RLS khusus Modul Siswa belum dijalankan/dikonfirmasi setelah perubahan ini.
- Belum ada formulir CRUD, pencarian/filter, halaman detail/riwayat, atau integrasi kelas/tahun ajaran.
- Data siswa tidak ditambahkan ke `publicNav` dan tidak dibuat route publik.

### Langkah berikutnya
1. Tinjau dan terapkan migrasi siswa pada target Supabase yang benar setelah backup dan pemeriksaan migration list.
2. Jalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`; perbaiki semua error.
3. Implementasikan schema Zod, server actions dengan pemeriksaan permission, create/edit form, detail siswa, pencarian/filter, serta activity log.
4. Uji RLS menggunakan anon dan akun dengan permission berbeda; pastikan anon tidak dapat membaca atau menulis data siswa.
5. Setelah Admin Siswa stabil, lanjutkan Portal Siswa dan integrasi PPDB/SPMB.

### Catatan konsistensi dokumentasi
- Bagian status lama di atas masih memuat sejumlah catatan migrasi dan tahapan yang sudah kedaluwarsa/bertentangan dengan perkembangan berikutnya. Untuk pekerjaan Modul Siswa, gunakan catatan bertanggal terbaru dan verifikasi commit/migration list aktual sebelum menyimpulkan status production.


## 2026-11-24 — Admin Siswa: CRUD aman, pencarian, detail, dan riwayat

- Sebelum perubahan ini, pengguna mengonfirmasi pnpm typecheck, pnpm lint, pnpm test, dan pnpm build selesai tanpa error.
- Pengguna mengirim migration list --remote: seluruh 20 versi Local/Remote sinkron, termasuk 20261124250000_students_foundation.sql pada production project nofznzznzjsvnkrmzpwx.
- Menambahkan validasi Zod untuk NIS, NISN 10 digit, nama, jenis kelamin, tanggal kalender, kontak wali, jurusan, tahun masuk, status, dan tanggal lulus.
- Menambahkan server action create/update dengan validasi server, pemeriksaan sesi dan permission students:create/students:update, Supabase server client dengan RLS tetap aktif, activity log tanpa data pribadi, dan revalidasi route.
- Menambahkan formulir tambah/edit serta route /admin/siswa/tambah dan /admin/siswa/[id]/edit.
- Memperbarui /admin/siswa dengan pencarian nama/NIS/NISN dan filter status. Daftar hanya menampilkan kolom minimum.
- Menambahkan /admin/siswa/[id] untuk detail privat dan 50 riwayat status terakhir. Riwayat dibuat otomatis oleh trigger database.
- Tidak menambahkan operasi hapus permanen; status lulus/pindah/keluar mempertahankan rekam jejak. Tidak ada direktori siswa publik.

### Batas verifikasi
- Kode pada commit ini belum diuji setelah perubahan oleh asisten. Hasil empat pemeriksaan yang dikonfirmasi pengguna berlaku untuk kode sebelum perubahan ini.
- Jalankan ulang pnpm typecheck, pnpm lint, pnpm test, dan pnpm build.
- Uji integrasi: anon tidak dapat membaca students; akun tanpa permission ditolak; students:view dapat membaca daftar/detail/riwayat; students:create dapat membuat siswa; students:update dapat mengubah data dan memicu student_status_history.
- Tes unit baru: tests/unit/student-schema.test.ts. Uji mutasi dengan fixture/staging, bukan data nyata production.

### Langkah berikutnya
1. Tarik commit ke Kali dengan git pull origin main, lalu jalankan ulang empat pemeriksaan.
2. QA di environment aman: daftar, pencarian, filter, tambah data dummy, edit, dan riwayat status.
3. Verifikasi RLS memakai anon dan akun/role dengan permission berbeda. Migration list bukan bukti RLS lulus.
4. Setelah Admin Siswa lolos, rancang pengelolaan kelas/tahun ajaran sebelum Portal Siswa dan integrasi PPDB/SPMB.

### Catatan status terbaru yang mengesampingkan catatan lama
- Migration 20261124250000_students_foundation.sql telah dikonfirmasi tercatat sama pada Local dan Remote pada 2026-11-24; catatan lama yang menyebutnya belum diterapkan sudah kedaluwarsa.
- Typecheck/lint/test/build dilaporkan lolos sebelum implementasi Admin Siswa pada commit ini; belum ada klaim pemeriksaan setelah perubahan ini.


## 2026-11-24 — Perbaikan typecheck Admin Siswa

- Audit log GitHub Actions run 45376947319 pada commit 4a0107045775d675eed6043b829ebea770018d9e menemukan satu kegagalan pada `pnpm typecheck`, tepatnya `src/features/students/student-actions.ts(38,46)`.
- Akar masalah: object payload dibuat sebagai union antara varian `created_by` dan `updated_by`, lalu union itu dipakai untuk operasi Supabase update/insert. Inferensi tipe Supabase menolak varian insert saat memeriksa update.
- Perbaikan: pisahkan object payload umum, lalu tambahkan `updated_by` hanya pada pemanggilan `update()` dan `created_by` hanya pada pemanggilan `insert()`. Tidak mengubah skema database maupun perilaku permission/RLS.
- Pada run tersebut, instalasi dependency dan lint selesai; test/build dilewati karena typecheck gagal. Dua warning lint pada halaman agenda bukan error dan tidak menyebabkan CI gagal.
- Perbaikan ini belum diverifikasi oleh typecheck lokal; verifikasi berikutnya melalui GitHub Actions dan perintah lokal pengguna.


## 2026-11-24 — Fondasi Tahun Ajaran, Kelas, dan Penempatan Siswa

- Mengikuti keputusan pengguna, format nama rombongan belajar menggunakan contoh `X TKJ 1`. Nama kelas disimpan sebagai label yang dapat dibaca; tingkat (X/XI/XII), jurusan, wali kelas, dan tahun ajaran disimpan sebagai relasi terstruktur.
- Menambahkan migrasi baru `20261124260000_academic_years_and_class_groups.sql`: tabel `academic_years`, `class_groups`, `student_class_enrollments`, dan `student_class_history`.
- Satu tahun ajaran aktif dijamin oleh unique partial index. Kelas terikat pada satu tahun ajaran; siswa hanya memiliki satu penempatan per tahun ajaran.
- Trigger database memvalidasi bahwa kelas dan tahun ajaran cocok, serta hanya siswa berstatus aktif yang dapat ditempatkan. Trigger riwayat mencatat penempatan awal dan perpindahan kelas.
- RLS dan grant membatasi data kelas untuk permission `classes:view/create/update/delete`; penempatan dan riwayat memerlukan kombinasi `classes:view` dan `students:view`, sedangkan perubahan penempatan memerlukan `classes:update` dan `students:update`. Tidak ada akses anon.
- Menambahkan halaman privat `/admin/kelas` untuk membuat/mengaktifkan tahun ajaran, membuat rombongan belajar, melihat daftar kelas, dan menempatkan/memindahkan siswa pada tahun ajaran aktif.
- Menambahkan server actions dengan validasi Zod, pemeriksaan permission, activity log, dan revalidasi. Menu Kelas ditampilkan hanya jika route tersedia dan akun memiliki `classes:view`.
- Tidak mengubah migrasi lama dan tidak membuat direktori siswa publik.
- **Status migrasi:** file baru belum diterapkan ke Supabase. Jangan gunakan fitur kelas/penempatan sebelum migration list remote menunjukkan versi ini telah diterapkan.
- **Status verifikasi:** perubahan kode belum dijalankan pada environment lokal. Jalankan `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm build`; audit SQL dan uji RLS pada staging sebelum penerapan production.
- **Catatan batasan awal:** UI tahap pertama menyediakan pembuatan tahun ajaran/kelas dan penempatan siswa; edit/hapus kelas, pengelolaan kapasitas, kenaikan kelas massal, serta laporan wali kelas belum termasuk tahap ini.


## 2026-11-24 — Perbaikan CI awal modul Kelas

- GitHub Actions run `45379534402` pada commit `d1ec83f6785a941b13e170183df2209f16614120` berhasil pada instalasi dependency dan lint, tetapi typecheck gagal.
- Penyebab: nilai action activity log `activate`, `assign_class`, dan `transfer_class` belum termasuk union `ActivityAction`. Ada juga tiga variabel sesi yang tidak dipakai pada server actions.
- Perbaikan: gunakan action yang sudah didukung (`update`, `create`, `status_change`) dan hapus variabel sesi yang tidak diperlukan. Pemeriksaan CI ulang menunggu.


## 2026-11-24 — Audit statis migrasi Siswa dan Kelas (pra-production)

### Ruang lingkup
- Membaca README, status progress terbaru, daftar migrasi pada `main`, serta migrasi fondasi siswa, penguatan RLS/Storage, dan tahun ajaran/rombongan belajar.
- Memeriksa server action penempatan siswa untuk membandingkan validasi aplikasi dengan perlindungan di database.
- Tidak menjalankan SQL terhadap Supabase production, tidak menjalankan `db push`, dan tidak mengubah data production.

### Temuan audit
- Migrasi `20261124250000_students_foundation.sql` membuat data siswa privat: tidak ada policy untuk role `anon`; akses authenticated dibatasi permission RBAC. Riwayat status ditulis oleh trigger dan hanya diberikan hak baca kepada authenticated.
- Migrasi `20261124260000_academic_years_and_class_groups.sql` membuat tahun ajaran, rombongan belajar, penempatan siswa, dan riwayat kelas. RLS membatasi akses; constraint unik mencegah lebih dari satu tahun ajaran aktif dan lebih dari satu penempatan siswa pada tahun ajaran yang sama.
- **Temuan yang diperbaiki dengan migrasi baru:** trigger penempatan sebelumnya menerima nilai `assigned_by` dari klien bila kolom itu diisi. Selain itu, policy UPDATE berbasis baris tidak membatasi perubahan kolom identitas penempatan. Server action saat ini hanya mengubah kelas, tetapi akses PostgREST langsung dengan permission yang sama dapat mencoba mengubah `student_id`, `academic_year_id`, atau metadata penempatan.
- Menambahkan `20261124270000_student_class_enrollment_audit_guard.sql`: actor `assigned_by` selalu diambil dari `auth.uid()`; perubahan `student_id`, `academic_year_id`, `assigned_at`, atau `assigned_by` saat UPDATE ditolak; `updated_by` ditetapkan database dari `auth.uid()`. Validasi kecocokan kelas/tahun ajaran dan status siswa aktif tetap dipertahankan.
- Migrasi baru menggunakan `CREATE OR REPLACE FUNCTION`; migrasi lama tidak diedit.

### Status verifikasi dan batasan
- Ini adalah **review statis kode SQL**, bukan hasil eksekusi PostgreSQL. Belum ada klaim bahwa migrasi baru lolos pada database lokal/staging.
- Belum ada bukti status penerapan migrasi `20261124260000` dan `20261124270000` pada remote terbaru dalam sesi ini. Jangan menerapkan keduanya ke production sebelum backup, pemeriksaan migration list, dan uji pada database lokal/staging.
- Pemeriksaan CI untuk commit terbaru tidak dapat dipastikan dari hasil endpoint workflow yang tersedia pada sesi audit ini. Jangan menyatakan CI terbaru hijau tanpa membuka run yang sesuai.
- Perlu pengujian negatif: anon tidak dapat membaca tabel privat; authenticated tanpa permission ditolak; pengguna berizin tidak dapat memalsukan `assigned_by` atau mengubah identitas penempatan; transfer kelas yang sah tetap menghasilkan riwayat; kelas dan tahun ajaran yang tidak cocok ditolak.
- Aktivasi tahun ajaran pada server action saat ini dilakukan melalui dua request UPDATE terpisah (non-atomik). Ini perlu ditangani pada audit lanjutan, idealnya dengan operasi database transaksional agar kegagalan request kedua tidak meninggalkan kondisi tanpa tahun ajaran aktif.

### Langkah berikutnya
1. Tarik commit terbaru dari `main`.
2. Jalankan `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm cf:build`.
3. Audit dan uji migrasi `20261124270000` pada database lokal/staging yang terpisah dari production; sertakan uji RLS dan trigger di atas.
4. Audit atomisitas aktivasi tahun ajaran dan konsistensi relasi kelas/penempatan.
5. Hanya setelah semua bukti uji dan backup tersedia, rencanakan penerapan production secara terpisah.


## 2026-11-24 — Aktivasi tahun ajaran atomik (pra-production)

### Perubahan
- Menambahkan migrasi `20261124280000_atomic_academic_year_activation.sql` yang menyediakan RPC `public.activate_academic_year(uuid)`.
- Fungsi berjalan sebagai `SECURITY INVOKER`, memeriksa permission `classes:update`, dan tetap tunduk pada grants serta RLS pemanggil.
- Perubahan tahun aktif dilakukan dalam satu transaksi PostgreSQL: menonaktifkan tahun aktif sebelumnya lalu mengaktifkan target. Jika target tidak ditemukan/tidak dapat diakses atau operasi gagal, seluruh transaksi dibatalkan.
- Advisory transaction lock digunakan untuk menyerialkan permintaan aktivasi bersamaan dan mengurangi benturan dengan unique partial index satu tahun aktif.
- Server action `activateAcademicYear` sekarang memanggil RPC tersebut, bukan dua request UPDATE terpisah.
- Migrasi lama tidak diedit.

### Status dan pengujian
- Pengguna mengonfirmasi `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm cf:build` lolos **sebelum** perubahan aktivasi atomik ini.
- Perubahan kode dan migrasi baru belum diuji ulang setelah commit. Wajib jalankan keempat pemeriksaan tersebut setelah pull.
- Belum ada pengujian PostgreSQL lokal/staging untuk RPC, rollback, permission, RLS, dan dua aktivasi bersamaan.
- Tidak ada perintah database yang dijalankan; production tidak disentuh. Jangan jalankan `db push` ke production pada tahap ini.

### Langkah pengujian berikutnya
1. Pull branch `main`.
2. Jalankan `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm cf:build`.
3. Pada database lokal/staging terpisah, uji aktivasi normal, target tidak ada (harus rollback dan tahun aktif lama tetap aktif), role tanpa `classes:update` (harus ditolak), serta dua aktivasi bersamaan (harus berakhir dengan tepat satu tahun aktif).
4. Periksa `pnpm dlx supabase migration list --local` hanya jika local Supabase tersedia; jangan menghubungkan atau menerapkan ke production.
5. Setelah bukti uji tersedia, lanjutkan audit relasi dan kebijakan RLS sebelum merencanakan deployment database.


## 2026-11-25 — Validasi kode aktivasi tahun ajaran atomik

- Pengguna mengonfirmasi setelah menarik perubahan aktivasi tahun ajaran atomik bahwa `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm cf:build` semuanya lolos.
- Konfirmasi ini berlaku untuk kode server action RPC dan migrasi `20261124280000_atomic_academic_year_activation.sql`; hasil tes dicatat sebagai konfirmasi pengguna, bukan eksekusi independen oleh asisten.
- Pengujian PostgreSQL lokal/staging masih belum dilakukan: migrasi 2700 dan 2800, RLS, trigger audit penempatan, rollback RPC, penolakan permission, serta aktivasi bersamaan.
- Production tidak disentuh pada sesi ini. Jangan jalankan `db push --remote` atau SQL Editor production.
- Langkah berikutnya: pastikan Supabase local berjalan pada database terisolasi, lalu periksa `migration list --local` dan jalankan tes integrasi/negatif. Jika local stack tidak tersedia di perangkat, gunakan proyek staging Supabase terpisah (bukan project production).


## 2026-11-25 — Lingkungan Supabase lokal tidak tersedia

- Pengguna menjalankan pemeriksaan Docker dan `pnpm dlx supabase status` dari lingkungan Kali/Termux.
- Docker tidak tersedia; Podman juga tidak ditemukan. Supabase CLI melaporkan tidak dapat memeriksa container health karena runtime container tidak ada.
- CLI menunjukkan repository masih linked ke project `Web-Sekolah` dengan ref `nofznzznzjsvnkrmzpwx`, yaitu project production. Perintah status tersebut tidak menjalankan migrasi atau SQL dan tidak mengubah database.
- Karena local Supabase tidak dapat dijalankan pada lingkungan ini, rencana pengujian database dialihkan ke proyek Supabase staging terpisah. Jangan menjalankan `db push`, SQL Editor, atau tes tulis terhadap project production.
- Langkah berikutnya: buat project staging baru pada organisasi yang sesuai, jangan menyalin data pribadi production, lalu link CLI ke project ref staging sebelum memeriksa migration list atau menerapkan migrasi uji.

## 2026-11-25 — Audit migrasi Siswa dan Kelas tanpa staging tambahan

- Pengguna mengonfirmasi kedua slot project Supabase Free telah digunakan: satu untuk Website Sekolah dan satu untuk website lain. Project kedua tidak boleh dipakai sebagai staging dan tidak boleh disentuh.
- Karena Docker/Podman tidak tersedia di lingkungan Kali/Termux dan tidak ada slot project Supabase staging, audit dilanjutkan secara statis dari file migrasi di branch `main`. Tidak ada SQL yang dijalankan dan tidak ada koneksi/tindakan tulis terhadap project production.
- Membaca ulang `README.md`, bagian terbaru `progress.md`, serta migrasi `20261124250000_students_foundation.sql` sampai `20261124280000_atomic_academic_year_activation.sql`.
- Pemeriksaan statis: migrasi 2500 menjaga tabel siswa dan riwayat status di balik RLS authenticated/RBAC; migrasi 2600 membatasi akses tahun ajaran/kelas/penempatan dan memakai constraint unik untuk satu tahun aktif serta satu penempatan per siswa/tahun; migrasi 2700 memperbaiki kepercayaan pada metadata actor dan mengunci identitas awal penempatan; migrasi 2800 memindahkan aktivasi tahun ajaran ke satu transaksi, memeriksa permission, mempertahankan RLS melalui SECURITY INVOKER, dan memakai advisory transaction lock.
- Tidak ditemukan perintah penghapusan tabel/data massal pada empat migrasi yang ditinjau. Ini bukan bukti migrasi dapat dieksekusi atau seluruh perilaku database benar; pengujian PostgreSQL tetap belum tersedia.
- Butir audit lanjutan: verifikasi dependensi extension `pg_trgm`/operator class `extensions.gin_trgm_ops` pada migrasi fondasi; uji hak akses fungsi `has_permission` dan grants tabel; uji RLS anon/tanpa permission; uji trigger status dan riwayat kelas; uji rollback RPC untuk target tidak ada; serta uji dua aktivasi bersamaan. Perlu fixture PostgreSQL terisolasi yang dapat dijalankan di GitHub Actions tanpa menggunakan project Supabase kedua.
- Status migrasi 2600, 2700, dan 2800 pada production tidak dikonfirmasi ulang dalam sesi ini. Jangan menjalankan `db push`, SQL Editor, atau tes mutasi ke production.
- Konfirmasi pengguna sebelumnya tetap berlaku: `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm cf:build` hijau untuk kode saat itu. Tidak ada tes PostgreSQL yang diklaim lulus.
- Langkah berikutnya: siapkan test harness PostgreSQL sementara berbasis GitHub Actions dengan skema/fungsi Supabase minimum yang eksplisit, lalu jalankan migrasi dan tes negatif/positif di runner terisolasi. Jangan menggunakan project Supabase kedua.

## 2026-11-25 — PostgreSQL migration test harness di GitHub Actions

- Menambahkan job CI `database-tests` dengan service PostgreSQL 17 sementara di runner GitHub Actions. Job ini tidak menggunakan secret, URL, kredensial, atau project Supabase mana pun.
- Menambahkan fixture minimum yang eksplisit untuk role `anon`, `authenticated`, `service_role`, schema `auth` dan `extensions`, `auth.uid()`, `has_permission()`, serta tabel referensi `users`, `departments`, dan `teachers`. Permission helper hanya simulasi untuk tes RLS pada database disposable, bukan pengganti implementasi RBAC produksi.
- Job menjalankan migrasi `20261124250000` sampai `20261124280000` secara berurutan, lalu menguji: extension/operator class `pg_trgm`; grant SELECT dan RLS siswa tanpa permission; pencatatan riwayat status; pemaksaan `assigned_by = auth.uid()`; riwayat penempatan/perpindahan kelas; penolakan siswa nonaktif dan kelas lintas tahun; perlindungan identitas/metadata penempatan; aktivasi tahun ajaran; rollback saat target tidak ditemukan; dan penolakan aktivasi tanpa `classes:update`.
- Menambahkan tes konkurensi dua sesi PostgreSQL yang bersaing mengaktifkan tahun ajaran berbeda; invariant yang diperiksa adalah tepat satu tahun aktif dan hasil akhir sesuai urutan lock.
- Tes berjalan hanya di service PostgreSQL ephemeral GitHub Actions dengan data dummy deterministik. Tidak ada perintah yang diarahkan ke Supabase production atau project Supabase kedua.
- Status: workflow dan skrip baru telah dikomit; hasil eksekusi GitHub Actions masih menunggu. Jangan menyatakan tes database lulus sebelum job `database-tests` benar-benar hijau.
- Catatan cakupan: fixture menguji empat migrasi siswa/kelas terbaru, bukan seluruh rangkaian migrasi aplikasi dan bukan replika penuh Supabase Auth/Storage. Jika job menemukan perbedaan kompatibilitas, perbaiki fixture/test berdasarkan log sebelum mengubah migrasi produksi.
- Review awal harness menemukan dan memperbaiki nama variabel PL/pgSQL yang berpotensi ambigu pada assertion riwayat kelas sebelum hasil CI dinilai.
- Perbaikan lanjutan harness: seluruh referensi ID penempatan pada assertion PL/pgSQL diselaraskan ke variabel lokal `v_enrollment_id`.

## 2026-11-25 — Perbaikan CI #244: permission pada tes konkurensi

- CI run #244 (`45503812792`) menunjukkan job `check` lulus seluruh tahap (lint, typecheck, test, build), dan seluruh assertion migrasi database lulus.
- Kegagalan terbatas pada `tests/database/concurrency.sh`: kedua sesi tes hanya diberi `classes:update`, padahal RPC `activate_academic_year` menargetkan baris `academic_years` yang tetap dilindungi policy SELECT `classes:view`.
- Memperbaiki kedua sesi tes agar menggunakan permission `classes:view,classes:update`. Tidak mengubah migrasi atau kode aplikasi; hanya memperbaiki konteks permission pada fixture pengujian agar sesuai dengan RLS.
- Belum mengklaim CI hijau; workflow baru harus menyelesaikan ulang job `database-tests` dan `check`.
- Perubahan hanya pada skrip tes dan dokumentasi. Tidak ada koneksi atau perubahan pada Supabase production maupun project Supabase kedua.

## 2026-11-25 — CI #245 hijau dan detail rombongan belajar

- GitHub Actions run #245 (`45504395360`) pada commit `5acd253aaa8863b9a5e2e50c31e64e8ec5c06f01` selesai dengan conclusion `success` untuk kedua job: `check` dan `database-tests`.
- Job `check`: dependency install, lint, typecheck, unit test, dan build berhasil.
- Job `database-tests`: bootstrap PostgreSQL 17 disposable, penerapan migrasi `20261124250000`–`20261124280000`, seluruh assertion database, dan tes konkurensi aktivasi tahun ajaran berhasil.
- Hasil ini membuktikan migrasi tersebut lolos pada fixture PostgreSQL terisolasi di CI; bukan bukti migrasi sudah diterapkan pada Supabase production. Fixture permission `has_permission()` tetap simulasi dan bukan replika penuh RBAC Supabase.
- Menambahkan halaman detail rombongan belajar `/admin/kelas/[id]`. Dari daftar kelas, nama kelas dapat dibuka untuk melihat tingkat, jurusan, wali kelas, tahun ajaran, serta roster siswa bila akun juga memiliki `students:view`.
- Halaman detail hanya membaca data; tidak menambah/mengubah data siswa atau kelas. Validasi ID, `classes:view`, dan pembatasan roster dengan `students:view` tetap diterapkan.
- Tidak ada migrasi database baru dan tidak ada koneksi/perubahan ke Supabase production maupun project Supabase kedua.
- Status verifikasi fitur detail: menunggu CI baru setelah commit. Pengujian browser/preview Worker belum dilakukan.
- Langkah berikutnya: tunggu CI perubahan detail kelas; setelah hijau, pengguna pull `main` dan verifikasi halaman `/admin/kelas` serta detail kelas di preview. Pengelolaan edit/hapus kelas, kapasitas, dan kenaikan kelas massal tetap belum termasuk.


## 2026-11-25 — CI #246 dan review tampilan detail kelas

- GitHub Actions run #246 (`45517565078`) pada commit `14c55c1357a39c6e09e707e8734c947863b8ffa8` selesai dengan conclusion `success`.
- Job `check` berhasil pada dependency install, lint, typecheck, unit test, dan build.
- Job `database-tests` berhasil pada bootstrap PostgreSQL disposable, penerapan migrasi `20261124250000`–`20261124280000`, seluruh assertion, serta tes konkurensi aktivasi tahun ajaran.
- Review statis halaman `/admin/kelas` dan `/admin/kelas/[id]`: tautan nama kelas menuju detail; detail menampilkan tingkat, jurusan, wali kelas, tahun ajaran/periode, dan roster; halaman dilindungi `classes:view`, sedangkan roster hanya dimuat dengan `students:view`.
- Review ini hanya inspeksi kode dan hasil CI. Tidak ada browser/preview Worker yang dijalankan, sehingga rendering aktual dan keberadaan record kelas `X TKJ 1` belum terverifikasi.
- Tidak ada perubahan kode, migrasi, atau data Supabase. Production dan project Supabase kedua tidak disentuh.
- Langkah verifikasi berikutnya: pengguna pull commit `14c55c1`, jalankan aplikasi/preview, buka `/admin/kelas`, cari kelas `X TKJ 1`, lalu buka detailnya. Uji akun dengan `classes:view + students:view` dan akun dengan `classes:view` tanpa `students:view`; kirim screenshot atau hasilnya untuk review tampilan responsif dan state kosong/permission.


## 2026-11-25 — Pemeriksaan push terbaru dan CI #247

- Pemeriksaan riwayat commit branch `main` pada 2026-11-25 menemukan head terbaru `d58ab308ae9bca5449019a0c626057b435312e4a` (`docs(progress): record CI 246 and class detail review`). Commit tersebut hanya mengubah `progress.md`; README tidak berubah.
- Pengguna mengonfirmasi CI #247 hijau. Pemeriksaan workflow run untuk commit head melalui konektor GitHub tidak mengembalikan run, sehingga status ini dicatat sebagai konfirmasi pengguna, bukan verifikasi independen; detail job/run ID belum tersedia.
- Pengguna menegaskan pada 2026-11-25 bahwa penerapan migrasi production `20261124260000`–`20261124280000` sudah selesai dan telah dipastikan 100% olehnya. Catat sebagai konfirmasi langsung pengguna; hasil verifikasi terbaru tidak ditempelkan kembali dalam percakapan, sehingga asisten tidak mengklaim telah memeriksa database secara independen. Jangan meminta pemeriksaan migrasi berulang tanpa alasan baru.
- Tidak ada perubahan kode, migrasi, konfigurasi, atau tindakan terhadap Supabase dalam pemeriksaan GitHub ini. Project Supabase kedua tidak disentuh.
- Langkah berikutnya: lanjutkan validasi fitur kelas melalui browser/preview Worker pada `/admin/kelas` dan `/admin/kelas/[id]`; periksa daftar tahun ajaran, daftar kelas, detail, roster sesuai permission, serta tampilan responsif. Setelah QA, rencanakan fitur lanjutan seperti edit/hapus kelas, kapasitas, dan kenaikan kelas massal.


## 2026-11-25 — Fitur edit rombongan belajar

- Menambahkan server action `updateClassGroup` dengan validasi Zod, pemeriksaan permission `classes:update`, verifikasi ID kelas, dan pembatasan agar tahun ajaran asal tidak dapat diganti melalui form edit.
- Perubahan yang dapat dilakukan: nama kelas, tingkat X/XI/XII, jurusan, dan wali kelas.
- Perubahan disimpan melalui Supabase dengan RLS tetap berlaku; konflik nama kelas ditangani sebagai pesan duplikat.
- Aktivitas perubahan dicatat ke activity log dan daftar/detail kelas direvalidasi.
- Menambahkan form edit pada halaman detail `/admin/kelas/[id]`; hanya akun dengan permission `classes:update` yang melihat form.
- Tidak ada migrasi database baru dan tidak ada perubahan data langsung di Supabase. Project production dan project Supabase kedua tidak disentuh oleh pekerjaan kode ini.
- Status verifikasi: perubahan belum dijalankan lokal; CI baru menunggu. Setelah CI hijau, uji edit nama/tingkat/jurusan/wali kelas, konflik nama, akun tanpa permission, dan tampilan mobile.


## 2026-11-25 — Kapasitas rombongan belajar dan pengaman penempatan siswa

- Menambahkan migrasi baru `20261124290000_class_capacity_enrollment_guard.sql`; migrasi lama tidak diubah.
- Setiap rombel memiliki kapasitas yang dapat diatur (default 36, rentang 1–60) dan counter penempatan yang dipelihara oleh trigger database.
- Penempatan baru dan perpindahan kelas memesan slot secara atomik melalui conditional UPDATE pada baris rombel. Permintaan bersamaan ke kelas yang sama diserialkan PostgreSQL sehingga kapasitas tidak dapat terlampaui.
- Trigger mengunci dua rombel secara berurutan saat transfer, mengurangi counter kelas asal setelah transfer/penghapusan, dan menolak penurunan kapasitas di bawah jumlah siswa yang sudah ditempatkan.
- Form tambah/edit rombel menerima dan menyimpan kapasitas; daftar kelas dan detail kelas menampilkan jumlah siswa dibanding kapasitas hanya bila akun memiliki permission `students:view`, sedangkan akun tanpa permission hanya melihat batas maksimum. Server action menerjemahkan penolakan kapasitas menjadi pesan yang dapat dipahami.
- Assertion tambahan memastikan counter tidak dapat dipalsukan melalui UPDATE langsung oleh klien.
- Fixture PostgreSQL disposable CI diperluas untuk menguji counter transfer, penolakan penempatan melebihi kapasitas, penolakan pengurangan kapasitas, serta dua penempatan bersamaan yang berebut satu slot.
- Tidak ada SQL yang dijalankan terhadap Supabase production dan tidak ada perubahan pada project Supabase kedua. Migrasi baru belum diterapkan ke database mana pun.
- Status verifikasi: menunggu CI untuk lint, typecheck, unit test, build, migrasi/assertion PostgreSQL, dan uji konkurensi kapasitas. Setelah CI hijau, pengguna pull commit dan uji UI tambah/edit kelas serta penempatan saat kelas penuh.


## 2026-11-25 — CI kapasitas hijau dan kenaikan kelas massal

- Pengguna mengonfirmasi seluruh pemeriksaan lokal untuk perubahan kapasitas rombel lolos.
- Verifikasi GitHub Actions: run #45529710606 pada commit 4b989dcc8f3dd421d481a799605754db8b2c424f dan run #45529628690 pada commit f01c88f45dd569d2e2c96b196daf0528e7a3e63c selesai success. Job check (lint, typecheck, unit test, build) dan database-tests (migrasi, assertion, tes konkurensi aktivasi tahun ajaran dan kapasitas) lulus.
- Menambahkan migrasi 20261124300000_bulk_class_promotion.sql untuk RPC promote_class_students, SECURITY INVOKER, pemeriksaan empat permission, validasi tahun ajaran berurutan, kelas asal X/XI dan target satu tingkat di atas, serta proses batch atomik.
- Kenaikan dilakukan per rombel: seluruh siswa berstatus aktif yang terdaftar di kelas asal dipindahkan ke kelas tujuan tahun ajaran berikutnya. Trigger kapasitas dan riwayat penempatan tetap berjalan; bila kapasitas tidak cukup, seluruh batch rollback.
- UI admin kelas menyediakan form kenaikan per kelas X/XI dan pilihan kelas tujuan pada tahun ajaran berikutnya. Kelas XII tidak dinaikkan otomatis karena harus melalui alur kelulusan terpisah.
- Assertion PostgreSQL ditambah untuk rollback saat kapasitas kurang, keberhasilan seluruh batch, riwayat, dan penolakan duplikasi. Runner memuat migrasi 3000 dan menyiapkan permission penuh pada sesi uji promosi.
- Urutan database: migrasi 20261124290000 harus diterapkan sebelum 20261124300000. Keduanya belum diterapkan ke Supabase production; jangan jalankan SQL production otomatis.
- Tidak ada perubahan atau koneksi pada project Supabase kedua.
- Status verifikasi fitur kenaikan massal: menunggu CI baru dan pengujian UI pengguna.


## 2026-11-25 — CI kenaikan kelas massal hijau

- GitHub Actions run #45533769210 pada commit `e584a3d9fb30e4d7b36b483700fa52648542bc93` selesai dengan conclusion `success`; job `check` dan `database-tests` keduanya lulus.
- Job `check` mencakup lint, typecheck, unit test, dan build. Job `database-tests` berhasil menerapkan migrasi pada PostgreSQL disposable dan menjalankan assertion, termasuk rollback batch saat kapasitas tidak cukup, promosi penuh beserta riwayat, serta penolakan promosi duplikat.
- Ini adalah verifikasi CI pada database disposable, bukan penerapan ke Supabase production. Migrasi `20261124290000_class_capacity_enrollment_guard.sql` dan `20261124300000_bulk_class_promotion.sql` tetap belum diterapkan ke production.
- Project Supabase Website Sekolah production dan project Supabase kedua tidak disentuh.
- Status fitur kenaikan kelas massal: CI hijau; menunggu pull dan uji UI oleh pengguna. Uji harus menggunakan tahun ajaran berikutnya dan kelas target yang kapasitasnya memadai; kelas XII tidak muncul sebagai kelas asal.
- Kandidat pekerjaan lanjutan setelah QA: alur kelulusan siswa kelas XII yang mengubah status siswa menjadi `graduated`, mengisi tanggal kelulusan, dan mempertahankan riwayat status. Aturan tanggal dan cakupan kelulusan perlu dipastikan sebelum implementasi.


## 2026-11-25 — Kelulusan massal siswa kelas XII

- Menambahkan migrasi baru `20261124310000_bulk_student_graduation.sql` dengan RPC `graduate_class_students` berkarakteristik SECURITY INVOKER. Fungsi memeriksa permission `classes:view`, `students:view`, `classes:update`, dan `students:update`; mengunci rombel serta tahun ajaran; hanya menerima kelas XII pada tahun ajaran aktif; lalu mengubah semua siswa aktif yang terdaftar menjadi `graduated` dan mengisi tanggal kelulusan dalam satu transaksi.
- Trigger `record_student_status_change` yang sudah ada mencatat perubahan status secara otomatis. Siswa yang bukan aktif tidak diubah. Pengulangan proses ketika tidak ada siswa aktif ditolak, dan kegagalan constraint membatalkan seluruh batch.
- Menambahkan validasi Zod dan server action yang menerapkan permission, memanggil RPC, mencatat activity log, serta merevalidasi halaman kelas dan siswa.
- Menambahkan bagian UI Kelulusan kelas XII di `/admin/kelas`, dengan daftar rombel XII pada tahun aktif, jumlah siswa aktif berdasarkan penempatan, dan input tanggal kelulusan per rombel. Bagian hanya tampil untuk akun dengan permission yang diperlukan.
- Runner database CI memuat migrasi 3100 dan assertion untuk penolakan permission, penolakan kelas non-XII, rollback penuh saat tanggal tidak valid pada salah satu siswa, kelulusan tiga siswa, penyimpanan tanggal, pencatatan tiga riwayat status, dan penolakan proses ulang.
- Migrasi 3100 belum diterapkan ke Supabase production. Urutan deployment untuk fitur kapasitas, kenaikan, dan kelulusan adalah 2900 → 3000 → 3100 setelah fondasi 2500–2800 yang sudah dikonfirmasi pengguna diterapkan. Project Supabase kedua tidak disentuh.
- Status verifikasi: menunggu GitHub Actions dan uji UI pengguna. Tidak ada klaim pengujian lokal.


### Catatan CI kelulusan — perbaikan fixture
- Run #45541329118: job `check` sukses, tetapi `database-tests` gagal saat menyiapkan fixture siswa karena test session tidak menyertakan permission `students:create`. Ini adalah kekurangan permission pada fixture CI, bukan hasil kegagalan RPC kelulusan.
- Memperbarui permission fixture untuk menyertakan `students:create` sebelum membuat tiga data calon lulusan. Commit perbaikan memicu CI ulang; status akhir belum diklaim sampai run terbaru selesai.

## 2026-11-25 — Perbaikan CI #260: delimiter blok kelulusan

- GitHub Actions run #45541600801 (CI #260) menunjukkan job `check` sukses, tetapi `database-tests` gagal saat parsing `tests/database/run.sql:349` dengan `syntax error at or near "$"`.
- Akar masalah: blok PL/pgSQL pengujian kelulusan massal memakai delimiter `do $` dan penutup `$;`, bukan pasangan dollar-quote `do $$` dan `$$;`. Memperbaiki kedua delimiter tanpa mengubah assertion atau migrasi.
- Job `check` pada run tersebut tetap sukses; database-tests harus dijalankan ulang pada commit perbaikan sebelum fitur dinyatakan lolos CI.
- Perubahan hanya pada runner pengujian dan dokumentasi. Tidak ada migrasi yang diterapkan ke Supabase production; project Supabase kedua tidak disentuh.

## 2026-11-25 — Koreksi delimiter tes kelulusan setelah CI #261

- CI #261 (run `45544507071`) masih gagal pada `tests/database/run.sql:349` dengan `syntax error at or near "$"`. Inspeksi file branch menunjukkan blok PL/pgSQL kelulusan masih menggunakan pembuka `do $` dan penutup `$;`.
- Mengganti delimiter khusus blok kelulusan menjadi pasangan `do $$` dan `$$;`, lalu memverifikasi pembuka dan penutup baru pada konten sebelum commit.
- Job `check` CI #261 sukses; database-tests masih gagal sampai workflow baru menyelesaikan seluruh assertion.
- Tidak ada migrasi yang diterapkan ke Supabase production dan project Supabase kedua tidak disentuh.


## 2026-11-25 — CI #262 kelulusan massal hijau

- GitHub Actions run #262 (`45545066948`) pada commit `c2765514f141cef1853172deaec34398043533f1` selesai dengan conclusion `success`.
- Run ini memvalidasi job pemeriksaan aplikasi dan database-tests; koreksi delimiter PL/pgSQL pada blok uji kelulusan sudah lolos.
- Migrasi `20261124290000_class_capacity_enrollment_guard.sql`, `20261124300000_bulk_class_promotion.sql`, dan `20261124310000_bulk_student_graduation.sql` tetap belum diterapkan ke Supabase production. CI menggunakan PostgreSQL disposable.
- Belum ada klaim pengujian UI/browser lokal. Setelah pull, pengguna tetap perlu menguji form kelulusan kelas XII, tanggal, hasil status, dan riwayat sebelum deployment database.
- Project Supabase Website Sekolah production maupun project Supabase kedua tidak disentuh.


## 2026-11-25 — Pengamanan privasi dan penempatan siswa individual

- Audit halaman `/admin/kelas` menemukan query data induk siswa dan roster penempatan dijalankan tanpa memeriksa `students:view`, sementara tabel roster juga dirender untuk semua akun dengan `classes:view`. Memperbaiki agar query siswa/roster hanya dijalankan dan ditampilkan bila akun memiliki `students:view`.
- Form penempatan individual sekarang hanya tersedia dalam area yang dilindungi `students:view`; server action juga memeriksa `classes:view`, `classes:update`, `students:view`, dan `students:update` sehingga tidak bergantung pada visibilitas UI.
- Server action memverifikasi bahwa kelas tujuan berada pada tahun ajaran aktif, menolak pemilihan kelas yang sama dengan penempatan saat ini, serta menampilkan pesan sukses/error khusus penempatan.
- Perubahan hanya pada halaman admin dan server action serta dokumentasi. Tidak ada perubahan migrasi atau data Supabase; migrasi 2900–3100 tetap belum diterapkan ke production dan project Supabase kedua tidak disentuh.
- Status verifikasi: menunggu CI; belum ada klaim uji browser/local.


## 2026-11-25 — CI #264 hijau dan keputusan deployment database

- GitHub Actions run #264 (`45546928971`) pada commit `97bc9b619561201d43c59395555da6956056c435` selesai dengan conclusion `success`; job `check` dan `database-tests` keduanya hijau.
- Job `check` meliputi install dependency, lint, typecheck, unit test, dan build. Job `database-tests` berhasil menjalankan migrasi serta assertion PostgreSQL disposable, termasuk tes konkurensi kapasitas kelas.
- Hasil CI memverifikasi kode dan migrasi dalam lingkungan tes terisolasi; bukan penerapan atau verifikasi langsung pada Supabase production.
- Audit ulang status deployment: migrasi `20261124290000_class_capacity_enrollment_guard.sql`, `20261124300000_bulk_class_promotion.sql`, dan `20261124310000_bulk_student_graduation.sql` masih pending di production. Fondasi 2500–2800 sebelumnya telah dikonfirmasi pengguna diterapkan.
- Tidak menerapkan migrasi production pada sesi ini. Sebelum deployment, pengguna perlu menyelesaikan smoke test UI (kapasitas, penempatan dengan/tanpa `students:view`, kenaikan massal, dan kelulusan kelas XII), memastikan backup production tersedia, lalu memeriksa `supabase migration list --remote` pada project Website Sekolah yang benar. Jangan menyentuh project Supabase kedua.
- Jika riwayat remote menunjukkan hanya migrasi 2900–3100 yang tertunda dan backup sudah dipastikan, jalankan penerapan berurutan 2900 → 3000 → 3100, lalu verifikasi ulang daftar migrasi remote dan alur aplikasi. Hentikan bila ada versi tak dikenal atau ketidaksesuaian riwayat.
- Belum ada pengujian browser/local yang diklaim dan tidak ada SQL yang dijalankan terhadap Supabase production.


## 2026-11-25 — Pengamanan perubahan status melalui form data induk

- Audit alur CRUD siswa menemukan form umum tambah/edit mengizinkan pemilihan status `active`, `graduated`, `transferred`, atau `withdrawn` dan pengisian tanggal kelulusan secara langsung.
- Ini berpotensi melewati aturan proses akademik khusus, misalnya kelulusan massal yang hanya boleh dilakukan untuk rombel XII pada tahun ajaran aktif, serta membuat status/tanggal kelulusan tidak sinkron dengan riwayat.
- Form umum sekarang hanya mengelola data induk. Siswa baru selalu dibuat dengan status `active` dan `graduation_date = null`; saat edit, server action tidak mengirim kolom status/tanggal kelulusan sehingga nilai lifecycle yang sudah ada tetap dipertahankan.
- Menghapus field status dan tanggal kelulusan dari schema/form generik. UI memberi keterangan bahwa perubahan status harus melalui proses akademik khusus. Detail siswa tetap menampilkan status dan tanggal kelulusan.
- Perubahan ini tidak mengubah migrasi atau database production. Proses khusus untuk status `transferred` dan `withdrawn` masih perlu dirancang terpisah; fitur kelulusan XII tetap memakai RPC khusus.
- Status verifikasi: menunggu CI dan uji pengguna. Tidak ada pengujian lokal yang diklaim; tidak ada project Supabase yang disentuh.

## 2026-11-25 — Perbaikan CI #266: test schema lifecycle siswa

- GitHub Actions run #45548734154 (CI #266) gagal hanya pada job `check`, langkah `pnpm test`; job `database-tests` berhasil.
- Log menunjukkan satu unit test lama di `tests/unit/student-schema.test.ts` masih mengharapkan schema form data induk menolak tanggal kelulusan sebelum tanggal lahir.
- Ekspektasi tersebut sudah tidak sesuai dengan desain terbaru: `status` dan `graduation_date` sengaja dikeluarkan dari schema umum agar perubahan lifecycle hanya melalui alur akademik khusus. Zod mengabaikan properti asing secara default.
- Memperbarui unit test agar memverifikasi bahwa payload legacy yang memuat status/tanggal kelulusan tidak menyebabkan schema umum gagal dan kedua properti tersebut tidak masuk ke hasil parse.
- Tidak mengembalikan field lifecycle ke form umum, tidak mengubah migrasi/database, dan tidak menyentuh Supabase production maupun project kedua.
- Status verifikasi: perubahan test dan dokumentasi didorong ke branch `main`; menunggu CI baru. Jangan menyatakan CI hijau sebelum run baru selesai.

## 2026-11-25 — Pengamanan lifecycle siswa pada batas privilege database

- Audit setelah CI #267 hijau menemukan bahwa migrasi fondasi masih memberikan privilege tabel-level `INSERT` dan `UPDATE` kepada role `authenticated`. Menghapus field status dari form/server action belum cukup: klien Supabase langsung masih dapat mencoba mengirim `status` atau `graduation_date`.
- Menambahkan migrasi baru `20261124320000_student_lifecycle_column_guards.sql`: mencabut privilege tabel-level INSERT/UPDATE, lalu memberi privilege kolom hanya untuk data induk; kolom `status`, `graduation_date`, `created_by`, dan `updated_by` tidak dapat ditulis langsung oleh role authenticated.
- Trigger audit baru menetapkan `created_by` / `updated_by` dari `auth.uid()`. Form/server action tidak lagi mengirim field audit maupun lifecycle; status awal menggunakan default database `active`.
- RPC kelulusan kelas XII diubah menjadi SECURITY DEFINER dengan `search_path = ''`, tetap memeriksa empat permission dan aturan kelas XII/tahun ajaran aktif sebelum mengubah status/tanggal. Ini diperlukan karena SECURITY INVOKER tidak dapat melewati pembatasan kolom baru. Eksekusi hanya diberikan kepada authenticated.
- Runner PostgreSQL disposable menambahkan migrasi 3200 dan assertion bahwa insert/update lifecycle langsung ditolak, insert siswa tetap default aktif, metadata actor dipercaya dari JWT, dan trigger riwayat tetap berjalan; skenario kelulusan tetap menguji RPC khusus.
- Memperbarui keterangan halaman edit agar sesuai dengan alur lifecycle khusus.
- Tidak ada migrasi yang diterapkan ke Supabase production dan project Supabase kedua tidak disentuh. Urutan deployment kini 2900 → 3000 → 3100 → 3200 setelah fondasi 2500–2800.
- Status verifikasi: menunggu CI. SECURITY DEFINER RPC dan perubahan privilege harus lulus seluruh database-tests sebelum dianggap siap.


## 2026-11-25 — Perbaikan CI #268: privilege kolom ID siswa

- GitHub Actions run #268 (`45555596174`) pada commit `05c45e20a647279c2175ba82d57f0b8b2156a89f` gagal hanya pada job `database-tests`; job `check` sukses.
- Log PostgreSQL menunjukkan fixture uji langkah 5 gagal saat melakukan INSERT siswa dengan ID eksplisit: privilege INSERT kolom `id` belum diberikan setelah privilege tabel-level dicabut.
- Memperbaiki migrasi `20261124320000_student_lifecycle_column_guards.sql` dengan memberikan privilege INSERT kolom `id` kepada role authenticated. Kolom lifecycle (`status`, `graduation_date`) dan audit (`created_by`, `updated_by`) tetap tidak dapat ditulis langsung; privilege UPDATE untuk `id` juga tetap tidak diberikan.
- Perbaikan mempertahankan pembatasan lifecycle di database dan mendukung fixture serta klien yang menentukan UUID saat INSERT. Tidak mengubah RPC kelulusan atau kebijakan RLS.
- Belum ada klaim CI ulang berhasil sampai workflow pada commit perbaikan selesai. Migrasi 3200 tetap belum diterapkan ke Supabase production; project Supabase kedua tidak disentuh.


## 2026-11-25 — Mutasi siswa: pindah dan mengundurkan diri

- Pengguna mengonfirmasi aturan domain: ketika siswa pindah atau mengundurkan diri, penempatan kelas pada tahun ajaran aktif harus ditutup otomatis, kapasitas kelas dibebaskan, dan riwayat penempatan lama tetap disimpan.
- Baseline GitHub Actions CI #269 pada commit `79c27dcdac1526f0fa9b35f98c0dab2cbd11063c` dikonfirmasi hijau oleh pengguna.
- Menambahkan migrasi baru `20261124330000_student_transfer_withdrawal.sql`: kolom `ended_at` dan `ended_by` pada enrollment; pembatasan privilege agar klien authenticated tidak dapat menutup atau mengubah metadata penutupan secara langsung; trigger counter membebaskan slot saat penempatan ditutup; RPC `transition_student_status` memeriksa permission dan mengubah status serta menutup enrollment tahun ajaran aktif dalam satu transaksi.
- Enrollment dan `student_class_history` tidak dihapus. Baris penempatan ditandai berakhir sehingga histori tetap dapat ditelusuri. Penutupan hanya menyasar penempatan pada tahun ajaran aktif; penempatan tahun ajaran sebelumnya tidak diubah.
- Menambahkan server action dan kontrol pada detail siswa untuk status `transferred` dan `withdrawn`; perubahan status tetap tidak tersedia pada form data induk.
- Daftar roster kelas dan penempatan tahun ajaran aktif hanya menampilkan enrollment yang belum ditutup. Server action perpindahan kelas tidak lagi mengirim metadata audit yang dilindungi.
- Runner PostgreSQL disposable ditambah assertion privilege, transfer, withdrawal, pengurangan counter kapasitas, dan retensi riwayat penempatan/status.
- Status verifikasi implementasi: menunggu CI. Tes lokal tidak dijalankan oleh asisten. Migrasi 3300 belum diterapkan ke Supabase production; project Supabase kedua tidak disentuh. Jangan menjalankan migrasi production tanpa persetujuan eksplisit, backup, dan pemeriksaan urutan.


### Catatan verifikasi awal migrasi mutasi siswa

- CI #271 menunjukkan bahwa penggantian trigger guard awal belum mempertahankan reservasi kapasitas kelas tujuan saat perpindahan kelas biasa. Job aplikasi (lint, typecheck, unit test, build) lolos; database-tests berhenti pada assertion counter perpindahan.
- Memulihkan mekanisme reservasi slot atomik dan penguncian rombel dari migrasi kapasitas 2900 di dalam trigger guard baru, sambil tetap menambahkan validasi penutupan enrollment. Koreksi ini mempertahankan perilaku perpindahan kelas yang sudah ada.
- CI #272 dan #273 gagal pada revisi sebelum koreksi trigger kapasitas; hasil dan perbaikannya dicatat pada bagian verifikasi akhir di bawah.


### Verifikasi akhir mutasi siswa — CI #274 hijau

- GitHub Actions run #274 (`45562790576`) pada commit `896c10f647c44a2dc8cc29628425176c9fa71550` selesai dengan conclusion `success`.
- Job `check`: lint, typecheck, unit test, dan build seluruhnya sukses.
- Job `database-tests`: seluruh migrasi dan assertion PostgreSQL sukses, termasuk tes transfer dan pengunduran diri, privilege penutupan enrollment, pelepasan kapasitas, retensi riwayat, konkurensi aktivasi tahun ajaran, serta konkurensi kapasitas kelas.
- Kegagalan database-tests pada CI #271–#273 menjadi umpan balik iteratif: #271/#272/#273 menangkap bahwa trigger guard mutasi harus tetap mempertahankan reservasi kapasitas saat perpindahan kelas biasa; koreksi di commit `896c10f` mengembalikan mekanisme lock dan reservasi atomik. CI #274 memvalidasi koreksi tersebut.
- Status fitur mutasi siswa: CI hijau. Uji UI/browser oleh pengguna masih diperlukan setelah pull.
- Migrasi `20261124330000_student_transfer_withdrawal.sql` belum diterapkan ke Supabase production. Penerapan production tidak dilakukan oleh asisten; project Supabase kedua tidak disentuh. Ikuti urutan migrasi yang tercatat dan lakukan backup serta verifikasi target sebelum deployment dengan persetujuan eksplisit pengguna.

## 2026-11-25 — Verifikasi browser mutasi siswa: transfer berhasil

- Pengguna mengonfirmasi ada perubahan/migrasi yang sebelumnya belum di-push; setelah melakukan push, pengujian melalui browser diterima sistem.
- Pengguna berhasil mengubah status seorang siswa menjadi `transferred` melalui alur detail siswa. Ini mengonfirmasi jalur UI → server action → RPC `transition_student_status` dapat dijalankan pada environment yang diuji.
- Hasil ini melengkapi CI #274 yang sebelumnya hijau untuk lint, typecheck, unit test, build, dan database-tests termasuk transfer/withdrawal, pelepasan kapasitas, serta retensi riwayat.
- Pengujian browser yang dikonfirmasi secara eksplisit baru mencakup status `transferred`; alur `withdrawn` belum dikonfirmasi oleh pengguna.
- Status penerapan migration: pengguna melaporkan push yang tertinggal telah dilakukan dan alur transfer browser berhasil. Asisten tidak menjalankan atau mengubah database production.
- Project Supabase kedua tidak disentuh.



## 2026-11-25 — Fondasi onboarding akun Portal Siswa

- Keputusan produk: dua jalur berjalan berdampingan, yaitu undangan yang dibuat admin untuk satu data siswa dan pendaftaran mandiri yang wajib diverifikasi admin.
- Menambahkan migrasi `20261124340000_student_portal_account_onboarding.sql`: relasi satu-ke-satu akun Auth ↔ data siswa, antrean pendaftaran mandiri, undangan sekali pakai dengan token acak 256-bit yang disimpan sebagai hash SHA-256, role terbatas `siswa`, serta permission `student_portal:view`.
- Pembuatan undangan mensyaratkan `students:view` dan `students:update`, hanya untuk siswa aktif tanpa akun portal, dan token berlaku tujuh hari. Token mentah hanya dikembalikan saat RPC membuat undangan; database hanya menyimpan hash.
- Klaim undangan menghubungkan akun Auth yang sudah dibuat, mengaktifkan profil, dan memberikan role siswa secara atomik. Pendaftaran mandiri tetap nonaktif tanpa role sampai admin menyetujui; persetujuan mencocokkan NIS, nama, tanggal lahir, dan status siswa aktif secara persis.
- Fungsi profil Portal Siswa hanya mengembalikan nama, NIS/NISN, status, tahun masuk, jurusan, kelas, dan tahun ajaran; tidak membuka alamat, tanggal lahir, telepon wali, atau catatan internal. Tidak ada policy SELECT umum untuk tabel students bagi role siswa.
- Pengujian PostgreSQL disposable ditambah untuk klaim undangan, aktivasi tertunda pendaftaran mandiri, pencocokan data saat approval, role terbatas, larangan direct write, dan pembatasan kolom profil.
- Tahap ini baru fondasi database/RPC. UI pendaftaran, halaman antrean admin, undangan dari detail siswa, login routing khusus siswa, dan dashboard Portal Siswa belum dibuat.
- Migrasi baru belum diterapkan oleh asisten ke Supabase production. Jangan jalankan migration push sebelum backup, pemeriksaan urutan remote, dan persetujuan eksplisit. Project Supabase kedua tidak disentuh.
- Verifikasi CI untuk commit ini menunggu hasil GitHub Actions; belum ada klaim tes lokal.


### Catatan CI #277 — penyesuaian skema fixture dan assertion onboarding

- Database-tests CI #277 menemukan kolom `departments.name` tidak ada pada fixture minimal; skema production memang memiliki kolom tersebut. Fixture diperbarui agar fungsi profil dapat dikompilasi.
- Memisahkan assertion administratif dari role `authenticated`; tes kini tetap memanggil RPC pada role yang sesuai, tetapi membaca tabel internal untuk assertion setelah reset role database.
- Menghapus undangan lama yang belum diklaim sebelum menerbitkan token baru untuk siswa yang sama, sehingga indeks unik undangan aktif tidak menghalangi penerbitan ulang.
- CI #277 database-tests gagal pada tahap pembuatan fungsi profil; tidak ada klaim kelulusan CI. Koreksi dikirim sebagai commit baru dan menunggu run berikutnya.


## 2026-11-25 — Alur autentikasi Portal Siswa

- Menambahkan validasi pendaftaran Portal Siswa: email, password minimal delapan karakter, nama, serta NIS/tanggal lahir untuk jalur mandiri atau token 64 karakter untuk jalur undangan.
- Server action menggunakan Supabase Auth sign-up. Metadata onboarding diproses setelah sesi tersedia; bila konfirmasi email diaktifkan, pemrosesan ditunda sampai login pertama setelah verifikasi email.
- Login memproses klaim undangan atau pengajuan mandiri yang tertunda, lalu mengarahkan role `siswa` ke `/portal`; akun tanpa role tetap ditolak dan di-sign-out.
- Pemisahan guard server: `requireAdmin` tidak menerima role siswa, sedangkan `requireStudent` hanya menerima role siswa.
- UI halaman pendaftaran, antrean verifikasi admin, undangan detail siswa, dan dashboard Portal Siswa akan ditambahkan pada commit lanjutan. CI untuk perubahan autentikasi ini menunggu workflow baru.
- Migrasi 3400 belum diterapkan ke Supabase production; project Supabase kedua tidak disentuh.


## 2026-11-25 — UI onboarding dan dashboard awal Portal Siswa

- Menambahkan halaman `/portal/daftar` dengan dua jalur: pendaftaran memakai kode undangan admin atau pendaftaran mandiri memakai nama, NIS, tanggal lahir, email, dan password.
- Menambahkan halaman `/portal/menunggu` untuk status pengajuan mandiri yang belum disetujui.
- Menambahkan dashboard awal `/portal` melalui RPC profil terbatas; role siswa tidak membaca langsung tabel privat `students`.
- Menambahkan halaman admin `/admin/akses-siswa` untuk meninjau, menyetujui, atau menolak pengajuan. Approval mensyaratkan NIS, nama, tanggal lahir, dan status siswa aktif cocok persis.
- Detail siswa menyediakan pembuatan token undangan sekali pakai; token hanya ditampilkan kepada admin saat dibuat dan harus dibagikan secara pribadi.
- Jalur undangan adalah undangan admin, bukan pembuatan password/Auth user secara langsung. Siswa menetapkan password sendiri. Pembuatan Auth user langsung oleh admin memerlukan Auth Admin API secret terpisah yang belum dikonfigurasi dan tidak ditambahkan.
- UI dan auth flow menunggu CI baru serta uji browser pengguna. Migrasi 3400 belum diterapkan ke Supabase production; project Supabase kedua tidak disentuh.


### Catatan validasi UI Portal Siswa

- Menambahkan unit test schema pendaftaran untuk kedua jalur (token undangan dan mandiri), format token, tanggal kalender, email, serta panjang password.
- Memperbaiki pola validasi tanggal agar memeriksa digit tahun/bulan/hari dengan benar.
- Perubahan UI Portal Siswa di commit sebelumnya menunggu hasil CI; verifikasi browser belum dilakukan.


### Koreksi pola tanggal pada schema pendaftaran

- Review kode setelah penambahan unit test menemukan pola tanggal tersimpan dengan escape ganda sehingga regex tidak mengenali digit tanggal.
- Mengoreksi pola menjadi digit regex standar dan mempertahankan validasi kalender ISO.
- Unit test baru akan memverifikasi koreksi ini pada CI berikutnya.


### Catatan CI #280 — tipe activity action

- CI #280 pada commit `4c0544ef`: lint sukses, database-tests sukses, tetapi typecheck gagal karena union `ActivityAction` tidak memiliki nilai `approve` dan `reject`.
- Menggunakan action `verify` yang memang tersedia pada tipe activity log untuk kedua keputusan verifikasi; ringkasan log tetap membedakan persetujuan dan penolakan.
- CI #281/#282 akan memverifikasi koreksi ini beserta validasi tanggal pendaftaran yang diperbaiki.


## Verifikasi akhir onboarding Portal Siswa — CI #283 hijau

- GitHub Actions run #283 (`45566247613`) pada commit `93402b9aa5c0762ec825dc6d7def7cfc7f3285c4` selesai dengan conclusion `success`.
- Job `check`: lint, typecheck, unit test (termasuk schema pendaftaran Portal Siswa), dan build seluruhnya sukses.
- Job `database-tests`: migrasi 2500–3400 serta seluruh assertion onboarding lulus; tes konkurensi aktivasi tahun ajaran dan kapasitas kelas juga sukses.
- Perbaikan yang ditangkap CI selama iterasi: fixture jurusan harus menyertakan `departments.name`; delimiter PL/pgSQL dan assertion role database disesuaikan; activity log menggunakan enum `verify`; regex tanggal pendaftaran diperbaiki.
- Fitur onboarding dan dashboard awal sudah tersedia di branch `main`; belum ada uji browser yang dikonfirmasi untuk alur Portal Siswa.
- Migrasi `20261124340000_student_portal_account_onboarding.sql` belum diterapkan oleh asisten ke Supabase production. Lakukan pemeriksaan migration list remote, backup, dan persetujuan sebelum deployment. Project Supabase kedua tidak disentuh.
- Uji browser berikutnya: buat undangan dari detail siswa aktif, daftar menggunakan token, login ke `/portal`; lalu uji pendaftaran mandiri, pastikan akun tetap tertahan, setujui di `/admin/akses-siswa`, dan login kembali. Uji juga token kedaluwarsa/salah, data identitas tidak cocok, serta akun siswa yang sudah terhubung.

## 2026-11-25 — Hardening status akun Portal Siswa (migrasi 3500)

- Review sebelum deployment menemukan bahwa RPC klaim undangan dan approval pendaftaran belum secara eksplisit memverifikasi status akun `public.users` saat proses aktivasi.
- Menambahkan migrasi baru `20261124350000_student_portal_onboarding_account_state_guard.sql`; migrasi 3400 tidak diubah agar tetap immutable.
- `claim_student_portal_invitation` kini mengunci row akun dan hanya menerima akun yang masih `is_active = false` serta `deleted_at IS NULL`. Pemeriksaan dilakukan sebelum token dikonsumsi atau relasi akun dibuat.
- `approve_student_portal_registration` menerapkan pemeriksaan yang sama setelah mengunci request dan row akun, sebelum penautan siswa.
- Menambahkan assertion database untuk menolak klaim undangan dari akun aktif dan menolak approval jika akun menjadi aktif setelah pendaftaran. Pengujian memastikan token tidak dikonsumsi, relasi tidak dibuat, dan request tetap pending.
- `tests/database/run.sql` menerapkan migrasi 3500 setelah 3400 dan menjalankan skenario regresi tambahan.
- Perubahan disiapkan pada branch `main`; CI wajib hijau sebelum deployment. Belum ada migrasi yang diterapkan ke Supabase production.
- Backup gratis dibuat pengguna pada 2026-11-25: `web-sekolah-20261125-before-student-portal.dump`, ukuran 550 KB, TOC 789 entri, SHA-256 `c146afa3c7e4a46f154dae19d98ae3a7160b5606b5d2982fefccf15ff170d20b`. Arsip berhasil dibaca `pg_restore --list`; full restore belum diuji. Pastikan permission file `600` sebelum deployment.
- Target deployment tetap hanya Supabase Website Sekolah `nofznzznzjsvnkrmzpwx`. Jangan menyentuh project Supabase kedua.

### Hasil CI #286 — hardening Portal Siswa

- GitHub Actions run #286 (`45569059580`) pada commit `30f818ff0a46f2667244cf54eede4dca397c96e7` selesai dengan conclusion `success`.
- Job `check`: lint, typecheck, unit test, dan build seluruhnya sukses.
- Job `database-tests`: migrasi 2500–3500, assertion onboarding, penolakan akun Auth yang sudah aktif, serta tes konkurensi aktivasi tahun ajaran dan kapasitas kelas seluruhnya sukses.
- Hasil ini hanya memverifikasi CI pada database fixture terisolasi. Migrasi 3400 dan 3500 belum diterapkan ke Supabase production; jangan jalankan `db push` sebelum migration list remote, pemeriksaan backup/permission, dan persetujuan deployment.


## 2026-11-25 — Pemulihan migrasi hardening Portal Siswa

- Pemeriksaan setelah pengguna menjalankan `git pull origin main` menemukan commit dokumentasi `9435460c9c91ae08104c6a96a25f36855240ae23` secara tidak sengaja menghapus file migrasi `20261124350000_student_portal_onboarding_account_state_guard.sql` dan 81 baris assertion hardening dari `tests/database/run.sql`.
- Memulihkan migrasi 3500 dan runner database lengkap dari commit tervalidasi sebelumnya `30f818ff0a46f2667244cf54eede4dca397c96e7`; migrasi 3400 tetap tidak diubah.
- CI #286 memang hijau pada commit sebelum penghapusan, tetapi tidak memvalidasi keadaan branch setelah penghapusan. CI wajib dijalankan ulang pada commit pemulihan sebelum deployment.
- Pemeriksaan Supabase production menunjukkan migrasi 3400 belum diterapkan; 3500 tidak tercantum di remote karena belum ada di repository lokal/branch saat pemeriksaan. Backup pengguna berukuran 562.928 byte dengan permission `600`.
- Tidak ada `db push`, perubahan database production, atau perubahan pada project Supabase kedua. Deployment tetap menunggu CI baru dan persetujuan eksplisit pengguna.


## 2026-11-25 — Mempermudah akses publik pendaftaran Portal Siswa

- Audit repository memastikan halaman publik `/portal/daftar` dan formulir pendaftaran dua jalur (kode undangan atau mandiri) sebenarnya sudah tersedia; tautan pendaftaran juga sudah ada di formulir login.
- Temuan UX: halaman pendaftaran belum cukup terlihat dari website publik, sehingga pengunjung dapat mengira formulir belum tersedia.
- Menambahkan tautan **Portal Siswa** pada header desktop dan CTA **Daftar Portal Siswa** pada hero beranda agar siswa/orang tua dapat menemukan formulir tanpa harus membuka halaman login terlebih dahulu.
- Route pendaftaran tetap menggunakan halaman yang sama; tidak membuat formulir atau endpoint duplikat. Jalur mandiri tetap memerlukan persetujuan admin sebelum akun diaktifkan.
- Perubahan ini hanya pada navigasi/penemuan halaman publik. Tidak mengubah skema database, migrasi, atau data production.
- CI untuk commit navigasi ini menunggu hasil GitHub Actions; browser QA publik masih perlu dilakukan setelah deployment aplikasi.


## 2026-11-25 — Perbaikan pendaftaran Portal Siswa dan persetujuan daftar mandiri

- Audit alur browser menunjukkan pesan `Pendaftaran akun gagal. Periksa email dan password...` berasal dari kegagalan `supabase.auth.signUp()`, sebelum RPC pencocokan NIS/nama/tanggal lahir dijalankan. Jadi pesan tersebut tidak membuktikan bahwa data siswa di database tidak cocok.
- Mengganti pesan generik untuk kegagalan Auth dengan penjelasan berdasarkan kode error yang aman ditampilkan (email sudah terdaftar, format email, password lemah, pembatasan percobaan, signup dinonaktifkan, dan kegagalan pembuatan profil database). Log server hanya mencatat kode/status, bukan email atau password.
- Menambahkan persetujuan eksplisit pada jalur daftar mandiri. Field NIS dan tanggal lahir terkunci sampai checkbox dicentang; validasi server juga menolak permohonan daftar mandiri tanpa nilai persetujuan, sehingga tidak hanya mengandalkan kontrol browser.
- Jalur kode undangan tetap dapat digunakan tanpa checkbox daftar mandiri.
- Memperbarui unit test schema untuk memastikan persetujuan wajib pada daftar mandiri dan tidak diwajibkan untuk jalur undangan.
- Tidak mengubah migrasi atau database production. Belum ada klaim CI/lint/typecheck sampai workflow commit ini selesai.


## 2026-11-25 — Perbaikan regresi unit test pendaftaran Portal Siswa

- CI #290 (`45607411790`) gagal hanya pada satu unit test: `studentPortalSignupSchema` menolak tanggal lahir valid `2010-01-15`.
- Akar masalah: regex validasi tanggal di `src/features/auth/schema.ts` memiliki escaping berlebih (`\\d` pada source), sehingga mencari karakter literal backslash dan huruf d, bukan digit tanggal.
- Memperbaiki regex menjadi digit matcher TypeScript yang benar (`\d`) dan mempertahankan pemeriksaan tanggal kalender agar tanggal seperti 30 Februari tetap ditolak.
- Database tests pada CI #290 sukses; lint dan typecheck juga sukses. Unit test dan build harus dijalankan ulang pada commit perbaikan ini.
- Tidak ada perubahan migrasi atau database production.


## 2026-11-25 — Perbaikan konfirmasi email dan antrean verifikasi Portal Siswa

- Audit laporan redirect menemukan aksi `signUp()` belum mengirim `emailRedirectTo`, sehingga Supabase memakai Site URL proyek (yang saat ini mengarah ke `localhost:3000`). Pendaftaran kini mengarahkan email konfirmasi ke origin website yang sedang diakses dan endpoint aplikasi `/auth/callback`.
- Menambahkan callback server `src/app/auth/callback/route.ts` untuk menukar authorization code menjadi sesi, memproses metadata pendaftaran setelah email terkonfirmasi, menyimpan permohonan melalui RPC `submit_student_portal_registration`, lalu mengeluarkan akun dan mengarahkan pendaftar ke halaman menunggu verifikasi. Jalur undangan juga diklaim setelah konfirmasi.
- Mempertahankan fallback pada proses login untuk akun lama yang metadata pendaftarannya belum sempat diproses.
- Temuan navigasi admin: halaman `/admin/akses-siswa` dan action persetujuan sebenarnya sudah ada, tetapi route tersebut tidak dimasukkan ke daftar route aktif dan tidak memiliki item navigasi. Menambahkan menu **Verifikasi Portal Siswa** dengan permission `students:view`, sehingga antrean pendaftaran dapat ditemukan admin.
- Antrean ini memang terpisah dari `/admin/siswa`: data induk siswa tidak dibuat ulang. Admin memverifikasi dan menautkan akun pendaftar ke siswa aktif yang sudah ada.
- Tidak mengubah migrasi, skema, atau database production. Konfigurasi Supabase Auth URL Configuration tetap harus mengizinkan domain production dengan path callback `/auth/callback`; Site URL sebaiknya disetel ke domain production agar tautan fallback tidak memakai localhost.
- CI #291 untuk perbaikan regex sebelumnya selesai dengan status sukses. Status CI perubahan callback dan navigasi ini menunggu workflow commit terbaru.


## 2026-11-25 — Visibilitas Portal Siswa pada navigasi publik

- Menambahkan Portal Siswa ke daftar navigasi publik di dekat Beranda agar tampil pada menu desktop, dropdown, dan menu mobile.
- Menonjolkan tautan Portal Siswa dengan warna amber pada menu desktop dan mobile; tautan penting di footer juga ditambahkan.
- Menghapus tombol Portal Siswa terpisah pada header agar tidak ada duplikasi tautan.
- Tidak mengubah migrasi atau database production. CI untuk perubahan ini menunggu workflow commit terbaru.


## 2026-11-25 — Pengiriman ulang email konfirmasi Portal Siswa

- Menambahkan aksi server untuk meminta ulang email konfirmasi melalui Supabase Auth resend dengan tipe signup. URL callback memakai host website yang sedang diakses agar tautan kembali ke domain website, bukan localhost.
- Menambahkan formulir Email konfirmasi belum masuk pada halaman pendaftaran. Pendaftar dapat meminta tautan baru tanpa mencoba membuat akun ulang; UI menampilkan pesan untuk pembatasan laju dan akun yang sudah terkonfirmasi.
- Pengiriman ulang tidak membuat akun baru. Fitur ini hanya ditujukan bagi akun yang masih menunggu konfirmasi; akun yang sudah terkonfirmasi harus langsung masuk.
- Tidak mengubah migrasi atau database production. CI untuk commit sebelumnya #292 dikonfirmasi hijau semua; CI untuk perubahan ini menunggu workflow terbaru. Pengujian email nyata tetap diperlukan.


## 2026-11-25 — Perapian navigasi Portal Siswa dan formulir kirim ulang

- Memastikan Portal Siswa tampil sebagai item tersendiri di daftar menu publik desktop dan mobile dengan warna amber yang kontras.
- Menambahkan tautan Portal Siswa ke footer dan menghindari tombol duplikat pada header.
- Menambahkan UI permintaan ulang email konfirmasi pada halaman pendaftaran agar pengguna tidak mencoba signup berulang.
- Tidak ada perubahan database atau migrasi. CI terbaru perlu diverifikasi sebelum menyatakan pemeriksaan lulus.


### Koreksi markup formulir kirim ulang

- Mengganti pemisah baris literal yang sempat tersimpan pada JSX dengan newline sebenarnya agar file dapat diparse oleh ESLint/TypeScript.
- Menunggu hasil CI commit koreksi ini; CI sebelumnya mengidentifikasi parsing error pada file formulir, sementara database tests tetap sukses.


## 2026-11-25 — Pemulihan pengajuan setelah konfirmasi email

- Screenshot browser menunjukkan email sudah terkonfirmasi tetapi RPC penyimpanan pengajuan gagal; callback sebelumnya langsung sign-out sehingga metadata pendaftaran tidak bisa dipakai untuk retry dari halaman yang sama.
- Callback kini mempertahankan sesi dan metadata ketika penyimpanan gagal, serta mencatat kode/pesan/detail error database pada log server untuk diagnosis tanpa menampilkan detail sensitif ke publik.
- Menambahkan aksi Lanjutkan pengajuan yang mengulang RPC memakai metadata akun terkonfirmasi, tanpa membuat akun Auth baru. Duplikat hanya dianggap sukses jika antrean pengajuan milik akun benar-benar ditemukan.
- Memperbaiki JSX formulir yang masih menyimpan karakter literal \\n di antara wrapper dan form.
- Tidak mengubah migrasi atau database production. CI untuk commit ini perlu diverifikasi; pengujian browser perlu memastikan pengajuan masuk ke Verifikasi Portal Siswa.


### Koreksi akhir tampilan pemulihan

- Memastikan urutan kondisi pesan pemulihan memakai grouping boolean yang benar untuk kedua parameter error.
- Koreksi literal pemisah baris JSX divalidasi terhadap isi file pada branch sebelum commit.

- Pemeriksaan isi file memastikan karakter backslash-n literal di awal form diganti menjadi baris baru JSX yang sebenarnya.


## 2026-11-25 — Pemulihan pendaftaran tanpa metadata dan salin kode undangan

- Hasil uji pengguna: CI #299 hijau; callback konfirmasi sudah berhasil, tetapi aksi pemulihan menampilkan metadata pendaftaran tidak ditemukan. Ini menunjukkan data identitas pendaftaran tidak tersedia pada user metadata di sesi pemulihan. Penyebab historis persisnya belum dapat dipastikan dari bukti yang tersedia.
- Memperbaiki aksi pemulihan agar tetap dapat mengirim pengajuan ketika metadata tidak tersedia: pendaftar dapat mengisi ulang nama lengkap, NIS, dan tanggal lahir saat masih login dengan akun terkonfirmasi. Validasi dilakukan di server; RPC database tetap menjadi penjaga bahwa akun harus belum aktif dan belum terhubung.
- Jika metadata masih tersedia, data metadata diprioritaskan. Jika RPC mendeteksi duplikat, sistem hanya melanjutkan bila antrean untuk user yang sama benar-benar ditemukan.
- Menambahkan tombol **Salin kode undangan** pada detail siswa admin. Menggunakan Clipboard API pada HTTPS, menyediakan fallback instruksi salin manual, dan mempertahankan kode agar dapat dipilih/disalin dengan tekan lama.
- Pengiriman ulang email tidak mencoba melewati batas Supabase Auth. Rate limit provider tetap dihormati; pengguna diarahkan menunggu jika batas pengiriman tercapai. Pengujian email nyata diperlukan setelah deployment.
- Tidak mengubah migrasi atau database production. Menunggu CI commit ini.


## 2026-11-25 — Tombol pemulihan langsung terlihat setelah konfirmasi

- Temuan pengguna: pesan callback meminta menekan tombol di bawah, tetapi tombol pemulihan berada setelah formulir pendaftaran dan kirim ulang email yang panjang.
- Route `/portal/daftar?error=lanjutkan` kini mengaktifkan mode pemulihan khusus dan menampilkan formulir pemulihan tepat di bawah pesan konfirmasi, di bagian atas halaman.
- Dalam mode pemulihan, formulir signup baru dan resend email disembunyikan agar pengguna tidak membuat akun baru atau mengirim email lagi secara tidak perlu.
- Pesan `error=konfirmasi` diperjelas agar tidak mengklaim email berhasil dikonfirmasi jika pertukaran kode gagal.
- Tidak ada perubahan database/migrasi. CI dan uji browser setelah deployment masih diperlukan.


- CI #301 menemukan parsing error ESLint: cabang ternary mode pendaftaran menghasilkan dua elemen sibling tanpa fragment. Membungkus formulir signup dan bagian kirim ulang email dalam React Fragment; mode pemulihan tetap satu section. Database tests CI #301 lulus.


## 2026-11-25 — Countdown pengiriman ulang email konfirmasi

- CI #302 pada commit `d7515f94acfdffe5f5de495fb2eb60f0dc0fc189` dikonfirmasi hijau oleh pengguna.
- Menambahkan countdown 60 detik pada tombol kirim ulang email konfirmasi. Setelah signup berhasil mengirim email, timer langsung terlihat; setiap percobaan kirim ulang juga memulai jeda 60 detik berikutnya.
- Tombol dinonaktifkan selama countdown untuk mengurangi klik berulang. Batas ini hanya UX; Supabase tetap menjadi enforcement server-side.
- Menambahkan catatan bahwa layanan email bawaan Supabase memiliki batas 2 email per jam untuk seluruh project (bukan per pengguna). Karena itu countdown 60 detik adalah jeda minimum dan tidak menjamin kuota project sudah tersedia.
- Referensi resmi Supabase: Auth Rate Limits (cooldown signup 60 detik; built-in email provider 2 email/jam), Testing Auth Flows, dan Send Custom SMTP. Tidak ada perubahan SMTP, Auth config, database, atau migrasi.
- Menunggu CI untuk commit countdown ini dan uji browser setelah deployment.


## 2026-11-26 — Audit arsitektur dan pencatatan pekerjaan tertunda

- Audit ulang branch `main`, README, progress, tree repository, riwayat commit, dan workflow terbaru.
- Commit terbaru saat audit: `d5e8401541b2bafcc835e27b23ed06441fc3cbdd`.
- CI #303 sukses pada kedua job: `check` (lint, typecheck, unit test, build) dan `database-tests`.
- Menyelaraskan bagian Status saat ini dengan keadaan repository setelah pengembangan lifecycle siswa dan Portal Siswa.
- Menambahkan `docs/known-issues-and-deferred.md` sebagai daftar terpusat pengujian tertunda, batasan layanan email, verifikasi deployment, dan pekerjaan QA yang belum dikonfirmasi.
- Uji browser pendaftaran Portal Siswa sengaja ditunda oleh pengguna karena pembatasan pengiriman email bawaan Supabase. Countdown 60 detik hanya jeda UX; bukan penambahan kuota email.
- Tidak ada perubahan kode aplikasi, migrasi, konfigurasi runtime, atau database production.
- Rekomendasi fase berikutnya: rancang Modul Absensi Siswa, dimulai dengan aturan pencatatan per hari/rombel, status kehadiran, pencegahan duplikasi, koreksi dengan audit trail, matriks permission, dan kebutuhan rekap. Jangan membuat migrasi sebelum aturan domain disepakati.


## 2026-11-26 — Fondasi undangan akun guru (branch kerja)
- Menambahkan migrasi baru `20261124360000_teacher_account_invitations.sql`: pemetaan privat satu-ke-satu `teacher_user_links`, undangan guru dengan hash token, masa berlaku 24 jam, pencabutan, validasi email terverifikasi dan pencocokan email profil, serta klaim atomik yang mengaktifkan akun dan memberi role `guru`.
- Menambahkan form undangan pada halaman edit profil guru. Admin membuat tautan undangan untuk email yang sudah tercatat pada profil; tautan disalin dan dikirim melalui kanal resmi sekolah (belum mengirim email otomatis).
- Menambahkan halaman aktivasi `/guru/aktivasi`; guru menetapkan password sendiri. Callback Auth mengklaim undangan setelah verifikasi email.
- Login role guru diarahkan ke `/ruang-guru`; guard area admin menolak akun guru murni. Akun dengan role admin yang sah tetap menggunakan area admin.
- `/ruang-guru` saat ini merupakan landing awal, belum memuat roster atau absensi.
- **Belum diuji dan belum diterapkan:** migrasi, flow signup/email/callback, role redirect, dan browser QA. Jangan menjalankan `db push` tanpa persetujuan eksplisit dan pemeriksaan migration list remote.
- Commit dasar branch: `a1043ab4c355e29415c937c8156e5f4bc9f01d76`. Semua file perubahan harus diperiksa CI sebelum merge.


### Catatan perbaikan CI undangan guru
- CI #305: lint lolos; typecheck gagal karena action log memakai nilai `revoke` yang tidak tersedia pada tipe activity action. Database test juga menemukan fixture belum memiliki role `guru`.
- Perbaikan: gunakan action log `update` untuk pencabutan undangan dan pastikan role sistem `guru` tersedia secara idempotent pada migrasi fitur.
- CI #306: lint, typecheck, dan unit test lolos; database test menemukan fixture permission belum mengikuti permission khusus `teacher_accounts:manage`. Perbaikan fixture dan pemberian permission kepada role `admin_sekolah` sudah disiapkan pada commit berikutnya.
- Menambahkan validasi pasangan token/email sebelum signup Auth agar alamat email yang salah tidak membuat akun Auth yatim yang tidak dapat diklaim.
- Status akhir tetap menunggu CI pada commit terbaru; jangan menandai fitur lulus sebelum job database dan build selesai.
- CI #307: typecheck dan unit test lolos; database test menemukan delimiter fungsi validasi token/email terpotong pada migrasi. Fungsi diperbaiki dengan dollar-quote bernama, validasi token heksadesimal tanpa pola ambigu, serta grant execute eksplisit untuk anon/authenticated. Menunggu CI ulang pada commit sesudah perbaikan ini.
- Audit lanjutan menemukan trigger `users_guard` dari onboarding siswa hanya mengizinkan aktivasi mandiri jika ada `student_portal_accounts`. Migrasi guru kini memperluas guard agar akun baru dapat aktif mandiri hanya setelah `teacher_user_links` dibuat melalui klaim undangan terverifikasi. Fixture database kini memasang trigger yang sama dan menguji aktivasi sebelum/sesudah link.
- CI #309: database job berhenti pada bootstrap karena delimiter fungsi trigger fixture memakai `$` tunggal. Fixture diperbaiki memakai delimiter bernama `$stub$`; menunggu CI ulang.
- Penguatan fixture: berikan grant UPDATE pada `public.users` agar skenario pra-klaim benar-benar melewati trigger status (bukan berhenti di privilege tabel), lalu assertion memastikan akun tetap nonaktif saat link belum ada.
- CI #311: guard trigger sudah berjalan, tetapi assertion pasca-penolakan mencoba membaca `public.users` saat masih ber-role authenticated tanpa grant SELECT fixture. Assertion dipindahkan setelah `RESET ROLE`; pengujian tetap menjalankan UPDATE di bawah role authenticated agar trigger yang diuji.
- **CI #312 sukses** pada commit `0da2e49b687fe89a0091a01cad3bb2e2ccc1ffae`: job `check` (lint, typecheck, unit test, build) dan `database-tests` seluruhnya sukses. Cakupan database termasuk penolakan aktivasi sebelum link guru tersedia dan aktivasi setelah klaim undangan.


## 2026-11-26 — Undangan akun guru digabung ke main
- PR #1 `feat(teachers): secure teacher account invitations` berhasil digabung ke `main` melalui squash merge.
- Commit merge: `7ec5cf7589c351f49e4fedddc106c074faf66a02`.
- CI #312 pada commit kode `0da2e49b687fe89a0091a01cad3bb2e2ccc1ffae` sukses; CI #313 pada head PR terakhir `e32d35b858c4a7a6cc37543ba9262fabbc7b3930` juga sukses. Lint, typecheck, unit test, build, database assertions, dan concurrency tests lulus.
- Migrasi `20261124360000_teacher_account_invitations.sql` **belum diterapkan ke Supabase production**. Tidak ada perubahan remote database pada sesi ini.
- Undangan admin saat ini menghasilkan tautan 24 jam untuk disalin dan dikirim manual melalui kanal resmi; belum ada email undangan otomatis.
- Halaman `/ruang-guru` masih landing awal. Belum ada roster kelas atau fitur absensi.
- Tindak lanjut: verifikasi migration list pada project Website Sekolah, pastikan backup, minta persetujuan sebelum deployment, lalu uji signup/verifikasi email pada domain production. Setelah fondasi guru terverifikasi, lanjutkan Modul Absensi Siswa sesuai aturan domain yang telah disepakati.


## 2026-11-26 — Peralihan verifikasi email ke OTP (branch kerja)
- Branch `feat/email-otp-verification` dibuat dari `main`.
- Kode mengalihkan pendaftaran Portal Siswa (undangan dan mandiri) serta aktivasi undangan Guru ke OTP 6 digit melalui Supabase Auth `verifyOtp({ type: "signup" })`.
- Pengiriman ulang kode OTP tersedia pada alur Portal Siswa dan Guru. Callback lama dipertahankan untuk kompatibilitas tautan yang sudah terkirim sebelum perubahan.
- **Konfigurasi eksternal wajib:** template email Signup/Confirmation di Supabase harus menampilkan `{{ .Token }}`; template yang hanya menggunakan `{{ .ConfirmationURL }}` tidak mengirim kode yang dapat dimasukkan di form.
- Konfigurasi dashboard Supabase belum diubah. Belum ada pengujian email nyata/browser production atau verifikasi kuota email provider.
- Tidak ada migrasi, perubahan database, perubahan project Supabase, atau deployment pada sesi ini.

- Pemeriksaan lanjutan setelah commit awal: memperbaiki pembungkusan JSX pada form aktivasi Guru dan mempertahankan tampilan langkah OTP saat validasi server menolak format kode.


- CI run `45833840670` pada commit `62c78826c4c36507490798f20bc9d4e8331b6d3e` sukses penuh: lint, typecheck, unit test, build, database assertions, dan concurrency tests. Ini belum mencakup pengiriman email nyata, browser QA, perubahan template Supabase, atau deployment.


## 2026-11-27 — Perbaikan tahap OTP setelah permintaan kirim ulang
- Audit kode setelah PR #3 digabung menemukan bahwa aksi kirim ulang OTP Portal Siswa hanya mengembalikan pesan/email, tanpa `awaitingOtp`; akibatnya kolom input OTP hanya tampil setelah signup awal berhasil, bukan setelah resend berhasil.
- Perbaikan pada branch `fix/student-otp-resend-flow`: respons resend sukses kini mengaktifkan tahap OTP dan membawa email yang diminta; UI memakai email dari respons resend untuk form verifikasi. Jika resend gagal/rate-limit, tahap OTP tidak diaktifkan oleh aksi resend.
- Terapkan pola state yang sama pada aktivasi Guru agar state verifikasi dan email tetap konsisten.
- Belum ada perubahan database, migrasi, konfigurasi Supabase, atau deployment. Perlu CI dan browser QA setelah PR ditinjau/digabung.


## 2026-11-27 — Diagnosis kegagalan signup setelah peralihan OTP

- Audit kode pada `main` menemukan pesan generik pendaftaran berasal dari fallback `getSignupErrorMessage()` saat Supabase Auth mengembalikan error yang belum dipetakan.
- Peralihan ke OTP membuat keberhasilan signup bergantung pada pengiriman email konfirmasi. Pengguna mengonfirmasi konfigurasi SMTP kustom Supabase telah diselesaikan pada 2026-11-26; pastikan template Confirm signup menggunakan `{{ .Token }}` dan lakukan uji pengiriman terkontrol.
- Memetakan kode Auth `email_address_not_authorized`, `smtp_error`, dan `unexpected_failure` ke pesan yang lebih spesifik agar kendala provider tidak lagi tampil sebagai error duplikasi email yang ambigu.
- **Batas perbaikan:** perubahan kode ini hanya memperjelas pesan error; tidak mengubah konfigurasi SMTP/Supabase. Status keberhasilan signup end-to-end tetap perlu divalidasi melalui uji email nyata.
- Tidak mengubah database, migrasi, konfigurasi Supabase, atau project lain.


## 2026-11-27 — Diagnostik lanjutan signup OTP
- Pengguna melaporkan pesan generik signup tetap muncul setelah pemetaan error pada PR #5.
- Audit menunjukkan fallback masih menyamarkan seluruh kode Auth yang belum dikenal; log signup juga hanya mencatat kode/status tanpa pesan provider.
- Branch `fix/auth-signup-diagnostic-errors` mengubah fallback agar menampilkan kode Auth dan status HTTP (tanpa menampilkan pesan provider mentah kepada pengguna), serta mencatat `error.message` di log server untuk diagnosis.
- Perubahan ini belum membuktikan atau memperbaiki akar kegagalan provider. Setelah deployment, satu percobaan terkontrol diperlukan untuk memperoleh kode diagnostik; jika pesan generik lama tetap tampil persis, periksa deployment Worker atau jalur form/action yang sedang dipakai.
- Tidak ada perubahan database, migrasi, konfigurasi Supabase, atau project lain. CI dan deployment belum diverifikasi.

## 2026-11-27 — Akar kegagalan OTP terkonfirmasi: kredensial SMTP Gmail
- Auth Logs production menunjukkan request `POST /signup` gagal dengan `error_code=unexpected_failure`, HTTP 500, dan respons SMTP Gmail `535 5.7.8 Username and Password not accepted (BadCredentials)`.
- Akar masalah terkonfirmasi berada pada autentikasi SMTP Gmail yang dikonfigurasi di Supabase, bukan pada validasi kode OTP atau komponen input. Supabase tidak dapat mengirim email konfirmasi sehingga signup gagal sebelum aplikasi mengaktifkan state input OTP.
- PR #7 pada branch `fix/gmail-smtp-auth-error-guidance` memetakan pesan Gmail 535 BadCredentials pada signup dan resend menjadi instruksi spesifik untuk admin memperbarui SMTP password menggunakan Google App Password. Pesan mentah provider tetap hanya dicatat di log server.
- Tindakan eksternal wajib: admin membuat Google App Password untuk akun Gmail pengirim (dengan 2-Step Verification aktif), lalu memperbarui password SMTP pada project Supabase Website Sekolah di Authentication → SMTP Settings. Jangan memakai password login Gmail biasa. Pastikan username dan sender email sesuai akun Gmail tersebut.
- Setelah SMTP diperbaiki, lakukan satu uji signup dan satu uji resend terkontrol; pastikan email OTP diterima dan template Confirm signup memakai `{{ .Token }}`. Jangan mengulang percobaan berkali-kali karena batas pengiriman provider.
- Perubahan PR #7 hanya menyentuh pesan diagnostik aplikasi dan dokumentasi. Tidak ada perubahan database, migrasi, secret, konfigurasi Supabase, project lain, atau deployment. CI dan browser QA masih menunggu.


## 2026-11-27 — Penyesuaian panjang OTP Supabase menjadi 8 digit
- Pengguna berhasil menerima email OTP setelah perbaikan SMTP, tetapi menemukan kode yang dikirim Supabase terdiri dari 8 digit sedangkan formulir dan validasi server hanya menerima 6 digit.
- Menyesuaikan input Portal Siswa: petunjuk, label, HTML pattern, dan maxLength menjadi 8 digit; validasi server `verifyStudentPortalOtp` kini menerima tepat 8 angka.
- Menyamakan alur aktivasi akun Guru dengan panjang 8 digit, termasuk input UI, pola HTML, pesan, dan validasi server, agar kedua alur email OTP konsisten dengan konfigurasi Supabase saat ini.
- Perubahan dilakukan pada branch `fix/gmail-smtp-auth-error-guidance` yang menjadi head PR #7. Tidak mengubah konfigurasi Supabase, template email, database, migrasi, atau deployment.
- CI dan pengujian browser/email nyata untuk panjang kode 8 digit masih perlu dijalankan setelah commit ini.
\n\n## 2026-11-27 — Pengikatan undangan Portal Siswa ke email\n- Temuan audit: form data induk siswa tidak memiliki kolom email, sedangkan RPC undangan hanya mengikat token ke `student_id`; klaim undangan sebelumnya tidak membandingkan email Auth dengan email yang dituju. Token dapat diklaim akun dengan email berbeda.\n- Menambahkan field email opsional pada form tambah/edit siswa, validasi server, penyimpanan, dan tampilan detail. Email harus diisi sebelum admin dapat membuat undangan.\n- Menambahkan migrasi `20261127300000_student_portal_invitation_email_binding.sql`: menyimpan `target_email` pada undangan, membuat undangan dari email siswa, dan memvalidasi kecocokan email Auth saat klaim. Undangan lama tanpa `target_email` tidak dapat diklaim; buat ulang setelah email siswa diisi.\n- Form detail siswa menampilkan alamat email target dan instruksi agar pendaftar memakai alamat yang sama.\n- Perubahan berada di branch `fix/student-portal-invitation-email`. Migrasi belum diterapkan ke Supabase; belum ada CI/browser/OTP end-to-end verification. Jangan menyatakan siap produksi sampai CI dan migration tests lulus.\n

## 2026-11-27 — Perbaikan penyimpanan data siswa dan verifikasi pendaftaran mandiri
- Audit PR #8 setelah merge menemukan kode aplikasi menulis `students.email`, tetapi migrasi `20261127300000_student_portal_invitation_email_binding.sql` harus diterapkan secara terpisah ke Supabase production. Jika belum diterapkan, insert/update data siswa gagal karena kolom email belum ada.
- Aksi simpan siswa kini mencatat kode, pesan, detail, dan hint error database pada log server; kode error kolom email yang belum tersedia dipetakan ke pesan yang menyebut nama migrasi yang perlu diterapkan. Email dinormalisasi dengan trim dan lowercase.
- Fungsi persetujuan pendaftaran mandiri diperbarui melalui migrasi `20261127310000_student_portal_registration_identity_normalization.sql`: NIS dibandingkan tanpa whitespace, nama dibandingkan tanpa membedakan kapitalisasi dan dengan spasi berulang dinormalisasi, sedangkan tanggal lahir tetap harus sama persis.
- Database test runner kini menerapkan kedua migrasi terbaru dan menambahkan skenario yang menguji kecocokan NIS/nama walau terdapat spasi dan perbedaan kapitalisasi pada data induk.
- Perubahan berada di branch `fix/student-save-and-registration-approval`; CI, pengujian migrasi, dan verifikasi production belum dilakukan. Migrasi harus diterapkan ke Supabase setelah memeriksa migration list remote dan memastikan urutan migrasi.

- Temuan tambahan dari CI database: migrasi students foundation memakai grant per kolom untuk melindungi status/audit. Karena itu menambahkan `students.email` tanpa grant eksplisit membuat insert/update oleh role `authenticated` ditolak walaupun kolom sudah ada. Migrasi perbaikan kini memberikan `INSERT(email)` dan `UPDATE(email)`; database test menegaskan kedua privilege tersebut tersedia.

- Audit migrasi lanjutan juga menemukan migrasi email PR #8 mengganti RPC klaim undangan dan tanpa sengaja menghilangkan guard akun Auth harus nonaktif/belum dihapus. Migrasi perbaikan terbaru memulihkan guard tersebut sambil mempertahankan pencocokan email undangan; guard yang sama dipertahankan pada RPC persetujuan mandiri.
- Fixture database dirapikan agar perubahan data uji dilakukan sebagai admin dan alamat email undangan sesuai dengan alamat Auth.


## 2026-11-27 — Arsip data siswa dari dashboard admin

- Menambahkan aksi **Arsipkan siswa** pada halaman detail siswa. Aksi memerlukan permission `students:delete` dan konfirmasi teks `HAPUS`; data aktif disembunyikan dari daftar utama.
- Penghapusan dibuat sebagai soft-delete melalui kolom `students.archived_at`, bukan hard-delete, agar riwayat status, penempatan kelas, dan audit akademik tidak rusak atau hilang.
- Dashboard memiliki tampilan **Lihat arsip** dan halaman detail arsip menyediakan aksi pemulihan dengan permission `students:update`.
- RPC database memeriksa permission dan menolak pengarsipan jika siswa masih terhubung ke akun Portal Siswa, memiliki undangan yang belum kedaluwarsa, atau masih mempunyai penempatan kelas aktif. Undangan baru juga ditolak untuk siswa yang sudah diarsipkan.
- Menambahkan database assertions untuk pengarsipan dan pemulihan serta memastikan riwayat status tetap tersimpan.
- Migrasi baru: `20261127320000_student_archive.sql`. Migrasi belum diterapkan ke Supabase production; perlu diperiksa dan diterapkan setelah PR lulus CI.
- Menunggu CI dan uji browser setelah merge/deploy. Tidak ada perubahan pada database production.


## 2026-11-27 — Portal Siswa selesai diuji dan Modul Absensi tahap pertama

- Pengguna mengonfirmasi simulasi pendaftaran Portal Siswa berhasil dan akun dapat login ke portal. Daftar deferred tidak lagi memuat item uji pendaftaran Portal Siswa.
- Keputusan domain absensi disetujui: satu sesi harian per rombel; guru wali kelas pencatat; status hadir/terlambat/sakit/izin/alpa; batas input hari ini hingga 7 hari ke belakang; submit memerlukan seluruh status; koreksi admin wajib alasan; lock/unlock oleh admin; siswa hanya melihat absensi sendiri setelah submit.
- PR #12 dibuat pada branch feat/student-attendance-daily.
- Migrasi 20261127330000_student_daily_attendance.sql menambah sesi, entri, histori koreksi, permission, dan RPC untuk roster, simpan draft, submit, koreksi, lock/unlock, serta pembacaan pribadi siswa.
- Route /ruang-guru menampilkan roster wali kelas dan form draft/submit. Route /admin/absensi menyediakan rekap harian, koreksi, dan lock/unlock. Portal Siswa menampilkan riwayat kehadiran pribadi.
- Database test runner diperbarui untuk menerapkan migrasi dan memeriksa akses tabel serta keberadaan RPC/permission.
- Tidak ada migrasi production yang dijalankan. Browser QA belum dilakukan. Rekap bulanan/persentase dan ekspor masih tahap berikutnya.


## 2026-11-27 — Modul Absensi masuk main dan audit lanjutan

- PR #12 `feat(attendance): implement daily student attendance` merged ke `main` pada merge commit `c7c15aa0bd2aee942a7e30563f10fa53fe27d03b`.
- CI #367 pada commit head PR `0a56f8933d6315d6ddc9bbbe428f49921cbb9fa8` sukses: lint, typecheck, unit test, build, database assertions, serta concurrency tests.
- Audit pasca-merge menemukan ketidaksesuaian UI: RPC membatasi input guru dari hari ini sampai 7 hari sebelumnya, tetapi halaman `/ruang-guru` selalu mengirim tanggal hari ini dan tidak menyediakan date picker.
- Perbaikan pemilihan tanggal sedang dikerjakan pada branch `fix/teacher-attendance-date-range`. Pilihan tanggal divalidasi di server dan batas database tetap menjadi enforcement utama.
- Browser QA absensi dengan akun guru wali kelas, admin, dan siswa masih belum dilakukan. Migrasi absensi belum diterapkan ke Supabase production; tidak ada perubahan production database pada pekerjaan ini.


## 2026-11-28 — PR absensi/arsip merged dan QA admin awal
- PR #13 `fix(attendance): allow teachers to select attendance dates` merged ke `main` melalui `db742ce0f6ba4b3ab546435f0826dfa40cd6c7b3`. Pemilih tanggal guru dan validasi server kini tersedia di main.
- PR #14 `fix(database): make student archive migration safe to resume` merged ke `main` melalui `01d3b0a3171c333a5c97b88cc222c6f9c511a3e5`. Penambahan `students.archived_at` memakai `ADD COLUMN IF NOT EXISTS`, dan database test menguji rerun migrasi.
- Pengguna mengonfirmasi CI seluruhnya hijau sebelum merge.
- Browser QA admin: pengguna mengonfirmasi tab Absensi tampil di dashboard admin dan rekap absensi termuat. Cakupan ini hanya memverifikasi tampilan/rekap harian; koreksi, lock/unlock, input guru, dan riwayat Portal Siswa belum terkonfirmasi.
- Tidak ada migrasi yang diterapkan ke Supabase production. Status migration history dan backup tetap perlu diverifikasi sebelum deployment.


## 2026-11-28 — Rekap bulanan absensi merged dan deployed
- PR #15 dokumentasi QA merged (`f283b144781c777f10a7f98d7da463b3ebe6b7ea`).
- PR #16 rekap bulanan absensi per rombel merged (`fef07c7122728456327fcebe08e76e42c373c26c`). Pengguna mengonfirmasi CI #375 hijau, PR merged, dan migrasi `20261128090000_student_attendance_monthly_summary.sql` sudah diterapkan ke Supabase.
- Rekap bulanan menghitung sesi `submitted`/`locked`, distribusi status, dan persentase `(present + late) / seluruh entri × 100`; draft dikecualikan.
- Pekerjaan berikutnya: ekspor CSV rekap bulanan. Branch `feat/attendance-monthly-csv-export` menambahkan endpoint terproteksi permission `attendance:view_all`, serializer CSV dengan BOM/escaping dan mitigasi formula injection, link unduh pada dashboard, serta unit tests. Menunggu CI dan review.
- Browser QA rekap bulanan/unduh CSV belum dikonfirmasi. Tidak ada perubahan database production untuk ekspor.


## 2026-11-28 — Ekspor CSV absensi bulanan
- PR #17 sudah merged dengan merge commit `081527840df3ac1229af7fdffe1b7d42e031ea5d`; pengguna mengonfirmasi CI hijau.
- Endpoint ekspor mengambil data dari RPC rekap bulanan, menjaga konsistensi dengan dashboard, dan memerlukan `attendance:view_all`.
- Belum ada migrasi database baru. Browser QA unduh dan validasi isi CSV masih tertunda.

## 2026-11-28 — Penguatan permission penempatan siswa individual
- Audit menemukan policy RLS INSERT/UPDATE `student_class_enrollments` hanya mewajibkan permission update, sedangkan server action penempatan individual juga mensyaratkan `classes:view` dan `students:view`. Klien PostgREST berpotensi melewati pemeriksaan view pada server action.
- Branch `fix/student-enrollment-rbac-guards-main` menambahkan migrasi `20261128100000_student_enrollment_permission_guards.sql`: INSERT/UPDATE kini mensyaratkan `classes:view`, `students:view`, `classes:update`, dan `students:update`.
- Database test menegaskan insert ditolak dan update tidak mengubah penempatan ketika akun tidak memiliki permission view. Browser QA UI tetap tertunda.
- Integrasi branch ke `main` menghilangkan konflik PR #19. CI #396 menemukan delimiter `DO $` yang terpotong menjadi `DO # Progress Pengembangan Website Sekolah

> Dokumen serah terima kerja. Baca sebelum melanjutkan dan perbarui setiap kali ada perubahan kode, database, konfigurasi, keputusan arsitektur, atau hasil pengujian.

## Status saat ini

- **Tanggal pembaruan:** 2026-11-28.
- PR #17 ekspor CSV absensi bulanan sudah merged (merge commit `081527840df3ac1229af7fdffe1b7d42e031ea5d`); pengguna mengonfirmasi CI hijau. Browser QA unduhan masih tertunda.
- PR #18 regression test lifecycle withdrawn sudah merged (merge commit `42b884b39db0b2c4a94ccf540edd36c1f7954d9d`); CI #393 sukses. Browser QA alur withdrawn masih tertunda.
- **Branch utama:** `main`; PR #12 (modul absensi), PR #13 (pemilihan tanggal absensi guru), PR #14 (idempotensi migrasi arsip siswa), PR #15 (pembaruan dokumentasi QA), dan PR #16 (rekap bulanan absensi), PR #17 (ekspor CSV), dan PR #18 (regression test lifecycle withdrawn) sudah merged. Merge commit PR #13: `db742ce0f6ba4b3ab546435f0826dfa40cd6c7b3`; PR #14: `01d3b0a3171c333a5c97b88cc222c6f9c511a3e5`.
- **CI:** PR #12 (run #367), PR #13 (termasuk run #371), dan PR #14 (run #370) dikonfirmasi pengguna seluruhnya hijau sebelum merge.
- **Tahap fungsional:** website publik/CMS, administrasi siswa/kelas/tahun ajaran/lifecycle, onboarding Portal Siswa, dan tahap pertama Modul Absensi Siswa. Browser QA admin pada 2026-11-28 mengonfirmasi tab Absensi tampil dan rekap harian termuat; koreksi serta lock/unlock belum diuji. Pengguna mengonfirmasi PR #16 sudah merged dan migrasi rekap bulanan sudah dideploy.
- **Portal Siswa:** pengguna mengonfirmasi simulasi pendaftaran berhasil dan akun dapat login pada 2026-11-27. Item pengujian pendaftaran Portal Siswa dihapus dari daftar deferred; cakupan konfirmasi tidak berarti seluruh edge-case sudah diuji.
- **Modul Absensi:** migrasi `20261127330000_student_daily_attendance.sql`, UI guru, rekap/koreksi admin, dan tampilan riwayat Portal Siswa sudah masuk main. Browser QA guru/admin/siswa masih tertunda.
- **Perbaikan lanjutan absensi:** pemilih tanggal guru (hari ini hingga 7 hari kalender sebelumnya), validasi server, dan retensi tanggal setelah submit/error sudah merged melalui PR #13.
- **Rancangan dan keputusan domain:** `docs/attendance-module-design.md`.
- **Daftar tertunda:** `docs/known-issues-and-deferred.md`.
- **Database production:** migrasi absensi belum diterapkan. Periksa migration list remote, review SQL, pastikan backup, dan minta persetujuan eksplisit sebelum deployment. Jangan sentuh project Supabase kedua.
- **Deployment aplikasi:** Cloudflare Workers/OpenNext (`wrangler.jsonc`).
- **Aturan kerja:** jangan mengklaim build/typecheck/test/migrasi/browser QA berhasil tanpa bukti.

## Ringkasan arsitektur

- Next.js App Router + TypeScript + Tailwind CSS 4.
- Supabase PostgreSQL/Auth/Storage dengan Row Level Security (RLS) dan Role-Based Access Control (RBAC).
- Query publik berada di `src/features/content/public-queries.ts` dan menggunakan `createPublicClient()` dengan anon key.
- Route website publik berada di `src/app/(public)/`; route administrasi berada di `src/app/admin/`.
- Fitur/domain berada di `src/features/`; integrasi Supabase, autentikasi, RBAC, dan storage berada di `src/lib/`.
- Migrasi database ditambahkan sebagai file baru dan diterapkan berurutan. Jangan mengubah migrasi lama yang mungkin sudah diterapkan.

## Pekerjaan selesai

### Fondasi dan keamanan
- Fondasi RBAC, role, permission, user profile, dan RLS tersedia melalui migrasi.
- Storage buckets dan activity log tersedia melalui migrasi.
- Identitas sekolah dan profil sekolah memiliki alur pengelolaan.
- Pengujian fase 3D sebelumnya dilaporkan lulus: 6 skenario lolos, 0 gagal.
- Prinsip keamanan: query publik menggunakan anon client; data tulis harus dilindungi RLS dan permission, bukan hanya disembunyikan di UI.

### Website publik
- Beranda dinamis, profil sekolah, kontak, metadata publik, dan robots.
- Halaman Guru dan Jurusan.
- Berita dan detail berita: `/berita`, `/berita/[slug]`.
- Pengumuman dan detail pengumuman: `/pengumuman`, `/pengumuman/[slug]`.
- Galeri dan detail album: `/galeri`, `/galeri/[slug]`.
- Prestasi dan detail: `/prestasi`, `/prestasi/[slug]`.
- Agenda mendatang/berlangsung dan detail: `/agenda`, `/agenda/[slug]`.
- Halaman daftar menyediakan empty state ketika belum ada konten publik.
- Agenda publik menampilkan kegiatan yang belum berakhir (akan datang atau sedang berlangsung), statusnya published, dan waktu publikasinya sudah tiba. Waktu detail ditampilkan dalam zona Asia/Jakarta.

### Fondasi konten database

| Migrasi | Isi | Status penerapan |
|---|---|---|
| `20261124100000_public_content_foundation.sql` | departments, teachers, news_categories, news, announcements | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124110000_default_teacher_unpublished.sql` | Default guru tidak langsung tampil | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124120000_public_galleries.sql` | galleries, gallery_images | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124130000_public_achievements.sql` | achievements + permission publish | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124140000_public_events.sql` | events + permission events:publish | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124150000_content_publication_guard.sql` | Penguatan RLS publish News, Announcements, dan Galleries | Diterapkan — dikonfirmasi pengguna 2026-11-24 |
| `20261124160000_announcement_publish_permission.sql` | Mendaftarkan permission `announcements:publish` yang dipakai policy RLS | Pending — belum diterapkan |

Semua konten publik mengikuti status publikasi dan waktu tayang. Operasi tulis harus mengikuti permission RBAC masing-masing modul.

## Audit struktur proyek — 2026-11-24

- README dan progress diperiksa terhadap branch `main`, termasuk tree route, konfigurasi package, navigasi, query publik, dan migrasi.
- Struktur domain dan pemisahan route publik/admin sudah terbentuk dan konsisten.
- Temuan awal: navigasi admin mencantumkan banyak modul yang belum memiliki route. Setelah tahap CMS Berita, route admin yang tersedia adalah `/admin`, `/admin/identitas`, `/admin/profil`, `/admin/pengaturan`, dan `/admin/berita`. Menu yang belum memiliki route kini disembunyikan dari sidebar.
- `publicNav` mencantumkan Siswa dan PPDB/SPMB, sementara route publik untuk beberapa menu itu belum terlihat di tree saat audit.
- README sebelumnya belum menyebut migrasi Galeri, Prestasi, dan Agenda; ringkasan database sudah diperbarui.
- Catatan progress lama memuat langkah yang sudah kedaluwarsa dan baris literal `\\n`; dokumen ini menggantinya dengan status yang diselaraskan terhadap tree terbaru.

## Perubahan terbaru

### 2026-11-24 — Agenda Sekolah
- Menambahkan migrasi `20261124140000_public_events.sql` untuk tabel `events`, indeks publikasi, trigger `updated_at`, validasi waktu mulai/selesai, URL pendaftaran HTTPS, serta RLS publik/staf.
- Menambahkan permission `events:publish`; create/update/delete dan publikasi dilindungi permission RBAC.
- Menambahkan tipe `PublicEvent`, `getPublicEvents`, dan `getPublicEventBySlug` di `src/features/content/public-queries.ts`.
- Menambahkan `/agenda` untuk agenda mendatang dan `/agenda/[slug]` untuk detail kegiatan.
- Detail agenda memuat waktu, lokasi, gambar, deskripsi, dan tautan pendaftaran bila tersedia.
- Waktu detail diformat dengan zona `Asia/Jakarta`.
- Commit migrasi: `16b4e96`; query: `071ebcb`; filter agenda mendatang: `dc62218`; daftar publik: `066a739`; detail: `272e96d`; format zona waktu: `3475d54`.
- README diperbarui pada commit `1048ba7`.
- Pengujian typecheck/lint/test setelah perubahan Agenda belum dijalankan atau dikonfirmasi. Migrasi Agenda belum dikonfirmasi diterapkan ke Supabase.

### 2026-11-24 — Prestasi Sekolah
- Menambahkan migrasi `20261124130000_public_achievements.sql` untuk tabel `achievements`, indeks, trigger, validasi tingkat/status/tanggal, serta RLS.
- Menambahkan permission `achievements:publish`; operasi tulis mengikuti permission RBAC.
- Menambahkan query publik daftar dan detail prestasi.
- Menambahkan `/prestasi` dan `/prestasi/[slug]`.
- Commit migrasi: `8caa738`; query: `c409ca0`; daftar: `d379a61`; detail: `79f8fef`.
- Pengguna mengonfirmasi `pnpm typecheck`, `pnpm lint`, dan `pnpm test` lolos setelah tahap ini.

### 2026-11-24 — Perbaikan query Galeri
- Menghapus blok import duplikat `server-only`, `cache`, dan `createPublicClient` pada `src/features/content/public-queries.ts`.
- Commit perbaikan: `952f32e`; catatan dokumentasi sebelumnya: `42c6789`.

### 2026-11-24 — Galeri Sekolah
- Menambahkan migrasi `20261124120000_public_galleries.sql` untuk `galleries` dan `gallery_images`, termasuk RLS dan permission.
- Menambahkan query publik album dan detail album.
- Menambahkan `/galeri` dan `/galeri/[slug]`.
- Commit migrasi: `260909f`; query: `a287b3f`; daftar: `cd89db6`; detail: `aa70729`; catatan progress: `ff91217`.

### 2026-11-24 — Berita dan Pengumuman
- Menambahkan query publik dan halaman daftar/detail berita serta pengumuman.
- Commit query: `648f858`; berita: `dd92fdf`, `776e8bb`; pengumuman: `673f491`, `eab72bb`.

### 2026-11-24 — Guru dan Jurusan
- Menambahkan query publik dan halaman `/guru`, `/jurusan`.
- Menambahkan migrasi default guru tidak dipublikasikan.
- Commit query: `b91180c`; Guru: `d900580`; Jurusan: `2596efd`; migrasi default: `baa74fe`; perapian kartu: `d00f30b`.

## Temuan dan tindak lanjut

1. Lanjutkan CMS Pengumuman; pertahankan pola validasi, server permission, activity log, RLS, dan dokumentasi progress.
2. Terapkan migrasi Supabase secara berurutan dan konfirmasi hasilnya. Verifikasi RLS menggunakan sesi anon dan akun dengan permission berbeda.
3. Setelah CMS Berita lolos, implementasikan CMS Pengumuman, Galeri, Prestasi, Agenda, Guru, dan Jurusan secara bertahap.
4. Audit serta sinkronkan menu publik yang belum memiliki route (misalnya Siswa dan PPDB/SPMB) sebelum dianggap siap.
5. Lakukan build Cloudflare/OpenNext dan pengujian browser responsif serta aksesibilitas setelah rangkaian halaman publik dan admin stabil.

## Catatan yang belum diverifikasi

- Penerapan migrasi konten, Galeri, Prestasi, Agenda, dan penguatan RLS publikasi pada Supabase aktif.
- Typecheck/lint/test setelah perubahan Agenda.
- Build Cloudflare/OpenNext.
- Pengujian browser untuk responsivitas, aksesibilitas, dan perilaku seluruh tautan navigasi.
- Ketersediaan data konten produksi dan validasi alur publikasi dari panel admin.


## 2026-11-24 — Tahap Admin CRUD dan Publikasi (modul pertama: Berita)

- Pengguna mengonfirmasi seluruh pemeriksaan Agenda sebelumnya lolos.
- Audit menemukan halaman admin yang tersedia masih terbatas dan sebagian besar tautan navigasi admin belum memiliki route.
- Audit keamanan menemukan kebijakan RLS News dan Announcements lama belum mensyaratkan permission `:publish` saat status diubah menjadi `published`; kebijakan insert Galeri juga belum mensyaratkan permission publikasi.
- Menambahkan migrasi `20261124150000_content_publication_guard.sql` untuk memperketat RLS News, Announcements, dan Galeri. Commit: `6acb18a`.
- Menambahkan validasi berita (Zod), server actions create/update/delete, pemeriksaan permission pada server, pencatatan activity log, dan revalidasi route. Commit schema: `ff25c16`; actions: `881dcfe`.
- Menambahkan editor berita dengan dukungan draft, publish, arsip, serta penjadwalan waktu Asia/Jakarta. Commit: `27fc102`.
- Menambahkan halaman daftar berita, tambah berita, edit berita, dan kontrol hapus dengan konfirmasi. Commit: `aa335c4`, `0204365`, `4a6cf5d`, `1a2f6ff`.
- Menambahkan penyaringan navigasi admin berdasarkan permission dan menyembunyikan modul yang belum memiliki route admin aktif agar tidak ada tautan mati. Commit: `2e99797`, `98e38ce`, `2dd1b04`, `884ecac`, `1972285`.
- Menambahkan unit test validasi schema berita. Commit: `ebfe419`.
- Perbaikan import tak terpakai pada halaman daftar berita: `d13e3d9`.
- Status pengujian perubahan CMS ini: pengguna mengonfirmasi `pnpm typecheck`, `pnpm lint`, dan `pnpm test` semuanya lolos (2026-11-24). Asisten tidak menjalankan tes secara lokal.
- Status migrasi `20261124150000_content_publication_guard.sql`: belum dikonfirmasi diterapkan ke Supabase.
- Modul Berita dinyatakan lolos pemeriksaan oleh pengguna. Tahap selanjutnya: gunakan pola yang sama untuk Pengumuman, kemudian Galeri, Prestasi, Agenda, Guru, dan Jurusan. Jangan menambahkan menu admin baru sebelum route dan permission guard modul tersedia.


## Panduan penerapan migrasi Supabase (belum dijalankan/dikonfirmasi)

Pengguna belum pernah mengonfirmasi penerapan migrasi konten. Status semua migrasi di tabel di atas tetap **Belum dikonfirmasi**. Tes aplikasi yang lolos tidak membuktikan migrasi database sudah diterapkan.

### Jalur yang direkomendasikan: Supabase CLI

1. Pastikan proyek Supabase yang benar dipilih dan pengguna memiliki akses.
2. Dari root repository, login CLI: `pnpm dlx supabase login` (atau gunakan instalasi Supabase CLI yang sudah tersedia).
3. Hubungkan folder proyek ke project Supabase yang benar: `pnpm dlx supabase link --project-ref <PROJECT_REF>`. Project ref dapat dilihat di Dashboard Supabase → Project Settings → General. Jangan menaruh access token atau database password di Git.
4. Periksa riwayat migrasi pada proyek Supabase remote (bukan local stack): `pnpm dlx supabase migration list --remote`. Tanpa `--remote`, CLI mencoba menghubungi database lokal di `127.0.0.1:54322` dan dapat gagal bila Docker/local stack tidak berjalan.
5. Jika riwayat remote cocok dan belum ada migrasi tertunda yang tidak dikenal, jalankan `pnpm dlx supabase db push`.
6. Periksa output CLI. Jika ada perbedaan riwayat, migrasi yang sudah pernah dijalankan secara manual, atau error, **berhenti** dan audit dahulu; jangan menjalankan ulang SQL secara membabi buta dan jangan memakai `migration repair` tanpa memastikan keadaan database.
7. Setelah berhasil, jalankan kembali tes integrasi yang relevan dan konfirmasi tanggal, project ref (boleh disamarkan), serta daftar migrasi yang berhasil. Baru ubah status migrasi di dokumen ini menjadi diterapkan.

**Penting:** jangan menjalankan seluruh file SQL secara manual di SQL Editor jika nanti akan mengelola migrasi dengan CLI, karena eksekusi manual tidak otomatis mencatat versi tersebut pada tabel riwayat migrasi CLI. Jika migrasi sebelumnya memang sudah dijalankan manual, hentikan dulu sebelum `db push`; kita perlu menyelaraskan riwayat secara hati-hati.

### Urutan migrasi konten yang harus diperiksa

- `20261124100000_public_content_foundation.sql`
- `20261124110000_default_teacher_unpublished.sql`
- `20261124120000_public_galleries.sql`
- `20261124130000_public_achievements.sql`
- `20261124140000_public_events.sql`
- `20261124150000_content_publication_guard.sql`

Migrasi fondasi sebelumnya (RBAC, akses, storage/activity log, identitas sekolah) juga harus tercatat pada database target. Jangan menganggap daftar di atas sebagai keseluruhan migrasi proyek.


### Bukti pemeriksaan migrasi remote — 2026-11-24

Pengguna menjalankan `pnpm dlx supabase migration list --remote` pada proyek production `Web-Sekolah` (project ref `nofznzznzjsvnkrmzpwx`). Output menunjukkan:

- Lima migrasi fondasi tercatat sama pada Local dan Remote: `20261123091127`, `20261123100631`, `20261123101642`, `20261123133817`, `20261123134224`.
- Enam migrasi konten belum memiliki timestamp Remote: `20261124100000`, `20261124110000`, `20261124120000`, `20261124130000`, `20261124140000`, `20261124150000`.
- Kesimpulan: enam migrasi tersebut pending berdasarkan riwayat CLI remote. Belum ada bukti bahwa skema konten telah dibuat di production.
- CLI melewati `.gitkeep` karena bukan file migrasi SQL; ini aman diabaikan.
- Peringatan pnpm native binary dan pemberitahuan versi CLI lebih baru bukan penyebab kegagalan; perintah remote berhasil terhubung.
- Langkah berikutnya: sebelum `supabase db push`, tinjau keenam file SQL, pastikan target project benar dan lakukan backup database production. Setelah itu jalankan push secara sadar, tinjau output, lalu ulangi `pnpm dlx supabase migration list --remote` untuk memastikan semua versi tercatat.

### Review SQL migrasi pending — 2026-11-24

- Keenam file migrasi pending (`20261124100000` sampai `20261124150000`) dibaca dari branch `main`.
- Isi utama: membuat tabel konten dan akademik, indeks, trigger `updated_at`, grants, RLS policies, menambah permission publikasi, mengubah default `teachers.is_published`, dan memperketat policy publikasi.
- Tidak ditemukan perintah `drop table`, `truncate`, atau penghapusan massal data pada keenam file yang ditinjau.
- Migrasi `20261124150000` menggunakan `drop policy if exists` untuk mengganti policy RLS; ini menghapus policy bernama tersebut lalu membuat policy penggantinya, bukan menghapus tabel/data.
- Review isi SQL bukan pengganti backup atau verifikasi skema live. Sebelum push ke production, lakukan backup dan preview migrasi jika CLI mendukung `--dry-run`; jangan lanjut jika preview menampilkan versi yang tidak diharapkan.

### Dry-run penerapan migrasi production — 2026-11-24

- Pengguna menjalankan `pnpm dlx supabase db push --remote --dry-run` terhadap project production `nofznzznzjsvnkrmzpwx`.
- Dry-run berhasil dan menampilkan tepat enam migrasi pending yang diharapkan: `20261124100000_public_content_foundation.sql`, `20261124110000_default_teacher_unpublished.sql`, `20261124120000_public_galleries.sql`, `20261124130000_public_achievements.sql`, `20261124140000_public_events.sql`, `20261124150000_content_publication_guard.sql`.
- Output secara eksplisit menyatakan migrasi tidak didorong ke database. Jadi sampai bukti push aktual tersedia, keenam migrasi tetap berstatus pending/belum diterapkan.
- Langkah aman berikutnya: pastikan backup database production tersedia/selesai, kemudian pengguna dapat menyetujui dan menjalankan `pnpm dlx supabase db push --remote`; setelah itu periksa ulang `pnpm dlx supabase migration list --remote`.

### Keputusan backup database — 2026-11-24

- Pengguna memilih tetap menggunakan paket Supabase gratis dan tidak melakukan upgrade berbayar hanya untuk fitur backup Dashboard.
- Backup otomatis/point-in-time dari Dashboard tidak tersedia pada paket saat ini; karena itu belum ada backup production yang terkonfirmasi.- Keenam migrasi konten sudah ditinjau dan dry-run hanya menampilkan enam file yang diharapkan. Tidak ditemukan `drop table`, `truncate`, atau penghapusan massal data, tetapi ini tidak menghilangkan risiko kegagalan SQL atau perubahan policy.
- **Jangan menyebut database sudah dibackup dan jangan menganggap migrasi sudah diterapkan.** Status keenam migrasi tetap pending.
- Opsi backup tanpa upgrade yang dapat dipertimbangkan: gunakan PostgreSQL `pg_dump` dari mesin pengguna dengan connection string database Supabase (secret disimpan lokal, tidak dikirim ke chat atau Git). Untuk backup yang lebih lengkap, gunakan custom-format dump yang mencakup schema dan data, lalu verifikasi file dump. Alternatif ekspor CSV per tabel dari Dashboard hanya mencadangkan data tabel yang dipilih dan bukan pengganti backup penuh.
- Sebelum memberi perintah backup yang spesifik, pastikan metode koneksi database yang tersedia (direct connection atau session pooler) dan apakah `pg_dump` terpasang. Jangan meminta pengguna menempelkan database password/connection string rahasia ke percakapan.
- Langkah berikutnya: siapkan dan verifikasi backup lokal gratis terlebih dahulu. Setelah itu pengguna dapat memutuskan apakah akan menjalankan `pnpm dlx supabase db push --remote`. Jika pengguna memilih tetap tanpa backup, jelaskan risiko production secara eksplisit dan minta persetujuan sadar sebelum memberi langkah push.

### Lingkungan backup lokal — 2026-11-24

- Pengguna mengonfirmasi lingkungan terminal: Kali Linux ARM64 (aarch64) pada kernel Android 14, hostname localhost, direktori kerja ~/web-sekolah.
- Rencana backup gratis menggunakan PostgreSQL pg_dump dari lingkungan Linux tersebut; belum ada perintah backup dijalankan dan belum ada file dump terverifikasi.
- Langkah pemeriksaan awal: command -v pg_dump dan pg_dump --version. Setelah hasil diketahui, tentukan apakah perlu memasang client PostgreSQL yang sesuai sebelum koneksi ke Supabase.
- Jangan meminta atau mencatat database password/connection string rahasia di chat maupun repository.

### Pemeriksaan pg_dump — 2026-11-24

- Pengguna menjalankan command -v pg_dump dan pg_dump --version pada Kali Linux ARM64; executable tersedia di /usr/bin/pg_dump, versi PostgreSQL 18.6 (Debian 18.6-3).
- Tidak perlu memasang PostgreSQL client tambahan pada tahap ini. Belum ada koneksi database atau backup yang dijalankan.
- Langkah berikutnya: ambil URI koneksi database dari Supabase Dashboard secara lokal, simpan secara aman sebagai environment variable tanpa menempelkannya ke chat/repository, lalu uji koneksi dan jalankan dump custom-format schema + data. Pastikan host/port sesuai mode koneksi Supabase dan jaringan IPv4/IPv6 lingkungan pengguna.


### 2026-11-24 — Mulai menyiapkan backup PostgreSQL dari Proot Kali/Termux

- Pengguna meminta pendampingan langkah demi langkah untuk membuat backup Supabase melalui PostgreSQL Direct Connection dari Proot Kali Linux di Termux Android, tetap pada paket gratis.
- Sebelum melanjutkan, README.md dan progress.md branch main dibaca ulang; commit terbaru yang terlihat saat audit adalah `2e9133e9fe3f0ccc77959c6a57b816cf152ca217` (`docs: record pg_dump availability`). README menegaskan stack Next.js 16.4.6, React 19, Tailwind CSS 4, Supabase PostgreSQL/Auth/RLS/Storage, Cloudflare Workers/OpenNext, dan kewajiban membaca serta memperbarui progress.md.
- progress.md mengonfirmasi enam migrasi konten `20261124100000`–`20261124150000` masih pending pada remote; dry-run sebelumnya hanya mem-preview keenam migrasi dan tidak mengubah database. Jangan jalankan `db push` sebelum backup selesai diverifikasi dan pengguna menyetujui langkah berikutnya.
- Lingkungan pengguna: Proot Kali Linux pada Termux/Android, ARM64/aarch64; `pg_dump` tersedia di `/usr/bin/pg_dump`, versi PostgreSQL 18.6.
- Dokumentasi resmi Supabase yang diperiksa (2026-11-24): untuk `pg_dump`/backup gunakan Direct Connection bila jaringan mendukung IPv6; jika tidak, gunakan Shared Pooler Session Mode (port 5432, IPv4). Jangan gunakan Transaction Pooler (port 6543) untuk backup. Connection string harus disalin dari Dashboard → Connect, bukan merakit host pooler sendiri. Direct connection Supabase Free menggunakan IPv6; session pooler tersedia melalui IPv4.
- Referensi resmi: https://supabase.com/docs/guides/database/connecting-to-postgres dan https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore.
- Tahap berikutnya: periksa kemampuan IPv6/DNS/TLS dari Proot, lalu pilih direct connection atau session pooler sesuai hasil; uji koneksi tanpa menampilkan password; jalankan custom-format `pg_dump` dengan schema + data; verifikasi file menggunakan `pg_restore --list` dan ukuran/checksum. Secret hanya boleh dimasukkan secara lokal, tidak di chat atau Git.
- Status saat catatan ini dibuat: belum ada koneksi PostgreSQL yang diuji, belum ada file backup, dan keenam migrasi konten tetap pending.


### 2026-11-24 — Pengguna melaporkan koneksi Session Pooler berhasil

- Pengguna melaporkan sudah berhasil masuk/terhubung ke PostgreSQL Supabase menggunakan Session Pooler.
- Tahap berikutnya adalah menjalankan `pg_dump` dari shell Proot Kali (bukan dari prompt interaktif SQL `postgres=>`). Jika masih berada di psql, keluar dengan `\\q` terlebih dahulu.
- Disiapkan folder backup privat di luar repository: `$HOME/db-backups` dengan permission direktori `700`.
- Belum ada bukti bahwa `pg_dump` sudah dijalankan atau file dump sudah terbentuk. Jangan menandai backup selesai sebelum arsip diverifikasi dengan `pg_restore --list` dan checksum.
- Untuk menyusun perintah yang tepat, perlu mengetahui host pooler dan username persis dari Dashboard → Connect (bukan password); port Session Pooler umumnya 5432 dan database umumnya postgres, tetapi nilai aktual harus mengikuti connection string proyek.
- Tetap jangan menjalankan migrasi production sampai backup diverifikasi dan pengguna menyetujui.


## 2026-11-24 — Session Pooler details confirmed for database backup
- User supplied the Session Pooler endpoint shown in Supabase Dashboard: host `aws-1-ap-northeast-2.pooler.supabase.com`, username `postgres.nofznzznzjsvnkrmzpwx`.
- Backup connection parameters to use: port `5432`, database `postgres`, Session Pooler host and username above.
- `pg_dump` has not yet been executed; no backup file or checksum has been verified. Do not run pending production migrations until a backup archive is created and validated.
- Keep the backup outside the Git repository in `$HOME/db-backups` with directory permissions `700`; prompt for the database password interactively rather than placing it in shell history or sharing it in chat.


## 2026-11-24 — Production database backup created and archive validated
- User successfully ran `pg_dump` against the Supabase Session Pooler and created `/home/kali/db-backups/web-sekolah-20261124-003809.dump`.
- Reported file size: 497 KB. Archive metadata: CUSTOM format, gzip compression, 769 TOC entries; source PostgreSQL 17.12; client `pg_dump` 18.6.
- `pg_restore --list "$BACKUP_FILE" | head -n 30` returned archive metadata and schema entries without a reported error, establishing that the archive is readable/listable. This is not a full restore test.
- Reported SHA-256: `c4eeda6de6efb3aeb853a0e401d8dfb2cb0cb5fd9f7cf4e71901459948ae8fd2`.
- File was stored outside the repository under `/home/kali/db-backups`; displayed mode was `-rw-rw----` and the containing directory was previously set to mode `700`. Recommend tightening the archive file itself to mode `600` with `chmod 600 "$BACKUP_FILE"`.
- The six reviewed content migrations remain pending production application. Do not claim a restore test or migration execution occurred. Before applying, confirm the backup file and checksum remain available, then run the previously reviewed migration push and verify remote migration status.


## 2026-11-24 — Migrasi konten production diterapkan (konfirmasi pengguna)
- Pengguna mengonfirmasi bahwa perintah `pnpm dlx supabase db push --remote` dan verifikasi `pnpm dlx supabase migration list --remote` sudah dijalankan tanpa masalah.
- Berdasarkan konfirmasi pengguna, keenam migrasi konten yang sebelumnya pending telah diterapkan ke Supabase production: `20261124100000`, `20261124110000`, `20261124120000`, `20261124130000`, `20261124140000`, dan `20261124150000`.
- Catatan evidensi: output terminal lengkap tidak ditempel ulang pada percakapan ini; status dicatat sebagai konfirmasi langsung pengguna, bukan verifikasi independen oleh asisten.
- Dampak skema yang diharapkan: fondasi tabel konten/akademik, Galeri, Prestasi, Agenda, default guru unpublished, permission publikasi, dan penguatan policy RLS publikasi.
- Langkah berikutnya: audit implementasi CMS Pengumuman dan pola CMS Berita terkini pada branch `main`, lalu implementasikan Pengumuman dengan validasi, server-side permission checks, activity log, RLS, UI draft/publish/archive/scheduling, test, dan pembaruan progress.


## 2026-11-24 — Implementasi CMS Pengumuman (kode awal)
- Menambahkan schema validasi Zod untuk judul, slug, ringkasan, isi, status, waktu publikasi, masa berlaku, dan path lampiran: `src/features/content/announcement-schema.ts`.
- Menambahkan server actions create/update/delete di `src/features/content/announcement-actions.ts`. Semua operasi memeriksa sesi dan permission di server; publikasi memerlukan `announcements:publish`; perubahan dicatat melalui activity log; route publik dan admin direvalidasi.
- Waktu input `datetime-local` dikonversi secara eksplisit dari Asia/Jakarta (UTC+7), termasuk validasi kalender; tanggal kedaluwarsa wajib setelah waktu publikasi.
- Menambahkan editor, daftar admin, halaman tambah/edit, konfirmasi hapus, dan unit test schema.
- Mengaktifkan tautan `/admin/pengumuman` pada navigasi admin dengan permission `announcements:view`. Route lain yang belum diimplementasikan tetap disembunyikan.
- Lampiran saat ini menerima path objek Storage pada bucket `public-docs`; unggah file langsung dari editor belum diimplementasikan dan perlu tahap terpisah.
- Audit menemukan policy RLS pada migrasi `20261124150000_content_publication_guard.sql` sudah memeriksa `announcements:publish`, tetapi permission tersebut belum didaftarkan oleh migrasi sebelumnya. Menambahkan migrasi baru `20261124160000_announcement_publish_permission.sql` untuk mendaftarkan permission tersebut. Migrasi baru ini **belum diterapkan** ke Supabase production.
- Commit implementasi: schema `5d4d0c2`; actions `2da25f9`; editor `e21ef7b`; delete form `66011fa`; daftar admin `fee57e2`; halaman tambah `5c206a4`; halaman edit `f048c3c`; unit test `a21cb9e`; migrasi permission `ec876e5`; navigasi `4c8caa1`; validasi kalender `ed5ff8b`.
- **Status pengujian:** belum dijalankan oleh asisten (tidak tersedia checkout lokal repository). Pengguna perlu menarik commit terbaru lalu menjalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`. Jangan anggap CMS siap produksi sebelum hasil pemeriksaan dikonfirmasi.
- **Langkah berikutnya:** review diff lengkap, jalankan pemeriksaan lokal, perbaiki semua error, preview migrasi `20261124160000`, terapkan ke production setelah konfirmasi, lalu uji alur draft/publish/schedule/expiry dan RLS dengan akun berpermission berbeda.


## 2026-11-24 — Dry-run migrasi permission Pengumuman production (konfirmasi pengguna)
- Pengguna mengonfirmasi dry-run terakhir untuk migrasi production berhasil tanpa error.
- Migrasi tambahan yang menunggu penerapan berdasarkan status proyek adalah `20261124160000_announcement_publish_permission.sql`, yang mendaftarkan permission `announcements:publish` agar konsisten dengan RLS publication guard yang sudah diterapkan pada migrasi `20261124150000`.
- Migrasi ini hanya menjalankan `INSERT ... ON CONFLICT (code) DO NOTHING`; tidak menghapus atau mengubah data konten yang sudah ada.
- Status migrasi `20261124160000` tetap **Pending** sampai `pnpm dlx supabase db push --remote` berhasil dan `pnpm dlx supabase migration list --remote` menunjukkan versi tersebut tercatat di Remote.
- Backup production yang telah diverifikasi sebelumnya: `/home/kali/db-backups/web-sekolah-20261124-003809.dump`; SHA-256 `c4eeda6de6efb3aeb853a0e401d8dfb2cb0cb5fd9f7cf4e71901459948ae8fd2`. Ini adalah validasi arsip dengan `pg_restore --list`, bukan uji restore penuh.
- Langkah berikutnya: terapkan migrasi tersebut ke project ref `nofznzznzjsvnkrmzpwx`, lalu verifikasi riwayat migrasi remote. Jangan tandai selesai sebelum hasil terminal dikonfirmasi.


## 2026-11-24 — Migrasi permission Pengumuman production berhasil diverifikasi
- Pengguna mengonfirmasi `pnpm dlx supabase db push --remote` selesai tanpa error.
- Output `pnpm dlx supabase migration list --remote` yang dibagikan pengguna menunjukkan migrasi `20261124160000` tercatat sama pada kolom Local dan Remote dengan waktu UTC `2026-11-24 16:00:00`.
- Dengan demikian seluruh migrasi sampai `20261124160000_announcement_publish_permission.sql` sudah tercatat diterapkan pada Supabase production project `nofznzznzjsvnkrmzpwx`.
- Catatan CLI: pesan pnpm tentang native binary/build scripts dan notifikasi versi Supabase CLI lebih baru muncul sebagai peringatan/informasi; tidak menghalangi push maupun pembacaan daftar migrasi pada sesi ini.
- Langkah berikutnya: lanjutkan validasi aplikasi CMS Pengumuman di lokal (typecheck, lint, unit test), kemudian uji permission/RLS dengan akun yang memiliki dan tidak memiliki `announcements:publish`. Jangan menganggap pengujian aplikasi sudah lulus sebelum hasilnya dikonfirmasi.


## 2026-11-24 — Validasi CMS Pengumuman lulus
- Pengguna mengonfirmasi pemeriksaan lokal setelah implementasi CMS Pengumuman: `pnpm typecheck`, `pnpm lint`, dan `pnpm test` semuanya **lolos**.
- Konfirmasi ini mencakup pemeriksaan statis dan unit test yang dijalankan pengguna pada checkout lokal; asisten tidak menjalankan perintah tersebut secara independen.
- Migrasi `20261124160000_announcement_publish_permission.sql` sudah tercatat sama pada Local dan Remote berdasarkan output `supabase migration list --remote` yang sebelumnya dibagikan pengguna.
- Status CMS Pengumuman: implementasi awal dan pemeriksaan otomatis lulus. Pengujian fungsional UI, alur draft/publikasi/penjadwalan/kedaluwarsa, serta verifikasi RLS menggunakan akun dengan permission berbeda masih perlu dilakukan.
- Catatan koreksi terhadap bagian historis di atas: beberapa paragraf lama masih menyebut migrasi konten dan permission Pengumuman berstatus pending, serta menyebut CMS Pengumuman belum diimplementasikan. Itu adalah status pada saat catatan lama dibuat dan **sudah digantikan** oleh bukti konfirmasi yang lebih baru pada bagian ini.
- Langkah berikutnya: audit skema dan pola UI Galeri yang sudah ada, kemudian implementasikan CMS Galeri dengan server-side permission checks, validasi, activity log, RLS, dan pengelolaan gambar yang aman. Jangan mengubah migrasi yang sudah diterapkan; buat migrasi baru hanya jika audit membuktikan memang diperlukan.


## 2026-11-24 — Implementasi awal CMS Galeri
- Audit branch `main`: halaman publik `/galeri` dan `/galeri/[slug]`, query publik, tabel `galleries` dan `gallery_images`, serta bucket Storage publik `media` sudah tersedia. Route admin Galeri sebelumnya belum tersedia.
- Menambahkan schema Zod `src/features/content/gallery-schema.ts` dan unit test `tests/unit/gallery-schema.test.ts`.
- Menambahkan server actions `src/features/content/gallery-actions.ts` untuk create/update album, upload foto ke bucket `media`, hapus foto, hapus album, revalidasi halaman publik/admin, dan activity log. Upload memvalidasi signature byte, MIME, dan ukuran menggunakan helper `validateUpload`; path objek dibuat acak di folder `galleries/`.
- Menambahkan editor album dengan upload multi-foto (maksimal 20 file per submit, maksimal 3 MB per file), preview foto, status draft/published/archived, penjadwalan Asia/Jakarta, urutan album, dan kontrol hapus foto.
- Menambahkan halaman admin daftar/tambah/edit Galeri dan mengaktifkan route `/admin/galeri` pada sidebar. Permission server-side mengikuti `galleries:view/create/update/delete/publish`; RLS tetap menjadi lapisan keamanan database dan Storage.
- Mengatur batas body Server Actions Next.js menjadi 64 MB agar pengiriman foto tidak terhenti pada batas default 1 MB; tiap file tetap dibatasi helper Storage pada 3 MB dan jumlah file dibatasi 20.
- Audit menemukan policy lama `gallery_images_insert` meminta permission `galleries:create` DAN `galleries:update`, sehingga pemilik permission update saja tidak dapat menambah foto. Menambahkan migrasi baru `20261124170000_gallery_image_update_permission.sql` yang menyelaraskan insert foto dengan `galleries:update`. Migrasi ini **belum diterapkan ke production**.
- Commit implementasi: schema `448f35e`; test `e5431f5`; actions `1ba871f`; delete forms `94c4236`, `5f3db31`; editor `dca191c`; halaman admin `5dafbc7`, `f112b59`, `ba97db6`; navigasi `0fa1f0f`; konfigurasi batas upload `e1467a3`; migrasi policy `9f05c46`.
- **Status pengujian CMS Galeri:** belum dijalankan/dikonfirmasi. Pengguna perlu menarik commit terbaru lalu menjalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`. Asisten tidak memiliki checkout lokal untuk menjalankan perintah tersebut.
- **Status database:** migrasi sampai `20261124160000` sudah dikonfirmasi diterapkan pengguna. Migrasi baru `20261124170000` masih pending; jangan menjalankan fitur uji tulis Galeri terhadap production sampai migrasi ini diterapkan. Lakukan dry-run dan verifikasi daftar migrasi sebelum push.
- Catatan koreksi: bagian status migrasi dan tindak lanjut lama di atas adalah catatan historis. Bukti yang lebih baru pada entri ini dan entri validasi CMS Pengumuman menjadi acuan status saat ini.
- Langkah berikutnya: jalankan pemeriksaan otomatis lokal; perbaiki temuan; preview dan terapkan migrasi `20261124170000` setelah review; lalu uji create/edit album, upload file valid/invalid, hapus foto/album, publikasi terjadwal, serta akses RLS dengan role yang memiliki dan tidak memiliki permission Galeri.


### Review keamanan lanjutan CMS Galeri — 2026-11-24
- Menutup celah pada penghapusan foto: server action sekarang memeriksa status album induk dan mensyaratkan `galleries:publish` bila foto dihapus dari album yang sudah published. Ini mencegah pengguna dengan `galleries:update` saja mengubah konten album terbit melalui action langsung.
- Audit Storage menemukan helper `can_manage_media()` sebelumnya tidak mencakup `galleries:delete`. Tanpa izin tersebut, penghapusan album/foto dapat menghapus row database tetapi gagal membersihkan objek Storage. Menambahkan migrasi `20261124180000_gallery_storage_delete_permission.sql` untuk memasukkan permission tersebut.
- Migrasi Galeri yang sekarang menunggu penerapan: `20261124170000_gallery_image_update_permission.sql` dan `20261124180000_gallery_storage_delete_permission.sql`. Keduanya **belum diterapkan ke production**; jangan tandai selesai sebelum dry-run, push, dan daftar remote dikonfirmasi pengguna.
- Commit review keamanan: `2dae8d0`; migrasi Storage: `315ea61`.
- Status tes tetap belum dijalankan setelah perubahan Galeri. Jalankan kembali typecheck, lint, dan unit test setelah menarik commit terbaru.

- Perapian tambahan: urutan foto baru sekarang dimulai setelah `sort_order` tertinggi yang sudah ada, sehingga penambahan foto pada album lama tidak menimpa urutan foto sebelumnya. Commit: `9f09a78`.


## 2026-11-24 — Validasi kode CMS Galeri lulus
- Pengguna mengonfirmasi bahwa pemeriksaan setelah implementasi awal CMS Galeri berjalan tanpa error. Dicatat sebagai konfirmasi pengguna untuk `pnpm typecheck`, `pnpm lint`, dan `pnpm test` pada checkout lokal.
- Pemeriksaan ini dilakukan setelah implementasi Galeri, termasuk review keamanan penghapusan foto dan penambahan migrasi policy Storage. Asisten tidak menjalankan perintah lokal secara independen.
- Status migrasi production tetap **belum terkonfirmasi diterapkan**: pengguna belum memberikan output `supabase migration list --remote` yang menunjukkan versi `20261124170000` dan `20261124180000`. Tidak boleh menganggap migrasi sudah diterapkan hanya dari hasil tes kode.
- Tindakan operasional berikutnya: jalankan `pnpm dlx supabase db push --remote`, lalu `pnpm dlx supabase migration list --remote`; pastikan dua versi Galeri tersebut muncul pada daftar Local dan Remote. Setelah itu lakukan uji fungsional upload, penghapusan, dan permission dengan akun berbeda.


## 2026-11-24 — CMS Galeri: migrasi dan hardening action
- Pengguna mengonfirmasi langkah penerapan migrasi Galeri berjalan aman/tanpa masalah. Berdasarkan konfirmasi tersebut, migrasi `20261124170000_gallery_image_update_permission.sql` dan `20261124180000_gallery_storage_delete_permission.sql` dicatat telah diterapkan ke Supabase production. Output lengkap daftar migrasi tidak ditempel pada pesan konfirmasi ini, sehingga status merupakan konfirmasi pengguna, bukan verifikasi independen.
- Pengguna sebelumnya juga mengonfirmasi `pnpm typecheck`, `pnpm lint`, dan `pnpm test` lolos untuk implementasi CMS Galeri. Pemeriksaan tersebut dilakukan pada checkout lokal pengguna.
- Audit lanjutan menemukan celah pada `saveGallery`: pengguna yang memiliki `galleries:update` tetapi tidak `galleries:publish` berpotensi mengubah metadata atau menurunkan status album yang sudah published melalui pemanggilan Server Action langsung, meskipun halaman edit sudah membatasi UI.
- Memperbaiki `src/features/content/gallery-actions.ts`: saat update, action sekarang membaca status album yang ada dan mewajibkan `galleries:publish` jika album lama sudah published atau status baru akan published. Pemeriksaan dilakukan di server sebelum update database. Commit: `d767753977fe06e8dcc72c0e90683d5977b66a66`.
- Status pengujian setelah hardening terakhir: belum dikonfirmasi. Jalankan ulang `pnpm typecheck`, `pnpm lint`, dan `pnpm test` setelah `git pull`.
- Tindak lanjut: uji alur CRUD album, upload foto, hapus foto/album, dan pastikan akun tanpa `galleries:publish` tidak dapat mengubah album terbit melalui UI maupun Server Action; lalu verifikasi objek Storage benar-benar terhapus dan halaman publik ter-revalidate.


## 2026-11-24 — Validasi hardening CMS Galeri lulus
- Pengguna mengonfirmasi pemeriksaan lokal setelah commit hardening Galeri `d767753` aman/tanpa error. Dicatat sebagai konfirmasi pengguna bahwa `pnpm typecheck`, `pnpm lint`, dan `pnpm test` kembali lolos.
- Konfirmasi tersebut berlaku setelah penambahan pemeriksaan status album lama pada `saveGallery`; asisten tidak menjalankan pemeriksaan secara independen.
- Tindak lanjut: lanjutkan CMS Prestasi dengan pola validasi schema, server actions, RBAC/RLS, activity log, halaman admin, unit test, dan pembaruan dokumen ini.


## 2026-11-24 — Implementasi CMS Prestasi (tahap awal)
- Pengguna mengonfirmasi pemeriksaan hardening Galeri sebelumnya aman. Konfirmasi hasil pemeriksaan Galeri dicatat pada entri tepat di atas.
- Menambahkan schema Zod dan unit test untuk data prestasi: judul, slug, deskripsi, penerima, tingkat, tanggal pencapaian, status publikasi, waktu publikasi, dan urutan.
- Menambahkan Server Actions create/update/delete dengan pemeriksaan sesi dan permission server-side, validasi tanggal dan waktu Asia/Jakarta, upload gambar ke bucket `media` memakai validasi signature/MIME/ukuran dan object path acak, activity log, serta revalidasi halaman publik/admin.
- Menambahkan editor prestasi, preview gambar, halaman admin daftar/tambah/edit, konfirmasi penghapusan, dan mengaktifkan menu `/admin/prestasi`.
- Audit RLS menemukan update row prestasi published sebelumnya hanya memeriksa permission `achievements:update` pada row lama dan hanya mensyaratkan `achievements:publish` bila row baru berstatus published. Ini memungkinkan pengeditan isi prestasi terbit oleh pengguna tanpa permission publish. Migrasi baru `20261124190000_achievement_publication_storage_guard.sql` memperketat USING dan WITH CHECK agar perubahan row published memerlukan permission publish.
- Migrasi 1900 juga menambahkan `achievements:delete` ke helper `can_manage_media()`, agar penghapusan prestasi dapat membersihkan gambar di Storage. Migrasi ini **belum diterapkan ke production**.
- Commit utama: schema `809eb33`; unit test `fdb142a`; actions `edd12b6`; delete form `738e5be`; editor `8a1f9d3`; daftar admin `2418fc6`; tambah `fa6181b`; edit `66fd99a`; migrasi RLS/Storage `ea5f70b`; navigasi `f146c53`.
- **Status pengujian CMS Prestasi:** belum dijalankan/dikonfirmasi oleh pengguna. Setelah menarik commit terbaru, jalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`; perbaiki setiap error sebelum menguji alur UI.
- **Status database:** migrasi `20261124190000` masih pending. Lakukan dry-run, pastikan backup production tersedia, terapkan setelah review, lalu verifikasi Local dan Remote pada `supabase migration list --remote`.
- Tindak lanjut pengujian fungsional: buat/edit/hapus prestasi; upload gambar valid dan tolak file invalid; jadwalkan publikasi; uji akun tanpa `achievements:publish` tidak dapat membuat atau mengubah prestasi terbit; pastikan gambar Storage ikut dibersihkan saat penghapusan.


## 2026-11-24 — Validasi awal CMS Prestasi dan migrasi production
- Pengguna mengonfirmasi `pnpm typecheck`, `pnpm lint`, dan `pnpm test` lolos setelah implementasi awal CMS Prestasi.
- Pengguna menjalankan dry-run `pnpm dlx supabase db push --remote --dry-run`; output hanya menampilkan satu migrasi yang akan didorong: `20261124190000_achievement_publication_storage_guard.sql`. Tidak ada migrasi lain yang tertunda.
- Output `pnpm dlx supabase migration list --remote` yang dibagikan pengguna menunjukkan `20261124190000` tercatat sama pada kolom Local dan Remote dengan waktu UTC `2026-11-24 19:00:00`. Ini mengonfirmasi migrasi guard publikasi dan Storage Prestasi telah tercatat diterapkan pada production project `nofznzznzjsvnkrmzpwx`.
- Pesan CLI tentang pnpm native binary, file `.gitkeep`, dan versi Supabase CLI baru merupakan peringatan/informasi; tidak menghalangi daftar migrasi.
- Status: pemeriksaan otomatis kode dan riwayat migrasi production terkonfirmasi oleh pengguna. Asisten tidak menjalankan tes atau mengakses database secara independen.
- Berikutnya: uji fungsional CMS Prestasi dan otorisasi menggunakan akun berbeda: create/edit draft, upload gambar valid/invalid, penjadwalan publikasi, pembatasan perubahan konten published untuk akun tanpa `achievements:publish`, penghapusan prestasi, dan verifikasi objek Storage benar-benar terhapus. Periksa juga halaman publik `/prestasi` dan detailnya.


## 2026-11-24 — Kompresi gambar otomatis CMS Prestasi
- Menambahkan komponen client-side `src/features/content/compressed-image-input.tsx` dan mengintegrasikannya ke editor CMS Prestasi.
- Sebelum form dikirim, gambar diproses di browser: orientasi mengikuti decoder browser, dimensi maksimum 1920 px, metadata gambar tidak ikut disalin oleh proses canvas, dan hasil dikodekan ulang ke WebP (fallback JPEG).
- Kompresi mencoba beberapa tingkat kualitas dan pengurangan dimensi hingga target sekitar 2,7 MB; batas hasil akhir tetap 3 MB sesuai kebijakan bucket `media`.
- Ukuran sumber dibatasi 25 MB dan jumlah piksel dibatasi 40 juta untuk mengurangi risiko konsumsi memori berlebihan pada perangkat pengguna. Jika pemrosesan gagal, input dikosongkan dan pengguna mendapat pesan; file asli tidak otomatis dikirim.
- Keamanan server tidak dilonggarkan: `achievement-actions.ts` tetap menjalankan `validateUpload` terhadap ukuran, signature byte, MIME aktual, serta MIME yang dideklarasikan, dan tetap menggunakan object path acak. Kompresi browser bukan pengganti validasi server dan dapat dilewati oleh pemanggil yang memanipulasi request.
- Tidak ada migrasi database atau perubahan policy Storage pada pekerjaan ini.
- Commit komponen: `589aa90`; integrasi editor: `a5ab64c`; perapian tipe event: `da846fa`.
- Status: perubahan sudah di-commit ke `main`; pemeriksaan typecheck/lint/test belum dijalankan setelah perubahan. Pengguna perlu `git pull` lalu menjalankan seluruh pemeriksaan.
- Catatan diagnosis: kegagalan unggah sebelumnya belum dapat dipastikan hanya karena ukuran. Jika kompresi berhasil tetapi upload tetap gagal, catat pesan error di UI dan kode/detail server log `admin_achievement_upload_failed`; penyebab lain dapat berupa sesi/permission, policy Storage, jaringan, atau batas request.


## 2026-11-24 — Implementasi awal CMS Agenda Sekolah
- Mengimplementasikan area admin Agenda pada `/admin/agenda`, halaman tambah, halaman edit, editor, dan konfirmasi hapus.
- Menambahkan schema Zod `event-schema.ts` serta unit test `event-schema.test.ts` untuk judul, slug, ringkasan, deskripsi, lokasi, URL HTTPS, waktu mulai/selesai, status publikasi, dan urutan.
- Server Actions `event-actions.ts` memeriksa sesi dan permission `events:create/update/delete/publish` di server; memvalidasi tanggal/waktu lokal Asia/Jakarta, rentang waktu, URL pendaftaran HTTPS, file melalui `validateUpload`, dan object path acak; mencatat activity log; membersihkan gambar lama atau upload baru yang gagal disimpan; serta me-revalidate route publik/admin.
- Editor Agenda mendukung draft, published, archived, penjadwalan publikasi, gambar dengan kompresi browser melalui komponen yang sama seperti Prestasi, waktu mulai/selesai, lokasi, ringkasan, deskripsi, dan tautan pendaftaran.
- Mengaktifkan menu Agenda di sidebar hanya setelah route admin tersedia. Pemeriksaan route tetap disaring dengan permission `events:view`.
- Review keamanan menemukan policy RLS `events_update` sebelumnya hanya mensyaratkan `events:publish` pada row baru berstatus published. Hal itu belum melindungi isi row lama yang sudah published. Migrasi baru `20261124200000_event_publication_storage_guard.sql` memperketat USING dan WITH CHECK, serta menambahkan `events:delete` ke helper Storage `can_manage_media()` agar gambar dapat dibersihkan ketika agenda dihapus.
- File utama: `src/features/content/event-schema.ts`, `event-actions.ts`, `event-editor.tsx`, `delete-event-form.tsx`; route `src/app/admin/agenda/**`; test `tests/unit/event-schema.test.ts`; migrasi `supabase/migrations/20261124200000_event_publication_storage_guard.sql`.
- Commit implementasi schema: `d0e40cb6a73a53f1ddaa4a378ce1bee3b567aea9`; test: `8abf40de1f0fdd190dfced9542df7d22ba51aff3`; actions: `00337ee4ff27f2971735c481828e61534a394673`; delete form: `37c95ebed50df688f589a2b39f73b23b7e3305da`; editor: `b6d5e84515bdeb1032e5586d1f98ea06f7566105`; daftar: `2b0e1c02e6448a3acf61397e5e200434f3409bfc`; tambah: `1ff325eff70e135920d1d90b5530434b018aa41f`; edit: `18e53ba600d882bc5706121f17b87cc7b60cad61`; migrasi: `463651b467d4df4f1d9401c1c2b788c45a4e9c82`; navigasi: `c1d28769cdc511339c448e0fea4258e2b411293c`.
- **Status pemeriksaan:** belum dijalankan setelah implementasi Agenda. Jangan menganggap typecheck, lint, unit test, build, atau uji browser berhasil sebelum pengguna mengonfirmasi hasilnya.
- **Status migrasi:** `20261124200000_event_publication_storage_guard.sql` baru ditambahkan dan belum dikonfirmasi diterapkan ke Supabase production. Lakukan dry-run, tinjau bahwa hanya migrasi ini yang pending (atau tinjau semua yang tampil), lalu push dan verifikasi `supabase migration list --remote`.
- Tindak lanjut: jalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`; perbaiki error bila ada. Setelah lolos, uji create/edit/delete agenda, upload gambar, jadwal publikasi, halaman publik `/agenda` dan detail, serta akun tanpa `events:publish` yang mencoba mengubah agenda terbit melalui UI dan pemanggilan Server Action langsung.

## 2026-11-24 — Migrasi guard CMS Agenda diterapkan ke production
- Pengguna mengonfirmasi menjalankan `pnpm dlx supabase db push --remote` pada project production `Web-Sekolah` (project ref `nofznzznzjsvnkrmzpwx`). CLI menerapkan tepat satu migrasi: `20261124200000_event_publication_storage_guard.sql`; output berakhir dengan `Finished supabase db push.`- Pengguna kemudian menjalankan `pnpm dlx supabase migration list --remote`. Versi `20261124200000` tercatat sama pada kolom Local dan Remote dengan waktu UTC `2026-11-24 20:00:00`. Ini mengonfirmasi migrasi guard publikasi Agenda dan permission penghapusan media Agenda sudah tercatat diterapkan pada production.- Tidak ada migrasi lain yang tertunda pada daftar yang dibagikan: semua versi dari `20261123091127` sampai `20261124200000` tercatat sinkron Local/Remote.- Peringatan pnpm tentang native binary/build scripts, pesan melewati `.gitkeep`, dan notifikasi Supabase CLI versi baru tidak menghalangi operasi; push dan pembacaan daftar migrasi selesai tanpa error.
- Konfirmasi ini hanya membuktikan penerapan dan pencatatan migrasi. Pemeriksaan `pnpm typecheck`, `pnpm lint`, `pnpm test` setelah implementasi CMS Agenda serta uji fungsional/RLS masih belum dikonfirmasi.
- Langkah berikutnya: pengguna menjalankan typecheck, lint, dan unit test; setelah lolos, uji CRUD Agenda, upload gambar, penjadwalan, halaman publik, dan pembatasan perubahan Agenda terbit untuk akun tanpa `events:publish`.


## 2026-11-24 — Validasi kode CMS Agenda lulus
- Pengguna mengonfirmasi setelah menarik perubahan CMS Agenda dan menerapkan migrasi production bahwa `pnpm typecheck`, `pnpm lint`, dan `pnpm test` semuanya berhasil tanpa error.
- Konfirmasi berlaku untuk checkout lokal pengguna setelah implementasi awal CMS Agenda dan migrasi guard `20261124200000_event_publication_storage_guard.sql` diterapkan serta tercatat sinkron pada Local/Remote.
- Asisten tidak menjalankan tes secara independen. Build Cloudflare/OpenNext dan pengujian browser/fungsional masih belum diverifikasi.
- Tahap admin berikutnya dipilih: CMS Guru, menggunakan tabel `teachers` yang sudah tersedia. Audit awal menunjukkan permission CRUD dasar dan policy RLS telah ada; perlu menambahkan kontrol publikasi yang aman untuk row guru terbit serta memastikan permission Storage saat mengganti/menghapus foto. Tidak perlu membuat ulang tabel guru.


## 2026-11-24 — Implementasi awal CMS Guru
- Pengguna mengonfirmasi `pnpm typecheck`, `pnpm lint`, dan `pnpm test` setelah CMS Agenda semuanya lolos tanpa error. Konfirmasi tersebut dicatat sebelum memulai modul berikutnya.
- Audit database: tabel `teachers` sudah tersedia dari fondasi konten; kolom mencakup nama, slug, nomor pegawai, jabatan, relasi jurusan/unit, pendidikan, biografi, foto, email, urutan, dan `is_published`. Migrasi `20261124110000_default_teacher_unpublished.sql` sudah mengubah default publikasi menjadi false. Tidak membuat ulang tabel atau mengubah migrasi lama.
- Menambahkan schema Zod `src/features/content/teacher-schema.ts` dan unit test `tests/unit/teacher-schema.test.ts`.
- Menambahkan Server Actions `src/features/content/teacher-actions.ts` untuk create/update/delete dengan pemeriksaan sesi dan permission server-side (`teachers:create/update/delete/publish`), validasi data, validasi signature/MIME/ukuran foto melalui `validateUpload`, object path acak di bucket `media`, pembersihan foto lama/upload gagal, activity log, dan revalidasi halaman `/guru` serta admin.
- Menambahkan editor `teacher-editor.tsx` dengan profil guru, nomor pegawai, jabatan, jurusan/unit, pendidikan, email dinas (tidak ditampilkan publik), biografi, urutan, status tampil, dan foto terkompresi otomatis melalui komponen `CompressedImageInput` yang sama dengan Prestasi/Agenda.
- Menambahkan route admin daftar, tambah, dan edit pada `src/app/admin/guru/**`, konfirmasi hapus, serta mengaktifkan menu Guru pada sidebar.
- Keamanan: RLS lama untuk guru hanya memeriksa permission update/create tanpa permission publikasi khusus. Menambahkan migrasi `20261124210000_teacher_publication_storage_guard.sql` untuk mendaftarkan `teachers:publish`, mewajibkan permission tersebut saat membuat/mengubah row yang tampil, dan menambahkan `teachers:delete` serta `events:delete` ke daftar permission yang dapat mengelola objek media Storage. Policy RLS melindungi pemanggilan langsung di luar UI.
- File/commit: schema `ba78f8e`; test `d99f772`; actions `4855a68`; delete form `54f99aa`; editor `905e42d` dan perbaikan permission checkbox `3db6d84`; daftar `02fb661`; tambah `5548bd1`; edit `17b716e`; migrasi `1656a03`; navigasi `9601b66`.
- Tidak ada perubahan query publik `getPublicTeachers`; halaman publik `/guru` tetap memakai field publik yang tidak mencakup nomor pegawai atau email.
- **Status pengujian CMS Guru:** belum dijalankan setelah implementasi. Pengguna perlu menarik commit terbaru dan menjalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`. Asisten tidak menjalankan tes secara independen.
- **Status migrasi:** `20261124210000_teacher_publication_storage_guard.sql` baru ditambahkan dan belum diterapkan ke production. Lakukan dry-run, tinjau bahwa hanya migrasi ini yang pending, pastikan backup tersedia, kemudian push dan verifikasi Local/Remote pada `supabase migration list --remote`.
- Langkah uji fungsional setelah pemeriksaan otomatis: buat/edit/hapus profil guru; upload foto valid dan tolak file invalid; pastikan akun tanpa `teachers:publish` tidak dapat membuat atau mengubah profil tampil melalui UI maupun Server Action langsung; uji foto lama terhapus dari Storage setelah diganti/dihapus; cek `/guru` hanya menampilkan profil terbit.


## 2026-11-24 — Implementasi CMS Jurusan
- Pengguna mengonfirmasi seluruh tes setelah CMS Guru hijau: `pnpm typecheck`, `pnpm lint`, dan `pnpm test`. Konfirmasi berasal dari pengguna; asisten tidak menjalankan tes secara independen.
- Audit skema memastikan tabel `departments` sudah tersedia pada migrasi fondasi `20261124100000_public_content_foundation.sql`, dengan kolom `name`, `slug`, `description`, `image_path`, `sort_order`, dan `is_published`. Halaman publik `/jurusan` dan query `getPublicDepartments` juga sudah tersedia; tidak membuat tabel baru atau mengubah query publik.
- Menambahkan schema Zod `src/features/content/department-schema.ts` dan unit test `tests/unit/department-schema.test.ts`.
- Menambahkan Server Actions `department-actions.ts` untuk create/update/delete dengan pemeriksaan sesi dan permission server-side (`departments:create/update/delete/publish`), validasi data, validasi signature/MIME/ukuran gambar melalui `validateUpload`, object path acak pada bucket `media`, pembersihan gambar lama/upload yang gagal, activity log, dan revalidasi `/jurusan`, `/guru`, serta route admin terkait.
- Menambahkan editor jurusan dengan nama, slug, deskripsi, gambar terkompresi otomatis, urutan tampil, dan kontrol publikasi; menambahkan halaman admin daftar/tambah/edit serta konfirmasi penghapusan.
- Mengaktifkan menu `/admin/jurusan` setelah route tersedia; menu tetap dibatasi permission `departments:view`.
- Audit RLS menemukan policy awal departments insert/update hanya memerlukan permission create/update dan belum mensyaratkan permission publish pada row yang tampil. Migrasi baru `20261124220000_department_publication_storage_guard.sql` mendaftarkan `departments:publish`, memperketat policy insert/update agar draft dapat dikelola editor tetapi row published hanya dapat diubah publisher, serta menambahkan `departments:delete` ke helper Storage `can_manage_media()` untuk pembersihan gambar.
- Commit: schema `253c2626ccdc4a5c8dc586c7917f20b2f47fc610`; unit test `9860e9a0d4312be50435a3a99805148fc87c8b81`; actions `0b1fa66a991b27f1f98db73eed2230207ce4944d`; delete form `e81119cafdf799264f80c71bc6e023a3263c1744`; editor `60fd3f210f27f2642a11419bb9c03169f611dadc`; daftar `d3d9da4907e5598cca114a03426ce5c47e526298`; tambah `7dcc848491223256d2bd4e3a0ffb28904f7e2dc4`; edit `b99b2183a6301eba6c194f3af13bcab0745b39fe`; migrasi `5d2e9bcfb15c67d2951ab35a9c0c78b0cc05c41d`; navigasi diperbarui setelahnya.
- Status pengujian CMS Jurusan: belum dijalankan setelah implementasi. Pengguna perlu `git pull origin main`, lalu `pnpm typecheck`, `pnpm lint`, dan `pnpm test`. Asisten tidak menjalankan tes secara independen.
- Status migrasi: `20261124220000_department_publication_storage_guard.sql` baru ditambahkan dan belum dikonfirmasi diterapkan ke Supabase production. Sebelum push, tinjau dry-run dan pastikan hanya migrasi yang diharapkan pending; setelah push, verifikasi dengan `pnpm dlx supabase migration list --remote`.
- Status migrasi CMS Guru `20261124210000_teacher_publication_storage_guard.sql`: belum ada konfirmasi eksplisit pada percakapan ini bahwa migrasi sudah diterapkan ke production. Jangan menganggap hasil tes kode membuktikan migrasi database telah diterapkan.
- Tindak lanjut: jalankan pemeriksaan otomatis CMS Jurusan, tinjau dry-run migrasi Guru dan Jurusan secara berurutan, lalu uji CRUD, upload gambar valid/invalid, publikasi draft/published, serta RLS/Storage dengan akun yang memiliki dan tidak memiliki permission terkait.


## 2026-11-24 — Implementasi CMS Fasilitas Sekolah

- Pengguna mengonfirmasi seluruh pemeriksaan CMS Jurusan (pnpm typecheck, pnpm lint, pnpm test) hijau. Konfirmasi ini mendahului implementasi Fasilitas; pemeriksaan setelah perubahan Fasilitas belum dilakukan.
- Audit struktur branch main: belum ada tabel facilities, query publik fasilitas, halaman publik /fasilitas, atau route admin fasilitas. Menu fasilitas sudah tercantum di konfigurasi navigasi, tetapi sebelumnya disembunyikan karena route admin belum aktif.
- Menambahkan migrasi baru 20261124230000_public_facilities.sql: tabel fasilitas dengan nama/slug, jenis (gedung, ruang, laboratorium, olahraga, ibadah, lainnya), deskripsi, lokasi, kapasitas opsional, foto, urutan, status publikasi, timestamp, indeks dan trigger. RLS membatasi pembacaan publik pada data terbit; create/update/delete dan publikasi memerlukan permission masing-masing.
- Migrasi mendaftarkan permission facilities:view/create/update/delete/publish dan memperbarui can_manage_media() agar penghapusan foto fasilitas di bucket media dapat dilakukan oleh pemegang permission fasilitas yang sesuai. Migrasi ini belum diterapkan ke production.
- Menambahkan schema Zod dan unit test fasilitas; Server Actions create/update/delete memeriksa sesi dan permission di server, validasi file melalui validateUpload, object path acak, pembersihan foto lama/upload gagal, activity log, serta revalidasi route.
- Menambahkan editor fasilitas dengan kompresi gambar client-side melalui komponen bersama CompressedImageInput; validasi server tetap aktif. Field meliputi jenis, lokasi, kapasitas, deskripsi, urutan, foto, dan publikasi.
- Menambahkan halaman admin daftar/tambah/edit dan konfirmasi hapus pada /admin/fasilitas; mengaktifkan menu admin dan tautan navigasi publik /fasilitas. Komponen konfirmasi hapus ditandai client-side dan memakai onSubmit agar pembatalan konfirmasi menghentikan pengiriman form.
- Menambahkan query anon getPublicFacilities yang hanya membaca baris terbit, serta halaman publik fasilitas dengan kartu dan statistik jumlah per jenis yang dihitung otomatis dari data yang tampil.
- Memperbarui README agar tabel facilities dan statistik fasilitas tercatat dalam dokumentasi.
- Commit implementasi: migrasi 398abac95a70d4a8be9eae76789016c3f7cbf974; schema 43a9ebfb4612c72e049a790abe10cd2f20990eec dan penyesuaian schema f264023b17af7b697e3a2df236e2dc3a07dafdc3; test 3cd8bd1660d7ceda0d4c3857c8d3328b958804d8; actions ed3493698d367d5057ac701ec5e4a3aea4b2466f; editor 4e375355c1be55930a1f4cddd24816731a372c17; delete form 162e30f131f591a146378e16ef833820186375f7; admin list cc80cbf1383bd4c581a9bfbd608fbc72f76d0abc; create 5c74a4c474557a7e7ca187be999a9496c838132f; edit 7ae8b87a3b191c3764243e14b33e8ccfdcd7820d; public page fe03fa7c045f3e1117921076a31a49b1e939531f; public query 58029a782cc74358bff0375509c41c92f5e5fb57; admin nav 6f5e7abdee8674da62d0c4a5332cccfd74c5c720; public nav 22801b13af4e2dcc21267a51a8453eabaa3e3720; README 052dc8566889e552e8ea6fc387f95410e22ef2ef.
- Status pengujian: pengguna mengonfirmasi pnpm typecheck, pnpm lint, dan pnpm test semuanya hijau setelah menarik implementasi CMS Fasilitas (2026-11-24). Asisten tidak menjalankan tes secara independen.
- Status migrasi: 20261124230000_public_facilities.sql diterapkan ke Supabase production project nofznzznzjsvnkrmzpwx; pengguna mengonfirmasi pnpm dlx supabase db push --remote selesai dan seluruh daftar pnpm dlx supabase migration list --remote sesuai/sinkron pada 2026-11-24.
- Tindak lanjut fungsional: uji tambah/edit/hapus, upload gambar valid/invalid, draft/publish, akun tanpa facilities:publish tidak dapat mengubah baris terbit, serta statistik publik yang berubah sesuai jumlah fasilitas terbit.


## 2026-11-24 — Backup production dan penerapan CMS Fasilitas

- Dry-run pnpm dlx supabase db push --remote --dry-run pada project production nofznzznzjsvnkrmzpwx menampilkan tepat satu migrasi pending: 20261124230000_public_facilities.sql.
- Sebelum penerapan, pengguna membuat backup production melalui Supabase Session Pooler (host aws-1-ap-northeast-2.pooler.supabase.com, port 5432) menggunakan pg_dump --format=custom --no-owner --no-acl. Password tidak disimpan dalam dokumentasi.
- Arsip backup: /home/kali/db-backups/web-sekolah-20261124-before-facilities.dump; ukuran 464 KB; format CUSTOM; 654 TOC entries; database source PostgreSQL 17.12; dibuat dengan pg_dump 18.6. pg_restore --list berhasil membaca arsip.
- SHA-256 backup: ca15cc96c925a2343c822a7cf5820212b3c487d7f888303fda42b070443d7fa6.
- Pengguna mengonfirmasi pnpm dlx supabase db push --remote berhasil dan seluruh daftar pnpm dlx supabase migration list --remote sudah sesuai. Dengan demikian migrasi 20261124230000_public_facilities.sql tercatat diterapkan pada production dan sinkron Local/Remote.
- Status tes kode CMS Fasilitas: pengguna mengonfirmasi pnpm typecheck, pnpm lint, dan pnpm test semuanya hijau sebelum migrasi production.
- Belum ada konfirmasi uji fungsional langsung pada production. Tindak lanjut: uji CRUD fasilitas, upload gambar valid/invalid, pembersihan foto lama, akses draft oleh staf berizin, visibilitas publik hanya untuk fasilitas terbit, serta pembatasan publikasi oleh permission facilities:publish. Pastikan uji dilakukan dengan akun/role yang sesuai dan jangan menguji penghapusan data penting.


## 2026-11-24 — Perbaikan alur publikasi CMS Fasilitas

- Berdasarkan laporan uji browser pengguna, fasilitas berhasil disimpan tetapi tidak muncul pada halaman publik; pengguna mengonfirmasi tidak menemukan tombol publikasi.
- Audit kode menemukan halaman daftar admin hanya menyediakan Edit dan Hapus. Kontrol publikasi sebelumnya hanya berupa checkbox pada editor, dan checkbox tersebut nonaktif untuk akun tanpa permission `facilities:publish`; tidak tersedia tindakan publikasi khusus pada daftar fasilitas.
- Menambahkan Server Action `publishFacility` untuk memublikasikan fasilitas Draft yang sudah ada. Action memvalidasi UUID, sesi, permission `facilities:update` dan `facilities:publish`, status data, hasil update Supabase, activity log, serta revalidasi `/fasilitas` dan `/admin/fasilitas`. RLS tabel tetap menjadi lapisan perlindungan database; tidak ada perubahan migrasi.
- Menambahkan tombol **Publikasikan** pada baris fasilitas berstatus Draft. Tombol hanya ditampilkan bagi akun yang memiliki kedua permission yang diperlukan; fasilitas berstatus Tampil tidak menampilkan tombol tersebut.
- Commit perbaikan: Server Action `5c647401b9b781d102ecdf992c20255f2342a4e0`, UI tombol publikasi `f6be8de1731634ea3e2bae81817bf7b71bc3520d`, pemeriksaan hasil update `35c6525a727fdbaeb371147469247087795165bc`.
- **Status pemeriksaan:** belum dijalankan setelah perbaikan. Pengguna perlu menarik `main`, menjalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`, lalu menguji tombol Publikasikan dengan akun yang memiliki permission `facilities:update` dan `facilities:publish`.
- **Catatan:** akun tanpa permission publikasi memang tidak akan melihat tombol. Jika tombol tetap tidak muncul pada akun administrator, periksa assignment permission akun tersebut; jangan melemahkan pemeriksaan RBAC atau RLS sebagai jalan pintas.


## 2026-11-24 — Konfirmasi halaman publik Fasilitas dan langkah lanjutan

- Pengguna mengonfirmasi bahwa hasil pembaruan fasilitas sekarang sudah dapat dilihat pada halaman publik.
- Ini mengonfirmasi alur data fasilitas terbit ke halaman publik berfungsi pada kondisi production saat ini. Penyebab teknis/perubahan spesifik yang menyelesaikan kendala akses sebelumnya belum dikonfirmasi, sehingga catatan ini tidak mengatribusikannya pada GRANT atau perubahan policy tertentu.
- Tidak ada migrasi baru yang dibuat atau diklaim diterapkan pada sesi konfirmasi ini.
- Langkah berikutnya: audit konsistensi RLS dan Storage lintas modul (terutama izin baca publik, pemisahan draft/published, validasi upload, dan hak hapus objek), lalu verifikasi build Cloudflare/OpenNext dan pengujian browser responsif/aksesibilitas.
- Catatan status: implementasi tombol Publikasikan Fasilitas sebelumnya belum memiliki konfirmasi terpisah bahwa typecheck/lint/test dijalankan setelah commit perbaikannya. Konfirmasi tampilnya data publik bukan pengganti pemeriksaan otomatis.


## 2026-11-24 — Audit dan hardening RLS/Storage (migration disiapkan)

- Pengguna memberikan hasil audit policy production untuk tabel konten, `gallery_images`, dan `storage.objects`, serta definisi aktif fungsi `has_permission`, `has_any_permission`, `is_super_admin`, `can_manage_media`, dan `can_manage_public_docs`.
- Konfirmasi ACL terbaru: `has_permission(text)` memiliki EXECUTE untuk `anon`; definisinya memeriksa `auth.uid()`, akun aktif/tidak terhapus, dan permission. Untuk sesi anon tanpa UID, pemeriksaan permission staf menghasilkan false. Temuan error EXECUTE anon sebelumnya tidak lagi berlaku untuk keadaan ACL terbaru.
- Temuan policy: SELECT publik dan staf masih digabung pada sejumlah tabel; News, Announcements, dan Galleries memiliki celah transisi unpublish karena USING tidak mensyaratkan permission publish pada row lama; policy `gallery_images` belum mengikat mutasi pada status publikasi album; helper `can_manage_media()` menggabungkan permission banyak modul untuk seluruh folder bucket media.
- Menambahkan migration baru `20261124240000_security_rls_storage_hardening.sql` untuk memisahkan policy SELECT anon/staf pada News, kategori berita, Guru, Jurusan, Fasilitas, dan Pengumuman; mensyaratkan permission publish untuk mengubah row terbit; mengikat mutasi gambar galeri pada permission dan status publikasi album; serta mengganti policy bucket media agar permission diperiksa berdasarkan folder objek.
- Helper `can_manage_gallery_images(uuid)` hanya memeriksa keberadaan album dan izin publikasi; permission operasi tetap diperiksa terpisah di masing-masing policy (update memerlukan `galleries:update`, delete memerlukan `galleries:update` atau `galleries:delete`). Helper `can_manage_media_folder(text)` menggunakan allowlist folder yang sudah tercantum pada policy insert sebelumnya dan permission modul terkait.
- Commit migration awal: `ab92490d81789cf1f122b917e06369bdb64e1dce`; perbaikan pemisahan permission update/delete gambar galeri: `9c02a6edd8bf8ecd0ca9a21b3a396d9156df56cf`.
- **Status penting:** migration baru hanya committed ke branch `main`; belum diterapkan ke Supabase production dan belum diuji dengan dry-run. Jangan jalankan `db push` sebelum memeriksa urutan migration, membuat backup terbaru, dan meninjau SQL.
- **Status pengujian:** belum ada typecheck/lint/test/build atau pengujian RLS/Storage setelah perubahan ini. Uji wajib mencakup anon, staf tanpa permission publish, publisher, serta akun dengan permission hanya satu modul untuk memastikan tidak dapat mengelola folder media modul lain.
- **Catatan risiko tersisa:** bucket `media` tetap public. Pada Supabase public bucket, objek dapat diunduh oleh siapa pun yang mengetahui URL; policy SELECT Storage bukan kontrol kerahasiaan untuk objek public. Jangan simpan dokumen sensitif atau file draft yang harus benar-benar privat di bucket ini.
- Langkah berikutnya: tinjau SQL dan dry-run migration; verifikasi permission code yang benar-benar terdaftar (terutama `news:delete` dan `announcements:delete`); pastikan backup production terbaru tersedia; baru rencanakan penerapan dan tes regresi.


## 2026-11-24 — Verifikasi akhir sebelum penerapan hardening RLS/Storage

- Pengguna mengonfirmasi hasil query permission menunjukkan `news:delete`, `announcements:delete`, dan `galleries:publish` tersedia; dry-run Supabase dilaporkan aman.
- Pemeriksaan kode upload fasilitas memastikan object path menggunakan folder `facilities/`. Pemeriksaan migration sebelumnya menunjukkan policy insert media yang ada memakai allowlist folder tetap dan tidak mencantumkan `announcements`; untuk menghindari perluasan hak akses yang tidak diminta, cabang folder `announcements` dihapus dari helper `can_manage_media_folder(text)`. Folder lain tetap mengikuti allowlist lama.
- Migration `20261124240000_security_rls_storage_hardening.sql` diperbarui sebelum penerapan; commit penyesuaian tercatat pada GitHub setelah pemeriksaan akhir.
- **Status:** migration tetap belum diterapkan. Dry-run yang dilaporkan pengguna dilakukan sebelum penyesuaian kecil ini, sehingga wajib jalankan ulang `git pull origin main`, `pnpm dlx supabase migration list --remote`, dan `pnpm dlx supabase db push --remote --dry-run`.
- Backup production terbaru masih wajib dibuat sebelum `db push`; backup yang tersedia dibuat sebelum migration Fasilitas dan tidak mencakup keadaan database terkini.
- Setelah backup terverifikasi dan dry-run ulang hanya menampilkan migration hardening yang diharapkan, pengguna dapat menjalankan `pnpm dlx supabase db push --remote`, lalu memverifikasi `pnpm dlx supabase migration list --remote`.
- Pengujian RLS/Storage dengan anon, editor tanpa publish, publisher, serta pemegang permission lintas folder tetap menjadi tindak lanjut wajib. Belum ada klaim migration production diterapkan atau tes regresi lulus.


## 2026-11-24 — Verifikasi penerapan hardening RLS/Storage production

- Pengguna mengonfirmasi hasil `pnpm dlx supabase migration list --remote`: migration `20261124240000` tercatat sama pada Local dan Remote; dry-run dilaporkan aman. Ini menunjukkan migration sudah tercatat diterapkan pada project production `nofznzznzjsvnkrmzpwx`.
- Backup sebelum hardening dibuat di `/home/kali/db-backups/web-sekolah-20261124-before-security-hardening.dump`, ukuran 471 KB, format CUSTOM, 665 TOC entries. `pg_restore --list` berhasil membaca arsip. SHA-256: `b901c58673f1da87f0c158ba2a17d756e3bfd918b85a88ead65d2bdee4200422`.
- Pengguna mengirim verifikasi `pg_policies`: policy SELECT publik/staf terpisah pada News, kategori berita, Guru, Jurusan, Fasilitas, Pengumuman, Galeri, dan gambar galeri; policy update/insert/delete tetap ada. Policy Storage `media_insert/select/update/delete` kini memanggil `can_manage_media_folder((storage.foldername(name))[1])`.
- Pengguna mengonfirmasi kedua helper `can_manage_gallery_images(uuid)` dan `can_manage_media_folder(text)` tersedia sebagai SECURITY DEFINER dengan `search_path` kosong; EXECUTE tidak diberikan kepada anon dan tersedia untuk authenticated.
- **Batas verifikasi:** hasil `pg_policies` yang dikirim baru memuat nama, command, dan role untuk tabel publik; ekspresi `qual`/`with_check` policy tabel belum dikirim. Belum ada uji sesi anon/editor/publisher atau uji akses folder Storage lintas modul. Jangan menyatakan seluruh skenario RLS sudah lolos sebelum pengujian tersebut.
- Tindak lanjut: periksa ekspresi policy UPDATE/INSERT untuk News, Pengumuman, Galeri, dan gallery_images; lalu uji dengan JWT role/akun terpisah bahwa anon hanya membaca konten terbit, editor tanpa permission publish tidak dapat mengubah/unpublish konten terbit atau album terbit, publisher dapat melakukan aksi yang diizinkan, serta permission fasilitas tidak dapat mengelola folder media modul lain.


## 2026-11-24 — Uji awal RLS menggunakan role anon

- Pengguna menjalankan transaksi read-only dengan `SET LOCAL ROLE anon` untuk menghitung baris yang terlihat pada sembilan tabel konten.
- Hasil: `news=0`, `announcements=0`, `galleries=0`, `gallery_images=0`, `achievements=1`, `events=0`, `teachers=0`, `departments=0`, `facilities=1`.
- Tidak ada error permission/RLS yang dilaporkan. Hasil ini konsisten dengan policy SELECT yang mengizinkan role anon membaca data publik; dua modul memiliki masing-masing satu baris yang terlihat.
- **Batas bukti:** hitungan nol tidak membuktikan draft tersembunyi jika tabel memang tidak memiliki draft/row lain. Hitungan positif juga belum memeriksa kolom/status/waktu publikasi pada baris yang terlihat. Karena itu, ini merupakan smoke test anon, bukan bukti lengkap seluruh skenario RLS.
- Pemeriksaan sebelumnya telah mengonfirmasi ekspresi policy UPDATE untuk News, Announcements, Galleries, serta policy mutasi `gallery_images`: editor memerlukan permission modul, dan operasi pada konten/album terbit memerlukan permission publish.
- **Tindak lanjut audit:** lakukan pengujian terkontrol memakai sesi akun editor tanpa permission publish dan publisher; uji transisi draft/published tanpa mengubah data penting (gunakan fixture/test row bila memungkinkan). Lanjutkan pengujian Storage lintas-folder: akun dengan permission fasilitas tidak boleh mengelola folder media modul lain. Setelah itu jalankan build Cloudflare/OpenNext dan uji responsivitas/aksesibilitas.
- Tidak ada perubahan kode atau database pada langkah pengujian ini. Catatan ini hanya mendokumentasikan hasil yang dilaporkan pengguna.


## 2026-11-24 — Pengujian akun editor dan Storage lintas-folder dilaporkan selesai

- Pengguna mengonfirmasi pengujian akun editor dan permission Storage lintas-folder telah selesai dilakukan setelah smoke test anon serta pemeriksaan ekspresi policy UPDATE/`gallery_images`.
- **Batas bukti:** pesan konfirmasi belum menyertakan skenario, hasil aktual (diizinkan/ditolak), akun/role yang dipakai, atau output SQL. Karena itu dokumentasi mencatat pengujian telah dilakukan berdasarkan laporan pengguna, tetapi tidak mengklaim seluruh skenario lulus. Lengkapi hasil pass/fail bila tersedia.
- Query agregasi role/permission yang dikirim pengguna menghasilkan: `super_admin` memiliki 1 akun aktif; role `editor`, `admin_sekolah`, `guru`, `operator_ppdb`, dan `superadmin` masing-masing 0 akun aktif. Role `editor` tetap memiliki daftar permission termasuk `news:publish`, `announcements:publish`, dan `galleries:publish`, tetapi tidak ada assignment user aktif ke role tersebut pada saat query dijalankan. Jangan menyamakan daftar permission role dengan bukti bahwa akun editor aktif benar-benar memakai role itu.
- Query role hanya membaca metadata RBAC; tidak mengubah data. Untuk mengulang pengujian akun, verifikasi assignment role aktual dan hindari menambah/mengubah akun production hanya demi tes tanpa rencana dan persetujuan.
- Smoke test anon sebelumnya: `news=0`, `announcements=0`, `galleries=0`, `gallery_images=0`, `achievements=1`, `events=0`, `teachers=0`, `departments=0`, `facilities=1`. Ini hanya hitungan visibilitas, bukan pemeriksaan isi/status tiap row.
- Ekspresi policy UPDATE News/Announcements/Galleries mensyaratkan permission `:update` serta permission `:publish` untuk row terbit; mutasi `gallery_images` memakai helper `can_manage_gallery_images(gallery_id)`.
- Konfigurasi build: `package.json` menyediakan script `pnpm cf:build` = `opennextjs-cloudflare build`; konfigurasi ada pada `open-next.config.ts` dan `wrangler.jsonc`. Script `pnpm build` menjalankan `next build`, bukan build Cloudflare.
- **Langkah berikutnya:** jalankan `git pull origin main`, pastikan working tree bersih, lalu `pnpm cf:build`. Simpan output lengkap jika gagal; jangan menganggap build sukses sebelum ada hasil terminal. Setelah build berhasil, lanjutkan smoke test preview/deployment dan uji browser responsif, keyboard, label form, kontras, serta tautan navigasi.
- **Commit rujukan sebelum catatan ini:** `187b166c1128b129cb8dc248b495ff887a96eac9` (`docs: record anon RLS smoke test results`).

## 2026-11-24 — Konfirmasi build Cloudflare/OpenNext

- Pengguna mengonfirmasi perintah `pnpm cf:build` selesai tanpa error pada lingkungan Kali/Termux.
- Pengguna memeriksa direktori `.open-next/`; artefak build tersedia, termasuk `worker.js`, `assets/`, `server-functions/`, `middleware/`, `cloudflare/`, dan direktori runtime lainnya.
- Konfigurasi yang diperiksa pada branch `main`: script `cf:build` menjalankan `opennextjs-cloudflare build`; `wrangler.jsonc` menunjuk `.open-next/worker.js` sebagai entry point dan `.open-next/assets` sebagai asset binding `ASSETS`; compatibility flags mencakup `nodejs_compat` dan `global_fetch_strictly_public`.
- **Kesimpulan:** build artefak Cloudflare/OpenNext berhasil menurut output pengguna. Ini belum membuktikan Worker berhasil berjalan, ter-deploy, terhubung ke binding/environment production, atau seluruh halaman lolos browser QA.
- **Langkah berikutnya:** jalankan preview lokal Worker dengan `pnpm exec wrangler dev` setelah build. Buka URL localhost yang dicetak Wrangler dan lakukan smoke test halaman publik serta admin. Jangan jalankan `wrangler deploy` dahulu; deployment production dilakukan setelah preview, binding, dan QA diperiksa.
- Checklist browser: halaman beranda, berita, pengumuman, galeri, prestasi, agenda, guru, jurusan, fasilitas; navigasi mobile/desktop; login dan route admin; form; upload gambar; konsol browser/network; keyboard focus dan label form. Pastikan environment variable/binding yang diperlukan tersedia tanpa menyalin secret ke chat atau Git.
- **Batas pengujian:** pengguna belum melaporkan hasil `wrangler dev` atau pengujian browser. Jangan menyatakan preview/deployment/QA berhasil sebelum ada outputnya.

## 2026-11-24 — Kendala preview lokal Wrangler pada Termux/Proot

- Pengguna menjalankan `pnpm exec wrangler dev` setelah build OpenNext berhasil. Wrangler 4.166.0 membaca `.env.local` dan menampilkan binding `ASSETS`, `NEXT_PUBLIC_SUPABASE_URL`, serta `NEXT_PUBLIC_SUPABASE_ANON_KEY`.
- Proses runtime lokal kemudian gagal saat memulai `ProxyWorker/InspectorProxyWorker`: TCMalloc gagal melakukan `MmapAligned()` untuk region 1 GiB dan menyatakan asumsi virtual address space 48-bit tidak terpenuhi; proses berakhir dengan fatal allocator error, lalu Wrangler melaporkan `write EPIPE`.
- Log terlampir tidak menunjukkan error aplikasi, Supabase, atau kegagalan artefak build. Kegagalan terjadi pada runtime `workerd` yang dipakai Wrangler untuk local dev. Ini konsisten dengan known limitation upstream Cloudflare workerd pada Termux/Android/PRoot dan beberapa kernel ARM64 dengan virtual address space 39-bit (lihat workerd issue #5020 dan workers-sdk issue #10878).
- Dokumentasi Cloudflare menyebut `wrangler dev --remote` sebagai mode legacy remote development: kode Worker diunggah ke preview Cloudflare dan dieksekusi di infrastruktur Cloudflare; seluruh binding menggunakan resource remote. Mode ini menghindari eksekusi workerd lokal, tetapi berarti harus memperlakukan environment/backend yang terhubung sebagai remote/berpotensi production.
- **Jangan** menganggap menaikkan RAM, mengganti versi Node, atau meng-upgrade Wrangler pasti menyelesaikan masalah; laporan upstream menunjukkan akar masalah allocator/virtual address space, bukan sekadar heap Node.
- **Jangan** memasang binary workerd pihak ketiga yang tidak cocok versinya secara langsung. Ada build komunitas tanpa TCMalloc untuk ARM64/39-bit, tetapi perlu verifikasi kecocokan versi workerd dengan Wrangler yang terpasang serta sumber binary sebelum dipakai.
- **Langkah aman berikutnya:** bila pengguna setuju memakai remote preview, jalankan `pnpm exec wrangler dev --remote` hanya setelah memahami bahwa kode dan konfigurasi akan dikirim ke Cloudflare dan semua binding akan mengarah ke resource remote. Untuk uji awal, batasi pada halaman publik/read-only; jangan login admin, submit form, upload, atau menjalankan aksi mutasi yang dapat mengubah Supabase production. Alternatif paling aman untuk QA penuh adalah preview di staging terpisah atau menjalankan local preview pada Linux desktop/server yang didukung.
- **Status:** build `pnpm cf:build` berhasil; local `wrangler dev` gagal karena kompatibilitas runtime pada lingkungan saat ini; remote preview dan browser QA belum dijalankan.

## 2026-11-24 — Menyiapkan konfigurasi Cloudflare Worker Previews

- Pengguna mencoba `pnpm dlx wrangler@4.167.0 preview --name web-sekolah-audit`. Wrangler berhasil melewati autentikasi, tetapi menolak konfigurasi karena `wrangler.jsonc` belum memiliki blok `previews`.
- Dokumentasi Cloudflare menyatakan Worker Previews memerlukan Wrangler 4.135.0 atau lebih baru dan blok `previews` pada konfigurasi; blok boleh kosong jika tidak ada pengaturan Preview khusus.
- Menambahkan `"previews": {}` ke `wrangler.jsonc`. Pengaturan top-level produksi, entry point OpenNext, compatibility flags, dan asset binding tidak diubah.
- Status: perubahan konfigurasi sudah dicommit ke `main`; pengguna perlu menarik perubahan, lalu mencoba kembali `pnpm dlx wrangler@4.167.0 preview --name web-sekolah-audit`.
- Peringatan keamanan: Worker Preview memiliki URL publik secara default dan konfigurasi Preview tidak otomatis mewarisi variabel/secret produksi. Namun, nilai `NEXT_PUBLIC_*` dapat tertanam ke bundle ketika `pnpm cf:build` dijalankan. Build sebelumnya dilakukan saat `.env.local` memuat konfigurasi Supabase produksi; karena itu Preview harus diperlakukan sebagai terhubung ke Supabase produksi sampai dibuktikan sebaliknya. Batasi pengujian pada GET halaman publik; jangan login admin, submit form, upload, atau menjalankan Server Action yang mengubah data.
- Belum ada URL Preview atau hasil browser QA. Jangan menyatakan Preview berhasil sebelum output Wrangler dan uji browser diterima.

## 2026-11-24 — Browser QA Worker Preview (laporan pengguna)

- Pengguna membuka Worker Preview `https://web-sekolah-audit-web-sekolah.soegenglz7.workers.dev` dan melaporkan halaman-halaman yang sudah tersedia dapat dibuka dengan normal, tanpa error.
- Pengguna juga menguji tautan/route PPDB/SPMB dan Siswa; keduanya masih menampilkan halaman tidak ditemukan (404).
- Ini bukan kegagalan runtime Preview berdasarkan laporan yang tersedia. Audit struktur sebelumnya memang mencatat navigasi publik Siswa dan PPDB/SPMB belum memiliki route/implementasi halaman.
- **Status QA:** smoke test browser untuk halaman publik yang sudah diimplementasikan dilaporkan aman oleh pengguna. Route PPDB/SPMB dan Siswa belum lulus QA karena belum dibuat. Tidak ada klaim pengujian admin, form, upload, atau operasi tulis.
- **Tindak lanjut:** rancang dan implementasikan modul Siswa serta PPDB/SPMB secara terpisah; tentukan terlebih dahulu kebutuhan data, alur pendaftaran, akses orang tua/calon siswa, role/permission, dan kebijakan privasi sebelum menambah tabel, route, atau form. Setelah implementasi, jalankan typecheck/lint/test/build dan QA pada environment staging yang aman.


## 2026-11-24 — Awal implementasi Modul Siswa

### Keputusan arsitektur
- Modul Siswa adalah sistem internal sekolah; data induk dan data pribadi siswa tidak ditampilkan di website publik.
- Rencana bertahap: database dan keamanan → Admin Siswa (CRUD/pencarian) → pengelolaan kelas/tahun ajaran → Portal Siswa → integrasi PPDB/SPMB.
- Calon siswa PPDB tetap berada pada domain pendaftaran; hanya pendaftar yang diterima dan menyelesaikan daftar ulang yang dikonversi menjadi data induk siswa.
- Penghapusan bukan alur operasional utama. Status `graduated`, `transferred`, dan `withdrawn` dipakai untuk mempertahankan riwayat.

### Perubahan yang sudah di-commit- `supabase/migrations/20261124250000_students_foundation.sql` (awal: `89cb2278bae75187ad3d02d05751b91761924080`; perbaikan: `4fc518b75ad2ee77acada41826cbbaeaf7beb2a6`):
  - Membuat tabel privat `students` dengan NIS, NISN opsional, nama, jenis kelamin, tempat/tanggal lahir, alamat, wali, kontak wali, jurusan, tahun masuk, status, tanggal lulus, dan catatan.
  - Menambahkan indeks pencarian nama, status, jurusan, dan tahun masuk.
  - Membuat `student_status_history`; trigger otomatis mencatat status awal dan setiap perubahan status, termasuk user yang melakukan perubahan.
  - Review SQL lanjutan menghapus CHECK berbasis `current_date` (fungsi non-immutable untuk CHECK PostgreSQL) dan grant sequence yang tidak diperlukan oleh pengguna aplikasi.
  - Mengaktifkan RLS. Tidak ada policy untuk `anon`; akses authenticated mensyaratkan permission `students:view/create/update/delete`.
  - Permission dasar `students:* ` sudah didefinisikan oleh migrasi RBAC fondasi; role `admin_sekolah` sudah mendapat permission modul students.
- `src/app/admin/siswa/page.tsx` (commit `9d9c9b0047ec0ebdb3c616b3b7c781b4e7220620`):
  - Menambahkan halaman daftar siswa yang memanggil `requirePermission("students:view")`.
  - Menampilkan data minimum yang dibutuhkan pada daftar; tidak menampilkan alamat, tanggal lahir, atau kontak wali.
  - Menyediakan empty/error state. Form tambah/edit dan pencarian belum dibuat.
- `src/components/layout/admin/admin-nav.tsx` (commit `b4eaa9e8ac2d6e27843005e488599206a3fcb3ca`):
  - Mengaktifkan menu Siswa hanya untuk route yang sudah tersedia dan akun dengan permission `students:view`.

### Status dan batas verifikasi
- Ketiga perubahan di atas sudah tersimpan di branch `main`.
- Migrasi `20261124250000_students_foundation.sql` **belum diterapkan ke Supabase**. Jangan menganggap route daftar sudah dapat membaca tabel sebelum migrasi diterapkan.
- Typecheck, lint, test, build, dan pengujian RLS khusus Modul Siswa belum dijalankan/dikonfirmasi setelah perubahan ini.
- Belum ada formulir CRUD, pencarian/filter, halaman detail/riwayat, atau integrasi kelas/tahun ajaran.
- Data siswa tidak ditambahkan ke `publicNav` dan tidak dibuat route publik.

### Langkah berikutnya
1. Tinjau dan terapkan migrasi siswa pada target Supabase yang benar setelah backup dan pemeriksaan migration list.
2. Jalankan `pnpm typecheck`, `pnpm lint`, dan `pnpm test`; perbaiki semua error.
3. Implementasikan schema Zod, server actions dengan pemeriksaan permission, create/edit form, detail siswa, pencarian/filter, serta activity log.
4. Uji RLS menggunakan anon dan akun dengan permission berbeda; pastikan anon tidak dapat membaca atau menulis data siswa.
5. Setelah Admin Siswa stabil, lanjutkan Portal Siswa dan integrasi PPDB/SPMB.

### Catatan konsistensi dokumentasi
- Bagian status lama di atas masih memuat sejumlah catatan migrasi dan tahapan yang sudah kedaluwarsa/bertentangan dengan perkembangan berikutnya. Untuk pekerjaan Modul Siswa, gunakan catatan bertanggal terbaru dan verifikasi commit/migration list aktual sebelum menyimpulkan status production.


## 2026-11-24 — Admin Siswa: CRUD aman, pencarian, detail, dan riwayat

- Sebelum perubahan ini, pengguna mengonfirmasi pnpm typecheck, pnpm lint, pnpm test, dan pnpm build selesai tanpa error.
- Pengguna mengirim migration list --remote: seluruh 20 versi Local/Remote sinkron, termasuk 20261124250000_students_foundation.sql pada production project nofznzznzjsvnkrmzpwx.
- Menambahkan validasi Zod untuk NIS, NISN 10 digit, nama, jenis kelamin, tanggal kalender, kontak wali, jurusan, tahun masuk, status, dan tanggal lulus.
- Menambahkan server action create/update dengan validasi server, pemeriksaan sesi dan permission students:create/students:update, Supabase server client dengan RLS tetap aktif, activity log tanpa data pribadi, dan revalidasi route.
- Menambahkan formulir tambah/edit serta route /admin/siswa/tambah dan /admin/siswa/[id]/edit.
- Memperbarui /admin/siswa dengan pencarian nama/NIS/NISN dan filter status. Daftar hanya menampilkan kolom minimum.
- Menambahkan /admin/siswa/[id] untuk detail privat dan 50 riwayat status terakhir. Riwayat dibuat otomatis oleh trigger database.
- Tidak menambahkan operasi hapus permanen; status lulus/pindah/keluar mempertahankan rekam jejak. Tidak ada direktori siswa publik.

### Batas verifikasi
- Kode pada commit ini belum diuji setelah perubahan oleh asisten. Hasil empat pemeriksaan yang dikonfirmasi pengguna berlaku untuk kode sebelum perubahan ini.
- Jalankan ulang pnpm typecheck, pnpm lint, pnpm test, dan pnpm build.
- Uji integrasi: anon tidak dapat membaca students; akun tanpa permission ditolak; students:view dapat membaca daftar/detail/riwayat; students:create dapat membuat siswa; students:update dapat mengubah data dan memicu student_status_history.
- Tes unit baru: tests/unit/student-schema.test.ts. Uji mutasi dengan fixture/staging, bukan data nyata production.

### Langkah berikutnya
1. Tarik commit ke Kali dengan git pull origin main, lalu jalankan ulang empat pemeriksaan.
2. QA di environment aman: daftar, pencarian, filter, tambah data dummy, edit, dan riwayat status.
3. Verifikasi RLS memakai anon dan akun/role dengan permission berbeda. Migration list bukan bukti RLS lulus.
4. Setelah Admin Siswa lolos, rancang pengelolaan kelas/tahun ajaran sebelum Portal Siswa dan integrasi PPDB/SPMB.

### Catatan status terbaru yang mengesampingkan catatan lama
- Migration 20261124250000_students_foundation.sql telah dikonfirmasi tercatat sama pada Local dan Remote pada 2026-11-24; catatan lama yang menyebutnya belum diterapkan sudah kedaluwarsa.
- Typecheck/lint/test/build dilaporkan lolos sebelum implementasi Admin Siswa pada commit ini; belum ada klaim pemeriksaan setelah perubahan ini.


## 2026-11-24 — Perbaikan typecheck Admin Siswa

- Audit log GitHub Actions run 45376947319 pada commit 4a0107045775d675eed6043b829ebea770018d9e menemukan satu kegagalan pada `pnpm typecheck`, tepatnya `src/features/students/student-actions.ts(38,46)`.
- Akar masalah: object payload dibuat sebagai union antara varian `created_by` dan `updated_by`, lalu union itu dipakai untuk operasi Supabase update/insert. Inferensi tipe Supabase menolak varian insert saat memeriksa update.
- Perbaikan: pisahkan object payload umum, lalu tambahkan `updated_by` hanya pada pemanggilan `update()` dan `created_by` hanya pada pemanggilan `insert()`. Tidak mengubah skema database maupun perilaku permission/RLS.
- Pada run tersebut, instalasi dependency dan lint selesai; test/build dilewati karena typecheck gagal. Dua warning lint pada halaman agenda bukan error dan tidak menyebabkan CI gagal.
- Perbaikan ini belum diverifikasi oleh typecheck lokal; verifikasi berikutnya melalui GitHub Actions dan perintah lokal pengguna.


## 2026-11-24 — Fondasi Tahun Ajaran, Kelas, dan Penempatan Siswa

- Mengikuti keputusan pengguna, format nama rombongan belajar menggunakan contoh `X TKJ 1`. Nama kelas disimpan sebagai label yang dapat dibaca; tingkat (X/XI/XII), jurusan, wali kelas, dan tahun ajaran disimpan sebagai relasi terstruktur.
- Menambahkan migrasi baru `20261124260000_academic_years_and_class_groups.sql`: tabel `academic_years`, `class_groups`, `student_class_enrollments`, dan `student_class_history`.
- Satu tahun ajaran aktif dijamin oleh unique partial index. Kelas terikat pada satu tahun ajaran; siswa hanya memiliki satu penempatan per tahun ajaran.
- Trigger database memvalidasi bahwa kelas dan tahun ajaran cocok, serta hanya siswa berstatus aktif yang dapat ditempatkan. Trigger riwayat mencatat penempatan awal dan perpindahan kelas.
- RLS dan grant membatasi data kelas untuk permission `classes:view/create/update/delete`; penempatan dan riwayat memerlukan kombinasi `classes:view` dan `students:view`, sedangkan perubahan penempatan memerlukan `classes:update` dan `students:update`. Tidak ada akses anon.
- Menambahkan halaman privat `/admin/kelas` untuk membuat/mengaktifkan tahun ajaran, membuat rombongan belajar, melihat daftar kelas, dan menempatkan/memindahkan siswa pada tahun ajaran aktif.
- Menambahkan server actions dengan validasi Zod, pemeriksaan permission, activity log, dan revalidasi. Menu Kelas ditampilkan hanya jika route tersedia dan akun memiliki `classes:view`.
- Tidak mengubah migrasi lama dan tidak membuat direktori siswa publik.
- **Status migrasi:** file baru belum diterapkan ke Supabase. Jangan gunakan fitur kelas/penempatan sebelum migration list remote menunjukkan versi ini telah diterapkan.
- **Status verifikasi:** perubahan kode belum dijalankan pada environment lokal. Jalankan `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm build`; audit SQL dan uji RLS pada staging sebelum penerapan production.
- **Catatan batasan awal:** UI tahap pertama menyediakan pembuatan tahun ajaran/kelas dan penempatan siswa; edit/hapus kelas, pengelolaan kapasitas, kenaikan kelas massal, serta laporan wali kelas belum termasuk tahap ini.


## 2026-11-24 — Perbaikan CI awal modul Kelas

- GitHub Actions run `45379534402` pada commit `d1ec83f6785a941b13e170183df2209f16614120` berhasil pada instalasi dependency dan lint, tetapi typecheck gagal.
- Penyebab: nilai action activity log `activate`, `assign_class`, dan `transfer_class` belum termasuk union `ActivityAction`. Ada juga tiga variabel sesi yang tidak dipakai pada server actions.
- Perbaikan: gunakan action yang sudah didukung (`update`, `create`, `status_change`) dan hapus variabel sesi yang tidak diperlukan. Pemeriksaan CI ulang menunggu.


## 2026-11-24 — Audit statis migrasi Siswa dan Kelas (pra-production)

### Ruang lingkup
- Membaca README, status progress terbaru, daftar migrasi pada `main`, serta migrasi fondasi siswa, penguatan RLS/Storage, dan tahun ajaran/rombongan belajar.
- Memeriksa server action penempatan siswa untuk membandingkan validasi aplikasi dengan perlindungan di database.
- Tidak menjalankan SQL terhadap Supabase production, tidak menjalankan `db push`, dan tidak mengubah data production.

### Temuan audit
- Migrasi `20261124250000_students_foundation.sql` membuat data siswa privat: tidak ada policy untuk role `anon`; akses authenticated dibatasi permission RBAC. Riwayat status ditulis oleh trigger dan hanya diberikan hak baca kepada authenticated.
- Migrasi `20261124260000_academic_years_and_class_groups.sql` membuat tahun ajaran, rombongan belajar, penempatan siswa, dan riwayat kelas. RLS membatasi akses; constraint unik mencegah lebih dari satu tahun ajaran aktif dan lebih dari satu penempatan siswa pada tahun ajaran yang sama.
- **Temuan yang diperbaiki dengan migrasi baru:** trigger penempatan sebelumnya menerima nilai `assigned_by` dari klien bila kolom itu diisi. Selain itu, policy UPDATE berbasis baris tidak membatasi perubahan kolom identitas penempatan. Server action saat ini hanya mengubah kelas, tetapi akses PostgREST langsung dengan permission yang sama dapat mencoba mengubah `student_id`, `academic_year_id`, atau metadata penempatan.
- Menambahkan `20261124270000_student_class_enrollment_audit_guard.sql`: actor `assigned_by` selalu diambil dari `auth.uid()`; perubahan `student_id`, `academic_year_id`, `assigned_at`, atau `assigned_by` saat UPDATE ditolak; `updated_by` ditetapkan database dari `auth.uid()`. Validasi kecocokan kelas/tahun ajaran dan status siswa aktif tetap dipertahankan.
- Migrasi baru menggunakan `CREATE OR REPLACE FUNCTION`; migrasi lama tidak diedit.

### Status verifikasi dan batasan
- Ini adalah **review statis kode SQL**, bukan hasil eksekusi PostgreSQL. Belum ada klaim bahwa migrasi baru lolos pada database lokal/staging.
- Belum ada bukti status penerapan migrasi `20261124260000` dan `20261124270000` pada remote terbaru dalam sesi ini. Jangan menerapkan keduanya ke production sebelum backup, pemeriksaan migration list, dan uji pada database lokal/staging.
- Pemeriksaan CI untuk commit terbaru tidak dapat dipastikan dari hasil endpoint workflow yang tersedia pada sesi audit ini. Jangan menyatakan CI terbaru hijau tanpa membuka run yang sesuai.
- Perlu pengujian negatif: anon tidak dapat membaca tabel privat; authenticated tanpa permission ditolak; pengguna berizin tidak dapat memalsukan `assigned_by` atau mengubah identitas penempatan; transfer kelas yang sah tetap menghasilkan riwayat; kelas dan tahun ajaran yang tidak cocok ditolak.
- Aktivasi tahun ajaran pada server action saat ini dilakukan melalui dua request UPDATE terpisah (non-atomik). Ini perlu ditangani pada audit lanjutan, idealnya dengan operasi database transaksional agar kegagalan request kedua tidak meninggalkan kondisi tanpa tahun ajaran aktif.

### Langkah berikutnya
1. Tarik commit terbaru dari `main`.
2. Jalankan `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm cf:build`.
3. Audit dan uji migrasi `20261124270000` pada database lokal/staging yang terpisah dari production; sertakan uji RLS dan trigger di atas.
4. Audit atomisitas aktivasi tahun ajaran dan konsistensi relasi kelas/penempatan.
5. Hanya setelah semua bukti uji dan backup tersedia, rencanakan penerapan production secara terpisah.


## 2026-11-24 — Aktivasi tahun ajaran atomik (pra-production)

### Perubahan
- Menambahkan migrasi `20261124280000_atomic_academic_year_activation.sql` yang menyediakan RPC `public.activate_academic_year(uuid)`.
- Fungsi berjalan sebagai `SECURITY INVOKER`, memeriksa permission `classes:update`, dan tetap tunduk pada grants serta RLS pemanggil.
- Perubahan tahun aktif dilakukan dalam satu transaksi PostgreSQL: menonaktifkan tahun aktif sebelumnya lalu mengaktifkan target. Jika target tidak ditemukan/tidak dapat diakses atau operasi gagal, seluruh transaksi dibatalkan.
- Advisory transaction lock digunakan untuk menyerialkan permintaan aktivasi bersamaan dan mengurangi benturan dengan unique partial index satu tahun aktif.
- Server action `activateAcademicYear` sekarang memanggil RPC tersebut, bukan dua request UPDATE terpisah.
- Migrasi lama tidak diedit.

### Status dan pengujian
- Pengguna mengonfirmasi `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm cf:build` lolos **sebelum** perubahan aktivasi atomik ini.
- Perubahan kode dan migrasi baru belum diuji ulang setelah commit. Wajib jalankan keempat pemeriksaan tersebut setelah pull.
- Belum ada pengujian PostgreSQL lokal/staging untuk RPC, rollback, permission, RLS, dan dua aktivasi bersamaan.
- Tidak ada perintah database yang dijalankan; production tidak disentuh. Jangan jalankan `db push` ke production pada tahap ini.

### Langkah pengujian berikutnya
1. Pull branch `main`.
2. Jalankan `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm cf:build`.
3. Pada database lokal/staging terpisah, uji aktivasi normal, target tidak ada (harus rollback dan tahun aktif lama tetap aktif), role tanpa `classes:update` (harus ditolak), serta dua aktivasi bersamaan (harus berakhir dengan tepat satu tahun aktif).
4. Periksa `pnpm dlx supabase migration list --local` hanya jika local Supabase tersedia; jangan menghubungkan atau menerapkan ke production.
5. Setelah bukti uji tersedia, lanjutkan audit relasi dan kebijakan RLS sebelum merencanakan deployment database.


## 2026-11-25 — Validasi kode aktivasi tahun ajaran atomik

- Pengguna mengonfirmasi setelah menarik perubahan aktivasi tahun ajaran atomik bahwa `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm cf:build` semuanya lolos.
- Konfirmasi ini berlaku untuk kode server action RPC dan migrasi `20261124280000_atomic_academic_year_activation.sql`; hasil tes dicatat sebagai konfirmasi pengguna, bukan eksekusi independen oleh asisten.
- Pengujian PostgreSQL lokal/staging masih belum dilakukan: migrasi 2700 dan 2800, RLS, trigger audit penempatan, rollback RPC, penolakan permission, serta aktivasi bersamaan.
- Production tidak disentuh pada sesi ini. Jangan jalankan `db push --remote` atau SQL Editor production.
- Langkah berikutnya: pastikan Supabase local berjalan pada database terisolasi, lalu periksa `migration list --local` dan jalankan tes integrasi/negatif. Jika local stack tidak tersedia di perangkat, gunakan proyek staging Supabase terpisah (bukan project production).


## 2026-11-25 — Lingkungan Supabase lokal tidak tersedia

- Pengguna menjalankan pemeriksaan Docker dan `pnpm dlx supabase status` dari lingkungan Kali/Termux.
- Docker tidak tersedia; Podman juga tidak ditemukan. Supabase CLI melaporkan tidak dapat memeriksa container health karena runtime container tidak ada.
- CLI menunjukkan repository masih linked ke project `Web-Sekolah` dengan ref `nofznzznzjsvnkrmzpwx`, yaitu project production. Perintah status tersebut tidak menjalankan migrasi atau SQL dan tidak mengubah database.
- Karena local Supabase tidak dapat dijalankan pada lingkungan ini, rencana pengujian database dialihkan ke proyek Supabase staging terpisah. Jangan menjalankan `db push`, SQL Editor, atau tes tulis terhadap project production.
- Langkah berikutnya: buat project staging baru pada organisasi yang sesuai, jangan menyalin data pribadi production, lalu link CLI ke project ref staging sebelum memeriksa migration list atau menerapkan migrasi uji.

## 2026-11-25 — Audit migrasi Siswa dan Kelas tanpa staging tambahan

- Pengguna mengonfirmasi kedua slot project Supabase Free telah digunakan: satu untuk Website Sekolah dan satu untuk website lain. Project kedua tidak boleh dipakai sebagai staging dan tidak boleh disentuh.
- Karena Docker/Podman tidak tersedia di lingkungan Kali/Termux dan tidak ada slot project Supabase staging, audit dilanjutkan secara statis dari file migrasi di branch `main`. Tidak ada SQL yang dijalankan dan tidak ada koneksi/tindakan tulis terhadap project production.
- Membaca ulang `README.md`, bagian terbaru `progress.md`, serta migrasi `20261124250000_students_foundation.sql` sampai `20261124280000_atomic_academic_year_activation.sql`.
- Pemeriksaan statis: migrasi 2500 menjaga tabel siswa dan riwayat status di balik RLS authenticated/RBAC; migrasi 2600 membatasi akses tahun ajaran/kelas/penempatan dan memakai constraint unik untuk satu tahun aktif serta satu penempatan per siswa/tahun; migrasi 2700 memperbaiki kepercayaan pada metadata actor dan mengunci identitas awal penempatan; migrasi 2800 memindahkan aktivasi tahun ajaran ke satu transaksi, memeriksa permission, mempertahankan RLS melalui SECURITY INVOKER, dan memakai advisory transaction lock.
- Tidak ditemukan perintah penghapusan tabel/data massal pada empat migrasi yang ditinjau. Ini bukan bukti migrasi dapat dieksekusi atau seluruh perilaku database benar; pengujian PostgreSQL tetap belum tersedia.
- Butir audit lanjutan: verifikasi dependensi extension `pg_trgm`/operator class `extensions.gin_trgm_ops` pada migrasi fondasi; uji hak akses fungsi `has_permission` dan grants tabel; uji RLS anon/tanpa permission; uji trigger status dan riwayat kelas; uji rollback RPC untuk target tidak ada; serta uji dua aktivasi bersamaan. Perlu fixture PostgreSQL terisolasi yang dapat dijalankan di GitHub Actions tanpa menggunakan project Supabase kedua.
- Status migrasi 2600, 2700, dan 2800 pada production tidak dikonfirmasi ulang dalam sesi ini. Jangan menjalankan `db push`, SQL Editor, atau tes mutasi ke production.
- Konfirmasi pengguna sebelumnya tetap berlaku: `pnpm typecheck`, `pnpm lint`, `pnpm test`, dan `pnpm cf:build` hijau untuk kode saat itu. Tidak ada tes PostgreSQL yang diklaim lulus.
- Langkah berikutnya: siapkan test harness PostgreSQL sementara berbasis GitHub Actions dengan skema/fungsi Supabase minimum yang eksplisit, lalu jalankan migrasi dan tes negatif/positif di runner terisolasi. Jangan menggunakan project Supabase kedua.

## 2026-11-25 — PostgreSQL migration test harness di GitHub Actions

- Menambahkan job CI `database-tests` dengan service PostgreSQL 17 sementara di runner GitHub Actions. Job ini tidak menggunakan secret, URL, kredensial, atau project Supabase mana pun.
- Menambahkan fixture minimum yang eksplisit untuk role `anon`, `authenticated`, `service_role`, schema `auth` dan `extensions`, `auth.uid()`, `has_permission()`, serta tabel referensi `users`, `departments`, dan `teachers`. Permission helper hanya simulasi untuk tes RLS pada database disposable, bukan pengganti implementasi RBAC produksi.
- Job menjalankan migrasi `20261124250000` sampai `20261124280000` secara berurutan, lalu menguji: extension/operator class `pg_trgm`; grant SELECT dan RLS siswa tanpa permission; pencatatan riwayat status; pemaksaan `assigned_by = auth.uid()`; riwayat penempatan/perpindahan kelas; penolakan siswa nonaktif dan kelas lintas tahun; perlindungan identitas/metadata penempatan; aktivasi tahun ajaran; rollback saat target tidak ditemukan; dan penolakan aktivasi tanpa `classes:update`.
- Menambahkan tes konkurensi dua sesi PostgreSQL yang bersaing mengaktifkan tahun ajaran berbeda; invariant yang diperiksa adalah tepat satu tahun aktif dan hasil akhir sesuai urutan lock.
- Tes berjalan hanya di service PostgreSQL ephemeral GitHub Actions dengan data dummy deterministik. Tidak ada perintah yang diarahkan ke Supabase production atau project Supabase kedua.
- Status: workflow dan skrip baru telah dikomit; hasil eksekusi GitHub Actions masih menunggu. Jangan menyatakan tes database lulus sebelum job `database-tests` benar-benar hijau.
- Catatan cakupan: fixture menguji empat migrasi siswa/kelas terbaru, bukan seluruh rangkaian migrasi aplikasi dan bukan replika penuh Supabase Auth/Storage. Jika job menemukan perbedaan kompatibilitas, perbaiki fixture/test berdasarkan log sebelum mengubah migrasi produksi.
- Review awal harness menemukan dan memperbaiki nama variabel PL/pgSQL yang berpotensi ambigu pada assertion riwayat kelas sebelum hasil CI dinilai.
- Perbaikan lanjutan harness: seluruh referensi ID penempatan pada assertion PL/pgSQL diselaraskan ke variabel lokal `v_enrollment_id`.

## 2026-11-25 — Perbaikan CI #244: permission pada tes konkurensi

- CI run #244 (`45503812792`) menunjukkan job `check` lulus seluruh tahap (lint, typecheck, test, build), dan seluruh assertion migrasi database lulus.
- Kegagalan terbatas pada `tests/database/concurrency.sh`: kedua sesi tes hanya diberi `classes:update`, padahal RPC `activate_academic_year` menargetkan baris `academic_years` yang tetap dilindungi policy SELECT `classes:view`.
- Memperbaiki kedua sesi tes agar menggunakan permission `classes:view,classes:update`. Tidak mengubah migrasi atau kode aplikasi; hanya memperbaiki konteks permission pada fixture pengujian agar sesuai dengan RLS.
- Belum mengklaim CI hijau; workflow baru harus menyelesaikan ulang job `database-tests` dan `check`.
- Perubahan hanya pada skrip tes dan dokumentasi. Tidak ada koneksi atau perubahan pada Supabase production maupun project Supabase kedua.

## 2026-11-25 — CI #245 hijau dan detail rombongan belajar

- GitHub Actions run #245 (`45504395360`) pada commit `5acd253aaa8863b9a5e2e50c31e64e8ec5c06f01` selesai dengan conclusion `success` untuk kedua job: `check` dan `database-tests`.
- Job `check`: dependency install, lint, typecheck, unit test, dan build berhasil.
- Job `database-tests`: bootstrap PostgreSQL 17 disposable, penerapan migrasi `20261124250000`–`20261124280000`, seluruh assertion database, dan tes konkurensi aktivasi tahun ajaran berhasil.
- Hasil ini membuktikan migrasi tersebut lolos pada fixture PostgreSQL terisolasi di CI; bukan bukti migrasi sudah diterapkan pada Supabase production. Fixture permission `has_permission()` tetap simulasi dan bukan replika penuh RBAC Supabase.
- Menambahkan halaman detail rombongan belajar `/admin/kelas/[id]`. Dari daftar kelas, nama kelas dapat dibuka untuk melihat tingkat, jurusan, wali kelas, tahun ajaran, serta roster siswa bila akun juga memiliki `students:view`.
- Halaman detail hanya membaca data; tidak menambah/mengubah data siswa atau kelas. Validasi ID, `classes:view`, dan pembatasan roster dengan `students:view` tetap diterapkan.
- Tidak ada migrasi database baru dan tidak ada koneksi/perubahan ke Supabase production maupun project Supabase kedua.
- Status verifikasi fitur detail: menunggu CI baru setelah commit. Pengujian browser/preview Worker belum dilakukan.
- Langkah berikutnya: tunggu CI perubahan detail kelas; setelah hijau, pengguna pull `main` dan verifikasi halaman `/admin/kelas` serta detail kelas di preview. Pengelolaan edit/hapus kelas, kapasitas, dan kenaikan kelas massal tetap belum termasuk.


## 2026-11-25 — CI #246 dan review tampilan detail kelas

- GitHub Actions run #246 (`45517565078`) pada commit `14c55c1357a39c6e09e707e8734c947863b8ffa8` selesai dengan conclusion `success`.
- Job `check` berhasil pada dependency install, lint, typecheck, unit test, dan build.
- Job `database-tests` berhasil pada bootstrap PostgreSQL disposable, penerapan migrasi `20261124250000`–`20261124280000`, seluruh assertion, serta tes konkurensi aktivasi tahun ajaran.
- Review statis halaman `/admin/kelas` dan `/admin/kelas/[id]`: tautan nama kelas menuju detail; detail menampilkan tingkat, jurusan, wali kelas, tahun ajaran/periode, dan roster; halaman dilindungi `classes:view`, sedangkan roster hanya dimuat dengan `students:view`.
- Review ini hanya inspeksi kode dan hasil CI. Tidak ada browser/preview Worker yang dijalankan, sehingga rendering aktual dan keberadaan record kelas `X TKJ 1` belum terverifikasi.
- Tidak ada perubahan kode, migrasi, atau data Supabase. Production dan project Supabase kedua tidak disentuh.
- Langkah verifikasi berikutnya: pengguna pull commit `14c55c1`, jalankan aplikasi/preview, buka `/admin/kelas`, cari kelas `X TKJ 1`, lalu buka detailnya. Uji akun dengan `classes:view + students:view` dan akun dengan `classes:view` tanpa `students:view`; kirim screenshot atau hasilnya untuk review tampilan responsif dan state kosong/permission.


## 2026-11-25 — Pemeriksaan push terbaru dan CI #247

- Pemeriksaan riwayat commit branch `main` pada 2026-11-25 menemukan head terbaru `d58ab308ae9bca5449019a0c626057b435312e4a` (`docs(progress): record CI 246 and class detail review`). Commit tersebut hanya mengubah `progress.md`; README tidak berubah.
- Pengguna mengonfirmasi CI #247 hijau. Pemeriksaan workflow run untuk commit head melalui konektor GitHub tidak mengembalikan run, sehingga status ini dicatat sebagai konfirmasi pengguna, bukan verifikasi independen; detail job/run ID belum tersedia.
- Pengguna menegaskan pada 2026-11-25 bahwa penerapan migrasi production `20261124260000`–`20261124280000` sudah selesai dan telah dipastikan 100% olehnya. Catat sebagai konfirmasi langsung pengguna; hasil verifikasi terbaru tidak ditempelkan kembali dalam percakapan, sehingga asisten tidak mengklaim telah memeriksa database secara independen. Jangan meminta pemeriksaan migrasi berulang tanpa alasan baru.
- Tidak ada perubahan kode, migrasi, konfigurasi, atau tindakan terhadap Supabase dalam pemeriksaan GitHub ini. Project Supabase kedua tidak disentuh.
- Langkah berikutnya: lanjutkan validasi fitur kelas melalui browser/preview Worker pada `/admin/kelas` dan `/admin/kelas/[id]`; periksa daftar tahun ajaran, daftar kelas, detail, roster sesuai permission, serta tampilan responsif. Setelah QA, rencanakan fitur lanjutan seperti edit/hapus kelas, kapasitas, dan kenaikan kelas massal.


## 2026-11-25 — Fitur edit rombongan belajar

- Menambahkan server action `updateClassGroup` dengan validasi Zod, pemeriksaan permission `classes:update`, verifikasi ID kelas, dan pembatasan agar tahun ajaran asal tidak dapat diganti melalui form edit.
- Perubahan yang dapat dilakukan: nama kelas, tingkat X/XI/XII, jurusan, dan wali kelas.
- Perubahan disimpan melalui Supabase dengan RLS tetap berlaku; konflik nama kelas ditangani sebagai pesan duplikat.
- Aktivitas perubahan dicatat ke activity log dan daftar/detail kelas direvalidasi.
- Menambahkan form edit pada halaman detail `/admin/kelas/[id]`; hanya akun dengan permission `classes:update` yang melihat form.
- Tidak ada migrasi database baru dan tidak ada perubahan data langsung di Supabase. Project production dan project Supabase kedua tidak disentuh oleh pekerjaan kode ini.
- Status verifikasi: perubahan belum dijalankan lokal; CI baru menunggu. Setelah CI hijau, uji edit nama/tingkat/jurusan/wali kelas, konflik nama, akun tanpa permission, dan tampilan mobile.


## 2026-11-25 — Kapasitas rombongan belajar dan pengaman penempatan siswa

- Menambahkan migrasi baru `20261124290000_class_capacity_enrollment_guard.sql`; migrasi lama tidak diubah.
- Setiap rombel memiliki kapasitas yang dapat diatur (default 36, rentang 1–60) dan counter penempatan yang dipelihara oleh trigger database.
- Penempatan baru dan perpindahan kelas memesan slot secara atomik melalui conditional UPDATE pada baris rombel. Permintaan bersamaan ke kelas yang sama diserialkan PostgreSQL sehingga kapasitas tidak dapat terlampaui.
- Trigger mengunci dua rombel secara berurutan saat transfer, mengurangi counter kelas asal setelah transfer/penghapusan, dan menolak penurunan kapasitas di bawah jumlah siswa yang sudah ditempatkan.
- Form tambah/edit rombel menerima dan menyimpan kapasitas; daftar kelas dan detail kelas menampilkan jumlah siswa dibanding kapasitas hanya bila akun memiliki permission `students:view`, sedangkan akun tanpa permission hanya melihat batas maksimum. Server action menerjemahkan penolakan kapasitas menjadi pesan yang dapat dipahami.
- Assertion tambahan memastikan counter tidak dapat dipalsukan melalui UPDATE langsung oleh klien.
- Fixture PostgreSQL disposable CI diperluas untuk menguji counter transfer, penolakan penempatan melebihi kapasitas, penolakan pengurangan kapasitas, serta dua penempatan bersamaan yang berebut satu slot.
- Tidak ada SQL yang dijalankan terhadap Supabase production dan tidak ada perubahan pada project Supabase kedua. Migrasi baru belum diterapkan ke database mana pun.
- Status verifikasi: menunggu CI untuk lint, typecheck, unit test, build, migrasi/assertion PostgreSQL, dan uji konkurensi kapasitas. Setelah CI hijau, pengguna pull commit dan uji UI tambah/edit kelas serta penempatan saat kelas penuh.


## 2026-11-25 — CI kapasitas hijau dan kenaikan kelas massal

- Pengguna mengonfirmasi seluruh pemeriksaan lokal untuk perubahan kapasitas rombel lolos.
- Verifikasi GitHub Actions: run #45529710606 pada commit 4b989dcc8f3dd421d481a799605754db8b2c424f dan run #45529628690 pada commit f01c88f45dd569d2e2c96b196daf0528e7a3e63c selesai success. Job check (lint, typecheck, unit test, build) dan database-tests (migrasi, assertion, tes konkurensi aktivasi tahun ajaran dan kapasitas) lulus.
- Menambahkan migrasi 20261124300000_bulk_class_promotion.sql untuk RPC promote_class_students, SECURITY INVOKER, pemeriksaan empat permission, validasi tahun ajaran berurutan, kelas asal X/XI dan target satu tingkat di atas, serta proses batch atomik.
- Kenaikan dilakukan per rombel: seluruh siswa berstatus aktif yang terdaftar di kelas asal dipindahkan ke kelas tujuan tahun ajaran berikutnya. Trigger kapasitas dan riwayat penempatan tetap berjalan; bila kapasitas tidak cukup, seluruh batch rollback.
- UI admin kelas menyediakan form kenaikan per kelas X/XI dan pilihan kelas tujuan pada tahun ajaran berikutnya. Kelas XII tidak dinaikkan otomatis karena harus melalui alur kelulusan terpisah.
- Assertion PostgreSQL ditambah untuk rollback saat kapasitas kurang, keberhasilan seluruh batch, riwayat, dan penolakan duplikasi. Runner memuat migrasi 3000 dan menyiapkan permission penuh pada sesi uji promosi.
- Urutan database: migrasi 20261124290000 harus diterapkan sebelum 20261124300000. Keduanya belum diterapkan ke Supabase production; jangan jalankan SQL production otomatis.
- Tidak ada perubahan atau koneksi pada project Supabase kedua.
- Status verifikasi fitur kenaikan massal: menunggu CI baru dan pengujian UI pengguna.


## 2026-11-25 — CI kenaikan kelas massal hijau

- GitHub Actions run #45533769210 pada commit `e584a3d9fb30e4d7b36b483700fa52648542bc93` selesai dengan conclusion `success`; job `check` dan `database-tests` keduanya lulus.
- Job `check` mencakup lint, typecheck, unit test, dan build. Job `database-tests` berhasil menerapkan migrasi pada PostgreSQL disposable dan menjalankan assertion, termasuk rollback batch saat kapasitas tidak cukup, promosi penuh beserta riwayat, serta penolakan promosi duplikat.
- Ini adalah verifikasi CI pada database disposable, bukan penerapan ke Supabase production. Migrasi `20261124290000_class_capacity_enrollment_guard.sql` dan `20261124300000_bulk_class_promotion.sql` tetap belum diterapkan ke production.
- Project Supabase Website Sekolah production dan project Supabase kedua tidak disentuh.
- Status fitur kenaikan kelas massal: CI hijau; menunggu pull dan uji UI oleh pengguna. Uji harus menggunakan tahun ajaran berikutnya dan kelas target yang kapasitasnya memadai; kelas XII tidak muncul sebagai kelas asal.
- Kandidat pekerjaan lanjutan setelah QA: alur kelulusan siswa kelas XII yang mengubah status siswa menjadi `graduated`, mengisi tanggal kelulusan, dan mempertahankan riwayat status. Aturan tanggal dan cakupan kelulusan perlu dipastikan sebelum implementasi.


## 2026-11-25 — Kelulusan massal siswa kelas XII

- Menambahkan migrasi baru `20261124310000_bulk_student_graduation.sql` dengan RPC `graduate_class_students` berkarakteristik SECURITY INVOKER. Fungsi memeriksa permission `classes:view`, `students:view`, `classes:update`, dan `students:update`; mengunci rombel serta tahun ajaran; hanya menerima kelas XII pada tahun ajaran aktif; lalu mengubah semua siswa aktif yang terdaftar menjadi `graduated` dan mengisi tanggal kelulusan dalam satu transaksi.
- Trigger `record_student_status_change` yang sudah ada mencatat perubahan status secara otomatis. Siswa yang bukan aktif tidak diubah. Pengulangan proses ketika tidak ada siswa aktif ditolak, dan kegagalan constraint membatalkan seluruh batch.
- Menambahkan validasi Zod dan server action yang menerapkan permission, memanggil RPC, mencatat activity log, serta merevalidasi halaman kelas dan siswa.
- Menambahkan bagian UI Kelulusan kelas XII di `/admin/kelas`, dengan daftar rombel XII pada tahun aktif, jumlah siswa aktif berdasarkan penempatan, dan input tanggal kelulusan per rombel. Bagian hanya tampil untuk akun dengan permission yang diperlukan.
- Runner database CI memuat migrasi 3100 dan assertion untuk penolakan permission, penolakan kelas non-XII, rollback penuh saat tanggal tidak valid pada salah satu siswa, kelulusan tiga siswa, penyimpanan tanggal, pencatatan tiga riwayat status, dan penolakan proses ulang.
- Migrasi 3100 belum diterapkan ke Supabase production. Urutan deployment untuk fitur kapasitas, kenaikan, dan kelulusan adalah 2900 → 3000 → 3100 setelah fondasi 2500–2800 yang sudah dikonfirmasi pengguna diterapkan. Project Supabase kedua tidak disentuh.
- Status verifikasi: menunggu GitHub Actions dan uji UI pengguna. Tidak ada klaim pengujian lokal.


### Catatan CI kelulusan — perbaikan fixture
- Run #45541329118: job `check` sukses, tetapi `database-tests` gagal saat menyiapkan fixture siswa karena test session tidak menyertakan permission `students:create`. Ini adalah kekurangan permission pada fixture CI, bukan hasil kegagalan RPC kelulusan.
- Memperbarui permission fixture untuk menyertakan `students:create` sebelum membuat tiga data calon lulusan. Commit perbaikan memicu CI ulang; status akhir belum diklaim sampai run terbaru selesai.

## 2026-11-25 — Perbaikan CI #260: delimiter blok kelulusan

- GitHub Actions run #45541600801 (CI #260) menunjukkan job `check` sukses, tetapi `database-tests` gagal saat parsing `tests/database/run.sql:349` dengan `syntax error at or near "$"`.
- Akar masalah: blok PL/pgSQL pengujian kelulusan massal memakai delimiter `do $` dan penutup `$;`, bukan pasangan dollar-quote `do $$` dan `$$;`. Memperbaiki kedua delimiter tanpa mengubah assertion atau migrasi.
- Job `check` pada run tersebut tetap sukses; database-tests harus dijalankan ulang pada commit perbaikan sebelum fitur dinyatakan lolos CI.
- Perubahan hanya pada runner pengujian dan dokumentasi. Tidak ada migrasi yang diterapkan ke Supabase production; project Supabase kedua tidak disentuh.

## 2026-11-25 — Koreksi delimiter tes kelulusan setelah CI #261

- CI #261 (run `45544507071`) masih gagal pada `tests/database/run.sql:349` dengan `syntax error at or near "$"`. Inspeksi file branch menunjukkan blok PL/pgSQL kelulusan masih menggunakan pembuka `do $` dan penutup `$;`.
- Mengganti delimiter khusus blok kelulusan menjadi pasangan `do $$` dan `$$;`, lalu memverifikasi pembuka dan penutup baru pada konten sebelum commit.
- Job `check` CI #261 sukses; database-tests masih gagal sampai workflow baru menyelesaikan seluruh assertion.
- Tidak ada migrasi yang diterapkan ke Supabase production dan project Supabase kedua tidak disentuh.


## 2026-11-25 — CI #262 kelulusan massal hijau

- GitHub Actions run #262 (`45545066948`) pada commit `c2765514f141cef1853172deaec34398043533f1` selesai dengan conclusion `success`.
- Run ini memvalidasi job pemeriksaan aplikasi dan database-tests; koreksi delimiter PL/pgSQL pada blok uji kelulusan sudah lolos.
- Migrasi `20261124290000_class_capacity_enrollment_guard.sql`, `20261124300000_bulk_class_promotion.sql`, dan `20261124310000_bulk_student_graduation.sql` tetap belum diterapkan ke Supabase production. CI menggunakan PostgreSQL disposable.
- Belum ada klaim pengujian UI/browser lokal. Setelah pull, pengguna tetap perlu menguji form kelulusan kelas XII, tanggal, hasil status, dan riwayat sebelum deployment database.
- Project Supabase Website Sekolah production maupun project Supabase kedua tidak disentuh.


## 2026-11-25 — Pengamanan privasi dan penempatan siswa individual

- Audit halaman `/admin/kelas` menemukan query data induk siswa dan roster penempatan dijalankan tanpa memeriksa `students:view`, sementara tabel roster juga dirender untuk semua akun dengan `classes:view`. Memperbaiki agar query siswa/roster hanya dijalankan dan ditampilkan bila akun memiliki `students:view`.
- Form penempatan individual sekarang hanya tersedia dalam area yang dilindungi `students:view`; server action juga memeriksa `classes:view`, `classes:update`, `students:view`, dan `students:update` sehingga tidak bergantung pada visibilitas UI.
- Server action memverifikasi bahwa kelas tujuan berada pada tahun ajaran aktif, menolak pemilihan kelas yang sama dengan penempatan saat ini, serta menampilkan pesan sukses/error khusus penempatan.
- Perubahan hanya pada halaman admin dan server action serta dokumentasi. Tidak ada perubahan migrasi atau data Supabase; migrasi 2900–3100 tetap belum diterapkan ke production dan project Supabase kedua tidak disentuh.
- Status verifikasi: menunggu CI; belum ada klaim uji browser/local.


## 2026-11-25 — CI #264 hijau dan keputusan deployment database

- GitHub Actions run #264 (`45546928971`) pada commit `97bc9b619561201d43c59395555da6956056c435` selesai dengan conclusion `success`; job `check` dan `database-tests` keduanya hijau.
- Job `check` meliputi install dependency, lint, typecheck, unit test, dan build. Job `database-tests` berhasil menjalankan migrasi serta assertion PostgreSQL disposable, termasuk tes konkurensi kapasitas kelas.
- Hasil CI memverifikasi kode dan migrasi dalam lingkungan tes terisolasi; bukan penerapan atau verifikasi langsung pada Supabase production.
- Audit ulang status deployment: migrasi `20261124290000_class_capacity_enrollment_guard.sql`, `20261124300000_bulk_class_promotion.sql`, dan `20261124310000_bulk_student_graduation.sql` masih pending di production. Fondasi 2500–2800 sebelumnya telah dikonfirmasi pengguna diterapkan.
- Tidak menerapkan migrasi production pada sesi ini. Sebelum deployment, pengguna perlu menyelesaikan smoke test UI (kapasitas, penempatan dengan/tanpa `students:view`, kenaikan massal, dan kelulusan kelas XII), memastikan backup production tersedia, lalu memeriksa `supabase migration list --remote` pada project Website Sekolah yang benar. Jangan menyentuh project Supabase kedua.
- Jika riwayat remote menunjukkan hanya migrasi 2900–3100 yang tertunda dan backup sudah dipastikan, jalankan penerapan berurutan 2900 → 3000 → 3100, lalu verifikasi ulang daftar migrasi remote dan alur aplikasi. Hentikan bila ada versi tak dikenal atau ketidaksesuaian riwayat.
- Belum ada pengujian browser/local yang diklaim dan tidak ada SQL yang dijalankan terhadap Supabase production.


## 2026-11-25 — Pengamanan perubahan status melalui form data induk

- Audit alur CRUD siswa menemukan form umum tambah/edit mengizinkan pemilihan status `active`, `graduated`, `transferred`, atau `withdrawn` dan pengisian tanggal kelulusan secara langsung.
- Ini berpotensi melewati aturan proses akademik khusus, misalnya kelulusan massal yang hanya boleh dilakukan untuk rombel XII pada tahun ajaran aktif, serta membuat status/tanggal kelulusan tidak sinkron dengan riwayat.
- Form umum sekarang hanya mengelola data induk. Siswa baru selalu dibuat dengan status `active` dan `graduation_date = null`; saat edit, server action tidak mengirim kolom status/tanggal kelulusan sehingga nilai lifecycle yang sudah ada tetap dipertahankan.
- Menghapus field status dan tanggal kelulusan dari schema/form generik. UI memberi keterangan bahwa perubahan status harus melalui proses akademik khusus. Detail siswa tetap menampilkan status dan tanggal kelulusan.
- Perubahan ini tidak mengubah migrasi atau database production. Proses khusus untuk status `transferred` dan `withdrawn` masih perlu dirancang terpisah; fitur kelulusan XII tetap memakai RPC khusus.
- Status verifikasi: menunggu CI dan uji pengguna. Tidak ada pengujian lokal yang diklaim; tidak ada project Supabase yang disentuh.

## 2026-11-25 — Perbaikan CI #266: test schema lifecycle siswa

- GitHub Actions run #45548734154 (CI #266) gagal hanya pada job `check`, langkah `pnpm test`; job `database-tests` berhasil.
- Log menunjukkan satu unit test lama di `tests/unit/student-schema.test.ts` masih mengharapkan schema form data induk menolak tanggal kelulusan sebelum tanggal lahir.
- Ekspektasi tersebut sudah tidak sesuai dengan desain terbaru: `status` dan `graduation_date` sengaja dikeluarkan dari schema umum agar perubahan lifecycle hanya melalui alur akademik khusus. Zod mengabaikan properti asing secara default.
- Memperbarui unit test agar memverifikasi bahwa payload legacy yang memuat status/tanggal kelulusan tidak menyebabkan schema umum gagal dan kedua properti tersebut tidak masuk ke hasil parse.
- Tidak mengembalikan field lifecycle ke form umum, tidak mengubah migrasi/database, dan tidak menyentuh Supabase production maupun project kedua.
- Status verifikasi: perubahan test dan dokumentasi didorong ke branch `main`; menunggu CI baru. Jangan menyatakan CI hijau sebelum run baru selesai.

## 2026-11-25 — Pengamanan lifecycle siswa pada batas privilege database

- Audit setelah CI #267 hijau menemukan bahwa migrasi fondasi masih memberikan privilege tabel-level `INSERT` dan `UPDATE` kepada role `authenticated`. Menghapus field status dari form/server action belum cukup: klien Supabase langsung masih dapat mencoba mengirim `status` atau `graduation_date`.
- Menambahkan migrasi baru `20261124320000_student_lifecycle_column_guards.sql`: mencabut privilege tabel-level INSERT/UPDATE, lalu memberi privilege kolom hanya untuk data induk; kolom `status`, `graduation_date`, `created_by`, dan `updated_by` tidak dapat ditulis langsung oleh role authenticated.
- Trigger audit baru menetapkan `created_by` / `updated_by` dari `auth.uid()`. Form/server action tidak lagi mengirim field audit maupun lifecycle; status awal menggunakan default database `active`.
- RPC kelulusan kelas XII diubah menjadi SECURITY DEFINER dengan `search_path = ''`, tetap memeriksa empat permission dan aturan kelas XII/tahun ajaran aktif sebelum mengubah status/tanggal. Ini diperlukan karena SECURITY INVOKER tidak dapat melewati pembatasan kolom baru. Eksekusi hanya diberikan kepada authenticated.
- Runner PostgreSQL disposable menambahkan migrasi 3200 dan assertion bahwa insert/update lifecycle langsung ditolak, insert siswa tetap default aktif, metadata actor dipercaya dari JWT, dan trigger riwayat tetap berjalan; skenario kelulusan tetap menguji RPC khusus.
- Memperbarui keterangan halaman edit agar sesuai dengan alur lifecycle khusus.
- Tidak ada migrasi yang diterapkan ke Supabase production dan project Supabase kedua tidak disentuh. Urutan deployment kini 2900 → 3000 → 3100 → 3200 setelah fondasi 2500–2800.
- Status verifikasi: menunggu CI. SECURITY DEFINER RPC dan perubahan privilege harus lulus seluruh database-tests sebelum dianggap siap.


## 2026-11-25 — Perbaikan CI #268: privilege kolom ID siswa

- GitHub Actions run #268 (`45555596174`) pada commit `05c45e20a647279c2175ba82d57f0b8b2156a89f` gagal hanya pada job `database-tests`; job `check` sukses.
- Log PostgreSQL menunjukkan fixture uji langkah 5 gagal saat melakukan INSERT siswa dengan ID eksplisit: privilege INSERT kolom `id` belum diberikan setelah privilege tabel-level dicabut.
- Memperbaiki migrasi `20261124320000_student_lifecycle_column_guards.sql` dengan memberikan privilege INSERT kolom `id` kepada role authenticated. Kolom lifecycle (`status`, `graduation_date`) dan audit (`created_by`, `updated_by`) tetap tidak dapat ditulis langsung; privilege UPDATE untuk `id` juga tetap tidak diberikan.
- Perbaikan mempertahankan pembatasan lifecycle di database dan mendukung fixture serta klien yang menentukan UUID saat INSERT. Tidak mengubah RPC kelulusan atau kebijakan RLS.
- Belum ada klaim CI ulang berhasil sampai workflow pada commit perbaikan selesai. Migrasi 3200 tetap belum diterapkan ke Supabase production; project Supabase kedua tidak disentuh.


## 2026-11-25 — Mutasi siswa: pindah dan mengundurkan diri

- Pengguna mengonfirmasi aturan domain: ketika siswa pindah atau mengundurkan diri, penempatan kelas pada tahun ajaran aktif harus ditutup otomatis, kapasitas kelas dibebaskan, dan riwayat penempatan lama tetap disimpan.
- Baseline GitHub Actions CI #269 pada commit `79c27dcdac1526f0fa9b35f98c0dab2cbd11063c` dikonfirmasi hijau oleh pengguna.
- Menambahkan migrasi baru `20261124330000_student_transfer_withdrawal.sql`: kolom `ended_at` dan `ended_by` pada enrollment; pembatasan privilege agar klien authenticated tidak dapat menutup atau mengubah metadata penutupan secara langsung; trigger counter membebaskan slot saat penempatan ditutup; RPC `transition_student_status` memeriksa permission dan mengubah status serta menutup enrollment tahun ajaran aktif dalam satu transaksi.
- Enrollment dan `student_class_history` tidak dihapus. Baris penempatan ditandai berakhir sehingga histori tetap dapat ditelusuri. Penutupan hanya menyasar penempatan pada tahun ajaran aktif; penempatan tahun ajaran sebelumnya tidak diubah.
- Menambahkan server action dan kontrol pada detail siswa untuk status `transferred` dan `withdrawn`; perubahan status tetap tidak tersedia pada form data induk.
- Daftar roster kelas dan penempatan tahun ajaran aktif hanya menampilkan enrollment yang belum ditutup. Server action perpindahan kelas tidak lagi mengirim metadata audit yang dilindungi.
- Runner PostgreSQL disposable ditambah assertion privilege, transfer, withdrawal, pengurangan counter kapasitas, dan retensi riwayat penempatan/status.
- Status verifikasi implementasi: menunggu CI. Tes lokal tidak dijalankan oleh asisten. Migrasi 3300 belum diterapkan ke Supabase production; project Supabase kedua tidak disentuh. Jangan menjalankan migrasi production tanpa persetujuan eksplisit, backup, dan pemeriksaan urutan.


### Catatan verifikasi awal migrasi mutasi siswa

- CI #271 menunjukkan bahwa penggantian trigger guard awal belum mempertahankan reservasi kapasitas kelas tujuan saat perpindahan kelas biasa. Job aplikasi (lint, typecheck, unit test, build) lolos; database-tests berhenti pada assertion counter perpindahan.
- Memulihkan mekanisme reservasi slot atomik dan penguncian rombel dari migrasi kapasitas 2900 di dalam trigger guard baru, sambil tetap menambahkan validasi penutupan enrollment. Koreksi ini mempertahankan perilaku perpindahan kelas yang sudah ada.
- CI #272 dan #273 gagal pada revisi sebelum koreksi trigger kapasitas; hasil dan perbaikannya dicatat pada bagian verifikasi akhir di bawah.


### Verifikasi akhir mutasi siswa — CI #274 hijau

- GitHub Actions run #274 (`45562790576`) pada commit `896c10f647c44a2dc8cc29628425176c9fa71550` selesai dengan conclusion `success`.
- Job `check`: lint, typecheck, unit test, dan build seluruhnya sukses.
- Job `database-tests`: seluruh migrasi dan assertion PostgreSQL sukses, termasuk tes transfer dan pengunduran diri, privilege penutupan enrollment, pelepasan kapasitas, retensi riwayat, konkurensi aktivasi tahun ajaran, serta konkurensi kapasitas kelas.
- Kegagalan database-tests pada CI #271–#273 menjadi umpan balik iteratif: #271/#272/#273 menangkap bahwa trigger guard mutasi harus tetap mempertahankan reservasi kapasitas saat perpindahan kelas biasa; koreksi di commit `896c10f` mengembalikan mekanisme lock dan reservasi atomik. CI #274 memvalidasi koreksi tersebut.
- Status fitur mutasi siswa: CI hijau. Uji UI/browser oleh pengguna masih diperlukan setelah pull.
- Migrasi `20261124330000_student_transfer_withdrawal.sql` belum diterapkan ke Supabase production. Penerapan production tidak dilakukan oleh asisten; project Supabase kedua tidak disentuh. Ikuti urutan migrasi yang tercatat dan lakukan backup serta verifikasi target sebelum deployment dengan persetujuan eksplisit pengguna.

## 2026-11-25 — Verifikasi browser mutasi siswa: transfer berhasil

- Pengguna mengonfirmasi ada perubahan/migrasi yang sebelumnya belum di-push; setelah melakukan push, pengujian melalui browser diterima sistem.
- Pengguna berhasil mengubah status seorang siswa menjadi `transferred` melalui alur detail siswa. Ini mengonfirmasi jalur UI → server action → RPC `transition_student_status` dapat dijalankan pada environment yang diuji.
- Hasil ini melengkapi CI #274 yang sebelumnya hijau untuk lint, typecheck, unit test, build, dan database-tests termasuk transfer/withdrawal, pelepasan kapasitas, serta retensi riwayat.
- Pengujian browser yang dikonfirmasi secara eksplisit baru mencakup status `transferred`; alur `withdrawn` belum dikonfirmasi oleh pengguna.
- Status penerapan migration: pengguna melaporkan push yang tertinggal telah dilakukan dan alur transfer browser berhasil. Asisten tidak menjalankan atau mengubah database production.
- Project Supabase kedua tidak disentuh.



## 2026-11-25 — Fondasi onboarding akun Portal Siswa

- Keputusan produk: dua jalur berjalan berdampingan, yaitu undangan yang dibuat admin untuk satu data siswa dan pendaftaran mandiri yang wajib diverifikasi admin.
- Menambahkan migrasi `20261124340000_student_portal_account_onboarding.sql`: relasi satu-ke-satu akun Auth ↔ data siswa, antrean pendaftaran mandiri, undangan sekali pakai dengan token acak 256-bit yang disimpan sebagai hash SHA-256, role terbatas `siswa`, serta permission `student_portal:view`.
- Pembuatan undangan mensyaratkan `students:view` dan `students:update`, hanya untuk siswa aktif tanpa akun portal, dan token berlaku tujuh hari. Token mentah hanya dikembalikan saat RPC membuat undangan; database hanya menyimpan hash.
- Klaim undangan menghubungkan akun Auth yang sudah dibuat, mengaktifkan profil, dan memberikan role siswa secara atomik. Pendaftaran mandiri tetap nonaktif tanpa role sampai admin menyetujui; persetujuan mencocokkan NIS, nama, tanggal lahir, dan status siswa aktif secara persis.
- Fungsi profil Portal Siswa hanya mengembalikan nama, NIS/NISN, status, tahun masuk, jurusan, kelas, dan tahun ajaran; tidak membuka alamat, tanggal lahir, telepon wali, atau catatan internal. Tidak ada policy SELECT umum untuk tabel students bagi role siswa.
- Pengujian PostgreSQL disposable ditambah untuk klaim undangan, aktivasi tertunda pendaftaran mandiri, pencocokan data saat approval, role terbatas, larangan direct write, dan pembatasan kolom profil.
- Tahap ini baru fondasi database/RPC. UI pendaftaran, halaman antrean admin, undangan dari detail siswa, login routing khusus siswa, dan dashboard Portal Siswa belum dibuat.
- Migrasi baru belum diterapkan oleh asisten ke Supabase production. Jangan jalankan migration push sebelum backup, pemeriksaan urutan remote, dan persetujuan eksplisit. Project Supabase kedua tidak disentuh.
- Verifikasi CI untuk commit ini menunggu hasil GitHub Actions; belum ada klaim tes lokal.


### Catatan CI #277 — penyesuaian skema fixture dan assertion onboarding

- Database-tests CI #277 menemukan kolom `departments.name` tidak ada pada fixture minimal; skema production memang memiliki kolom tersebut. Fixture diperbarui agar fungsi profil dapat dikompilasi.
- Memisahkan assertion administratif dari role `authenticated`; tes kini tetap memanggil RPC pada role yang sesuai, tetapi membaca tabel internal untuk assertion setelah reset role database.
- Menghapus undangan lama yang belum diklaim sebelum menerbitkan token baru untuk siswa yang sama, sehingga indeks unik undangan aktif tidak menghalangi penerbitan ulang.
- CI #277 database-tests gagal pada tahap pembuatan fungsi profil; tidak ada klaim kelulusan CI. Koreksi dikirim sebagai commit baru dan menunggu run berikutnya.


## 2026-11-25 — Alur autentikasi Portal Siswa

- Menambahkan validasi pendaftaran Portal Siswa: email, password minimal delapan karakter, nama, serta NIS/tanggal lahir untuk jalur mandiri atau token 64 karakter untuk jalur undangan.
- Server action menggunakan Supabase Auth sign-up. Metadata onboarding diproses setelah sesi tersedia; bila konfirmasi email diaktifkan, pemrosesan ditunda sampai login pertama setelah verifikasi email.
- Login memproses klaim undangan atau pengajuan mandiri yang tertunda, lalu mengarahkan role `siswa` ke `/portal`; akun tanpa role tetap ditolak dan di-sign-out.
- Pemisahan guard server: `requireAdmin` tidak menerima role siswa, sedangkan `requireStudent` hanya menerima role siswa.
- UI halaman pendaftaran, antrean verifikasi admin, undangan detail siswa, dan dashboard Portal Siswa akan ditambahkan pada commit lanjutan. CI untuk perubahan autentikasi ini menunggu workflow baru.
- Migrasi 3400 belum diterapkan ke Supabase production; project Supabase kedua tidak disentuh.


## 2026-11-25 — UI onboarding dan dashboard awal Portal Siswa

- Menambahkan halaman `/portal/daftar` dengan dua jalur: pendaftaran memakai kode undangan admin atau pendaftaran mandiri memakai nama, NIS, tanggal lahir, email, dan password.
- Menambahkan halaman `/portal/menunggu` untuk status pengajuan mandiri yang belum disetujui.
- Menambahkan dashboard awal `/portal` melalui RPC profil terbatas; role siswa tidak membaca langsung tabel privat `students`.
- Menambahkan halaman admin `/admin/akses-siswa` untuk meninjau, menyetujui, atau menolak pengajuan. Approval mensyaratkan NIS, nama, tanggal lahir, dan status siswa aktif cocok persis.
- Detail siswa menyediakan pembuatan token undangan sekali pakai; token hanya ditampilkan kepada admin saat dibuat dan harus dibagikan secara pribadi.
- Jalur undangan adalah undangan admin, bukan pembuatan password/Auth user secara langsung. Siswa menetapkan password sendiri. Pembuatan Auth user langsung oleh admin memerlukan Auth Admin API secret terpisah yang belum dikonfigurasi dan tidak ditambahkan.
- UI dan auth flow menunggu CI baru serta uji browser pengguna. Migrasi 3400 belum diterapkan ke Supabase production; project Supabase kedua tidak disentuh.


### Catatan validasi UI Portal Siswa

- Menambahkan unit test schema pendaftaran untuk kedua jalur (token undangan dan mandiri), format token, tanggal kalender, email, serta panjang password.
- Memperbaiki pola validasi tanggal agar memeriksa digit tahun/bulan/hari dengan benar.
- Perubahan UI Portal Siswa di commit sebelumnya menunggu hasil CI; verifikasi browser belum dilakukan.


### Koreksi pola tanggal pada schema pendaftaran

- Review kode setelah penambahan unit test menemukan pola tanggal tersimpan dengan escape ganda sehingga regex tidak mengenali digit tanggal.
- Mengoreksi pola menjadi digit regex standar dan mempertahankan validasi kalender ISO.
- Unit test baru akan memverifikasi koreksi ini pada CI berikutnya.


### Catatan CI #280 — tipe activity action

- CI #280 pada commit `4c0544ef`: lint sukses, database-tests sukses, tetapi typecheck gagal karena union `ActivityAction` tidak memiliki nilai `approve` dan `reject`.
- Menggunakan action `verify` yang memang tersedia pada tipe activity log untuk kedua keputusan verifikasi; ringkasan log tetap membedakan persetujuan dan penolakan.
- CI #281/#282 akan memverifikasi koreksi ini beserta validasi tanggal pendaftaran yang diperbaiki.


## Verifikasi akhir onboarding Portal Siswa — CI #283 hijau

- GitHub Actions run #283 (`45566247613`) pada commit `93402b9aa5c0762ec825dc6d7def7cfc7f3285c4` selesai dengan conclusion `success`.
- Job `check`: lint, typecheck, unit test (termasuk schema pendaftaran Portal Siswa), dan build seluruhnya sukses.
- Job `database-tests`: migrasi 2500–3400 serta seluruh assertion onboarding lulus; tes konkurensi aktivasi tahun ajaran dan kapasitas kelas juga sukses.
- Perbaikan yang ditangkap CI selama iterasi: fixture jurusan harus menyertakan `departments.name`; delimiter PL/pgSQL dan assertion role database disesuaikan; activity log menggunakan enum `verify`; regex tanggal pendaftaran diperbaiki.
- Fitur onboarding dan dashboard awal sudah tersedia di branch `main`; belum ada uji browser yang dikonfirmasi untuk alur Portal Siswa.
- Migrasi `20261124340000_student_portal_account_onboarding.sql` belum diterapkan oleh asisten ke Supabase production. Lakukan pemeriksaan migration list remote, backup, dan persetujuan sebelum deployment. Project Supabase kedua tidak disentuh.
- Uji browser berikutnya: buat undangan dari detail siswa aktif, daftar menggunakan token, login ke `/portal`; lalu uji pendaftaran mandiri, pastikan akun tetap tertahan, setujui di `/admin/akses-siswa`, dan login kembali. Uji juga token kedaluwarsa/salah, data identitas tidak cocok, serta akun siswa yang sudah terhubung.

## 2026-11-25 — Hardening status akun Portal Siswa (migrasi 3500)

- Review sebelum deployment menemukan bahwa RPC klaim undangan dan approval pendaftaran belum secara eksplisit memverifikasi status akun `public.users` saat proses aktivasi.
- Menambahkan migrasi baru `20261124350000_student_portal_onboarding_account_state_guard.sql`; migrasi 3400 tidak diubah agar tetap immutable.
- `claim_student_portal_invitation` kini mengunci row akun dan hanya menerima akun yang masih `is_active = false` serta `deleted_at IS NULL`. Pemeriksaan dilakukan sebelum token dikonsumsi atau relasi akun dibuat.
- `approve_student_portal_registration` menerapkan pemeriksaan yang sama setelah mengunci request dan row akun, sebelum penautan siswa.
- Menambahkan assertion database untuk menolak klaim undangan dari akun aktif dan menolak approval jika akun menjadi aktif setelah pendaftaran. Pengujian memastikan token tidak dikonsumsi, relasi tidak dibuat, dan request tetap pending.
- `tests/database/run.sql` menerapkan migrasi 3500 setelah 3400 dan menjalankan skenario regresi tambahan.
- Perubahan disiapkan pada branch `main`; CI wajib hijau sebelum deployment. Belum ada migrasi yang diterapkan ke Supabase production.
- Backup gratis dibuat pengguna pada 2026-11-25: `web-sekolah-20261125-before-student-portal.dump`, ukuran 550 KB, TOC 789 entri, SHA-256 `c146afa3c7e4a46f154dae19d98ae3a7160b5606b5d2982fefccf15ff170d20b`. Arsip berhasil dibaca `pg_restore --list`; full restore belum diuji. Pastikan permission file `600` sebelum deployment.
- Target deployment tetap hanya Supabase Website Sekolah `nofznzznzjsvnkrmzpwx`. Jangan menyentuh project Supabase kedua.

### Hasil CI #286 — hardening Portal Siswa

- GitHub Actions run #286 (`45569059580`) pada commit `30f818ff0a46f2667244cf54eede4dca397c96e7` selesai dengan conclusion `success`.
- Job `check`: lint, typecheck, unit test, dan build seluruhnya sukses.
- Job `database-tests`: migrasi 2500–3500, assertion onboarding, penolakan akun Auth yang sudah aktif, serta tes konkurensi aktivasi tahun ajaran dan kapasitas kelas seluruhnya sukses.
- Hasil ini hanya memverifikasi CI pada database fixture terisolasi. Migrasi 3400 dan 3500 belum diterapkan ke Supabase production; jangan jalankan `db push` sebelum migration list remote, pemeriksaan backup/permission, dan persetujuan deployment.


## 2026-11-25 — Pemulihan migrasi hardening Portal Siswa

- Pemeriksaan setelah pengguna menjalankan `git pull origin main` menemukan commit dokumentasi `9435460c9c91ae08104c6a96a25f36855240ae23` secara tidak sengaja menghapus file migrasi `20261124350000_student_portal_onboarding_account_state_guard.sql` dan 81 baris assertion hardening dari `tests/database/run.sql`.
- Memulihkan migrasi 3500 dan runner database lengkap dari commit tervalidasi sebelumnya `30f818ff0a46f2667244cf54eede4dca397c96e7`; migrasi 3400 tetap tidak diubah.
- CI #286 memang hijau pada commit sebelum penghapusan, tetapi tidak memvalidasi keadaan branch setelah penghapusan. CI wajib dijalankan ulang pada commit pemulihan sebelum deployment.
- Pemeriksaan Supabase production menunjukkan migrasi 3400 belum diterapkan; 3500 tidak tercantum di remote karena belum ada di repository lokal/branch saat pemeriksaan. Backup pengguna berukuran 562.928 byte dengan permission `600`.
- Tidak ada `db push`, perubahan database production, atau perubahan pada project Supabase kedua. Deployment tetap menunggu CI baru dan persetujuan eksplisit pengguna.


## 2026-11-25 — Mempermudah akses publik pendaftaran Portal Siswa

- Audit repository memastikan halaman publik `/portal/daftar` dan formulir pendaftaran dua jalur (kode undangan atau mandiri) sebenarnya sudah tersedia; tautan pendaftaran juga sudah ada di formulir login.
- Temuan UX: halaman pendaftaran belum cukup terlihat dari website publik, sehingga pengunjung dapat mengira formulir belum tersedia.
- Menambahkan tautan **Portal Siswa** pada header desktop dan CTA **Daftar Portal Siswa** pada hero beranda agar siswa/orang tua dapat menemukan formulir tanpa harus membuka halaman login terlebih dahulu.
- Route pendaftaran tetap menggunakan halaman yang sama; tidak membuat formulir atau endpoint duplikat. Jalur mandiri tetap memerlukan persetujuan admin sebelum akun diaktifkan.
- Perubahan ini hanya pada navigasi/penemuan halaman publik. Tidak mengubah skema database, migrasi, atau data production.
- CI untuk commit navigasi ini menunggu hasil GitHub Actions; browser QA publik masih perlu dilakukan setelah deployment aplikasi.


## 2026-11-25 — Perbaikan pendaftaran Portal Siswa dan persetujuan daftar mandiri

- Audit alur browser menunjukkan pesan `Pendaftaran akun gagal. Periksa email dan password...` berasal dari kegagalan `supabase.auth.signUp()`, sebelum RPC pencocokan NIS/nama/tanggal lahir dijalankan. Jadi pesan tersebut tidak membuktikan bahwa data siswa di database tidak cocok.
- Mengganti pesan generik untuk kegagalan Auth dengan penjelasan berdasarkan kode error yang aman ditampilkan (email sudah terdaftar, format email, password lemah, pembatasan percobaan, signup dinonaktifkan, dan kegagalan pembuatan profil database). Log server hanya mencatat kode/status, bukan email atau password.
- Menambahkan persetujuan eksplisit pada jalur daftar mandiri. Field NIS dan tanggal lahir terkunci sampai checkbox dicentang; validasi server juga menolak permohonan daftar mandiri tanpa nilai persetujuan, sehingga tidak hanya mengandalkan kontrol browser.
- Jalur kode undangan tetap dapat digunakan tanpa checkbox daftar mandiri.
- Memperbarui unit test schema untuk memastikan persetujuan wajib pada daftar mandiri dan tidak diwajibkan untuk jalur undangan.
- Tidak mengubah migrasi atau database production. Belum ada klaim CI/lint/typecheck sampai workflow commit ini selesai.


## 2026-11-25 — Perbaikan regresi unit test pendaftaran Portal Siswa

- CI #290 (`45607411790`) gagal hanya pada satu unit test: `studentPortalSignupSchema` menolak tanggal lahir valid `2010-01-15`.
- Akar masalah: regex validasi tanggal di `src/features/auth/schema.ts` memiliki escaping berlebih (`\\d` pada source), sehingga mencari karakter literal backslash dan huruf d, bukan digit tanggal.
- Memperbaiki regex menjadi digit matcher TypeScript yang benar (`\d`) dan mempertahankan pemeriksaan tanggal kalender agar tanggal seperti 30 Februari tetap ditolak.
- Database tests pada CI #290 sukses; lint dan typecheck juga sukses. Unit test dan build harus dijalankan ulang pada commit perbaikan ini.
- Tidak ada perubahan migrasi atau database production.


## 2026-11-25 — Perbaikan konfirmasi email dan antrean verifikasi Portal Siswa

- Audit laporan redirect menemukan aksi `signUp()` belum mengirim `emailRedirectTo`, sehingga Supabase memakai Site URL proyek (yang saat ini mengarah ke `localhost:3000`). Pendaftaran kini mengarahkan email konfirmasi ke origin website yang sedang diakses dan endpoint aplikasi `/auth/callback`.
- Menambahkan callback server `src/app/auth/callback/route.ts` untuk menukar authorization code menjadi sesi, memproses metadata pendaftaran setelah email terkonfirmasi, menyimpan permohonan melalui RPC `submit_student_portal_registration`, lalu mengeluarkan akun dan mengarahkan pendaftar ke halaman menunggu verifikasi. Jalur undangan juga diklaim setelah konfirmasi.
- Mempertahankan fallback pada proses login untuk akun lama yang metadata pendaftarannya belum sempat diproses.
- Temuan navigasi admin: halaman `/admin/akses-siswa` dan action persetujuan sebenarnya sudah ada, tetapi route tersebut tidak dimasukkan ke daftar route aktif dan tidak memiliki item navigasi. Menambahkan menu **Verifikasi Portal Siswa** dengan permission `students:view`, sehingga antrean pendaftaran dapat ditemukan admin.
- Antrean ini memang terpisah dari `/admin/siswa`: data induk siswa tidak dibuat ulang. Admin memverifikasi dan menautkan akun pendaftar ke siswa aktif yang sudah ada.
- Tidak mengubah migrasi, skema, atau database production. Konfigurasi Supabase Auth URL Configuration tetap harus mengizinkan domain production dengan path callback `/auth/callback`; Site URL sebaiknya disetel ke domain production agar tautan fallback tidak memakai localhost.
- CI #291 untuk perbaikan regex sebelumnya selesai dengan status sukses. Status CI perubahan callback dan navigasi ini menunggu workflow commit terbaru.


## 2026-11-25 — Visibilitas Portal Siswa pada navigasi publik

- Menambahkan Portal Siswa ke daftar navigasi publik di dekat Beranda agar tampil pada menu desktop, dropdown, dan menu mobile.
- Menonjolkan tautan Portal Siswa dengan warna amber pada menu desktop dan mobile; tautan penting di footer juga ditambahkan.
- Menghapus tombol Portal Siswa terpisah pada header agar tidak ada duplikasi tautan.
- Tidak mengubah migrasi atau database production. CI untuk perubahan ini menunggu workflow commit terbaru.


## 2026-11-25 — Pengiriman ulang email konfirmasi Portal Siswa

- Menambahkan aksi server untuk meminta ulang email konfirmasi melalui Supabase Auth resend dengan tipe signup. URL callback memakai host website yang sedang diakses agar tautan kembali ke domain website, bukan localhost.
- Menambahkan formulir Email konfirmasi belum masuk pada halaman pendaftaran. Pendaftar dapat meminta tautan baru tanpa mencoba membuat akun ulang; UI menampilkan pesan untuk pembatasan laju dan akun yang sudah terkonfirmasi.
- Pengiriman ulang tidak membuat akun baru. Fitur ini hanya ditujukan bagi akun yang masih menunggu konfirmasi; akun yang sudah terkonfirmasi harus langsung masuk.
- Tidak mengubah migrasi atau database production. CI untuk commit sebelumnya #292 dikonfirmasi hijau semua; CI untuk perubahan ini menunggu workflow terbaru. Pengujian email nyata tetap diperlukan.


## 2026-11-25 — Perapian navigasi Portal Siswa dan formulir kirim ulang

- Memastikan Portal Siswa tampil sebagai item tersendiri di daftar menu publik desktop dan mobile dengan warna amber yang kontras.
- Menambahkan tautan Portal Siswa ke footer dan menghindari tombol duplikat pada header.
- Menambahkan UI permintaan ulang email konfirmasi pada halaman pendaftaran agar pengguna tidak mencoba signup berulang.
- Tidak ada perubahan database atau migrasi. CI terbaru perlu diverifikasi sebelum menyatakan pemeriksaan lulus.


### Koreksi markup formulir kirim ulang

- Mengganti pemisah baris literal yang sempat tersimpan pada JSX dengan newline sebenarnya agar file dapat diparse oleh ESLint/TypeScript.
- Menunggu hasil CI commit koreksi ini; CI sebelumnya mengidentifikasi parsing error pada file formulir, sementara database tests tetap sukses.


## 2026-11-25 — Pemulihan pengajuan setelah konfirmasi email

- Screenshot browser menunjukkan email sudah terkonfirmasi tetapi RPC penyimpanan pengajuan gagal; callback sebelumnya langsung sign-out sehingga metadata pendaftaran tidak bisa dipakai untuk retry dari halaman yang sama.
- Callback kini mempertahankan sesi dan metadata ketika penyimpanan gagal, serta mencatat kode/pesan/detail error database pada log server untuk diagnosis tanpa menampilkan detail sensitif ke publik.
- Menambahkan aksi Lanjutkan pengajuan yang mengulang RPC memakai metadata akun terkonfirmasi, tanpa membuat akun Auth baru. Duplikat hanya dianggap sukses jika antrean pengajuan milik akun benar-benar ditemukan.
- Memperbaiki JSX formulir yang masih menyimpan karakter literal \\n di antara wrapper dan form.
- Tidak mengubah migrasi atau database production. CI untuk commit ini perlu diverifikasi; pengujian browser perlu memastikan pengajuan masuk ke Verifikasi Portal Siswa.


### Koreksi akhir tampilan pemulihan

- Memastikan urutan kondisi pesan pemulihan memakai grouping boolean yang benar untuk kedua parameter error.
- Koreksi literal pemisah baris JSX divalidasi terhadap isi file pada branch sebelum commit.

- Pemeriksaan isi file memastikan karakter backslash-n literal di awal form diganti menjadi baris baru JSX yang sebenarnya.


## 2026-11-25 — Pemulihan pendaftaran tanpa metadata dan salin kode undangan

- Hasil uji pengguna: CI #299 hijau; callback konfirmasi sudah berhasil, tetapi aksi pemulihan menampilkan metadata pendaftaran tidak ditemukan. Ini menunjukkan data identitas pendaftaran tidak tersedia pada user metadata di sesi pemulihan. Penyebab historis persisnya belum dapat dipastikan dari bukti yang tersedia.
- Memperbaiki aksi pemulihan agar tetap dapat mengirim pengajuan ketika metadata tidak tersedia: pendaftar dapat mengisi ulang nama lengkap, NIS, dan tanggal lahir saat masih login dengan akun terkonfirmasi. Validasi dilakukan di server; RPC database tetap menjadi penjaga bahwa akun harus belum aktif dan belum terhubung.
- Jika metadata masih tersedia, data metadata diprioritaskan. Jika RPC mendeteksi duplikat, sistem hanya melanjutkan bila antrean untuk user yang sama benar-benar ditemukan.
- Menambahkan tombol **Salin kode undangan** pada detail siswa admin. Menggunakan Clipboard API pada HTTPS, menyediakan fallback instruksi salin manual, dan mempertahankan kode agar dapat dipilih/disalin dengan tekan lama.
- Pengiriman ulang email tidak mencoba melewati batas Supabase Auth. Rate limit provider tetap dihormati; pengguna diarahkan menunggu jika batas pengiriman tercapai. Pengujian email nyata diperlukan setelah deployment.
- Tidak mengubah migrasi atau database production. Menunggu CI commit ini.


## 2026-11-25 — Tombol pemulihan langsung terlihat setelah konfirmasi

- Temuan pengguna: pesan callback meminta menekan tombol di bawah, tetapi tombol pemulihan berada setelah formulir pendaftaran dan kirim ulang email yang panjang.
- Route `/portal/daftar?error=lanjutkan` kini mengaktifkan mode pemulihan khusus dan menampilkan formulir pemulihan tepat di bawah pesan konfirmasi, di bagian atas halaman.
- Dalam mode pemulihan, formulir signup baru dan resend email disembunyikan agar pengguna tidak membuat akun baru atau mengirim email lagi secara tidak perlu.
- Pesan `error=konfirmasi` diperjelas agar tidak mengklaim email berhasil dikonfirmasi jika pertukaran kode gagal.
- Tidak ada perubahan database/migrasi. CI dan uji browser setelah deployment masih diperlukan.


- CI #301 menemukan parsing error ESLint: cabang ternary mode pendaftaran menghasilkan dua elemen sibling tanpa fragment. Membungkus formulir signup dan bagian kirim ulang email dalam React Fragment; mode pemulihan tetap satu section. Database tests CI #301 lulus.


## 2026-11-25 — Countdown pengiriman ulang email konfirmasi

- CI #302 pada commit `d7515f94acfdffe5f5de495fb2eb60f0dc0fc189` dikonfirmasi hijau oleh pengguna.
- Menambahkan countdown 60 detik pada tombol kirim ulang email konfirmasi. Setelah signup berhasil mengirim email, timer langsung terlihat; setiap percobaan kirim ulang juga memulai jeda 60 detik berikutnya.
- Tombol dinonaktifkan selama countdown untuk mengurangi klik berulang. Batas ini hanya UX; Supabase tetap menjadi enforcement server-side.
- Menambahkan catatan bahwa layanan email bawaan Supabase memiliki batas 2 email per jam untuk seluruh project (bukan per pengguna). Karena itu countdown 60 detik adalah jeda minimum dan tidak menjamin kuota project sudah tersedia.
- Referensi resmi Supabase: Auth Rate Limits (cooldown signup 60 detik; built-in email provider 2 email/jam), Testing Auth Flows, dan Send Custom SMTP. Tidak ada perubahan SMTP, Auth config, database, atau migrasi.
- Menunggu CI untuk commit countdown ini dan uji browser setelah deployment.


## 2026-11-26 — Audit arsitektur dan pencatatan pekerjaan tertunda

- Audit ulang branch `main`, README, progress, tree repository, riwayat commit, dan workflow terbaru.
- Commit terbaru saat audit: `d5e8401541b2bafcc835e27b23ed06441fc3cbdd`.
- CI #303 sukses pada kedua job: `check` (lint, typecheck, unit test, build) dan `database-tests`.
- Menyelaraskan bagian Status saat ini dengan keadaan repository setelah pengembangan lifecycle siswa dan Portal Siswa.
- Menambahkan `docs/known-issues-and-deferred.md` sebagai daftar terpusat pengujian tertunda, batasan layanan email, verifikasi deployment, dan pekerjaan QA yang belum dikonfirmasi.
- Uji browser pendaftaran Portal Siswa sengaja ditunda oleh pengguna karena pembatasan pengiriman email bawaan Supabase. Countdown 60 detik hanya jeda UX; bukan penambahan kuota email.
- Tidak ada perubahan kode aplikasi, migrasi, konfigurasi runtime, atau database production.
- Rekomendasi fase berikutnya: rancang Modul Absensi Siswa, dimulai dengan aturan pencatatan per hari/rombel, status kehadiran, pencegahan duplikasi, koreksi dengan audit trail, matriks permission, dan kebutuhan rekap. Jangan membuat migrasi sebelum aturan domain disepakati.


## 2026-11-26 — Fondasi undangan akun guru (branch kerja)
- Menambahkan migrasi baru `20261124360000_teacher_account_invitations.sql`: pemetaan privat satu-ke-satu `teacher_user_links`, undangan guru dengan hash token, masa berlaku 24 jam, pencabutan, validasi email terverifikasi dan pencocokan email profil, serta klaim atomik yang mengaktifkan akun dan memberi role `guru`.
- Menambahkan form undangan pada halaman edit profil guru. Admin membuat tautan undangan untuk email yang sudah tercatat pada profil; tautan disalin dan dikirim melalui kanal resmi sekolah (belum mengirim email otomatis).
- Menambahkan halaman aktivasi `/guru/aktivasi`; guru menetapkan password sendiri. Callback Auth mengklaim undangan setelah verifikasi email.
- Login role guru diarahkan ke `/ruang-guru`; guard area admin menolak akun guru murni. Akun dengan role admin yang sah tetap menggunakan area admin.
- `/ruang-guru` saat ini merupakan landing awal, belum memuat roster atau absensi.
- **Belum diuji dan belum diterapkan:** migrasi, flow signup/email/callback, role redirect, dan browser QA. Jangan menjalankan `db push` tanpa persetujuan eksplisit dan pemeriksaan migration list remote.
- Commit dasar branch: `a1043ab4c355e29415c937c8156e5f4bc9f01d76`. Semua file perubahan harus diperiksa CI sebelum merge.


### Catatan perbaikan CI undangan guru
- CI #305: lint lolos; typecheck gagal karena action log memakai nilai `revoke` yang tidak tersedia pada tipe activity action. Database test juga menemukan fixture belum memiliki role `guru`.
- Perbaikan: gunakan action log `update` untuk pencabutan undangan dan pastikan role sistem `guru` tersedia secara idempotent pada migrasi fitur.
- CI #306: lint, typecheck, dan unit test lolos; database test menemukan fixture permission belum mengikuti permission khusus `teacher_accounts:manage`. Perbaikan fixture dan pemberian permission kepada role `admin_sekolah` sudah disiapkan pada commit berikutnya.
- Menambahkan validasi pasangan token/email sebelum signup Auth agar alamat email yang salah tidak membuat akun Auth yatim yang tidak dapat diklaim.
- Status akhir tetap menunggu CI pada commit terbaru; jangan menandai fitur lulus sebelum job database dan build selesai.
- CI #307: typecheck dan unit test lolos; database test menemukan delimiter fungsi validasi token/email terpotong pada migrasi. Fungsi diperbaiki dengan dollar-quote bernama, validasi token heksadesimal tanpa pola ambigu, serta grant execute eksplisit untuk anon/authenticated. Menunggu CI ulang pada commit sesudah perbaikan ini.
- Audit lanjutan menemukan trigger `users_guard` dari onboarding siswa hanya mengizinkan aktivasi mandiri jika ada `student_portal_accounts`. Migrasi guru kini memperluas guard agar akun baru dapat aktif mandiri hanya setelah `teacher_user_links` dibuat melalui klaim undangan terverifikasi. Fixture database kini memasang trigger yang sama dan menguji aktivasi sebelum/sesudah link.
- CI #309: database job berhenti pada bootstrap karena delimiter fungsi trigger fixture memakai `$` tunggal. Fixture diperbaiki memakai delimiter bernama `$stub$`; menunggu CI ulang.
- Penguatan fixture: berikan grant UPDATE pada `public.users` agar skenario pra-klaim benar-benar melewati trigger status (bukan berhenti di privilege tabel), lalu assertion memastikan akun tetap nonaktif saat link belum ada.
- CI #311: guard trigger sudah berjalan, tetapi assertion pasca-penolakan mencoba membaca `public.users` saat masih ber-role authenticated tanpa grant SELECT fixture. Assertion dipindahkan setelah `RESET ROLE`; pengujian tetap menjalankan UPDATE di bawah role authenticated agar trigger yang diuji.
- **CI #312 sukses** pada commit `0da2e49b687fe89a0091a01cad3bb2e2ccc1ffae`: job `check` (lint, typecheck, unit test, build) dan `database-tests` seluruhnya sukses. Cakupan database termasuk penolakan aktivasi sebelum link guru tersedia dan aktivasi setelah klaim undangan.


## 2026-11-26 — Undangan akun guru digabung ke main
- PR #1 `feat(teachers): secure teacher account invitations` berhasil digabung ke `main` melalui squash merge.
- Commit merge: `7ec5cf7589c351f49e4fedddc106c074faf66a02`.
- CI #312 pada commit kode `0da2e49b687fe89a0091a01cad3bb2e2ccc1ffae` sukses; CI #313 pada head PR terakhir `e32d35b858c4a7a6cc37543ba9262fabbc7b3930` juga sukses. Lint, typecheck, unit test, build, database assertions, dan concurrency tests lulus.
- Migrasi `20261124360000_teacher_account_invitations.sql` **belum diterapkan ke Supabase production**. Tidak ada perubahan remote database pada sesi ini.
- Undangan admin saat ini menghasilkan tautan 24 jam untuk disalin dan dikirim manual melalui kanal resmi; belum ada email undangan otomatis.
- Halaman `/ruang-guru` masih landing awal. Belum ada roster kelas atau fitur absensi.
- Tindak lanjut: verifikasi migration list pada project Website Sekolah, pastikan backup, minta persetujuan sebelum deployment, lalu uji signup/verifikasi email pada domain production. Setelah fondasi guru terverifikasi, lanjutkan Modul Absensi Siswa sesuai aturan domain yang telah disepakati.


## 2026-11-26 — Peralihan verifikasi email ke OTP (branch kerja)
- Branch `feat/email-otp-verification` dibuat dari `main`.
- Kode mengalihkan pendaftaran Portal Siswa (undangan dan mandiri) serta aktivasi undangan Guru ke OTP 6 digit melalui Supabase Auth `verifyOtp({ type: "signup" })`.
- Pengiriman ulang kode OTP tersedia pada alur Portal Siswa dan Guru. Callback lama dipertahankan untuk kompatibilitas tautan yang sudah terkirim sebelum perubahan.
- **Konfigurasi eksternal wajib:** template email Signup/Confirmation di Supabase harus menampilkan `{{ .Token }}`; template yang hanya menggunakan `{{ .ConfirmationURL }}` tidak mengirim kode yang dapat dimasukkan di form.
- Konfigurasi dashboard Supabase belum diubah. Belum ada pengujian email nyata/browser production atau verifikasi kuota email provider.
- Tidak ada migrasi, perubahan database, perubahan project Supabase, atau deployment pada sesi ini.

- Pemeriksaan lanjutan setelah commit awal: memperbaiki pembungkusan JSX pada form aktivasi Guru dan mempertahankan tampilan langkah OTP saat validasi server menolak format kode.


- CI run `45833840670` pada commit `62c78826c4c36507490798f20bc9d4e8331b6d3e` sukses penuh: lint, typecheck, unit test, build, database assertions, dan concurrency tests. Ini belum mencakup pengiriman email nyata, browser QA, perubahan template Supabase, atau deployment.


## 2026-11-27 — Perbaikan tahap OTP setelah permintaan kirim ulang
- Audit kode setelah PR #3 digabung menemukan bahwa aksi kirim ulang OTP Portal Siswa hanya mengembalikan pesan/email, tanpa `awaitingOtp`; akibatnya kolom input OTP hanya tampil setelah signup awal berhasil, bukan setelah resend berhasil.
- Perbaikan pada branch `fix/student-otp-resend-flow`: respons resend sukses kini mengaktifkan tahap OTP dan membawa email yang diminta; UI memakai email dari respons resend untuk form verifikasi. Jika resend gagal/rate-limit, tahap OTP tidak diaktifkan oleh aksi resend.
- Terapkan pola state yang sama pada aktivasi Guru agar state verifikasi dan email tetap konsisten.
- Belum ada perubahan database, migrasi, konfigurasi Supabase, atau deployment. Perlu CI dan browser QA setelah PR ditinjau/digabung.


## 2026-11-27 — Diagnosis kegagalan signup setelah peralihan OTP

- Audit kode pada `main` menemukan pesan generik pendaftaran berasal dari fallback `getSignupErrorMessage()` saat Supabase Auth mengembalikan error yang belum dipetakan.
- Peralihan ke OTP membuat keberhasilan signup bergantung pada pengiriman email konfirmasi. Pengguna mengonfirmasi konfigurasi SMTP kustom Supabase telah diselesaikan pada 2026-11-26; pastikan template Confirm signup menggunakan `{{ .Token }}` dan lakukan uji pengiriman terkontrol.
- Memetakan kode Auth `email_address_not_authorized`, `smtp_error`, dan `unexpected_failure` ke pesan yang lebih spesifik agar kendala provider tidak lagi tampil sebagai error duplikasi email yang ambigu.
- **Batas perbaikan:** perubahan kode ini hanya memperjelas pesan error; tidak mengubah konfigurasi SMTP/Supabase. Status keberhasilan signup end-to-end tetap perlu divalidasi melalui uji email nyata.
- Tidak mengubah database, migrasi, konfigurasi Supabase, atau project lain.


## 2026-11-27 — Diagnostik lanjutan signup OTP
- Pengguna melaporkan pesan generik signup tetap muncul setelah pemetaan error pada PR #5.
- Audit menunjukkan fallback masih menyamarkan seluruh kode Auth yang belum dikenal; log signup juga hanya mencatat kode/status tanpa pesan provider.
- Branch `fix/auth-signup-diagnostic-errors` mengubah fallback agar menampilkan kode Auth dan status HTTP (tanpa menampilkan pesan provider mentah kepada pengguna), serta mencatat `error.message` di log server untuk diagnosis.
- Perubahan ini belum membuktikan atau memperbaiki akar kegagalan provider. Setelah deployment, satu percobaan terkontrol diperlukan untuk memperoleh kode diagnostik; jika pesan generik lama tetap tampil persis, periksa deployment Worker atau jalur form/action yang sedang dipakai.
- Tidak ada perubahan database, migrasi, konfigurasi Supabase, atau project lain. CI dan deployment belum diverifikasi.

## 2026-11-27 — Akar kegagalan OTP terkonfirmasi: kredensial SMTP Gmail
- Auth Logs production menunjukkan request `POST /signup` gagal dengan `error_code=unexpected_failure`, HTTP 500, dan respons SMTP Gmail `535 5.7.8 Username and Password not accepted (BadCredentials)`.
- Akar masalah terkonfirmasi berada pada autentikasi SMTP Gmail yang dikonfigurasi di Supabase, bukan pada validasi kode OTP atau komponen input. Supabase tidak dapat mengirim email konfirmasi sehingga signup gagal sebelum aplikasi mengaktifkan state input OTP.
- PR #7 pada branch `fix/gmail-smtp-auth-error-guidance` memetakan pesan Gmail 535 BadCredentials pada signup dan resend menjadi instruksi spesifik untuk admin memperbarui SMTP password menggunakan Google App Password. Pesan mentah provider tetap hanya dicatat di log server.
- Tindakan eksternal wajib: admin membuat Google App Password untuk akun Gmail pengirim (dengan 2-Step Verification aktif), lalu memperbarui password SMTP pada project Supabase Website Sekolah di Authentication → SMTP Settings. Jangan memakai password login Gmail biasa. Pastikan username dan sender email sesuai akun Gmail tersebut.
- Setelah SMTP diperbaiki, lakukan satu uji signup dan satu uji resend terkontrol; pastikan email OTP diterima dan template Confirm signup memakai `{{ .Token }}`. Jangan mengulang percobaan berkali-kali karena batas pengiriman provider.
- Perubahan PR #7 hanya menyentuh pesan diagnostik aplikasi dan dokumentasi. Tidak ada perubahan database, migrasi, secret, konfigurasi Supabase, project lain, atau deployment. CI dan browser QA masih menunggu.


## 2026-11-27 — Penyesuaian panjang OTP Supabase menjadi 8 digit
- Pengguna berhasil menerima email OTP setelah perbaikan SMTP, tetapi menemukan kode yang dikirim Supabase terdiri dari 8 digit sedangkan formulir dan validasi server hanya menerima 6 digit.
- Menyesuaikan input Portal Siswa: petunjuk, label, HTML pattern, dan maxLength menjadi 8 digit; validasi server `verifyStudentPortalOtp` kini menerima tepat 8 angka.
- Menyamakan alur aktivasi akun Guru dengan panjang 8 digit, termasuk input UI, pola HTML, pesan, dan validasi server, agar kedua alur email OTP konsisten dengan konfigurasi Supabase saat ini.
- Perubahan dilakukan pada branch `fix/gmail-smtp-auth-error-guidance` yang menjadi head PR #7. Tidak mengubah konfigurasi Supabase, template email, database, migrasi, atau deployment.
- CI dan pengujian browser/email nyata untuk panjang kode 8 digit masih perlu dijalankan setelah commit ini.
\n\n## 2026-11-27 — Pengikatan undangan Portal Siswa ke email\n- Temuan audit: form data induk siswa tidak memiliki kolom email, sedangkan RPC undangan hanya mengikat token ke `student_id`; klaim undangan sebelumnya tidak membandingkan email Auth dengan email yang dituju. Token dapat diklaim akun dengan email berbeda.\n- Menambahkan field email opsional pada form tambah/edit siswa, validasi server, penyimpanan, dan tampilan detail. Email harus diisi sebelum admin dapat membuat undangan.\n- Menambahkan migrasi `20261127300000_student_portal_invitation_email_binding.sql`: menyimpan `target_email` pada undangan, membuat undangan dari email siswa, dan memvalidasi kecocokan email Auth saat klaim. Undangan lama tanpa `target_email` tidak dapat diklaim; buat ulang setelah email siswa diisi.\n- Form detail siswa menampilkan alamat email target dan instruksi agar pendaftar memakai alamat yang sama.\n- Perubahan berada di branch `fix/student-portal-invitation-email`. Migrasi belum diterapkan ke Supabase; belum ada CI/browser/OTP end-to-end verification. Jangan menyatakan siap produksi sampai CI dan migration tests lulus.\n

## 2026-11-27 — Perbaikan penyimpanan data siswa dan verifikasi pendaftaran mandiri
- Audit PR #8 setelah merge menemukan kode aplikasi menulis `students.email`, tetapi migrasi `20261127300000_student_portal_invitation_email_binding.sql` harus diterapkan secara terpisah ke Supabase production. Jika belum diterapkan, insert/update data siswa gagal karena kolom email belum ada.
- Aksi simpan siswa kini mencatat kode, pesan, detail, dan hint error database pada log server; kode error kolom email yang belum tersedia dipetakan ke pesan yang menyebut nama migrasi yang perlu diterapkan. Email dinormalisasi dengan trim dan lowercase.
- Fungsi persetujuan pendaftaran mandiri diperbarui melalui migrasi `20261127310000_student_portal_registration_identity_normalization.sql`: NIS dibandingkan tanpa whitespace, nama dibandingkan tanpa membedakan kapitalisasi dan dengan spasi berulang dinormalisasi, sedangkan tanggal lahir tetap harus sama persis.
- Database test runner kini menerapkan kedua migrasi terbaru dan menambahkan skenario yang menguji kecocokan NIS/nama walau terdapat spasi dan perbedaan kapitalisasi pada data induk.
- Perubahan berada di branch `fix/student-save-and-registration-approval`; CI, pengujian migrasi, dan verifikasi production belum dilakukan. Migrasi harus diterapkan ke Supabase setelah memeriksa migration list remote dan memastikan urutan migrasi.

- Temuan tambahan dari CI database: migrasi students foundation memakai grant per kolom untuk melindungi status/audit. Karena itu menambahkan `students.email` tanpa grant eksplisit membuat insert/update oleh role `authenticated` ditolak walaupun kolom sudah ada. Migrasi perbaikan kini memberikan `INSERT(email)` dan `UPDATE(email)`; database test menegaskan kedua privilege tersebut tersedia.

- Audit migrasi lanjutan juga menemukan migrasi email PR #8 mengganti RPC klaim undangan dan tanpa sengaja menghilangkan guard akun Auth harus nonaktif/belum dihapus. Migrasi perbaikan terbaru memulihkan guard tersebut sambil mempertahankan pencocokan email undangan; guard yang sama dipertahankan pada RPC persetujuan mandiri.
- Fixture database dirapikan agar perubahan data uji dilakukan sebagai admin dan alamat email undangan sesuai dengan alamat Auth.


## 2026-11-27 — Arsip data siswa dari dashboard admin

- Menambahkan aksi **Arsipkan siswa** pada halaman detail siswa. Aksi memerlukan permission `students:delete` dan konfirmasi teks `HAPUS`; data aktif disembunyikan dari daftar utama.
- Penghapusan dibuat sebagai soft-delete melalui kolom `students.archived_at`, bukan hard-delete, agar riwayat status, penempatan kelas, dan audit akademik tidak rusak atau hilang.
- Dashboard memiliki tampilan **Lihat arsip** dan halaman detail arsip menyediakan aksi pemulihan dengan permission `students:update`.
- RPC database memeriksa permission dan menolak pengarsipan jika siswa masih terhubung ke akun Portal Siswa, memiliki undangan yang belum kedaluwarsa, atau masih mempunyai penempatan kelas aktif. Undangan baru juga ditolak untuk siswa yang sudah diarsipkan.
- Menambahkan database assertions untuk pengarsipan dan pemulihan serta memastikan riwayat status tetap tersimpan.
- Migrasi baru: `20261127320000_student_archive.sql`. Migrasi belum diterapkan ke Supabase production; perlu diperiksa dan diterapkan setelah PR lulus CI.
- Menunggu CI dan uji browser setelah merge/deploy. Tidak ada perubahan pada database production.


## 2026-11-27 — Portal Siswa selesai diuji dan Modul Absensi tahap pertama

- Pengguna mengonfirmasi simulasi pendaftaran Portal Siswa berhasil dan akun dapat login ke portal. Daftar deferred tidak lagi memuat item uji pendaftaran Portal Siswa.
- Keputusan domain absensi disetujui: satu sesi harian per rombel; guru wali kelas pencatat; status hadir/terlambat/sakit/izin/alpa; batas input hari ini hingga 7 hari ke belakang; submit memerlukan seluruh status; koreksi admin wajib alasan; lock/unlock oleh admin; siswa hanya melihat absensi sendiri setelah submit.
- PR #12 dibuat pada branch feat/student-attendance-daily.
- Migrasi 20261127330000_student_daily_attendance.sql menambah sesi, entri, histori koreksi, permission, dan RPC untuk roster, simpan draft, submit, koreksi, lock/unlock, serta pembacaan pribadi siswa.
- Route /ruang-guru menampilkan roster wali kelas dan form draft/submit. Route /admin/absensi menyediakan rekap harian, koreksi, dan lock/unlock. Portal Siswa menampilkan riwayat kehadiran pribadi.
- Database test runner diperbarui untuk menerapkan migrasi dan memeriksa akses tabel serta keberadaan RPC/permission.
- Tidak ada migrasi production yang dijalankan. Browser QA belum dilakukan. Rekap bulanan/persentase dan ekspor masih tahap berikutnya.


## 2026-11-27 — Modul Absensi masuk main dan audit lanjutan

- PR #12 `feat(attendance): implement daily student attendance` merged ke `main` pada merge commit `c7c15aa0bd2aee942a7e30563f10fa53fe27d03b`.
- CI #367 pada commit head PR `0a56f8933d6315d6ddc9bbbe428f49921cbb9fa8` sukses: lint, typecheck, unit test, build, database assertions, serta concurrency tests.
- Audit pasca-merge menemukan ketidaksesuaian UI: RPC membatasi input guru dari hari ini sampai 7 hari sebelumnya, tetapi halaman `/ruang-guru` selalu mengirim tanggal hari ini dan tidak menyediakan date picker.
- Perbaikan pemilihan tanggal sedang dikerjakan pada branch `fix/teacher-attendance-date-range`. Pilihan tanggal divalidasi di server dan batas database tetap menjadi enforcement utama.
- Browser QA absensi dengan akun guru wali kelas, admin, dan siswa masih belum dilakukan. Migrasi absensi belum diterapkan ke Supabase production; tidak ada perubahan production database pada pekerjaan ini.


## 2026-11-28 — PR absensi/arsip merged dan QA admin awal
- PR #13 `fix(attendance): allow teachers to select attendance dates` merged ke `main` melalui `db742ce0f6ba4b3ab546435f0826dfa40cd6c7b3`. Pemilih tanggal guru dan validasi server kini tersedia di main.
- PR #14 `fix(database): make student archive migration safe to resume` merged ke `main` melalui `01d3b0a3171c333a5c97b88cc222c6f9c511a3e5`. Penambahan `students.archived_at` memakai `ADD COLUMN IF NOT EXISTS`, dan database test menguji rerun migrasi.
- Pengguna mengonfirmasi CI seluruhnya hijau sebelum merge.
- Browser QA admin: pengguna mengonfirmasi tab Absensi tampil di dashboard admin dan rekap absensi termuat. Cakupan ini hanya memverifikasi tampilan/rekap harian; koreksi, lock/unlock, input guru, dan riwayat Portal Siswa belum terkonfirmasi.
- Tidak ada migrasi yang diterapkan ke Supabase production. Status migration history dan backup tetap perlu diverifikasi sebelum deployment.


## 2026-11-28 — Rekap bulanan absensi merged dan deployed
- PR #15 dokumentasi QA merged (`f283b144781c777f10a7f98d7da463b3ebe6b7ea`).
- PR #16 rekap bulanan absensi per rombel merged (`fef07c7122728456327fcebe08e76e42c373c26c`). Pengguna mengonfirmasi CI #375 hijau, PR merged, dan migrasi `20261128090000_student_attendance_monthly_summary.sql` sudah diterapkan ke Supabase.
- Rekap bulanan menghitung sesi `submitted`/`locked`, distribusi status, dan persentase `(present + late) / seluruh entri × 100`; draft dikecualikan.
- Pekerjaan berikutnya: ekspor CSV rekap bulanan. Branch `feat/attendance-monthly-csv-export` menambahkan endpoint terproteksi permission `attendance:view_all`, serializer CSV dengan BOM/escaping dan mitigasi formula injection, link unduh pada dashboard, serta unit tests. Menunggu CI dan review.
- Browser QA rekap bulanan/unduh CSV belum dikonfirmasi. Tidak ada perubahan database production untuk ekspor.


## 2026-11-28 — Ekspor CSV absensi bulanan
- PR #17 sudah merged dengan merge commit `081527840df3ac1229af7fdffe1b7d42e031ea5d`; pengguna mengonfirmasi CI hijau.
- Endpoint ekspor mengambil data dari RPC rekap bulanan, menjaga konsistensi dengan dashboard, dan memerlukan `attendance:view_all`.
- Belum ada migrasi database baru. Browser QA unduh dan validasi isi CSV masih tertunda.

## 2026-11-28 — Penguatan permission penempatan siswa individual
- Audit menemukan policy RLS INSERT/UPDATE `student_class_enrollments` hanya mewajibkan permission update, sedangkan server action penempatan individual juga mensyaratkan `classes:view` dan `students:view`. Klien PostgREST berpotensi melewati pemeriksaan view pada server action.
- Branch `fix/student-enrollment-rbac-guards-main` menambahkan migrasi `20261128100000_student_enrollment_permission_guards.sql`: INSERT/UPDATE kini mensyaratkan `classes:view`, `students:view`, `classes:update`, dan `students:update`.
 pada blok test hasil integrasi; diperbaiki pada commit lanjutan dan menunggu CI ulang.
- Tidak ada migrasi production yang dijalankan.

## 2026-11-28 — Penguatan regression test arsip siswa
- Menambahkan skenario database untuk memastikan arsip ditolak jika siswa masih memiliki penempatan kelas aktif, akun Portal Siswa tertaut, atau undangan Portal Siswa yang belum kedaluwarsa.
- Menambahkan skenario lifecycle: tutup penempatan melalui RPC withdrawn, arsipkan siswa, lalu pastikan enrollment, histori kelas, dan pelepasan kapasitas tetap terjaga.
- Pengujian production/browser belum dilakukan. Migrasi 20261127320000_student_archive.sql tidak dijalankan pada Supabase production.

## 2026-11-28 — Regression test kenaikan kelas massal
- Memperluas database assertions untuk menolak kenaikan tanpa `students:update`, target dengan tingkat yang tidak satu tingkat di atas, target pada tahun ajaran yang sama, dan sumber dari tahun ajaran tidak aktif.
- Memastikan percobaan yang ditolak tidak menambah atau mengubah penempatan siswa pada kelas tujuan yang valid maupun target tidak valid.
- Skenario rollback kapasitas tidak cukup dan duplikasi penempatan sudah tercakup pada test sebelumnya. Browser QA dashboard tetap menunggu.
- Tidak ada migrasi baru atau perubahan Supabase production.


## 2026-11-28 — Regression test kelulusan massal kelas XII
- Memperkuat skenario kelulusan massal untuk menolak permission yang tidak lengkap, kelas non-XII, sumber dari tahun ajaran tidak aktif, dan tanggal kelulusan null.
- Memastikan tanggal kelulusan yang melanggar constraint membatalkan seluruh perubahan, termasuk tidak membuat histori status parsial.
- Memastikan kelulusan sukses menyimpan tanggal dan histori untuk seluruh siswa, sedangkan pemanggilan ulang tanpa siswa aktif ditolak tanpa menggandakan histori.
- Browser QA dashboard kelulusan tetap menunggu. Tidak ada migrasi baru atau perubahan Supabase production.


## 2026-11-28 — Regression test guard undangan akun guru
- Menambah uji database untuk undangan yang dicabut, kedaluwarsa, dan telah diklaim agar tidak dapat digunakan ulang.
- Menambah uji bahwa email Auth yang belum diverifikasi dan akun yang sudah memiliki role tidak dapat mengklaim undangan; undangan tetap belum terpakai dan tidak membuat link guru.
- Memastikan profil guru yang sudah tertaut tidak dapat menerima undangan baru.
- Browser QA alur undangan, termasuk token salah dan redirect role, tetap menunggu. Tidak ada migrasi baru atau perubahan Supabase production.

## 2026-11-28 — Regression test guard undangan akun guru merged
- PR #23 `test(auth): cover teacher invitation rejection guards` sudah merged ke `main`; pengguna mengonfirmasi CI hijau.
- Commit head PR: `a65e7107cd73775bdd2267ec3828be29ede67038`.
- Database regression tests mencakup undangan dicabut/kedaluwarsa/sudah diklaim, email Auth belum diverifikasi, akun yang sudah memiliki role, dan profil guru yang sudah tertaut.
- Perbaikan fixture memastikan role uji benar-benar tersimpan sebelum skenario authenticated dijalankan. Tidak ada migrasi baru, perubahan database production, atau deployment.
- Tindak lanjut tersisa: browser QA alur undangan guru (token salah/kedaluwarsa/dicabut/dipakai ulang, email berbeda/belum terverifikasi, akun existing-role, duplikasi link, dan redirect role), serta verifikasi migration `20261124360000_teacher_account_invitations.sql` pada project Supabase Website Sekolah setelah pemeriksaan migration history dan backup.

## 2026-11-28 — Dokumentasi QA lanjutan setelah PR #24
- PR #24 dokumentasi regression test undangan guru sudah merged ke `main`; pengguna mengonfirmasi sukses.
- Merge commit PR #24: `9b880232c038fe96f4141cb5fdcbce9ba6f9e914`.
- Audit ulang migrasi `20261124360000_teacher_account_invitations.sql`: token disimpan sebagai SHA-256, masa berlaku 24 jam, email diverifikasi dan dicocokkan, klaim mengunci baris undangan, dan pemeriksaan akun/role/link dilakukan di database.
- Tidak dilakukan koneksi atau perubahan pada Supabase production. Status penerapan migrasi masih harus diverifikasi setelah persetujuan eksplisit dan pemeriksaan project/migration history.
- Langkah paling dekat: browser QA manual alur undangan guru; setelah itu browser QA absensi yang masih tertunda. Kalender pendidikan pada PR #2 adalah implementasi lama yang tidak boleh digabung tanpa audit kompatibilitas terhadap modul absensi harian yang kini ada di main.


## 2026-11-28 — Browser QA happy-path undangan akun guru
- Pengguna mengonfirmasi simulasi undangan guru berjalan mulus: proses aktivasi/OTP berhasil dan akun dapat masuk ke `/ruang-guru`.
- Ini menutup verifikasi browser untuk alur normal saja. Token salah/kedaluwarsa/dicabut/dipakai ulang, email tidak cocok/belum terverifikasi, akun existing-role, penggunaan tautan duplikat, dan login ulang setelah logout belum dikonfirmasi.
- Migrasi `20261124360000_teacher_account_invitations.sql` pada Supabase production masih belum diverifikasi; tidak ada akses atau perubahan database production pada QA ini.
- Fokus QA berikutnya: modul Absensi (pencatatan guru, koreksi dan lock/unlock admin, riwayat Portal Siswa, rekap bulanan, serta ekspor CSV).

## 2026-11-28 — Temuan QA absensi guru dan perbaikan pemilih tanggal
- Pengguna berhasil masuk ke `/ruang-guru` melalui undangan admin, tetapi roster kosong pada 2026-11-28 dan pemilih tanggal selalu kembali ke tanggal 28 ketika memilih rentang 21–28.
- Audit kode menemukan query roster dibatasi oleh relasi `teacher_user_links` → `teachers` → `class_groups.homeroom_teacher_id`; roster juga hanya mengikutkan siswa aktif dengan enrollment aktif. Login guru yang sukses tidak otomatis berarti guru sudah ditetapkan sebagai wali kelas pada rombel.
- Lokasi pemeriksaan penugasan admin: **Admin → Kelas → pilih rombel → Edit data kelas → Wali kelas**. Pastikan profil guru yang diundang dipilih dan rombel memiliki siswa aktif.
- Branch `fix/teacher-attendance-date-picker` memindahkan filter tanggal ke client component terkontrol yang menavigasi ke query `?date=YYYY-MM-DD`, dan memperjelas empty-state agar admin tahu penugasan apa yang harus diperiksa.
- Belum ada hasil CI atau browser QA ulang. Tidak ada perubahan migrasi, Supabase production, atau deployment.
- Status migration dasar absensi harus diperiksa melalui `supabase migration list --remote`; pengguna sebelumnya mengonfirmasi migration rekap bulanan `20261128090000_student_attendance_monthly_summary.sql` deployed, sehingga catatan lama yang menyebut seluruh migrasi absensi belum diterapkan perlu direkonsiliasi.


## 2026-11-28 — Perbaikan penempatan siswa dan tampilan menu Kelas
- Form penempatan siswa di `/admin/kelas` dipindahkan agar tampil tepat setelah daftar kelas, bukan tersembunyi di bawah proses kenaikan/kelulusan.
- Halaman detail rombel menambahkan form penempatan siswa aktif untuk tahun ajaran aktif. Form hanya ditampilkan kepada akun dengan permission `classes:update`, `students:view`, dan `students:update`.
- Action penempatan menerima `return_to` yang dibatasi ke pola path detail kelas UUID, agar pengguna kembali ke kelas yang sedang dikelola dan menerima status berhasil/gagal di halaman yang sama.
- Literal dua karakter `\\n` yang sebelumnya berada sebelum komponen ringkasan di `src/app/admin/kelas/[id]/page.tsx` dihapus. Menu sidebar `AdminNav` dan konfigurasi label Kelas diperiksa; tidak ditemukan literal newline pada keduanya.
- Belum ada hasil CI atau browser QA untuk perubahan ini. Tidak ada migrasi, akses/perubahan Supabase production, atau deployment.


## 2026-11-28 — PR #28 merged dan browser QA penempatan siswa
- PR #28 sudah merged ke `main` (merge commit `4dea7b4e7f7d2424b3f77c7cbdc24cf384d7ba12`).
- Pengguna mengonfirmasi seluruh browser test PR #28 berhasil: form penempatan siswa aktif tersedia dari daftar Kelas dan detail rombel, serta tampilan karakter literal `\\n` sudah bersih.
- Tidak ada migrasi database, akses/perubahan Supabase production, atau deployment database pada PR #28.
- Tahap berikutnya memperkuat database integration tests untuk seluruh siklus RPC absensi guru/admin: roster, draft parsial, submit lengkap, koreksi dengan audit, lock/unlock, dan larangan perubahan setelah submit/lock.




## 2026-11-28 — Menu Login Guru
- Menambahkan entri **Login Guru** pada navigasi publik desktop dan mobile menuju `/guru/masuk`.
- Menambahkan halaman login guru khusus dengan validasi role server-side; akun tanpa role `guru` langsung di-sign-out dan ditolak.
- Akun guru dengan hak admin diarahkan ke dashboard admin; guru biasa diarahkan ke Ruang Guru.
- Menambahkan pengujian kebijakan role login guru. Verifikasi CI berjalan melalui PR; QA browser tetap perlu dilakukan pada preview deployment.


## 2026-11-28 — Akses silang halaman login
- Menambahkan tautan **Login Guru** langsung pada halaman login umum. Ini penting karena pengguna yang membuka /ruang-guru tanpa sesi akan diarahkan ke /login; jalur guru kini tetap mudah ditemukan tanpa harus kembali ke navigasi publik.
- Halaman login guru tetap menyediakan tautan kembali ke halaman login umum.


## 2026-11-28 — Menjaga filter admin absensi setelah tindakan
- Audit menemukan aksi koreksi dan lock/unlock pada `/admin/absensi` selalu redirect ke URL default, sehingga filter tanggal dan bulan yang sedang dibuka hilang.
- Branch `fix/admin-attendance-preserve-filters` menambahkan hidden filter pada form koreksi/lock/unlock dan helper redirect yang hanya mempertahankan tanggal kalender serta bulan valid.
- Regression test mencakup redirect sukses, redirect error, dan filter tidak valid.
- CI dan browser QA masih menunggu; tidak ada perubahan migrasi atau database production.


## 2026-11-28 — Dashboard admin dan halaman publik Siswa/PPDB
- Audit menemukan `/admin` masih merender placeholder “Statistik belum tersedia”; belum ada query statistik.
- Halaman `/siswa` dan `/ppdb` belum ada meskipun sudah ditautkan pada navigasi publik, footer, dan beranda.
- Branch `fix/admin-dashboard-and-public-student-pages` mengganti placeholder dashboard dengan hitungan data siswa aktif non-arsip, guru/tendik, program keahlian, rombongan belajar, dan pengajuan Portal Siswa pending. Setiap kartu hanya dimuat bila permission akun mengizinkan; error query dibedakan dari nilai nol.
- Menambahkan halaman publik `/siswa` sebagai pusat informasi layanan peserta didik tanpa mengekspos data induk pribadi, serta `/ppdb` dengan status informasi jadwal/persyaratan yang transparan dan tautan pengumuman/kontak.
- Tidak ada migrasi atau perubahan database production. CI dan browser QA menunggu.


## 2026-11-29 — PR #51: dokumen PPDB privat
- PR #50 pelacakan status PPDB telah merged dan CI hijau dikonfirmasi pengguna.
- Branch `feature/ppdb-private-documents` menambahkan alur unggah dokumen oleh petugas berizin `admissions:documents` dari halaman Admin → PPDB.
- Dokumen yang diterima: PDF/JPG/PNG/WEBP maksimal 2 MB; tipe file diperiksa dari signature byte, bukan hanya ekstensi atau MIME browser.
- File disimpan pada bucket privat `admission-docs` dengan path acak per ID pengajuan. Metadata mencatat kategori, MIME, ukuran, pengunggah, dan waktu.
- Petugas berizin dapat melihat dokumen melalui signed URL yang berlaku 60 detik. Tidak ada akses publik dan tidak ada SELECT publik pada metadata.
- Migration dan regression tests ditambahkan ke database-test runner. Migration belum diterapkan ke Supabase production; tetap menunggu rekonsiliasi migration history, backup, dan persetujuan eksplisit.
- Browser QA alur unggah dan buka dokumen masih menunggu preview deployment.



## 2026-11-29 — PR #52: pengelolaan dokumen PPDB
- Menambahkan aksi penghapusan dokumen PPDB khusus petugas yang memiliki permission `admissions:delete`, `admissions:documents`, dan `admissions:view`.
- Penghapusan file privat dilakukan lebih dahulu; metadata hanya dihapus setelah Storage mengonfirmasi penghapusan. Jika penghapusan metadata gagal, kegagalan ditampilkan agar dapat ditindaklanjuti tanpa menyembunyikan kondisi.
- Halaman admin menampilkan kontrol hapus hanya untuk petugas berizin dan membatasi query dokumen pada 200 pengajuan yang sedang ditampilkan.
- Menambahkan validasi UUID dan regression tests. Tidak ada migration baru atau perubahan Supabase production.
- Browser QA hapus dokumen dan verifikasi RLS tetap menunggu CI serta preview.


## 2026-11-29 — PR #56: unggah dokumen mandiri pendaftar PPDB
- Menambahkan unggah dokumen opsional langsung pada formulir publik PPDB dan unggah susulan/perbaikan dari halaman pelacakan setelah nomor pendaftaran + token rahasia berhasil diverifikasi.
- Dokumen tetap berada di bucket privat. RPC database menerbitkan path acak sekali pakai yang kedaluwarsa dalam 15 menit; finalisasi mengikat objek ke pendaftaran setelah metadata Storage diverifikasi. Metadata pendaftar tidak dapat dibaca langsung oleh anon.
- Validasi server memeriksa signature PDF/JPG/PNG/WEBP dan batas 2 MB; batas database membatasi maksimal 12 dokumen per pendaftaran, 3 per jenis, serta 3 otorisasi unggah tertunda.
- Menambahkan pengujian database untuk token salah, finalisasi satu kali, metadata privat, dan permission; unit test skema upload juga ditambahkan.
- Memperbesar dan memperjelas tombol pilih file di formulir pendaftar, halaman pelacakan, serta dashboard admin.
- CI #512 pada commit `951fb802` hijau (check/build dan database-tests). Migration baru hanya berada di branch PR; tidak ada perubahan Supabase production. Setelah merge, rekonsiliasi migration history, pastikan backup, dan minta persetujuan eksplisit sebelum deploy.
- Browser QA alur unggah awal, unggah susulan, signed URL petugas, dan tampilan mobile menunggu preview deployment.


## 2026-12-05 — Audit lengkap ACL objek lama Supabase

- Menyelesaikan pemeriksaan katalog PostgreSQL production secara read-only untuk ACL relation, sequence, routine/function, column-level ACL, schema privileges, default privileges, serta role membership yang relevan.
- Inventaris public: 39 tabel (semua RLS enabled), 5 sequence, 55 routine. Anon memiliki SELECT pada 13 tabel konten publik; tidak ada grant table-level DML anon pada schema public.
- Menemukan anon dan authenticated mendapat SELECT/UPDATE/USAGE pada kelima sequence public; ini menjadi prioritas audit granular.
- Menemukan 10 routine dapat dieksekusi anon: lima endpoint PPDB/undangan yang memang publik, dua helper Storage yang dipakai policy, drift `has_permission(text)`, serta `rls_auto_enable()` dan `set_updated_at()` yang merupakan fungsi event/trigger.
- Dua routine memiliki EXECUTE untuk PUBLIC: `rls_auto_enable()` dan `set_updated_at()`. Sebanyak 12 tabel juga memiliki privilege MAINTAIN untuk authenticated; perlu evaluasi khusus PostgreSQL 17.
- Mencatat column-level ACL pada admission_applications, admissions_settings, student_class_enrollments, students, dan users; perubahan ACL table-level harus mempertahankan desain kolom ini.
- Schema/default ACL bawaan Supabase (auth, storage, realtime, extensions, GraphQL) diinventarisasi tetapi tidak akan diubah lewat hardening aplikasi secara massal.
- Dokumen audit: [docs/supabase-existing-acl-audit.md](docs/supabase-existing-acl-audit.md). Rencana privilege diperbarui dengan temuan terbaru.
- Tidak ada GRANT/REVOKE, DDL, perubahan data, Auth, Storage, konfigurasi, atau deployment production. Tahap berikutnya: siapkan migration A dan B, lalu uji pada database restore lokal dan regression test sebelum meminta persetujuan production.

- Koreksi urutan dokumentasi: audit ACL objek lama adalah langkah 1/prasyarat sebelum migration A/B, bukan tahap sesudahnya.

## 2026-12-05 — Persiapan migration privilege hardening A/B

- Membuat branch review `security/supabase-privilege-hardening` dari progres audit ACL.
- Menambahkan draft A untuk memperketat default privileges objek baru pada schema public bagi creator `postgres` dan `supabase_admin`; default `service_role` dipertahankan.
- Menambahkan draft B untuk memperbaiki drift EXECUTE `has_permission(text)`, serta mencabut EXECUTE API yang tidak diperlukan dari fungsi event trigger `rls_auto_enable()` dan trigger `set_updated_at()`.
- Lima endpoint PPDB/undangan dan dua helper Storage tetap dipertahankan; tidak ada revoke massal terhadap schema Storage/Realtime/Auth/Extensions.
- Draft SQL berada di `docs/sql-drafts/`; belum menjadi migration resmi karena file migration harus dibuat melalui `supabase migration new` pada CLI project.
- Belum ada SQL draft yang dijalankan pada database mana pun. Tidak ada perubahan production.
- Tahap berikutnya: buat migration resmi via CLI, terapkan hanya pada database restore lokal, verifikasi effective default ACL dan trigger/event trigger, lalu regression test.


## 2026-12-05 — Migration resmi dan pengujian lokal disiapkan

- Menambahkan dua file migration timestamped pada branch review:
  - `20261205160000_harden_public_default_privileges.sql`
  - `20261205160100_harden_public_routine_acl.sql`
- Menambahkan skrip validasi lokal transaksional di `docs/sql-drafts/20261205_harden_public_acl_local_test.sql`. Skrip memeriksa privilege routine, kelima endpoint PPDB/undangan, dua helper Storage, default ACL untuk objek yang dibuat oleh postgres/supabase_admin, trigger updated_at, serta event trigger RLS. Objek tes di-ROLLBACK.
- Catatan penting: PostgreSQL global default EXECUTE PUBLIC tidak dapat dibatalkan hanya dengan REVOKE per-schema. Migration A harus mencabut default EXECUTE PUBLIC secara global untuk creator role postgres dan supabase_admin. Ini memengaruhi function baru yang dibuat kedua role di schema mana pun; perlu evaluasi kompatibilitas schema platform non-public sebelum merge.
- Migration dan test script baru disiapkan di branch review; belum dijalankan pada database lokal maupun production. Tidak ada perubahan Supabase production.
- Regression test aplikasi/browser belum dimulai. Tahap berikutnya adalah menjalankan migration A/B dan skrip validasi pada database restore lokal, memperbaiki temuan, lalu menjalankan regression test termasuk alur penambahan keanggotaan admin sebelum meminta persetujuan production.


### Pemeriksaan kompatibilitas default ACL lintas schema

- Sebelum uji lokal, dilakukan query read-only terhadap routine non-public yang dimiliki postgres/supabase_admin.
- Ditemukan default EXECUTE PUBLIC yang sedang dipakai pada schema extensions (kedua creator role) dan graphql_public (supabase_admin). Migration A direvisi untuk memulihkan default tersebut pada schema yang sesuai setelah global revoke.
- Schema pgbouncer dan vault saat ini tidak memiliki EXECUTE PUBLIC untuk routine milik kedua creator role; tidak diberi default PUBLIC baru.
- Skrip uji lokal diperluas untuk memastikan pola default lintas schema ini dipertahankan.


## Status checkpoint sebelum uji lokal (2026-12-05)

- Migration A dan B sudah memiliki nama timestamp resmi di `supabase/migrations/` pada branch review; belum di-merge dan belum dijalankan.
- Migration A sudah direvisi berdasarkan inventaris schema: global PUBLIC EXECUTE dicabut untuk creator role postgres/supabase_admin, lalu default PUBLIC EXECUTE dipulihkan hanya untuk extensions (kedua creator) dan graphql_public (supabase_admin), mengikuti ACL routine yang sedang ada. Default table/sequence/function di public untuk anon/authenticated tetap dibatasi.
- Migration B mempertahankan endpoint PPDB/undangan dan helper Storage; mencabut drift `has_permission(text)` dari anon serta EXECUTE API untuk dua fungsi trigger/event.
- Skrip test lokal tersedia: `docs/sql-drafts/20261205_harden_public_acl_local_test.sql`; semua test dibungkus transaksi dan diakhiri ROLLBACK.
- Belum ada akses dari sesi ini ke socket PostgreSQL lokal Android pada port 55432, sehingga pengujian runtime belum dapat diklaim selesai. Langkah berikutnya meminta hasil eksekusi pada database `restore_validation`; jika ada kegagalan, perbaiki dulu sebelum regression/browser test.
- Pengujian browser, terutama penambahan keanggotaan admin, belum dimulai. Pengguna akan diberi tahu secara eksplisit setelah uji lokal dan persiapan regression test siap.


## 2026-12-05 — Otomasi uji hardening ACL melalui GitHub Actions

- Menindaklanjuti arahan agar pengujian dan perbaikan yang dapat dilakukan melalui GitHub/Supabase dikerjakan langsung oleh assistant, bukan dialihkan sebagai tugas terminal Android.
- Menemukan gap pada fixture PostgreSQL CI: role `supabase_admin`, schema `graphql_public`, dan event trigger platform `rls_auto_enable()` belum disimulasikan. Tanpa fixture tersebut, skrip hardening A/B tidak dapat diuji secara representatif.
- Memperluas `tests/database/bootstrap.sql` dengan role/schema dan fixture event trigger yang meniru perilaku Supabase untuk database CI terisolasi. Fixture ini hanya untuk PostgreSQL sementara di GitHub Actions; tidak menyentuh Supabase production.
- Memperluas `tests/database/run.sql` agar setelah regression migration yang ada, CI menerapkan migration A/B lalu menjalankan `docs/sql-drafts/20261205_harden_public_acl_local_test.sql` (transaksional dan ROLLBACK).
- Perubahan ada pada branch `security/supabase-privilege-hardening`; workflow CI akan berjalan setelah branch diajukan sebagai pull request. Hasil runtime belum boleh diklaim sampai job database-tests benar-benar hijau.
- Pemeriksaan Supabase production tetap read-only: migration masih 48 versi hingga `20261130120000_school_legal_accreditation`; ACL live belum berubah. Tidak ada migration, ACL, data, Auth, Storage, konfigurasi, atau deployment production yang diterapkan.
- Supabase tidak memiliki development branch saat diperiksa. Pembuatan branch Supabase dapat menimbulkan biaya, jadi tidak dilakukan diam-diam. Tahap berikutnya adalah menjalankan CI terisolasi, memperbaiki kegagalan, lalu regression/smoke test yang memang dapat dilakukan tanpa mengubah production.


### Hasil CI PR #63 — pemeriksaan sementara

- GitHub Actions run `47505145563` mulai berjalan pada PR #63.
- Job `database-tests` **SUCCESS**: semua migration regression yang ada, migration hardening A/B, skrip validasi ACL transaksional, serta dua tes konkurensi selesai tanpa error.
- Job `check`: lint, typecheck, dan unit test **SUCCESS**; build masih berjalan saat checkpoint ini dicatat.
- Ini membuktikan migration A/B dan assertion ACL bekerja pada fixture PostgreSQL 17 ephemeral yang sudah dilengkapi kompatibilitas Supabase yang dibutuhkan. Ini bukan pengujian full-fidelity restore production atau HTTP/PostgREST/Storage hosted.
- Production tetap belum berubah; jangan merge PR atau terapkan migration ke production sebelum pemeriksaan job selesai, review SQL, regression browser/HTTP yang relevan, dan persetujuan eksplisit.


## 2026-12-05 — Tahap C: hardening ACL objek lama (rancangan + CI)

- Pemeriksaan katalog production read-only mengonfirmasi 12 tabel memiliki privilege PostgreSQL 17 `MAINTAIN` untuk `authenticated`: `academic_years`, `activity_logs`, `class_groups`, `permissions`, `role_permissions`, `roles`, `student_class_enrollments`, `student_class_history`, `student_status_history`, `students`, `user_roles`, dan `users`. Tidak ada operasi aplikasi normal yang memerlukan privilege administratif ini.
- Audit relasi sequence mengonfirmasi lima sequence. Empat sequence terkait identity column; authenticated memiliki INSERT langsung hanya pada tabel `student_class_history` dan `student_status_history`, sehingga dua sequence itu tetap memerlukan USAGE untuk `nextval`. Dua tabel history lain memakai jalur server/trigger; PPDB memakai SECURITY DEFINER RPC. Tidak diperlukan SELECT/UPDATE sequence langsung untuk aplikasi.
- Menambahkan migration `20261205160200_harden_legacy_relation_acl.sql`: mencabut MAINTAIN dari 12 tabel; mencabut seluruh akses sequence dari anon; mencabut seluruh akses sequence authenticated kecuali USAGE pada dua identity sequence yang diperlukan; mempertahankan seluruh grant service_role.
- Memperluas assertion lokal agar memverifikasi privilege sequence secara minimal, dua USAGE yang diperlukan tetap ada, dan authenticated tidak memiliki MAINTAIN pada 12 tabel.
- Memasukkan migration C ke `tests/database/run.sql` setelah A/B, sebelum skrip validasi.
- Semua pemeriksaan Supabase production tetap SELECT-only. Migration C belum dijalankan pada production; menunggu hasil CI dan review. Tidak ada merge, deployment, atau perubahan database production.

- Memperketat assertion sequence: anon harus kehilangan SELECT/UPDATE/USAGE pada kelima sequence; authenticated tidak boleh mengakses tiga sequence server-managed, hanya USAGE pada dua identity sequence yang diperlukan; SELECT/UPDATE tidak boleh tersisa; seluruh privilege service_role harus tetap ada.
- CI A/B/C berjalan ulang pada commit terbaru setelah assertion diperluas. Tunggu hasil final sebelum status tahap C dinyatakan lulus.

- CI run #551 mengungkap fixture PostgreSQL belum membuat `public.activity_logs`, padahal tabel ini ada di production dan termasuk daftar 12 tabel MAINTAIN. Migration sengaja gagal tertutup saat objek wajib tidak ada; bukan mengubah migration untuk melewati objek hilang.
- Menambahkan fixture minimal `activity_logs` dengan grant MAINTAIN ke authenticated agar CI mencakup objek yang benar-benar diaudit. Menunggu rerun CI untuk memastikan migration C dan seluruh assertion lulus.

- Rerun setelah fixture `activity_logs` menemukan gap kedua pada fixture: objek sequence CI belum mewarisi grant `service_role` yang memang ada di production. Migration C tidak mencabut grant tersebut; assertion membuktikan fixture kurang lengkap.
- Menambahkan default sequence grant service_role untuk creator postgres dan supabase_admin di bootstrap CI, mengikuti ACL production yang diaudit. Assertion service_role tetap dipertahankan (USAGE/SELECT/UPDATE untuk kelima sequence).
- Menunggu CI terbaru; jika gagal lagi, diagnosis berdasarkan log job dan perbaiki fixture/test secara spesifik, bukan melemahkan migration.

### Hasil CI final hardening A/B/C — run #554

- CI PostgreSQL 17 ephemeral pada commit `126227d8f3822980515e66f74c028d2793e79b2f` **SUCCESS**.
- Job `database-tests` lulus: migration regression, migration A/B/C, assertion default ACL/routine/sequence/MAINTAIN, trigger dan event trigger, PPDB/Storage DB assertions, serta tes konkurensi aktivasi tahun ajaran dan kapasitas kelas.
- Job `check` lulus: install frozen lockfile, lint, typecheck, unit test, dan build.
- Migration C memetakan sequence: anon tidak punya SELECT/UPDATE/USAGE pada lima sequence; authenticated hanya punya USAGE pada dua identity sequence yang perlu untuk direct INSERT dan tidak punya SELECT/UPDATE; service_role mempertahankan USAGE/SELECT/UPDATE. MAINTAIN dicabut dari 12 tabel.
- Fixture CI dilengkapi activity_logs dan default sequence grants service_role berdasarkan audit production; migration tetap gagal tertutup bila objek wajib tidak ada.
- Production tetap read-only dan belum berubah. CI tidak menggantikan full restore production maupun smoke test HTTP/PostgREST/Storage hosted. Tidak ada merge, deployment, migration production, atau perubahan ACL production.
- Audit juga memastikan route admin saat ini belum memiliki halaman manajemen membership/role; `/admin/akses-siswa` khusus verifikasi pendaftaran Portal Siswa dan `/admin/pengaturan` hanya tema. Browser test penambahan keanggotaan admin belum siap sampai UI/aksi membership tersedia dan diuji di preview.
- Langkah berikutnya: final review migration A/B/C dan rollback plan; lalu siapkan jalur hosted validation/preview tanpa menyentuh production. Setelah itu lanjutkan fitur membership admin sebagai pekerjaan terpisah sebelum browser QA.

- Menyiapkan rollback manual terpisah `docs/sql-drafts/20261205_harden_public_acl_rollback.sql`. Isinya membalik A/B/C ke ACL pra-hardening yang tercatat dalam audit, termasuk mengembalikan MAINTAIN, grant sequence, EXECUTE trigger/event, dan default ACL lama. File diberi peringatan eksplisit dan tidak dipanggil CI; tidak dijalankan.
- Production re-check setelah CI tetap menunjukkan 48 migration terakhir hingga `20261130120000_school_legal_accreditation`; anon masih memiliki EXECUTE drift/sequence dan authenticated masih memiliki MAINTAIN. Ini mengonfirmasi tidak ada perubahan production dari pekerjaan ini.
- Review rollback: default table grants dibedakan sesuai audit asli—creator `postgres` dipulihkan ke SELECT/INSERT/UPDATE/DELETE/MAINTAIN, sedangkan `supabase_admin` ke ALL. Ini menghindari rollback yang tanpa sengaja menambah TRUNCATE/REFERENCES/TRIGGER untuk default milik postgres.

### Supabase Security Advisor baseline (read-only, 2026-12-05)

- Security checks complete; performance advisor returned no findings.
- Advisor reports 9 anon-callable SECURITY DEFINER routines. Of these, migration B targets the unintended drift `has_permission(text)` and event-trigger `rls_auto_enable()`; five PPDB/invitation RPCs and two Storage policy helpers remain intentionally callable by anon.
- Advisor reports 38 authenticated-callable SECURITY DEFINER routines. This is not automatically a vulnerability; each RPC must be reviewed against its permission/ownership checks in a separate function-surface audit. Do not mass-revoke.
- Eight RLS-enabled/no-policy tables are internal workflow/history/rate-limit tables; their ACLs currently keep API roles out. Preserve this private design.
- Auth leaked-password protection is disabled (one warning). This is a separate Supabase Auth configuration change and was not modified; it requires its own review and explicit approval.

### Validasi rollback manual di CI

- Menambahkan assertion khusus untuk `docs/sql-drafts/20261205_harden_public_acl_rollback.sql`: CI menerapkan rollback pada database ephemeral, memeriksa bahwa ACL pra-hardening yang diaudit kembali (MAINTAIN, sequence, routine EXECUTE, default privileges), lalu menerapkan ulang A/B/C dan menjalankan kembali seluruh assertion hardening.
- Ini memverifikasi syntax dan arah rollback tanpa menyentuh Supabase production. Hasil CI untuk perubahan ini masih menunggu.


- CI run #552 meluluskan lint, typecheck, unit test, dan build, tetapi database-tests menemukan assertion fixture yang keliru: service_role pada fixture belum diberi grant sequence, sementara audit production read-only mengonfirmasi service_role memang memiliki USAGE/SELECT/UPDATE pada kelima sequence.
- Memperbaiki fixture runner dengan mereplikasi grant service_role yang teramati sebelum migration hardening dijalankan. Migration C tetap tidak mengubah grant service_role; assertion akan memastikan seluruh privilege itu tetap terjaga.
- Tidak melemahkan migration atau mengubah grant production. Menunggu CI ulang untuk memastikan migration C, rollback draft + rollback assertions, dan re-apply A/B/C semuanya lulus.

- CI rollback check awal menunjukkan assertion katalog global default ACL terlalu mengasumsikan PostgreSQL selalu menyimpan grant baseline PUBLIC sebagai baris `pg_default_acl`. Pada PostgreSQL, baseline bawaan dapat direpresentasikan dengan tidak adanya baris. Rollback script tidak error; test diperbaiki untuk memverifikasi perilaku efektif dengan membuat probe function sebagai `postgres` dan `supabase_admin`, memeriksa PUBLIC EXECUTE, lalu ROLLBACK seluruh probe.
- CI rerun menunggu; rollback belum dinyatakan lulus sampai probe dan seluruh forward reapply berhasil.


- Memperbaiki dokumentasi rollback agar jelas: skrip rollback memang dijalankan hanya di PostgreSQL ephemeral CI untuk menguji reversibilitas, tidak pernah dijalankan pada Supabase hosted/production.
- CI sebelumnya juga mengungkap asumsi katalog default PUBLIC EXECUTE. Assertion rollback kini membuat fungsi probe baru sebagai `postgres` dan `supabase_admin`, lalu memeriksa ACL efektif; ini menguji perilaku default PostgreSQL tanpa mengharuskan baris override `pg_default_acl` tetap ada.
- CI terbaru setelah perbaikan fixture service_role dan probe rollback sedang berjalan. Tunggu run final untuk status A/B/C + rollback + re-apply.

- Rollback behavioral test berikutnya menunjukkan fixture CI belum merepresentasikan default ACL pra-hardening pada schema public (anon/authenticated grants pada functions/tables/sequences). Production memiliki default tersebut; fixture sebelumnya hanya meniru grant sequence service_role.
- Menambahkan setup default ACL pra-hardening tepat setelah regression test lama dan sebelum migration A/B/C. Dengan begitu CI dapat menguji siklus: ACL awal ter-audit → A/B/C → assertion hardening → rollback → assertion ACL awal → A/B/C ulang → assertion hardening ulang. Perubahan hanya pada PostgreSQL ephemeral.


- CI run #569 berhasil melewati lint/typecheck/unit test; database rollback assertion menemukan konflik nama variabel PL/pgSQL `grantee` dengan kolom ACL. Assertion rollback diperbaiki dengan nama variabel lokal berawalan `v_` agar referensi katalog tidak ambigu.
- Perbaikan ini hanya menyentuh skrip tes rollback CI; migration hardening dan production tidak berubah. Menunggu run berikutnya.

### CI final: hardening + rollback + reapply — run #574

- GitHub Actions run #574 pada commit `9b6aa6b51d156afb64ccf6109b25f78b03cf9493` **SUCCESS** untuk kedua job.
- `database-tests` lulus: migration regression, A/B/C, ACL assertions, rollback manual pada PostgreSQL ephemeral, assertion pemulihan seluruh ACL pra-hardening, re-apply A/B/C, assertion hardening ulang, dan kedua concurrency tests.
- `check` lulus: frozen install, lint, typecheck, unit tests, dan build.
- Rollback diuji terhadap default ACL fixture yang kini mencerminkan baseline production: default anon/authenticated grants pada public functions/tables/sequences serta default sequence grants service_role.
- Hasil ini berlaku untuk PostgreSQL 17 CI terisolasi. Tidak membuktikan full restore production atau HTTP/PostgREST/Storage hosted. Production tetap tidak berubah dan PR #63 belum digabung.

### Pemeriksaan lanjutan RBAC dan kesiapan browser QA

- Pemeriksaan read-only role-permission menunjukkan tidak ada role biasa yang diberi `users:assign_roles`; fungsi `has_permission` memberi akses penuh hanya kepada super_admin. Ini sesuai model bahwa perubahan keanggotaan admin adalah operasi superadmin.
- Navigasi `Pengguna` dan `Role dan Permission` sudah ada sebagai placeholder di `src/config/navigation.ts`, tetapi `/admin/pengguna` dan `/admin/role` belum masuk daftar route yang diimplementasikan dan belum ada page/action membership di `main`. `/admin/akses-siswa` bukan halaman manajemen admin; itu khusus verifikasi pendaftaran Portal Siswa.
- Karena itu browser QA penambahan keanggotaan admin belum bisa dimulai. Jangan arahkan pengujian ke route yang belum ada. Implementasi UI/action membership harus menjadi PR terpisah dengan guard superadmin, audit log, dan tes RLS sebelum preview browser.
- Audit awal pada sampel SECURITY DEFINER yang sensitif menunjukkan search_path dikunci kosong, pemeriksaan permission/identitas pada mutasi admin, dan filter auth.uid pada fungsi profil siswa/guru. Ini bukan pengganti review semua 38 routine authenticated; audit fungsi penuh tetap pekerjaan terpisah. Tidak ada ACL mass revoke.

### CI head terbaru dan audit lanjutan SECURITY DEFINER — 2026-12-05

- GitHub Actions run #578 pada head PR `6660d27d16cb286ffd510834705ecca5b2e2fc72` **SUCCESS** untuk kedua job: database-tests (A/B/C, hardening assertions, rollback + pemulihan ACL, re-apply, concurrency tests) dan check (install, lint, typecheck, unit, build).
- Audit Supabase production tetap read-only. Migration history production terakhir `20261130120000`; migration hardening A/B/C belum diterapkan. Tidak ada Supabase development branch aktif.
- Supabase Security Advisor saat ini melaporkan 9 SECURITY DEFINER callable oleh anon dan 38 callable oleh authenticated. Migration B menangani drift `has_permission(text)` serta fungsi trigger/event, dan sengaja mempertahankan lima endpoint PPDB/undangan plus dua helper Storage yang dipakai Storage RLS.
- Pemeriksaan katalog menunjukkan 38 routine authenticated dimiliki `postgres` dan memakai `search_path` kosong (kecuali event trigger `rls_auto_enable()` yang memakai `pg_catalog`). Sebagian besar melakukan pemeriksaan permission atau mengikat operasi ke `auth.uid()`. Audit semantik penuh dan uji HTTP/PostgREST masih perlu dilanjutkan; linter Advisor bukan bukti otomatis kerentanan.
- Temuan tindak lanjut: `log_activity(...)` menerima panggilan dari setiap akun aktif dan mengambil user id dari `auth.uid()`, tetapi tidak membatasi `p_action`, `p_module`, atau target entity berdasarkan permission. Ini memungkinkan akun aktif memalsukan/mengotori catatan aktivitas modul lain. Tidak dimasukkan ke PR ACL A/B/C; perlu perbaikan terpisah yang tetap mengizinkan pencatatan login/logout guru/siswa dan aktivitas admin yang sah.
- Security Advisor juga menandai leaked-password protection Auth nonaktif. Ini konfigurasi Auth terpisah dan belum diubah.
- Browser QA untuk penambahan keanggotaan admin belum dapat dilakukan: route `/admin/pengguna` dan action membership belum tersedia. Jangan menyamakan dengan `/admin/akses-siswa`.
- Preview Cloudflare untuk head terbaru belum terverifikasi tersedia; komentar bot yang terlihat masih menunjuk build commit lebih lama dan status “Not deployed yet”. Tidak ada klaim browser/hosted smoke test lulus.
- Production tidak diubah. PR #63 tetap terbuka; CI hijau tidak menggantikan backup terverifikasi, hosted compatibility review, dan smoke test.

### Koreksi status preview Cloudflare

- Komentar Cloudflare pada PR #63 mengonfirmasi preview deployment sukses untuk commit `6660d27d16cb286ffd510834705ecca5b2e2fc72`: `https://e67cbd49-web-sekolah.soegenglz7.workers.dev` (status Deployed).
- Percobaan membuka URL melalui kanal web/browser yang tersedia di sesi ini ditolak/tidak dapat diakses, dan runtime container tidak memiliki DNS/internet. Karena itu status deployment terkonfirmasi dari Cloudflare bot, tetapi HTTP/browser smoke test belum dilakukan.
- Route manajemen keanggotaan admin tetap belum ada di source `main`; browser QA tambah anggota belum siap. Jangan menganggap preview deployment sebagai bukti fitur membership tersedia.

### Koreksi hosted compatibility migration A — 2026-12-05

- Setelah PR #63 masuk `main`, pemeriksaan dokumentasi resmi Supabase menemukan bahwa default privileges internal `supabase_admin` tidak dapat diubah oleh role `postgres` pada hosted Supabase. Read-only query production mengonfirmasi `pg_has_role('postgres','supabase_admin','MEMBER') = false` dan `USAGE = false`.
- Karena itu migration A yang semula mengubah default ACL `supabase_admin` berpotensi gagal di production. Belum ada migration A/B/C yang diterapkan ke production.
- Branch `fix/supabase-admin-default-privileges` memperbaiki migration A agar hanya mengubah default privileges milik `postgres`; default platform `supabase_admin` dibiarkan apa adanya. Objek aplikasi baru di schema public wajib dibuat sebagai `postgres`, bukan `supabase_admin`.
- Test lokal diperbarui: probe objek yang dibuat sebagai `supabase_admin` harus tetap menunjukkan grant platform; test tambahan memastikan role creator biasa tidak dapat mengubah default privileges `supabase_admin`. Rollback script tidak lagi mencoba mengubah default `supabase_admin`.
- Dokumen audit dan rencana hardening diperbarui dengan batasan role internal dan referensi Supabase KB. CI baru untuk corrective PR belum dijalankan.
- PR #63 sudah merged ke `main`, tetapi hanya migration files yang masuk repo; tidak ada migration Supabase production yang dijalankan. PR #64 (keanggotaan admin) menunggu branch ini selesai agar testnya memakai migration A yang kompatibel.

### Validasi tambahan hosted compatibility

- Menambahkan test SQL yang membuat role creator biasa lalu memastikan percobaan mengubah default ACL `supabase_admin` ditolak (`insufficient_privilege`).
- Probe objek baru yang dibuat sebagai `supabase_admin` kini harus mempertahankan grant platform (anon/authenticated), bukan dianggap ikut ter-hardening oleh migration A.
- CI corrective PR #65 run #583 masih berjalan; belum ada penerapan production.

### PR #65 merged — hosted Supabase default ACL compatibility

- PR #65 `fix(db): respect hosted Supabase supabase_admin ACL ownership` merged ke `main` pada commit `746ad0d6ce657c91dbad0b243d8ce4d0a7260077`.
- GitHub Actions run #588 lulus seluruhnya: database-tests (migration A/B/C, platform-default probes, rollback/re-apply, concurrency) dan check (lint, typecheck, unit, build).
- Migration A kini hanya mengubah default privileges milik `postgres`; default `supabase_admin` tidak disentuh karena role postgres hosted bukan member role internal tersebut. Local test juga membuktikan creator biasa tidak dapat mengubah default ACL `supabase_admin`.
- Production migration A/B/C tetap belum diterapkan. Sebelum persist, akan dilakukan dry-run transaction A/B/C langsung di hosted Supabase dengan ROLLBACK, kemudian verifikasi ACL dan migration history.
- PR #64 keanggotaan admin masih dalam pengujian; desain kini memisahkan assign role dari aktivasi akun agar akun nonaktif tidak otomatis diaktifkan.

### PR keanggotaan admin direbase setelah koreksi ACL

- PR #64 ditutup sebagai superseded karena branch-nya berbasis commit sebelum PR #65; test awalnya juga menemukan fixture role ID dan action log yang perlu diperbaiki.
- PR #66 `feat(admin): add secure admin membership management` dibuat ulang dari `main` setelah PR #65 merged, sehingga test runner memakai migration A yang sudah kompatibel dengan hosted Supabase.
- Desain final memisahkan assign role dari aktivasi akun. `users.is_active` default production adalah false; role assignment tidak mengaktifkan akun otomatis. Aktivasi eksplisit hanya untuk akun terverifikasi yang sudah punya role admin.
- PR #66 menunggu CI lengkap; tidak ada perubahan akun/role/data production.

### Hosted Supabase dry-run A/B/C berhasil — siap penerapan

- Setelah PR #65 merge, ketiga migration A/B/C dijalankan sekali dalam satu transaksi hosted Supabase lalu di-ROLLBACK. Seluruh perintah DDL/ACL berhasil pada role production dan seluruh assertion lulus.
- Dry-run memverifikasi `has_permission` grant plan, fungsi trigger/event tidak lagi dapat dipanggil API, tujuh endpoint PPDB/Storage tetap callable anon, MAINTAIN hilang pada 12 tabel, lima sequence mempertahankan service_role grants dan hanya dua identity sequence memberi USAGE ke authenticated, serta default `supabase_admin` tidak berubah.
- Dry-run kedua membuat function/table/sequence probe sebagai postgres dan memastikan default ACL pra-hardening kembali setelah ROLLBACK. Probe seluruhnya ikut rollback; migration history production tetap sampai `20261130120000`.
- Tidak ada perubahan permanen dari dry-run. Dengan izin penuh yang diberikan user, penerapan A/B/C ke production akan dilakukan bertahap, disertai verifikasi sesudah tiap migration.

### Migration A/B/C diterapkan ke Supabase production — 2026-12-05

- Setelah PR #65 terkoreksi dan merge, hosted dry-run A/B/C dalam satu transaksi `BEGIN ... ROLLBACK` sukses. Default ACL probe function/table/sequence membuktikan rollback memulihkan baseline dan tidak meninggalkan objek.
- Dengan izin penuh user, migration A `harden_public_default_privileges`, B `harden_public_routine_acl`, dan C `harden_legacy_relation_acl` berhasil diterapkan bertahap melalui Supabase migration runner.
- Migration history production kini mencatat versi `20261205102933`, `20261205102945`, `20261205103015` untuk A/B/C.
- Verifikasi sesudah penerapan: 0 dari 12 tabel target masih memberi MAINTAIN ke anon/authenticated; 0 dari 5 sequence memiliki grant API yang tidak diharapkan; dua identity sequence tetap memberi USAGE ke authenticated; kelima sequence mempertahankan USAGE/SELECT/UPDATE service_role.
- `anon` tidak lagi dapat EXECUTE `has_permission(text)`; authenticated dan service_role tetap bisa. `anon` dan authenticated tidak lagi dapat EXECUTE `rls_auto_enable()`/`set_updated_at()`. Event trigger `ensure_rls` tetap aktif dan 20 trigger `set_updated_at` tetap terpasang.
- Ketujuh endpoint PPDB/undangan dan helper Storage yang memang publik tetap dapat dipanggil anon. Dry-run probes telah rollback; tidak ada tabel/function/sequence probe tertinggal.
- Security Advisor setelah hardening: 7 SECURITY DEFINER callable anon (endpoint PPDB/Storage yang dipertahankan), 37 callable authenticated untuk audit semantik lanjutan, serta leaked-password protection Auth masih nonaktif. Tidak ada konfigurasi Auth yang diubah.
- PR #66 manajemen keanggotaan admin masih dalam CI; migration membership belum diterapkan dan tidak ada membership/user production yang diubah.

- PR #66 ditutup sebagai superseded karena main menerima update progress produksi setelah branch dibuat. PR #67 dibuat ulang dari `main` terbaru agar tidak divergen dan membawa file feature yang sama dengan CI branch pendahulu #66 run #600 yang lulus. PR #67 menunggu CI ulang.

### Fitur keanggotaan admin — branch release

- Branch `feat/admin-membership-release` dibuat langsung dari `main` terbaru setelah verifikasi migration ACL production.
- Membawa halaman `/admin/pengguna`, server actions, RPC migration, fixture grant legacy, dan regression test yang sama dengan branch pendahulu; tujuan branch ini hanya menghindari divergensi `progress.md` saat main diperbarui.
- Role admin yang dapat dikelola hanya `admin_sekolah`, `editor`, `operator_ppdb`; role siswa/guru/super_admin tetap di luar UI. Direct INSERT/UPDATE/DELETE authenticated pada user_roles dicabut.
- Assign role dan aktivasi akun dipisahkan; aktivasi memerlukan email terverifikasi, role admin yang sudah ada, dan permission `users:update`.
- CI branch pendahulu #66 run #600 lulus; branch release menjalankan ulang seluruh CI. Tidak ada akun/role production yang diubah.

### PR #68 merged — manajemen keanggotaan admin siap deployment

- PR #68 `feat(admin): add secure admin membership management` merged ke `main` pada commit `84bdf456b652d71519b3570f9d5f5e70e0b9de97`; CI run #606 lulus seluruhnya (database-tests, lint, typecheck, unit, build).
- Migration `admin_user_membership_management` berhasil diterapkan ke Supabase production (version `20261205103516`). Authenticated tetap dapat SELECT `user_roles`, tetapi INSERT/UPDATE/DELETE langsung dicabut. Ketiga RPC hanya dapat dieksekusi authenticated/service_role; anon ditolak.
- Hosted integration smoke test menggunakan user Auth sementara dan actor Super Admin aktual dalam transaksi rollback: assign role tidak otomatis mengaktifkan akun; aktivasi eksplisit sukses; pencabutan role terakhir menonaktifkan akun. Verifikasi setelah rollback memastikan auth.users, public.users, dan user_roles tidak menyimpan data uji.
- Semua fungsi production yang menulis ke `user_roles` sebelumnya diaudit: `approve_student_portal_registration`, `claim_student_portal_invitation`, `claim_teacher_account_invitation` semuanya SECURITY DEFINER dengan empty search_path, sehingga alur onboarding tetap dapat berjalan setelah direct DML dicabut.
- PR #67 ditutup sebagai superseded; PR #68 adalah versi final yang merged.
- Belum ada keanggotaan/akun admin production yang ditambahkan atau diubah. Halaman `/admin/pengguna` kini masuk main; menunggu konfirmasi deployment Cloudflare dan smoke test route sebelum menyatakan siap uji browser.

- GitHub Actions push ke main run #607 selesai SUCCESS seluruhnya: lint, typecheck, unit, build, database-tests, serta concurrency regression. Source dan database migration membership sudah sinkron.
- Status deployment Cloudflare Workers belum dapat diverifikasi dari koneksi GitHub/Supabase yang tersedia; URL workers.dev juga tidak dapat dibaca oleh pemeriksa web eksternal. Karena itu belum mengklaim browser smoke test lulus. Route dan RPC sudah siap; konfirmasi deployment live menjadi satu-satunya prasyarat sebelum uji Chrome.

### Temuan audit lanjutan — RPC log_activity

- Setelah hardening A/B/C/D, audit 37 SECURITY DEFINER callable authenticated menemukan `public.log_activity` hanya memeriksa akun aktif dan punya role; setiap authenticated user ber-role (termasuk siswa) dapat memalsukan event modul lain.
- Branch `security/harden-activity-log-rpc` menambahkan migration E: `log_activity` kini mensyaratkan permission sesuai modul/action. Event login/logout tetap diizinkan untuk akun aktif; `student_portal`, `teacher_accounts`, `users`, `admissions`, dan upload/status-change memiliki mapping permission eksplisit.
- `anon` dicabut dari EXECUTE; authenticated/service_role tetap dapat memanggil RPC, tetapi pemeriksaan permission dijalankan di dalam SECURITY DEFINER.
- Test PostgreSQL menutup kasus: izin modul cocok, izin modul lain ditolak, auth hanya login/logout, mapping student portal/teacher accounts/admissions/users, dan sanitasi password/token pada `changes`.
- Migration E belum diterapkan ke production; CI branch ini sedang dipersiapkan.

- Pemetaan `settings:update` disesuaikan dengan permission RBAC production: tidak ada permission module `settings`, sehingga audit settings memakai `school:update`. Test kini memverifikasi event settings juga dapat dicatat oleh admin sekolah.

### PR #69 merged — activity log RPC permission-gated

- PR #69 `security(db): gate activity log RPC by module permissions` merged ke `main`; CI run #612 lulus seluruhnya (database regression, lint, typecheck, unit, build).
- Migration E `harden_activity_log_rpc` berhasil diterapkan ke Supabase production (version `20261205104422`). `log_activity` tetap SECURITY DEFINER dengan empty search_path, tetapi non-auth event kini memerlukan permission yang cocok dengan module/action. Login/logout tetap tersedia untuk akun aktif.
- `anon` tidak dapat EXECUTE `log_activity`; authenticated/service_role tetap dapat. Direct INSERT pada `activity_logs` juga tidak diberikan ke authenticated.
- Hosted transaction smoke test dengan role nyata siswa, admin_sekolah, operator_ppdb, editor, super_admin berhasil: siswa hanya dapat menulis login/logout; lintas modul ditolak; mapping settings/student portal/teacher accounts/admissions/users berhasil; sanitasi password/token tetap berjalan. Seluruh auth user, profile, role membership, dan log uji di-ROLLBACK dan diverifikasi tidak tertinggal.
- Security Advisor kini menunjukkan 7 SECURITY DEFINER anon yang memang dipertahankan untuk alur PPDB/Storage berbasis token, 40 SECURITY DEFINER authenticated yang perlu dipahami sebagai RPC permission-gated/workflow; leaked-password protection Auth masih disabled (tidak ada upgrade/config Auth dilakukan).

- GitHub Actions push ke main setelah PR #69 (run #613) lulus seluruhnya: database-tests, lint, typecheck, unit, build. Source code, migrations A/B/C/D/E, dan regression runner sinkron.
- Dari sisi Supabase dan CI, fitur `/admin/pengguna` siap untuk browser smoke test. Status deployment Cloudflare Workers belum bisa dibaca melalui koneksi yang tersedia; pemeriksa web eksternal tidak dapat membuka workers.dev, jadi browser test live belum dinyatakan lulus.


## 2026-12-06 — Perbaikan akses riwayat absensi Portal Siswa

- Audit SECURITY DEFINER menemukan public.my_student_attendance() hanya mengikat data ke student_portal_accounts.user_id = auth.uid(), tetapi belum memeriksa permission student_portal:view seperti RPC my_student_portal_profile().
- Menambahkan migration 20261206071449_require_student_portal_permission_for_attendance.sql: hasil riwayat absensi kini mensyaratkan public.has_permission('student_portal:view') selain ikatan akun-ke-siswa. Fungsi tetap STABLE SECURITY DEFINER, search_path = kosong, dan tidak mengubah grant EXECUTE yang sudah ada.
- Menambahkan regression test pada tests/database/run.sql: akun siswa tertaut tanpa permission harus menerima 0 baris; akun yang sama dengan permission harus tetap menerima riwayat absensi final.
- Perubahan berada di branch fix/student-attendance-permission; belum di-merge dan belum diterapkan ke Supabase production. Hasil CI dan verifikasi production dicatat setelah tahap tersebut selesai.


### PR #71 merged — hardening riwayat absensi Portal Siswa

- PR #71 `fix(db): require student portal permission for attendance history` merged ke `main` pada commit `b25f8bcbea659c95df6fc2db2242721f65916754`.
- GitHub Actions run #619 lulus seluruhnya: database-tests (termasuk regression tanpa permission dan dengan permission), lint, typecheck, unit tests, dan build.
- Migration `require_student_portal_permission_for_attendance` diterapkan ke Supabase production melalui migration runner. Fungsi `my_student_attendance()` sekarang mensyaratkan `public.has_permission('student_portal:view')` dan tetap membatasi data ke `student_portal_accounts.user_id = auth.uid()`.
- Verifikasi katalog production: owner `postgres`, SECURITY DEFINER tetap aktif, `search_path` tetap kosong, EXECUTE authenticated tetap tersedia, anon tidak dapat EXECUTE, dan definisi fungsi memuat pemeriksaan permission.
- Smoke test SQL production dalam transaksi `ROLLBACK` memakai role authenticated tanpa permission menghasilkan 0 baris. Tidak ada data siswa yang diubah.
- Perubahan kode, migration, test, dan dokumentasi sudah masuk `main`. Tidak ada deployment aplikasi yang diperlukan karena perubahan ini hanya pada database RPC; migration production sudah diterapkan.

- Koreksi sinkronisasi migration: Supabase migration runner mencatat versi `20261206071449`; nama file di `main` disamakan menjadi `20261206071449_require_student_portal_permission_for_attendance.sql` dan path regression runner ikut diperbarui.


## 2026-12-06 — Pemisahan role akun Guru/Siswa dari role Admin (PR)

- Audit uji transaksi menemukan Super Admin dapat menetapkan role `admin_sekolah` kepada akun yang sudah memiliki role `guru`; pemeriksaan lama hanya menolak target dengan role `siswa`.
- Menyiapkan migration forward-only `20261206130000_prevent_teacher_admin_role_assignment.sql`: RPC `admin_assign_user_role` menolak target yang memiliki role `guru` maupun `siswa`. Pemeriksaan aktor `users:assign_roles`, daftar role admin yang dapat ditetapkan, verifikasi email, locking target, SECURITY DEFINER, empty search_path, serta ACL EXECUTE dipertahankan.
- Memperluas regression test database untuk memastikan akun Guru dan Siswa tidak dapat menerima role admin; jalur assignment yang sah dan penolakan aktor tanpa permission tetap diuji.
- Perubahan dibuat di branch `fix/admin-role-separation` dan diajukan melalui [PR #72](https://github.com/project-soe/Web-Sekolah/pull/72). Ini **belum di-merge dan belum diterapkan ke Supabase production**; jangan menjalankan migration ini di production sebelum review dan persetujuan eksplisit.
- GitHub Actions CI run #626 pada commit awal PR lulus: `database-tests` dan job `check` (install, lint, typecheck, unit tests, build) sukses; Cloudflare Workers preview build juga sukses. PR tetap terbuka untuk review.


### Status akhir — PR #72 merged dan migration role separation aktif di production

- Dengan persetujuan eksplisit user, PR #72 di-merge menggunakan squash ke `main` pada commit `e814ae56837319b8b1f7e658bd34f26097691cff`.
- Migration `prevent_teacher_admin_role_assignment` berhasil diterapkan ke Supabase production project `nofznzznzjsvnkrmzpwx`. Migration runner mencatat versi aktual `20261206094129` (runner menghasilkan timestamp sendiri); file sumber di repository tetap bernama `20261206130000_prevent_teacher_admin_role_assignment.sql`. Keduanya merujuk migration yang sama.
- Verifikasi SQL pascapenerapan: definisi `admin_assign_user_role(uuid,uuid)` memuat guard `r.slug IN ('siswa','guru')`; fungsi tetap SECURITY DEFINER dan `search_path = ''`; EXECUTE anon=false dan authenticated=true; migration tercatat di `supabase_migrations.schema_migrations`.
- Regression test database untuk target Guru dan Siswa lulus pada PR CI #628 dan pada database-tests push ke main run #629. Run #629 saat pencatatan ini: database-tests SUCCESS; lint dan typecheck SUCCESS; unit tests sedang berjalan, build menunggu.
- Security Advisor pascapenerapan masih memuat temuan umum yang sudah ada: 8 tabel RLS tanpa policy (tabel internal), 7 SECURITY DEFINER callable anon untuk endpoint PPDB/Storage yang dipertahankan, 40 callable authenticated, serta Auth leaked-password protection belum aktif. Fungsi `admin_assign_user_role` tidak callable oleh anon; warning authenticated pada RPC ini sesuai ACL authenticated yang dipertahankan dan permission check internal. Temuan advisor lain tidak diubah dalam pekerjaan ini.
- Tidak ada data user/role yang dimodifikasi, tidak ada akun uji yang dibuat, dan tidak ada konfigurasi Auth/Storage yang diubah.


## 2026-12-06 — Audit lanjutan keamanan Supabase pasca-hardening

- GitHub Actions pasca-merge role separation selesai: run #629 (merge commit `e814ae56837319b8b1f7e658bd34f26097691cff`) dan #630 (commit dokumentasi `fa136bc7a37252122c926b3229f56e1149180196`) keduanya SUCCESS untuk database-tests, lint, typecheck, unit tests, dan build.
- Memeriksa ulang migration production: A/B/C ACL hardening tercatat (`20261205160000`, `20261205160100`, `20261205160200`), diikuti membership, activity-log, student attendance permission, dan teacher/student role separation. Tidak ada migration tambahan yang diperlukan pada audit ini.
- Verifikasi ACL live: `has_permission(text)` tidak dapat dieksekusi oleh anon (uji `SET ROLE anon` menghasilkan permission denied); authenticated dan service_role tetap dapat EXECUTE. `rls_auto_enable()` dan `set_updated_at()` tidak dapat dieksekusi oleh anon/authenticated; fungsi trigger/event tetap tersedia bagi service_role/event mechanism.
- Default ACL creator `postgres` pada schema public tidak lagi memberi default EXECUTE function atau privilege table kepada anon. Nilai audit: default_function_acl_anon_entries=0 dan default_table_acl_anon_entries=0.
- Delapan tabel RLS tanpa policy tidak memiliki grant CRUD langsung kepada anon/authenticated (0 tabel tanpa policy yang memiliki grant API). Ini merupakan tabel internal/service-only; tidak dibuat policy baru.
- Tujuh SECURITY DEFINER yang masih dapat dipanggil anon dipetakan sebagai endpoint PPDB/validasi undangan publik dan helper Storage yang memang diperlukan oleh policy Storage. Definisi memakai empty search_path; endpoint submit/upload/finalize/track memakai token tracking hash, validasi input, batas unggah/rate-limit sesuai fungsinya. Helper Storage tetap dibatasi oleh exact object path authorization. Tidak ada grant yang dicabut karena akan merusak alur publik atau Storage policy.
- Empat puluh SECURITY DEFINER callable authenticated merupakan temuan lint yang harus dinilai berdasarkan permission check di body. Pemeriksaan statis menemukan fungsi aplikasi terlindungi oleh `has_permission`, `has_any_permission`, atau `auth.uid()`; pengecualian yang tidak memakai pola tersebut adalah helper Storage, endpoint PPDB publik, dan `role_assignable(uuid)` yang hanya mengembalikan boolean kelayakan role dan membatasi `super_admin` ke super admin. Tidak ada bukti bypass baru yang memerlukan migration pada tahap ini.
- Security Advisor saat ini masih menampilkan warning Auth `auth_leaked_password_protection`: perlindungan password bocor belum aktif. Fitur ini adalah konfigurasi Supabase Auth (bukan SQL migration) dan koneksi tool yang tersedia tidak menyediakan aksi untuk mengubah konfigurasi Auth. Tidak ada perubahan Auth dilakukan; perlu diaktifkan melalui Supabase Dashboard → Authentication → Settings → Password Security → Leaked Password Protection. Mengaktifkannya dapat menolak password baru yang terdeteksi bocor saat pendaftaran/perubahan password; tidak otomatis mereset password akun lama.
- Hasil Security Advisor tersisa: 7 anon SECURITY DEFINER (expected public PPDB/Storage), 40 authenticated SECURITY DEFINER (RPC permission-gated/helper), dan 1 leaked-password protection disabled. Temuan 8 RLS-no-policy adalah INFO dan seluruh tabel terbukti tidak punya grant API langsung. Tidak ada migration tambahan diterapkan karena tidak ditemukan drift ACL baru atau kebutuhan perubahan schema.
- Tidak ada data siswa/guru/pengguna yang diubah, tidak ada akun uji dibuat, dan tidak ada deployment aplikasi dilakukan dalam audit ini.

- CI database-tests #657 menemukan bahwa fixture minimal tidak memberi GRANT DML ke tabel `departments`, sehingga smoke-test DML yang baru ditambahkan tidak merepresentasikan production RLS. Pengujian tersebut diganti menjadi regression assertion RBAC saja; RLS INSERT/UPDATE sudah diuji langsung pada Supabase production menggunakan JWT akun Admin Sekolah dan transaksi ROLLBACK.