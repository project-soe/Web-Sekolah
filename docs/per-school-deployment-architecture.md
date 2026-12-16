# Arsitektur Operasional Web Sekolah — Satu Instalasi per Sekolah

**Status: keputusan arsitektur produk yang berlaku mulai 2026-12-16.**

## 1. Keputusan final

Web Sekolah menggunakan **satu repository kode, tetapi satu instalasi terisolasi untuk setiap sekolah**.

| Komponen | Pola |
|---|---|
| Source code | Satu repository GitHub: `project-soe/Web-Sekolah` |
| Aplikasi | Satu Cloudflare Worker per sekolah |
| Database/Auth | Satu Supabase project per sekolah |
| Supabase Storage | Bucket dan objek terpisah di project sekolah masing-masing |
| Domain | Domain/subdomain masing-masing sekolah |
| Konfigurasi | Environment dan secrets khusus instalasi |
| Backup | Database dan Storage dibackup per sekolah; salinan lokal dan cloud |
| Update | Satu rilis kode dapat dipromosikan ke instalasi sekolah secara bertahap |

Model ini **bukan shared-database multi-tenant**. Jangan menambahkan tenant resolver, `tenant_id`, tenant membership, atau RLS lintas sekolah sebagai prasyarat model operasional ini.

## 2. Batas isolasi

Setiap instalasi wajib memiliki:
- Supabase project URL dan anon/publishable key sendiri.
- Auth users, sessions, redirect URLs, email templates/provider settings, dan policies sendiri.
- Database, migration history, database roles, RPC, RLS, dan Storage sendiri.
- Cloudflare Worker name, route/custom domain, environment variables, dan secrets sendiri.
- Backup database dan ekspor objek Storage sendiri.

Tidak boleh ada konfigurasi sekolah A yang digunakan oleh Worker sekolah B. Jangan menaruh service-role key atau database password di browser, repository, dokumentasi, atau variabel `NEXT_PUBLIC_*`.

## 3. Konfigurasi aplikasi saat ini

Audit source pada `main` commit `4507c0e168f30e35db9f10c03b98c48ea2e957da` menemukan:
- `src/lib/env.ts` memvalidasi `NEXT_PUBLIC_SUPABASE_URL` dan `NEXT_PUBLIC_SUPABASE_ANON_KEY`.
- `src/lib/supabase/server.ts` menggunakan nilai environment tersebut untuk membuat Supabase server client.
- `wrangler.jsonc` saat ini menetapkan nama Worker statis `web-sekolah`.
- `open-next.config.ts` menggunakan konfigurasi default OpenNext Cloudflare.

Implikasi: deployment per sekolah harus memasok nilai Supabase yang benar untuk build/runtime sesuai cara OpenNext mengikat environment. Jangan mengubah env loader menjadi konfigurasi dinamis sebelum memastikan perilaku bundling Next.js, OpenNext, dan Cloudflare Worker. Nilai `NEXT_PUBLIC_*` biasanya di-inline saat build; karena itu build per sekolah adalah baseline aman sampai ada pembuktian teknis bahwa satu artefak dapat menerima konfigurasi runtime dengan aman.

## 4. Alur provisioning sekolah baru

1. Persetujuan onboarding dan identifikasi domain sekolah.
2. Buat Supabase project baru untuk sekolah tersebut.
3. Simpan project reference, URL, anon/publishable key, dan kredensial administratif di secret manager yang sesuai; jangan commit secret.
4. Jalankan migration repository secara berurutan ke project baru setelah backup/preflight.
5. Jalankan seed data minimum yang memang disetujui; jangan menyalin data siswa atau akun sekolah lain.
6. Buat Cloudflare Worker terpisah dengan nama unik sekolah.
7. Build dan deploy aplikasi dengan konfigurasi Supabase khusus sekolah tersebut.
8. Hubungkan domain sekolah dan verifikasi SSL, Auth callback/redirect, email, Storage, serta halaman publik/admin.
9. Buat backup awal database dan objek Storage.
10. Jalankan smoke test dan serahkan akses owner/admin sekolah.

## 5. Rilis dan pembaruan

- Repository tetap menjadi sumber kode tunggal.
- Setiap rilis diuji di CI dan preview terlebih dahulu.
- Deploy ke instalasi internal/pilot lebih dulu.
- Setelah smoke test lolos, promosikan versi yang sama ke sekolah lain secara bertahap.
- Catat commit aplikasi, versi migration terakhir, Worker, Supabase project reference, domain, waktu deploy, dan hasil smoke test per sekolah.
- Jangan menjalankan migration production massal tanpa daftar target, backup terverifikasi, dan persetujuan eksplisit.
- Sediakan prosedur menghentikan rollout dan memperbaiki deployment aplikasi. Migration database yang sudah diterapkan harus ditangani dengan migration forward/repair yang direview; jangan mengandalkan downgrade otomatis.

## 6. Backup dan pemulihan

Untuk setiap sekolah:
- Backup PostgreSQL terjadwal ke penyimpanan cloud privat dan salinan lokal terenkripsi/terbatas.
- Backup objek Storage secara terpisah; `pg_dump` hanya menyimpan metadata database, bukan byte objek.
- Catat checksum, waktu, project reference, versi migration, dan cakupan backup.
- Uji restore ke project/database terpisah secara berkala.
- Tetapkan RPO/RTO yang realistis sebelum kontrak layanan; jangan menjanjikan pemulihan sebelum restore test terbukti.
- Jangan pernah menaruh dump, file siswa, kredensial, atau token di GitHub.

## 7. Tahapan implementasi

### Fase 0 — Rekonsiliasi keputusan dan audit deployment
- [x] Tetapkan model satu Supabase + satu Worker per sekolah.
- [x] Inventaris env Supabase, konfigurasi Wrangler, dan OpenNext.
- [ ] Audit seluruh hardcoded school identity, URL, callback, bucket, dan konfigurasi deployment.
- [ ] Rekonsiliasi PR dokumentasi yang masih terbuka.

### Fase 1 — Template konfigurasi dan deployment
- [ ] Tentukan skema konfigurasi non-secret per instalasi.
- [ ] Tentukan secret names dan cara memasoknya untuk build/deploy.
- [ ] Tentukan penamaan Worker, domain, dan environment per sekolah.
- [ ] Buat contoh konfigurasi lokal yang aman tanpa nilai rahasia.
- [ ] Tambahkan validasi agar build/deploy gagal jika konfigurasi sekolah tidak lengkap atau salah target.

### Fase 2 — Provisioning dan migrasi
- [ ] Dokumentasikan pembuatan Supabase project baru.
- [ ] Buat checklist migration parity dan seed minimum.
- [ ] Otomatiskan provisioning hanya setelah prosedur manual teruji.
- [ ] Pastikan Auth, email, Storage, dan domain diverifikasi per instalasi.

### Fase 3 — Backup dan operasi
- [ ] Otomatiskan backup database dan Storage per sekolah.
- [ ] Uji restore pada instalasi terpisah.
- [ ] Buat inventory dan monitoring seluruh Worker/project.
- [ ] Buat SOP update, rollback aplikasi, dan incident response.

### Fase 4 — Pilot sekolah kedua
- [ ] Deploy instalasi kedua tanpa menyentuh data sekolah pertama.
- [ ] Uji signup/invitation, login, admin, guru, siswa, PPDB, upload, email, domain, dan backup.
- [ ] Buktikan tidak ada konfigurasi atau data yang saling tertukar.
- [ ] Buka onboarding komersial bertahap setelah pilot lolos.

## 8. Batas keselamatan

Dokumen ini tidak mengizinkan:
- Membuat atau menghapus Supabase project production.
- Menjalankan migration ke production.
- Mengubah DNS/domain production.
- Mengganti Auth settings, email provider, bucket, atau Storage objects.
- Deploy Worker production.
- Mengakses atau menyalin data pribadi sekolah.

Tindakan tersebut memerlukan pemeriksaan target, backup, dan persetujuan eksplisit.

## 9. Dokumen rancangan multi-tenant lama

`docs/saas-multitenant-architecture.md` dipertahankan sebagai arsip analisis alternatif shared-database. Rekomendasi shared application/shared Supabase/shared Storage di dokumen tersebut **tidak berlaku** untuk keputusan produk saat ini.
