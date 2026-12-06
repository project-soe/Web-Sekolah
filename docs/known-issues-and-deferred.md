### PPDB/SPMB online — tahap pertama
- [x] PR #48 intake online sudah merged; pendaftaran default tertutup dan operator harus mengisi ketentuan resmi sebelum mengaktifkannya.
- [x] PR lanjutan mengintegrasikan migration PPDB ke database-test runner dan menambahkan assertion privasi RPC serta alur verifikasi/keputusan status.
- [ ] Browser QA buka/tutup pendaftaran, submit publik, daftar admin, dan perubahan status belum dilakukan.
- [x] PR #50 pelacakan status mandiri sudah merged dan CI hijau dikonfirmasi pengguna: token acak 256-bit, hanya hash SHA-256 disimpan, RPC publik mengembalikan status dan timestamp tanpa data pribadi.
- [ ] Browser QA alur pelacakan status setelah preview deployment.
- [x] PR #51 menambahkan unggah dokumen privat oleh petugas berizin, validasi signature file PDF/JPG/PNG/WEBP (maks. 2 MB), metadata ber-RLS, serta signed URL 60 detik. CI #491 hijau dan PR merged (dikonfirmasi pengguna).
- [x] PR #52 menambahkan penghapusan dokumen dengan permission khusus; pengguna mengonfirmasi CI hijau dan PR merged. Browser QA tetap menunggu.
- [x] PR #56 unggah dokumen pendaftar sudah merged. Migration `20261129160000_admissions_applicant_document_upload` tercatat di Supabase production. Browser QA preview dan alur upload nyata masih tertunda.
- [x] Riwayat status PPDB privat ditambahkan dan ditampilkan pada halaman pelacakan (PR #53 merged; pengguna mengonfirmasi CI hijau).\n- [x] PR #54 rate-limit database untuk submit/tracking sudah merged (dikonfirmasi pengguna). PR lanjutan menambahkan cleanup bucket kedaluwarsa >48 jam, batch terbatas, permission service_role, dan skrip pg_cron per jam; scheduler production belum dipasang dan menunggu prosedur deployment/approval.\n- [ ] Pengiriman notifikasi email/SMS belum tersedia; perlu memilih dan mengonfigurasi provider serta template resmi. Seleksi multi-jalur/kuota dan daftar ulang masih tertunda.
- Migration hanya ada di repository/PR; jangan terapkan ke Supabase production tanpa rekonsiliasi migration history, backup, dan persetujuan eksplisit.
### Kegagalan pemuatan riwayat Portal Siswa — 2026-11-28
- Sebelumnya, error RPC `my_student_attendance()` diperlakukan sama dengan hasil kosong sehingga gangguan teknis dapat menyesatkan siswa.
- PR memisahkan status error, kosong, dan tersedia; error kini ditampilkan sebagai pesan gagal muat, bukan klaim tidak ada riwayat.
- Unit tests ditambahkan untuk ketiga kondisi. CI dan browser QA menunggu; tidak ada migrasi/database production.

### Validasi tanggal kalender absensi — 2026-11-28
- Audit menemukan filter tanggal harian admin sebelumnya hanya memeriksa pola `YYYY-MM-DD`, bukan validitas kalender.
- Perbaikan menggunakan helper bersama untuk halaman admin, Ruang Guru, dan server action; tanggal mustahil serta tahun `0000` ditolak sebelum query/action, sementara tanggal tahun empat digit awal tetap dapat diparse.
- Regression tests mencakup tahun kabisat, tanggal invalid, batas tahun, dan format malformed.
- Perubahan berada di PR dan menunggu CI; tidak ada migrasi atau perubahan database production. Browser QA modul absensi tetap menunggu.

### Validasi tahun filter rekap absensi — 2026-11-28
- Parameter bulan pada dashboard dan ekspor kini menolak tahun `0000`, sehingga nilai format-valid di JavaScript tidak diteruskan menjadi tanggal yang tidak valid bagi PostgreSQL.
- Regression tests route ekspor mencakup tahun nol.
- Tidak ada perubahan migrasi/database production.

### Hardening formula injection CSV — 2026-11-28
- Mitigasi formula injection pada ekspor CSV diperluas dari whitespace ASCII menjadi whitespace Unicode, termasuk NBSP, ideographic space, dan BOM sebelum karakter formula.
- Regression unit tests ditambahkan untuk memastikan nilai teks tetap diperlakukan sebagai teks saat dibuka di spreadsheet.
- CI dan browser QA unduhan tetap menunggu hasil verifikasi.

### Validasi payload RPC absensi pada database — 2026-11-28
- RPC `save_class_attendance` diperketat agar payload NULL/non-array, elemen non-object, siswa duplikat, status tidak dikenal, dan catatan lebih dari 500 karakter ditolak walaupun RPC dipanggil langsung.
- Regression tests database mencakup bypass server action untuk kasus payload malformed.
- Migration baru hanya ada di repository/PR; belum diterapkan ke Supabase production. Rekonsiliasi migration history, backup, dan persetujuan tetap wajib.

### Hardening server action absensi guru — 2026-11-28
- Input tanggal kini harus merupakan tanggal kalender nyata; status siswa dibatasi ke nilai domain, ID siswa harus UUID, field siswa duplikat ditolak, dan catatan maksimal 500 karakter.
- Regression test server action guru mencakup validasi input, autentikasi/permission, payload RPC, serta urutan penyimpanan draft sebelum submit.
- Perubahan hanya pada validasi server dan unit tests; tidak ada migrasi atau perubahan database production.

### Hardening validasi lock/unlock absensi — 2026-11-28
- Server action kini menolak nilai `locked` selain literal `true`/`false`, agar input malformed tidak ditafsirkan sebagai unlock.
- Alasan unlock wajib 5–500 karakter; alasan lock opsional dan maksimal 500 karakter.
- Regression test ditambahkan untuk state tidak dikenal dan alasan melebihi batas. Tidak ada perubahan database atau migrasi.

### Pembaruan regression test aksi admin absensi — 2026-11-28
- Branch `test/attendance-admin-actions` menambahkan unit test untuk validasi input, autentikasi, permission, payload RPC, normalisasi alasan koreksi, serta lock/unlock.
- Test ini melengkapi database lifecycle assertions yang sudah ada; tidak mengubah kode produksi atau database.
- Hasil CI PR masih menunggu. Browser QA koreksi dan lock/unlock tetap perlu dilakukan secara terpisah.

### Pembaruan PR #32 dan hardening CSV — 2026-11-28
- PR #32 sudah merged setelah CI #437 hijau; pengujian endpoint ekspor memeriksa BOM dari raw response bytes karena `Response.text()` menghapus BOM saat decoding.
- Tindak lanjut regression coverage CSV pada PR #33: menguji formula prefix `=`, `+`, `-`, dan `@`, termasuk ketika didahului whitespace/control characters serta nilai numerik yang diterima sebagai string.
- Browser QA unduhan CSV dan pencocokan isi file dengan rekap bulan terpilih tetap tertunda.

### Pembaruan PR #31 — 2026-11-28
- Regression test riwayat absensi Portal Siswa sudah merged; akun tertaut hanya membaca riwayat miliknya dan sesi final (`submitted`/`locked`), sedangkan sesi `draft` tidak tampil.
- Merge commit: `6a2b08df11521eb524aa86325570ee3cafedb244`.
- PR #32 menambahkan cakupan unit test route ekspor CSV; hasil CI masih menunggu.
- Browser QA riwayat Portal Siswa, rekap bulanan, dan unduhan CSV tetap terpisah dan belum dikonfirmasi.

# Known Issues, Deferred Tests, and Follow-ups

> Hanya pekerjaan yang masih tertunda atau belum diverifikasi. Portal Siswa dikeluarkan dari daftar uji pendaftaran setelah pengguna mengonfirmasi simulasi pendaftaran berhasil dan dapat login pada 2026-11-27.

**Terakhir diperbarui:** 2026-11-28

### Pembaruan QA menu Kelas — 2026-11-28
- PR #28 sudah merged; pengguna mengonfirmasi browser QA form penempatan siswa aktif pada halaman `/admin/kelas` dan detail rombel berhasil.
- Halaman detail rombel `/admin/kelas/[id]` sekarang menyediakan form penempatan langsung untuk siswa aktif, hanya pada tahun ajaran aktif dan dengan permission `classes:update`, `students:view`, serta `students:update`.
- Setelah penempatan dari detail rombel, pengguna kembali ke rombel yang sama; pesan sukses dan kegagalan ditampilkan pada halaman tersebut.
- Ditemukan dan dibersihkan literal `\\n` sebelum komponen ringkasan di halaman detail kelas. Pemeriksaan source search tidak menemukan literal serupa lain di area menu/halaman Kelas.
- Browser QA PR #28 berhasil menurut konfirmasi pengguna. Tidak ada migrasi atau perubahan database production.


### Pembaruan PR #28 — 2026-11-28
- PR #28 sudah merged ke `main` (merge commit `4dea7b4e7f7d2424b3f77c7cbdc24cf384d7ba12`).
- Pengguna mengonfirmasi seluruh browser QA penempatan siswa aktif dan perbaikan tampilan menu Kelas berhasil.
- Form tersedia di daftar kelas dan detail rombel; pilihan hanya siswa aktif/tidak diarsipkan, dengan validasi permission dan tahun ajaran.
- Tidak ada migrasi atau perubahan database production.

### Temuan browser QA absensi guru — 2026-11-28
- Pengguna berhasil masuk ke `/ruang-guru` melalui undangan admin, tetapi roster absensi kosong pada 2026-11-28.
- Pengguna melaporkan pemilih tanggal selalu kembali ke 2026-11-28 ketika memilih tanggal 21–27 November.
- Audit kode: roster hanya menampilkan rombel yang `class_groups.homeroom_teacher_id` cocok dengan `teacher_user_links.teacher_id` untuk akun login, serta siswa yang masih aktif dan memiliki enrollment aktif.
- Admin dapat memeriksa penugasan melalui **Admin → Kelas → pilih rombel → Edit data kelas → Wali kelas**. Pastikan profil guru yang diundang dipilih dan siswa aktif sudah ditempatkan pada rombel.
- PR #27 perbaikan pemilih tanggal terkontrol dan pesan empty-state sudah merged. Pengguna belum mengonfirmasi browser QA ulang untuk pencatatan absensi guru.
- Status migrasi dasar absensi perlu direkonsiliasi dengan `supabase migration list --remote`: migration rekap bulanan `20261128090000_student_attendance_monthly_summary.sql` sudah dikonfirmasi pengguna deployed, tetapi status remote migration dasar `20261127330000_student_daily_attendance.sql` belum tercatat ulang pada dokumen. Jangan menjalankan SQL/db push tanpa pemeriksaan history, backup, dan persetujuan eksplisit.

### Pembaruan browser QA undangan guru — 2026-11-28
- [x] Happy path: pengguna berhasil membuat undangan, menyelesaikan verifikasi OTP, dan masuk ke `/ruang-guru`.
- [ ] Edge-case browser: token salah/kedaluwarsa/dicabut/dipakai ulang, email berbeda/belum terverifikasi, akun existing-role, tautan duplikat, dan login ulang setelah logout.
- [x] Riwayat Supabase production memuat migration `20261124360000_teacher_account_invitations`; verifikasi versi migration selesai. Browser QA edge-case tetap tertunda.
- Prioritas QA berikutnya berpindah ke modul Absensi guru/admin/siswa, kemudian rekap bulanan dan ekspor CSV.

### Pembaruan PR #24 — 2026-11-28
- PR #24 dokumentasi status regression test undangan guru sudah merged; merge commit `9b880232c038fe96f4141cb5fdcbce9ba6f9e914`.
- Audit statis migrasi undangan guru telah dilakukan. Penerapan production belum diverifikasi dan tidak ada koneksi/perubahan database production.
- Prioritas QA berikutnya: alur undangan guru, lalu absensi guru/admin/siswa. Migrasi production tetap memerlukan pemeriksaan migration history, backup, dan persetujuan eksplisit.

### Pembaruan PR #23 — 2026-11-28
- Regression test guard undangan akun guru sudah merged melalui PR #23; fixture role existing-account diperbaiki agar benar-benar tersimpan sebelum pengujian authenticated.
- Item database regression test ditutup. Browser QA dan verifikasi migrasi production tetap tertunda; tidak ada perubahan database production.

### Pembaruan PR #29 — 2026-11-28
- PR #29 sudah merged ke `main` (merge commit `f45800aeff56e0ca512f9cabd7b506ea1090cad6`); pengguna mengonfirmasi CI #427 hijau.
- Regression test database mencakup siklus guru/admin: roster, draft parsial, submit lengkap, koreksi dan audit, lock/unlock, serta penolakan perubahan setelah submit/lock.
- Tidak ada migrasi baru atau perubahan Supabase production.
- Pekerjaan test berikutnya memperkuat rekap bulanan agar sesi draft terbukti tidak ikut dihitung; browser QA tetap terpisah.

### Pembaruan PR #30 — 2026-11-28
- PR #30 sudah merged ke `main` (merge commit `ca05bf06d12fb2199ec5885b982bc47deaac570f`); pengguna mengonfirmasi PR sukses.
- Rekap bulanan diuji agar sesi draft dan status di dalamnya tidak ikut dihitung.
- Lanjutan test: isolasi riwayat absensi siswa untuk sesi submitted/locked saja; browser QA riwayat Portal Siswa, rekap bulanan, dan ekspor CSV masih menunggu.

## 1. Lifecycle siswa dan kelas

- [x] Uji browser perubahan status siswa menjadi transferred dilaporkan berhasil.
- [ ] Uji alur withdrawn melalui UI dan verifikasi penutupan enrollment, pelepasan kapasitas, serta retensi histori.
- [x] Regression test database penempatan individual: INSERT/UPDATE ditolak tanpa permission `students:view` dan `classes:view`; PR #19 menambahkan guard RLS.
- [x] Browser QA penempatan individual melalui dashboard dan detail rombel; pengguna mengonfirmasi seluruh pengujian PR #28 berhasil.
- [x] Regression test database kenaikan kelas massal: rollback saat kapasitas tidak cukup, penolakan tanpa permission, tingkat tujuan salah, tahun ajaran salah, dan tahun asal tidak aktif; penempatan target tidak berubah pada percobaan yang ditolak.
- [ ] Browser QA kenaikan kelas massal melalui dashboard dengan data uji.
- [x] Regression test database kelulusan massal kelas XII: permission, kelas non-XII, tahun ajaran tidak aktif, tanggal null/tidak valid, rollback tanpa histori parsial, kelulusan sukses, dan penolakan pengulangan.
- [ ] Browser QA kelulusan kelas XII melalui dashboard, termasuk tanggal kelulusan dan riwayat status.
- [x] Regression test database arsip: penolakan untuk siswa dengan penempatan aktif, akun Portal Siswa tertaut, atau undangan aktif; arsip setelah penempatan ditutup tetap mempertahankan enrollment dan histori.
- [x] Riwayat Supabase production memuat migration `20261127320000_student_archive`. Definisi RPC/trigger dan browser QA arsip/pemulihan tetap perlu diuji terpisah; kolom `archived_at` pernah ditambahkan manual.

## 2. Modul Absensi Siswa

- [x] PR #12 sudah merged; CI #367 sukses pada head commit PR (lint, typecheck, unit test, build, database assertions, dan concurrency tests).
- [ ] Browser QA pencatatan guru: roster kelas wali yang benar, draft parsial, submit lengkap, dan pemilihan tanggal hari ini hingga 7 hari sebelumnya. Perbaikan pemilih tanggal telah merged melalui PR #27; verifikasi browser tetap tertunda.
- [x] Browser QA admin: tab Absensi tampil di dashboard dan rekap harian termuat (dikonfirmasi pengguna, 2026-11-28).
- [ ] Browser QA admin lanjutan: koreksi dengan alasan, lock dan unlock.
- [ ] Browser QA Portal Siswa: hanya riwayat siswa yang sedang login yang tampil.
- [x] Riwayat Supabase production memuat `20261127330000_student_daily_attendance` dan `20261128090000_student_attendance_monthly_summary`; rekonsiliasi migration selesai. Browser QA fitur tetap tertunda.
- [x] Rekap bulanan per rombel, filter bulan, distribusi status, dan persentase hadir sudah merged melalui PR #16; pengguna mengonfirmasi migration `20261128090000_student_attendance_monthly_summary.sql` sudah dideploy.
- [ ] Browser QA rekap bulanan: ganti bulan, validasi angka per rombel, dan pastikan draft tidak masuk statistik.
- [x] Ekspor CSV rekap bulanan sudah merged melalui PR #17 (merge commit `081527840df3ac1229af7fdffe1b7d42e031ea5d`); CI hijau dikonfirmasi pengguna.\n- [ ] Browser QA ekspor CSV: unduh dari dashboard, cocokkan isi dengan rekap bulan terpilih, dan buka file pada spreadsheet.
- [ ] Kalender libur dan absensi per mata pelajaran tetap opsi pengembangan berikutnya.

## 3. Undangan akun guru

- [x] Regression test database undangan guru: token dicabut/kedaluwarsa/telah dipakai, email belum diverifikasi, akun sudah memiliki role, dan profil yang sudah tertaut tidak dapat diundang ulang; PR #23 sudah merged dan CI hijau dikonfirmasi pengguna.
- [x] Browser QA happy-path: undangan berhasil dibuat, OTP diverifikasi, dan akun berhasil masuk ke `/ruang-guru` (dikonfirmasi pengguna, 2026-11-28).
- [ ] Browser QA edge-case: token salah/kedaluwarsa/dicabut/dipakai ulang, email berbeda/belum terverifikasi, akun yang sudah memiliki role, tautan duplikat, dan redirect role.
- [ ] Verifikasi migrasi 20261124360000_teacher_account_invitations.sql pada Supabase production.
- Tautan undangan saat ini disalin admin dan dikirim melalui kanal resmi; belum ada email otomatis.

## 4. Cloudflare/OpenNext dan website publik

- [ ] Jalankan preview Worker dan browser QA pada environment yang sesuai.
- [ ] Periksa responsivitas, navigasi, aksesibilitas dasar, gambar/storage, serta halaman publik/admin.
- [ ] Pastikan domain production sama dengan origin redirect Auth.

## 5. CI dan database production

- CI disposable bukan bukti email nyata, browser QA production, atau migrasi sudah diterapkan ke Supabase production.
- Sebelum tindakan database: periksa migration list remote pada project Website Sekolah yang benar, review SQL, pastikan backup, dan minta persetujuan eksplisit.
- Jangan menjalankan SQL manual atau db push jika riwayat migrasi tidak sinkron. Jangan menyentuh project Supabase kedua.

## 6. Aturan menutup item

Pindahkan item dari daftar tertunda hanya setelah ada bukti: hasil browser dari pengguna, output CLI, status CI pada commit yang benar, atau verifikasi konfigurasi. Catat tanggal, environment, hasil, dan cakupan uji. Jangan menghapus jejak kegagalan yang masih relevan.

## Referensi

- Rancangan dan keputusan domain: attendance-module-design.md.
- Catatan serah terima: progress.md.


### Pembaruan 2026-11-28 — Rekap bulanan
- PR #15 dan PR #16 telah merged; pengguna mengonfirmasi CI #375 hijau dan migrasi rekap bulanan sudah dideploy.
- Rekap bulanan dan definisi persentase tidak lagi menjadi pekerjaan implementasi tertunda; browser QA bulan/angka tetap menunggu.
- Ekspor CSV sedang dikerjakan pada branch `feat/attendance-monthly-csv-export`.


### Pembaruan 2026-11-28 — Ekspor CSV dan lifecycle siswa
- PR #17 ekspor CSV sudah merged; pengguna mengonfirmasi CI hijau. Browser QA unduhan dan isi file tetap tertunda.
- Berikutnya ditambahkan regression test database untuk alur withdrawn: penutupan enrollment aktif, pelepasan kapasitas, serta retensi histori.


### Audit lanjutan absensi admin — 2026-11-28
- [x] Perbaikan agar filter tanggal/bulan tetap dipertahankan setelah koreksi atau lock/unlock telah merged melalui PR #45. Browser QA admin lanjutan tetap tertunda.
- Cakupan: mempertahankan filter pada redirect sukses dan gagal, dengan validasi tanggal kalender/bulan; regression test unit ditambahkan.
- CI dan browser QA belum dilakukan. Tidak ada migrasi atau perubahan Supabase production.


### Dashboard Admin dan route publik Siswa/PPDB — 2026-11-28
- [x] PR #46 dashboard admin dan halaman publik `/siswa`, `/ppdb` sudah merged; pengguna mengonfirmasi CI hijau dan browser QA normal.
- Dashboard menggunakan hitungan tabel yang sudah ada dan menghormati permission/RLS; error query tidak ditampilkan sebagai angka nol.
- Halaman publik tidak menampilkan data induk siswa privat. Informasi PPDB tidak mengarang jadwal, kuota, atau persyaratan yang belum dipublikasikan sekolah.
- Regression test khusus penanganan count dashboard sedang ditambahkan pada PR lanjutan. Tidak ada migrasi atau perubahan Supabase production.


### Sinkronisasi status repository dan Supabase — 2026-12-06
- Pemeriksaan migration history production mengonfirmasi teacher invitations (`20261124360000`), student archive (`20261127320000`), daily attendance (`20261127330000`), dan applicant document upload (`20261129160000`) sudah tercatat. Status migration tidak lagi menjadi blocker untuk item-item tersebut.
- PR #27 (date picker guru) dan PR #45 (mempertahankan filter admin setelah aksi) sudah merged; item kode diperbarui, tetapi browser QA terkait tetap belum diklaim selesai.
- PR #56 applicant self-service document upload sudah merged; browser QA nyata masih perlu dilakukan.
- Jangan menandai browser QA selesai hanya karena CI, migration history, atau merge PR sukses. Checklist di atas memisahkan implementasi, penerapan migration, dan verifikasi browser.


### Audit keamanan terfokus Supabase production — 2026-12-06
- [x] Pemeriksaan Security Advisor: tidak ada temuan critical; 7 fungsi anon adalah jalur PPDB/helper Storage yang disengaja dan sudah ditinjau; bucket dokumen PPDB privat, batas file dan tipe MIME sesuai.
- [ ] Aktifkan Leaked Password Protection melalui Supabase Dashboard → Authentication → Settings.
- [ ] Review berkala seluruh SECURITY DEFINER authenticated (40 fungsi) dan dokumentasikan alasan grant per kelompok; jangan revoke massal tanpa pengujian regresi.
- [x] Pastikan tabel internal absensi, undangan guru, upload authorization, rate-limit, dan status event tidak memiliki grant tabel langsung kepada anon/authenticated; akses memakai RPC/policy terkontrol.


### Audit ulang PR #2 — 2026-12-06
- PR #2 feat/student-attendance ditutup karena draft branch sudah 490 commit tertinggal dari main, tidak mergeable, dan migrasi lamanya menduplikasi/mendefinisikan ulang tabel absensi yang sudah ada di production.
- Production sudah memakai attendance_sessions (status draft/submitted/locked), attendance_entries, dan attendance_entry_history melalui migration 20261127330000_student_daily_attendance.
- Jangan menerapkan migration lama 20261124370000_student_attendance.sql: ia mendefinisikan struktur attendance_sessions berbeda serta tabel attendance_records/attendance_change_logs yang tidak sesuai schema aktif.
- Kebutuhan kalender pendidikan yang dikelola admin tetap menjadi pekerjaan tertunda. Implementasi berikutnya harus menambah kalender secara kompatibel di atas schema absensi yang sudah ada, dengan regression test database dan browser QA; jangan mengulang tabel/fungsi fondasi.
