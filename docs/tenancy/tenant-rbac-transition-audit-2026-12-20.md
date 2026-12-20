# Audit Transisi RBAC Global ke Membership Sekolah

Tanggal audit: 2026-12-20  
Status: audit read-only dan rancangan transisi; bukan izin backfill atau cutover.

## Ringkasan

Model RBAC lama masih menjadi sumber otorisasi aktif aplikasi. Fondasi membership sekolah sudah tersedia, tetapi belum dipakai sebagai sumber sesi/permission aplikasi. Karena itu, tenant belum boleh diaktifkan dan role global belum boleh dinyalakan sebagai membership tenant secara massal.

Temuan produksi:
- `user_roles`: 10 assignment pada 5 akun.
- `roles`: 7 katalog role; 6 role memiliki assignment atau merupakan role legacy yang dikenal.
- Assignment menurut role: `admin_sekolah` 1, `editor` 1, `guru` 2, `operator_ppdb` 3, `siswa` 2, `super_admin` 1. Role `superadmin` ada di katalog tetapi tidak memiliki assignment.
- `school_memberships`, `school_membership_roles`, dan `platform_user_roles`: masing-masing 0 baris.
- Katalog permission berisi 130 kode. Jumlah permission pada template: Admin Sekolah 58, Editor 36, Guru 6, Operator PPDB 8, Siswa 1, Super Admin 0, Super Administrator 0.
- Tidak ada mutasi database, assignment role, perubahan RLS, grant, atau deployment dalam audit ini.

## Model yang sudah ada

### RBAC global lama

- `roles`, `permissions`, dan `role_permissions` adalah katalog global.
- `user_roles(user_id, role_id)` menetapkan role langsung pada identitas global.
- `has_permission(text)` membaca `user_roles` dan `role_permissions` tanpa konteks sekolah.
- `is_super_admin()` memeriksa role global dengan slug `super_admin`.
- `my_access()` mengembalikan roles dan permissions global.
- `src/lib/auth/session.ts` memanggil `my_access()`; `src/lib/rbac/access.ts` mengizinkan tindakan jika `is_super_admin` atau permission ada dalam daftar global.
- Banyak route dan server action masih memakai `requirePermission()` / `can()` berbasis sesi global.

### Fondasi tenant

- `school_memberships` menghubungkan user global ke sekolah dan memiliki status membership.
- `school_membership_roles` menghubungkan role ke membership dengan `school_id` dan composite FK.
- `platform_user_roles` terpisah dari membership sekolah.
- `my_school_access(school_id)` mengembalikan role/permission dari membership aktif.
- `has_school_permission(school_id, permission)` memeriksa membership aktif di sekolah yang diminta.
- Trigger `prevent_platform_role_in_school_membership` menolak slug platform `super_admin`, `superadmin`, dan `platform_support` pada assignment membership.
- Semua fondasi ini masih additive; helper tenant belum menjadi sumber sesi aplikasi.

## Matriks transisi role

| Role lama | Jumlah assignment | Tujuan target | Perlakuan |
|---|---:|---|---|
| `super_admin` | 1 | `platform_user_roles` | Role platform saja. Tidak pernah disalin ke membership sekolah. Perlu migrasi terverifikasi dan pembuktian bahwa helper platform membaca tabel target. |
| `admin_sekolah` | 1 | `school_membership_roles` | Kandidat role sekolah; hanya dipetakan ke sekolah yang dibuktikan dan disetujui. |
| `editor` | 1 | `school_membership_roles` | Kandidat role sekolah; jangan diasumsikan sekolahnya dari nama role atau email. |
| `operator_ppdb` | 3 | `school_membership_roles` | Kandidat role sekolah; hubungan setiap akun dengan sekolah dan lingkup tugas harus diverifikasi. |
| `guru` | 2 | `school_membership_roles` | Kandidat role sekolah, tetapi harus konsisten dengan `teacher_user_links` dan data guru. |
| `siswa` | 2 | `school_membership_roles` | Kandidat role sekolah, tetapi harus konsisten dengan `student_portal_accounts` dan data siswa. |
| `superadmin` | 0 | review | Alias platform di katalog dan `platform_user_roles` allowlist; jangan beri assignment otomatis. Putuskan apakah alias dipertahankan atau dihapus setelah dependency audit. |

Jumlah di atas adalah agregat, bukan pemetaan akun. Tidak ada identitas personal yang dicantumkan pada dokumen ini.

## Temuan risiko dan gap implementasi

### 1. Cutover aplikasi belum dilakukan

`getSession()` masih memanggil `my_access()`, bukan konteks tenant + `my_school_access()`. Akibatnya permission global lama masih dapat meloloskan tindakan yang seharusnya dibatasi per sekolah setelah data tenant mulai diaktifkan.

Syarat cutover:
- Sesi harus membawa tenant aktif yang diselesaikan server-side dari hostname terverifikasi atau pemilih sekolah yang tervalidasi.
- Role dan permission harus dimuat untuk membership aktif pada sekolah itu.
- Semua route, server action, RPC, query, dan komponen navigasi harus menggunakan access object tenant-scoped.
- Tidak boleh ada fallback diam-diam ke `my_access()` ketika tenant context tidak tersedia atau helper gagal.
- Cache sesi harus request-scoped dan menyertakan school context; tidak boleh memakai cache lintas tenant.

### 2. Platform role belum menjadi sumber kebenaran baru

`is_super_admin()` saat ini masih membaca `user_roles` dan `roles.slug='super_admin'`, bukan `platform_user_roles`. Tabel platform baru masih kosong. Memindahkan assignment tanpa mengubah dan menguji helper platform dapat menghilangkan akses operator platform atau membuat dua sumber otorisasi yang berbeda.

Syarat:
- Tentukan satu sumber kebenaran platform, yaitu `platform_user_roles`.
- Perbarui helper platform secara terpisah dan uji bahwa role sekolah tidak dapat memperoleh hak platform.
- Jangan menganggap `platform_support` setara dengan `super_admin`; akses support harus sempit, sementara, punya alasan, dan tercatat.
- `superadmin` (tanpa underscore) harus diselesaikan sebagai alias/legacy catalog value sebelum migrasi assignment.

### 3. Role template global dan permission

Saat ini `school_membership_roles.role_id` menunjuk katalog `roles` global dan `role_permissions` global. Ini cocok jika setiap sekolah menggunakan template permission yang sama dan hanya assignment-nya yang scoped. Ini belum mendukung modifikasi permission per sekolah tanpa mempengaruhi sekolah lain.

Rekomendasi desain awal:
- Pertahankan `roles`, `permissions`, dan `role_permissions` sebagai katalog/template platform yang dikendalikan migrasi.
- Assignment pengguna tetap melalui `school_membership_roles`.
- Jangan izinkan sekolah mengedit `role_permissions` global.
- Jika produk kelak memerlukan role custom atau permission berbeda per sekolah, desain tabel tenant-scoped terpisah (mis. `school_role_permissions`) dengan composite FK dan uji isolasi; jangan mengubah template global menjadi mutable tenant data.

### 4. Admin pengguna lama masih global

Halaman `src/app/admin/pengguna/page.tsx` membaca `user_roles` tetapi menamai hasilnya sebagai keanggotaan. Aksi `src/features/auth/admin-user-actions.ts` memanggil `admin_assign_user_role` dan `admin_remove_user_role` yang mengubah role global berdasarkan user dan role ID, tanpa parameter sekolah atau validasi membership tenant.

UI dan RPC tersebut harus diganti menjadi pengelolaan anggota sekolah yang eksplisit:
- daftar anggota hanya dari membership sekolah aktif yang sedang dipilih;
- assignment dan pencabutan role memakai `membership_id` + `school_id`;
- actor harus memiliki permission pengelolaan anggota pada sekolah yang sama;
- target tidak dapat dipindah ke sekolah lain dengan mengubah input;
- aktivasi akun global tidak boleh dilakukan sebagai efek samping pemberian role sekolah.

### 5. Helper tenant dan role platform

Helper `has_school_permission` hanya mengizinkan permission yang berasal dari role yang ditetapkan pada membership aktif; ia tidak memberi akses tenant otomatis kepada platform role. Pertahankan pemisahan ini. Jika dukungan platform perlu akses tenant, bangun jalur impersonation/support eksplisit dengan alasan, masa berlaku, audit log, dan permission minimum, bukan menambahkan platform role ke membership.

### 6. RLS dan fungsi privileged

Kebijakan lama pada tabel katalog dan `user_roles` menggunakan `has_permission()`, yaitu helper global. Kebijakan tenant baru tidak otomatis meniadakan kebijakan permissive lama karena PostgreSQL menggabungkan policy permissive dengan OR.

Sebelum cutover:
- ganti atau susun ulang policy lama agar keputusan akses benar-benar tenant-scoped;
- periksa grant tabel, RLS, `SECURITY DEFINER`, execute privilege, dan semua RPC yang mengelola role;
- jangan mengandalkan penyembunyian UI;
- uji langsung dengan JWT user A, user B, user tanpa membership, membership suspended/revoked, dan platform-only user.

## Mapping yang tidak boleh dilakukan otomatis

Jangan:
- menyalin semua role lama ke semua sekolah;
- menganggap semua 10 assignment milik satu tenant tanpa bukti;
- menganggap role `guru` atau `siswa` cukup sebagai bukti relasi ke record guru/siswa;
- menganggap role `admin_sekolah`, `editor`, atau `operator_ppdb` menentukan sekolah dari nama, email, atau aktivitas;
- menyalin `super_admin` ke `school_membership_roles`;
- memindahkan role global sebelum sesi aplikasi, UI, RPC, RLS, dan rollback siap.

Mapping akun harus disimpan dalam ledger privat terbatas, memuat sumber bukti, reviewer, status persetujuan, target school, target membership, dan checksum. Jangan menaruh email atau UUID pengguna dalam dokumen publik.

## Urutan implementasi yang direkomendasikan

1. Tetapkan semantik role platform `super_admin`, `platform_support`, dan alias `superadmin`.
2. Tetapkan role sekolah yang didukung dan apakah role template global immutable cukup untuk versi awal.
3. Tambahkan tes database dua sekolah untuk helper membership, role assignment, dan pemisahan platform.
4. Implementasikan tenant-aware session/access object tanpa mematikan RBAC lama.
5. Migrasikan server actions, route guards, RPC, admin-user UI, dan semua permission check secara bertahap.
6. Ganti policy permissive global dan uji akses langsung melalui Data API/Storage.
7. Siapkan mapping ledger privat dan dry-run agregat; jangan backfill sampai sekolah pertama dan pemilik datanya disetujui.
8. Setelah backup restore-tested, lakukan backfill idempotent dalam migration terpisah; verifikasi hitungan dan checksum.
9. Cutover dengan rollback plan; baru setelah periode stabil, cabut jalur global lama.

## Acceptance tests wajib

- User dengan admin di Sekolah A tidak memperoleh permission admin di Sekolah B.
- User dapat memiliki role berbeda pada dua sekolah tanpa role global bocor.
- Membership invited/suspended/revoked tidak memberikan permission.
- User tanpa membership tidak mendapat tenant context dengan memalsukan hostname atau `school_id`.
- Role platform tidak dapat dimasukkan ke membership.
- Role sekolah tidak dapat memperoleh akses platform.
- Platform support tidak otomatis memiliki semua permission tenant.
- Sesi tanpa tenant context gagal tertutup dan tidak fallback ke `my_access()`.
- Assignment dan revoke role harus memeriksa actor permission di sekolah yang sama.
- Perubahan role di satu sekolah tidak mengubah permission sekolah lain.
- RLS permissive policy lama tidak dapat memberi akses lintas sekolah.
- Semua test berjalan di PostgreSQL ephemeral CI dengan dua tenant dan beberapa user; tidak menggunakan production fixtures.

## Batas keselamatan audit

Dokumen ini tidak membuat sekolah, domain, membership, atau role assignment. Tidak ada `school_id` backfill, perubahan `user_roles`, migrasi Auth, perubahan RLS/grant/RPC/Storage, atau cutover aplikasi. Sekolah pertama belum ditentukan. Audit ini bukan persetujuan untuk memilih sekolah atau mengklaim data legacy.
