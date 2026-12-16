# Stage 1 — Identitas Tenant, Domain, dan Membership

Status: rancangan untuk ditinjau; **belum merupakan migrasi yang boleh diterapkan ke production**.

## Tujuan

Membangun fondasi identitas multi-tenant pada satu Supabase project. Satu akun Auth global dapat menjadi anggota beberapa sekolah dan mempunyai role berbeda pada tiap sekolah. Hostname hanya memilih tenant; hostname tidak pernah menjadi bukti otorisasi.

Tahap ini bersifat additive. Tabel dan helper baru dibuat terlebih dahulu tanpa memindahkan role lama, mengubah RLS tabel operasional, mengubah Auth, atau memindahkan objek Storage.

## Model data target

### `schools`

Satu baris per tenant.

- `id uuid primary key`.
- `slug text not null unique`, lowercase dan stabil untuk subdomain/URL internal.
- `name text not null`.
- `status text not null`: `provisioning`, `active`, `suspended`, `archived`.
- `created_at`, `updated_at`.
- Unique key tambahan `(id)` tetap tersedia untuk composite FK dari tabel tenant.

Jangan menjadikan nama sekolah, NPSN, atau domain sebagai primary key. Domain dan identitas administratif dapat berubah.

### `school_domains`

Satu sekolah dapat mempunyai beberapa hostname (domain utama, www, atau domain lama selama masa transisi).

- `id uuid primary key`, `school_id uuid not null references schools(id)`.
- `hostname text not null unique`: hostname saja, lowercase, tanpa skema, port, path, query, atau trailing dot. Normalisasi IDN menjadi punycode dilakukan sebelum penyimpanan.
- `status text not null`: `pending`, `verified`, `disabled`.
- `verification_token_hash text` dan `verification_method text`; jangan simpan token verifikasi plaintext.
- `verified_at timestamptz`, `is_primary boolean not null default false`, timestamps.
- Partial unique index: maksimal satu domain primary per sekolah.
- Constraint: domain berstatus verified harus memiliki `verified_at`.

Hanya domain berstatus verified yang boleh dipakai resolver publik. Verifikasi domain harus membuktikan kontrol DNS/HTTP dan dilakukan di server. Jangan mempercayai `Host`, `Origin`, `school_settings.website`, atau slug yang dikirim browser sebagai otorisasi.

### `school_memberships`

Relasi identitas global ke sekolah.

- `id uuid primary key`, `school_id uuid not null`, `user_id uuid not null references users(id)`.
- `status text not null`: `invited`, `active`, `suspended`, `revoked`.
- `invited_by uuid references users(id)`, `joined_at timestamptz`, timestamps.
- `unique (school_id, user_id)` dan `unique (school_id, id)`.

Status membership harus aktif sebelum permission sekolah dapat diberikan. User dapat memiliki banyak membership tanpa membuat akun Auth duplikat.

### `school_membership_roles`

Role sekolah melekat pada membership, bukan langsung pada user.

- `school_id uuid not null`, `membership_id uuid not null`, `role_id uuid not null references roles(id)`.
- `assigned_by uuid references users(id)`, `created_at timestamptz`.
- Primary key `(school_id, membership_id, role_id)`.
- Composite FK `(school_id, membership_id)` → `school_memberships(school_id, id)`.
- Role `super_admin` tidak boleh ditetapkan melalui tabel ini. Role tersebut adalah role platform, bukan role sekolah.

Katalog `roles`, `permissions`, dan `role_permissions` dapat tetap global sebagai template. Penugasan aktual selalu melalui membership.

### `platform_user_roles`

Akses operator platform dipisahkan dari admin sekolah.

- `user_id uuid references users(id)`, `role_code text`, `assigned_by uuid references users(id)`, `created_at timestamptz`.
- Primary key `(user_id, role_code)`.
- Tahap implementasi harus membatasi `role_code` pada daftar role platform eksplisit, misalnya `super_admin` dan `platform_support`.
- Akses support ke tenant wajib dicatat dengan actor, tenant, alasan, waktu mulai/selesai, dan tindakan; jangan menganggap support sebagai admin sekolah permanen.

## RLS dan privilege pada tahap fondasi

- Aktifkan RLS pada semua tabel baru.
- Pada migrasi fondasi, jangan memberikan privilege tabel kepada `anon` atau `authenticated` dan jangan membuat policy aplikasi yang terlalu luas.
- Operasi provisioning, verifikasi domain, undangan, dan assignment role dilakukan melalui jalur server tepercaya yang memvalidasi actor dan status.
- Jangan mengaktifkan `FORCE ROW LEVEL SECURITY` secara massal tanpa menguji fungsi `SECURITY DEFINER`, trigger, dan service role.
- Jangan membuat fungsi `SECURITY DEFINER` baru yang dapat dieksekusi `PUBLIC`; revoke default execute dan berikan grant minimum.
- Semua helper tenant berikutnya harus menerima konteks tenant yang eksplisit dan memeriksa membership aktif dari database. Konteks tenant dari browser saja tidak cukup.

## Transisi dari RBAC lama

Pada tahap fondasi, `user_roles` tetap utuh dan menjadi sumber akses aplikasi lama sampai cutover teruji.

Jangan menyalin seluruh `user_roles` secara otomatis ke setiap sekolah. Itu akan memberi role global kepada user pada tenant yang tidak semestinya. Sebelum backfill membership, pemilik sistem harus menentukan tenant existing yang mewakili data sekolah saat ini dan melakukan pemetaan per akun berdasarkan bukti hubungan yang ada.

Pemetaan awal wajib membedakan:
- `super_admin` → `platform_user_roles`, tidak pernah ke membership sekolah.
- `admin_sekolah`, `editor`, `operator_ppdb`, `guru`, `siswa` → hanya membership sekolah yang telah diverifikasi.
- Akun tanpa hubungan sekolah yang dapat dibuktikan → tidak diberi membership otomatis; masuk antrean review.

Setelah semua assignment diverifikasi dan aplikasi sudah memakai RBAC scoped, barulah migrasi terpisah dapat menonaktifkan jalur global lama.

## Urutan implementasi

1. **Stage 1A — schema additive**: buat lima tabel di atas, constraint, indeks, komentar, RLS, dan privilege minimum. Belum ada backfill.
2. **Stage 1B — fixture dan tes isolasi**: tambahkan dua sekolah, dua membership, dan role berbeda dalam database ephemeral GitHub Actions.
3. **Stage 1C — tenant context helpers**: resolver hostname server-side dan helper membership/permission scoped; belum mengubah semua route.
4. **Stage 1D — mapping tenant existing**: inventaris akun dan data sekolah existing, dry-run mapping, laporan jumlah baris yang akan terhubung, tanpa mutasi production sampai backup restore-tested.
5. **Stage 2 — data boundary**: tambah `school_id` ke tabel operasional bertahap, composite FK, unique constraint per sekolah, backfill terverifikasi, lalu RLS.
6. **Tahap selanjutnya**: tenant-aware RPC, undangan, PPDB, Storage path/policy, dan migrasi UI/query.

## Acceptance tests wajib

Tes berjalan pada PostgreSQL ephemeral CI, bukan database production.

1. Satu user dapat memiliki membership aktif di Sekolah A dan Sekolah B.
2. User hanya memiliki role admin di A dan role guru di B; permission A tidak berlaku di B.
3. Membership suspended/revoked tidak memberikan permission walaupun role assignment masih ada.
4. Membership dari A tidak dapat dipakai untuk membuat role assignment dengan `school_id` B (composite FK harus menolak).
5. Domain hostname yang sama tidak dapat diklaim dua sekolah.
6. Domain pending/disabled tidak dapat dipilih sebagai domain tenant aktif.
7. Maksimal satu domain primary per sekolah.
8. Role `super_admin` ditolak pada `school_membership_roles` dan hanya dapat diberikan melalui mekanisme platform.
9. User yang tidak memiliki membership tidak dapat memperoleh konteks sekolah hanya dengan mengirim slug atau hostname.
10. Semua tabel baru RLS-enabled; tidak ada akses langsung `anon`/ `authenticated` sampai policy/grant yang teruji ditambahkan.

## Batas keselamatan

- Tidak ada perubahan DDL/DML pada Supabase production dari PR rancangan ini.
- Tidak ada migration repair, Auth mutation, Storage mutation, atau deployment.
- Sebelum backfill: backup production terbaru harus selesai, integritas archive diverifikasi, dan restore test dilakukan pada lingkungan terpisah.
- Migration harus dibuat menggunakan `supabase migration new <name>` pada lingkungan kerja repo agar format timestamp dihasilkan CLI; jangan menebak timestamp atau menerapkan migration langsung ke production untuk mengujinya.
