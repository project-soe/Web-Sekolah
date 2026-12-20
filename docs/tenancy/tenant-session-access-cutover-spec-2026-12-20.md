# Spesifikasi Cutover Sesi dan Access Tenant

Tanggal: 2026-12-20  
Status: spesifikasi implementasi berdasarkan source `main`; belum mengubah runtime aplikasi atau otorisasi produksi.

## 1. Tujuan dan batas

Dokumen ini menetapkan kontrak teknis sebelum `getSession()`, route guards, dan pemeriksaan permission berpindah dari RBAC global ke RBAC berbasis membership sekolah.

Keputusan arsitektur yang menjadi dasar:
- Satu database bersama untuk banyak sekolah.
- Hostname terverifikasi hanya mengidentifikasi sekolah publik; hostname tidak memberi membership.
- Permission operasional berasal dari membership aktif dan role yang diberikan pada membership itu.
- Role platform disimpan terpisah di `platform_user_roles`; tidak otomatis menjadi membership atau permission sekolah.
- Sekolah pertama belum dipilih. Tidak ada backfill atau aktivasi tenant dalam pekerjaan ini.

Dokumen ini tidak mengubah source aplikasi, schema produksi, RLS, grants, role assignment, atau data.

## 2. Kondisi source saat ini

### 2.1 Sesi masih global

`src/lib/auth/session.ts`:
- `fetchAccess(supabase)` memanggil `my_access()` tanpa parameter tenant.
- `getSession()` mengambil user melalui `auth.getUser()`, lalu memuat satu access object global.
- Sesi ditolak jika access tidak ada atau `roles.length === 0`.
- `requireAdmin()`, `requireTeacher()`, `requireStudent()`, dan `requirePermission()` membuat keputusan dari role/permission global.

`src/lib/rbac/access.ts`:
- `Access` hanya berisi `is_super_admin`, `roles`, dan `permissions`.
- `can()` mengizinkan tindakan jika `is_super_admin` atau permission terdapat di array global.

### 2.2 Helper tenant tersedia tetapi belum menjadi sumber sesi

`src/lib/tenancy/request-context.ts` menyediakan `getCurrentSchoolContext()` dengan React `cache()` dan Next.js `headers()`. Ia memanggil resolver server-side dan saat ini sengaja opt-in.

`src/lib/tenancy/resolve-school.ts`:
- menormalisasi hostname;
- memanggil `resolve_school_by_hostname` melalui public Supabase client;
- menerima tepat satu hasil yang lolos schema;
- mengembalikan `null` jika resolver gagal.

RPC `my_school_access(p_school_id)` mengembalikan `school_id`, identitas sekolah, `membership_id`, roles dan permissions dari membership aktif milik `auth.uid()`. RPC mengembalikan `NULL` jika user bukan anggota aktif sekolah tersebut.

RPC `has_school_permission(p_school_id, p_permission_code)` melakukan pemeriksaan permission yang sama di database. Keduanya tidak membaca `platform_user_roles` sebagai jalan pintas.

### 2.3 Sumber platform belum dipindahkan

`is_super_admin()`, `has_permission(text)`, dan `my_access()` lama membaca `user_roles`. Tabel `platform_user_roles` masih merupakan fondasi terpisah dan belum menjadi sumber otorisasi aktif. Jangan memindahkan assignment sebelum helper platform dan seluruh pemanggilnya dipindahkan serta diuji.

## 3. Kontrak access object yang dituju

Access object tenant harus memuat sekurang-kurangnya:
- `userId`: dari `auth.getUser()`, bukan input form atau header;
- `schoolId`, `schoolSlug`, `schoolName`: hasil resolver server-side;
- `membershipId`: hasil `my_school_access`;
- `roles[]` dan `permissions[]`: hanya dari membership sekolah tersebut;
- `isPlatformAdmin`: hanya dari helper platform yang telah dipindah ke `platform_user_roles`, tidak diturunkan dari role membership.

Aturan:
1. Jangan menerima `school_id` dari query string, form, cookie buatan klien, atau parameter server action sebagai bukti otorisasi.
2. Tenant aktif berasal dari hostname tepercaya yang diselesaikan di server. Jika kelak tersedia pemilih sekolah untuk user multi-sekolah, pilihan harus diverifikasi terhadap membership aktif di database pada setiap request.
3. Hostname yang tidak terdaftar, pending, disabled, atau sekolah tidak aktif menghasilkan tenant context kosong.
4. Tenant context kosong berarti request tenant-scoped ditolak tertutup; tidak boleh fallback ke `my_access()`.
5. Resolver sukses tidak berarti user memiliki akses. `my_school_access(school_id)` harus berhasil dan menghasilkan membership aktif.
6. Permission hanya berlaku dalam `schoolId` yang melekat pada access object.
7. Platform role bukan school role. Akses dukungan platform ke tenant, bila diperlukan, harus menjadi jalur eksplisit, terbatas waktu, beralasan, dan diaudit.

Schema Zod untuk access object harus memvalidasi UUID dan tipe seluruh field. Respons RPC `null`, error, data malformed, atau school ID yang tidak sama dengan tenant context harus menghasilkan kegagalan sesi tenant, bukan access parsial.

## 4. Pemisahan sesi autentikasi dan sesi tenant

Satu akun dapat memiliki lebih dari satu membership. Karena itu, identitas login tidak boleh disamakan dengan satu tenant.

Kontrak yang disarankan:
- `getAuthenticatedUser()`: memvalidasi user Auth aktif dan profil `users` tidak dinonaktifkan/dihapus.
- `getCurrentSchoolContext()`: mengidentifikasi tenant dari hostname atau pilihan sekolah yang diverifikasi.
- `getSchoolSession()`: menggabungkan user + tenant context + hasil `my_school_access(school_id)`.
- `getPlatformSession()`: memeriksa role platform melalui helper platform yang sumber kebenarannya sudah dipindah.

Nama di atas adalah kontrak desain; jangan menganggap fungsi tersebut sudah ada.

Sesi tenant dan sesi platform harus mempunyai guard yang berbeda. `requireSchoolPermission(code)` memeriksa permission pada tenant yang terikat. `requirePlatformRole(code)` hanya memeriksa kapabilitas platform yang eksplisit. Hindari satu boolean super-admin yang secara implisit melewati seluruh pemeriksaan tenant.

## 5. Aturan cache dan request context

React `cache()` pada helper yang diperiksa adalah memoization request/render, bukan persistent cache. Walau demikian:
- cache access harus bergantung pada request context yang sama;
- jangan membuat module-level mutable variable untuk tenant aktif;
- jangan menyimpan hasil tenant di cache lintas request tanpa `school_id` sebagai bagian key;
- jangan memakai satu session object global untuk dua hostname dalam render yang sama;
- error resolver atau RPC tidak boleh menghasilkan hasil cache berupa akses global.

Jika nanti ada persistent cache untuk query data, key wajib memuat `school_id` immutable dan invalidasi harus tenant-scoped.

## 6. Transisi route guards dan permission API

Migrasi harus bertahap dan eksplisit:
- `requirePermission(code)` lama tetap hanya untuk jalur legacy yang belum dipotong dan tidak boleh dipakai pada tenant aktif.
- Tambahkan API baru dengan nama yang jelas, misalnya `requireSchoolPermission(code)`.
- Ubah route, server component, server action, dan query tenant per modul hanya setelah modul tersebut sudah menggunakan tenant-scoped query/RPC dan policy yang sesuai.
- Jangan mengubah `can()` global menjadi tenant-aware dengan optional `schoolId` yang boleh kosong; pola optional ini mudah menyebabkan fallback global.
- Komponen navigasi harus menerima access object dari guard yang sama, bukan memuat role global sendiri.
- Redirect UI bukan kontrol keamanan; server action, RPC, RLS, dan Storage tetap wajib menegakkan tenant boundary.

## 7. Administrasi anggota dan role

Aksi saat ini pada `src/features/auth/admin-user-actions.ts` memanggil `admin_assign_user_role(p_user_id,p_role_id)` dan `admin_remove_user_role(...)`. Keduanya mengubah role global.

Target tenant harus:
- mengelola `school_memberships` dan `school_membership_roles`;
- mengikat operasi ke `school_id` dari school session server-side;
- menggunakan `membership_id` dan `role_id`, bukan menerima school target yang dipercaya dari form;
- memvalidasi permission actor di sekolah yang sama;
- memvalidasi bahwa role yang diberikan adalah role sekolah yang boleh dipakai;
- mencatat actor, school, target membership, perubahan, dan hasil;
- tidak mengaktifkan akun global sebagai efek samping assignment membership.

Halaman pengguna yang saat ini membaca `user_roles` harus dipisah menjadi administrasi anggota sekolah dan administrasi platform. Jangan menampilkan assignment global sebagai membership sekolah.

## 8. Matriks perilaku yang wajib

| Kondisi | Hasil yang diwajibkan |
|---|---|
| Auth user tidak ada | Tidak ada sesi |
| User tidak aktif atau dihapus | Tidak ada sesi |
| Hostname tidak terverifikasi | Tidak ada school session |
| Sekolah tidak aktif | Tidak ada school session |
| User tidak punya membership pada sekolah hostname | Tidak ada school session |
| Membership invited, suspended, atau revoked | Tidak ada school session |
| Membership aktif tanpa role | Sesi tenant terbatas/tidak berhak melakukan aksi; perilaku halaman harus eksplisit |
| Permission ada hanya di Sekolah A | Tidak berlaku di Sekolah B |
| User punya role berbeda di dua sekolah | Tiap request hanya memuat role tenant yang terpilih |
| Platform-only user | Tidak otomatis menjadi anggota sekolah |
| School-only admin | Tidak mendapat permission platform |
| Platform support | Tidak otomatis mendapat seluruh permission tenant |
| Resolver/RPC error atau payload malformed | Fail closed; tidak fallback ke RBAC global untuk tenant route |

## 9. Rencana implementasi dengan gerbang

### Tahap A — kontrak dan tes
1. Pertahankan tes dua sekolah helper RBAC yang sudah ada.
2. Tambahkan test schema parsing untuk hasil RPC valid, null, malformed, dan school ID mismatch.
3. Tambahkan test status membership invited/suspended/revoked dan user disabled/deleted.
4. Tambahkan test user yang memiliki dua membership dengan permission berbeda.
5. Tetapkan keputusan produk: hostname-only untuk fase awal atau pemilih sekolah untuk user multi-sekolah.

### Tahap B — helper platform
1. Audit seluruh pemanggil `is_super_admin()`, `has_permission()`, dan `my_access()`.
2. Implementasikan helper platform berbasis `platform_user_roles` dalam perubahan terpisah.
3. Tetapkan semantik `super_admin`, `superadmin`, dan `platform_support`.
4. Uji bahwa role sekolah tidak memperoleh akses platform dan platform support tidak memperoleh akses tenant implisit.
5. Jangan memindahkan assignment produksi sebelum hasil audit akun disetujui.

### Tahap C — tenant session paralel
1. Tambahkan schema Zod dan helper `getSchoolSession()` tanpa mengganti `getSession()` lama.
2. Gunakan `getCurrentSchoolContext()` dan `my_school_access()` server-side.
3. Tambahkan guard `requireSchoolPermission()` dan `requirePlatformRole()`.
4. Tambahkan unit/integration tests tanpa tenant, tanpa membership, dan dua tenant.
5. Pastikan route legacy tetap tidak mengklaim tenant aktif.

### Tahap D — migrasi modul per modul
Urutan kandidat setelah query/RPC/RLS tiap modul siap:
1. identitas sekolah dan pengaturan;
2. konten publik dan media;
3. guru, siswa, kelas, tahun ajaran;
4. absensi;
5. portal siswa dan ruang guru;
6. PPDB;
7. log aktivitas dan administrasi pengguna.

Jangan memigrasikan guard suatu modul sebelum seluruh jalur baca/tulis dan policy modul itu sudah tenant-scoped. PPDB publik perlu tenant resolver terverifikasi, tetapi submission tetap tidak memberi membership kepada pengunjung.

### Tahap E — cutover
Cutover hanya boleh setelah:
- seluruh tenant routes tidak lagi memanggil global `my_access()`;
- seluruh server action/RPC memvalidasi school ownership;
- RLS permissive policy lama sudah diganti atau dibatasi secara benar;
- Storage policy dan object ownership siap;
- dua-school IDOR tests lulus pada query, mutation, RPC, dan Storage;
- legacy ownership ledger disetujui dan backup restore-tested;
- rollback plan dan observability tersedia.

Baru setelah itu jalur global RBAC untuk operasional sekolah dapat dipensiunkan. Jangan menghapus `user_roles` atau helper global selama masih ada pemanggil yang belum dimigrasikan.

## 10. Acceptance tests sebelum tenant session dipakai

- User A di host Sekolah A memperoleh hanya roles/permissions A.
- User A mencoba mengirim school ID B melalui form/header/query dan tetap tidak memperoleh access B.
- User A yang memiliki membership A dan B mendapat access sesuai hostname/pemilih tervalidasi, bukan gabungan permission.
- User tanpa membership pada hostname sekolah gagal tertutup.
- Membership nonaktif dan user nonaktif gagal tertutup.
- Resolver dan RPC error tidak fallback ke access global.
- Role platform tidak muncul di roles sekolah.
- Role sekolah tidak membuat `isPlatformAdmin` true.
- Session cache tidak membawa permission dari request tenant sebelumnya.
- Semua server action dan RPC memeriksa school ID terhadap konteks yang tepercaya.
- Direct Data API dan Storage tidak dapat melewati boundary melalui policy permissive lama.
- Seluruh test berjalan di CI dengan database ephemeral dan dua tenant.

## 11. Larangan sampai gerbang selesai

- Jangan memilih atau membuat sekolah pertama.
- Jangan mengisi `school_id` pada data legacy.
- Jangan memindahkan role dari `user_roles` ke membership/platform.
- Jangan mengganti `is_super_admin()` atau `my_access()` di produksi tanpa audit semua pemanggil.
- Jangan mengaktifkan resolver secara global atau mengubah routing host.
- Jangan menambah policy permissive tenant sambil membiarkan policy global lama yang membuka akses.
- Jangan menganggap CI test helper sebagai bukti bahwa seluruh aplikasi sudah tenant-safe.

## 12. Dampak perubahan ini

Spesifikasi ini bersifat dokumentasi. Tidak ada perubahan production Supabase, GitHub Actions secrets, Worker routing, app runtime, role assignment, school/domain/membership, data, RLS, grants, atau Storage.
