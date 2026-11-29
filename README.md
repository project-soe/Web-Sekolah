# Website Sekolah

Website resmi sekolah dan sistem informasi manajemen sekolah (SIMS), dibangun dengan Next.js App Router, TypeScript, Tailwind CSS, dan Supabase.

## Teknologi

- **Framework:** Next.js 16.4.6 (App Router)
- **UI:** React 19, Tailwind CSS 4, komponen UI proyek, Lucide
- **Backend:** Supabase (PostgreSQL, Auth, Row Level Security, Storage)
- **Deployment:** Cloudflare Workers melalui OpenNext
- **Package manager:** pnpm 12

## Menjalankan proyek

Persyaratan: Node.js >= 20.9 dan pnpm sesuai versi pada `package.json`.

```bash
pnpm install
pnpm dev
```

Buka http://localhost:3000.

## Perintah pemeriksaan

```bash
pnpm typecheck
pnpm lint
pnpm test
pnpm build
```

Jalankan pemeriksaan yang relevan setelah perubahan. Jangan menganggap pemeriksaan berhasil sebelum benar-benar dijalankan.

## Konfigurasi lingkungan

Salin variabel yang dibutuhkan ke file lingkungan lokal (jangan commit secret):

- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_ANON_KEY`

Kredensial service role tidak boleh diekspos ke browser atau dimasukkan ke variabel `NEXT_PUBLIC_*`.

## Arsitektur ringkas

- `src/app/(public)/`: halaman website publik.
- `src/app/admin/`: area administrasi.
- `src/features/`: fitur berdasarkan domain, termasuk query, action, schema, dan komponen.
- `src/lib/supabase/`: klien Supabase server/public.
- `src/lib/storage/`: validasi dan URL media.
- `supabase/migrations/`: perubahan skema database yang berurutan.
- `docs/`: dokumentasi teknis tambahan.
- `progress.md`: status pekerjaan, keputusan penting, pemeriksaan, dan langkah lanjutan.

### Prinsip keamanan data

1. Akses database dibatasi dengan PostgreSQL RLS; menyembunyikan elemen UI bukan kontrol keamanan.
2. Klien publik memakai anon key dan hanya membaca data yang diizinkan policy.
3. Data konten baru tidak boleh otomatis tampil ke publik; publikasi harus eksplisit.
4. Perubahan skema dibuat sebagai migrasi baru. Hindari mengedit migrasi yang mungkin sudah diterapkan.
5. Jangan pernah menyimpan secret, password, token, atau data pribadi sensitif dalam dokumentasi.

## Database

Migrasi berada di `supabase/migrations/` dan harus diterapkan berurutan ke proyek Supabase yang benar sebelum fitur yang bergantung padanya diuji secara integrasi.

Fondasi konten publik mencakup tabel `departments`, `teachers`, `news_categories`, `news`, `announcements`, `galleries`, `gallery_images`, `achievements`, `events`, dan `facilities`. Halaman fasilitas publik menampilkan gedung, ruang, laboratorium, olahraga, tempat ibadah, serta ringkasan jumlah per jenis yang dihitung dari data terbit. Migrasi harus diterapkan berurutan sebelum pengujian integrasi. Lihat `progress.md` untuk daftar migrasi, status penerapan, dan tindak lanjutnya.

### Backup database production ke penyimpanan lokal

Backup PostgreSQL production dilakukan dari lingkungan lokal pengelola (misalnya Kali Linux di proot Termux), lalu disimpan di direktori lokal `~/db-backups`. File backup tidak disimpan di repository Git, tidak diunggah ke folder publik, dan tidak boleh memuat kredensial di dokumentasi.

1. Pastikan `pg_dump` dan `pg_restore` tersedia, lalu siapkan direktori backup dengan akses terbatas:

   ```bash
   mkdir -p ~/db-backups
   chmod 700 ~/db-backups
   umask 077
   pg_dump --version
   ```

2. Ambil connection string PostgreSQL dari Supabase Dashboard → project yang benar → **Connect**. Gunakan URI **Session Pooler** bila koneksi Direct tidak dapat digunakan. Pastikan username, host, port, nama database, dan database password sesuai dengan URI yang ditampilkan Supabase. Jangan gunakan anon key atau service-role key sebagai password database.

3. Masukkan URI secara interaktif agar tidak ditulis ke dalam perintah atau file shell history, lalu buat arsip format custom:

   ```bash
   read -rsp "Masukkan PostgreSQL connection string: " DATABASE_URL
   echo

   BACKUP="$HOME/db-backups/web-sekolah-$(date +%Y%m%d-%H%M%S).dump"

   pg_dump \
     --dbname="$DATABASE_URL" \
     --format=custom \
     --no-owner \
     --no-acl \
     --verbose \
     --file="$BACKUP"

   DUMP_STATUS=$?
   unset DATABASE_URL

   if [ "$DUMP_STATUS" -ne 0 ]; then
     echo "Backup gagal; jangan gunakan file tersebut sebagai backup valid."
   else
     chmod 600 "$BACKUP"
     echo "Backup dibuat: $BACKUP"
   fi
   ```

   Jika autentikasi gagal, periksa kembali URI dan database password di Dashboard. Jangan menganggap file output yang mungkin terbentuk sebagai backup berhasil.

4. Verifikasi arsip sebelum mengandalkannya:

   ```bash
   pg_restore --list "$BACKUP" | head -30
   pg_restore --file=/dev/null "$BACKUP"
   sha256sum "$BACKUP"
   ls -lh "$BACKUP"
   ```

   `pg_restore --file=/dev/null` harus selesai dengan exit code 0. Simpan nilai SHA-256 bersama catatan backup agar integritas file dapat diperiksa kembali. Pemeriksaan daftar dan pembacaan arsip tidak menggantikan uji pemulihan berkala ke database terpisah.

5. Buat backup baru sebelum perubahan database production yang berisiko. Pertahankan backup lama sampai backup baru selesai diverifikasi. Catat waktu, nama file, checksum, project, serta migration terakhir yang telah diterapkan; jangan catat connection string atau password.

**Batas cakupan:** `pg_dump` mencadangkan database PostgreSQL, termasuk skema, data tabel, fungsi, policy, dan metadata Storage yang berada di database. File biner yang diunggah ke Supabase Storage (misalnya berkas dokumen PPDB) tidak ikut tersimpan sebagai isi objek dalam dump PostgreSQL. Jika file Storage perlu dicadangkan, lakukan ekspor/backup objek secara terpisah melalui prosedur yang aman. Simpan backup lokal di perangkat atau media terenkripsi dengan akses terbatas, dan pastikan ruang penyimpanan mencukupi.

**Pemulihan:** Jangan menjalankan `pg_restore` ke production secara spontan. Pemulihan harus direncanakan, diuji pada database terpisah, dan memerlukan persetujuan eksplisit serta pemeriksaan dampak terlebih dahulu.

## Dokumentasi dan serah terima

**Mulai dari `progress.md` sebelum mengerjakan tugas baru.** Dokumen itu mencatat commit terakhir, fitur yang selesai, status migrasi, hal yang belum diverifikasi, dan urutan pekerjaan berikutnya.

Setiap perubahan kode, database, konfigurasi, atau keputusan arsitektur wajib memperbarui README dan/atau progress sesuai dampaknya. Untuk setiap sesi kerja, tambahkan catatan progress agar pengembang berikutnya tidak perlu menelusuri seluruh riwayat commit.

## Admin CMS

Modul admin harus memeriksa permission pada server action dan dilindungi RLS di Supabase. Menyembunyikan tombol atau menu bukan kontrol keamanan. Alur konten mendukung draft, terbit, arsip, dan penjadwalan bila tabel menyediakan `published_at`. Catatan implementasi serta status migrasi dan pengujian berada di `progress.md`.

## Status pengujian dan pekerjaan tertunda

Daftar pengujian yang belum lolos, ditunda, atau masih membutuhkan verifikasi production/browser dicatat terpusat di [docs/known-issues-and-deferred.md](docs/known-issues-and-deferred.md). Baca dokumen tersebut bersama `progress.md` sebelum melanjutkan fitur.
