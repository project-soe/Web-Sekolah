import type { Metadata } from "next";
import { Card, CardContent } from "@/components/ui/card";
import { EmptyState, ErrorState } from "@/components/ui/states";
import { Button } from "@/components/ui/button";
import { activateAdminUser, assignAdminRole, removeAdminRole } from "@/features/auth/admin-user-actions";
import { requirePermission } from "@/lib/auth/session";
import { createClient } from "@/lib/supabase/server";

export const metadata: Metadata = { title: "Keanggotaan Admin" };
export const dynamic = "force-dynamic";

const ADMIN_ROLE_SLUGS = ["admin_sekolah", "editor", "operator_ppdb"] as const;

type UserRow = {
  id: string;
  email: string;
  full_name: string | null;
  is_active: boolean;
  deleted_at: string | null;
  created_at: string;
};

type RoleRow = { id: string; slug: string; name: string };
type MembershipRow = { user_id: string; role_id: string; created_at: string };

export default async function AdminUsersPage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string; saved?: string }>;
}) {
  await requirePermission("users:assign_roles");
  const params = await searchParams;
  const supabase = await createClient();

  const [usersResult, rolesResult, membershipsResult] = await Promise.all([
    supabase.from("users")
      .select("id,email,full_name,is_active,deleted_at,created_at")
      .order("email")
      .limit(200),
    supabase.from("roles")
      .select("id,slug,name")
      .order("name"),
    supabase.from("user_roles")
      .select("user_id,role_id,created_at")
      .order("created_at", { ascending: true }),
  ]);

  const hasError = Boolean(usersResult.error || rolesResult.error || membershipsResult.error);
  const users = (usersResult.data ?? []) as UserRow[];
  const roles = (rolesResult.data ?? []) as RoleRow[];
  const memberships = (membershipsResult.data ?? []) as MembershipRow[];
  const roleById = new Map(roles.map((role) => [role.id, role]));
  const membershipsByUser = new Map<string, RoleRow[]>();

  for (const membership of memberships) {
    const role = roleById.get(membership.role_id);
    if (!role) continue;
    const current = membershipsByUser.get(membership.user_id) ?? [];
    current.push(role);
    membershipsByUser.set(membership.user_id, current);
  }

  const adminRoles = roles.filter((role) =>
    ADMIN_ROLE_SLUGS.includes(role.slug as (typeof ADMIN_ROLE_SLUGS)[number]),
  );

  return (
    <div className="flex flex-col gap-6">
      <header>
        <h1 className="text-2xl font-bold">Keanggotaan Admin</h1>
        <p className="mt-1 text-sm text-muted-foreground">
          Atur role Admin Sekolah, Editor, dan Operator PPDB untuk akun yang sudah terdaftar.
        </p>
      </header>

      <Card>
        <CardContent className="p-5">
          <h2 className="font-semibold">Sebelum menambahkan akses</h2>
          <ul className="mt-2 list-disc space-y-1 pl-5 text-sm text-muted-foreground">
            <li>Akun harus dibuat terlebih dahulu di Supabase Authentication.</li>
            <li>Email wajib sudah diverifikasi. Setelah role ditambahkan, aktivasi akun dilakukan terpisah agar akun nonaktif tidak aktif tanpa tindakan eksplisit.</li>
            <li>Role Siswa tetap dikelola melalui Portal Siswa. Akun Guru dibuat melalui undangan Guru dan dapat diberi role admin tambahan jika ditunjuk.</li>
            <li>Role Super Admin tidak dapat ditambah atau dicabut dari halaman ini.</li>
          </ul>
        </CardContent>
      </Card>

      {params.error && (
        <p role="alert" className="rounded-lg border border-danger/30 bg-danger/10 p-3 text-sm text-danger">
          {params.error === "validasi" ? "Data akun atau role tidak valid."
            : params.error === "ditolak" ? "Akses ditolak. Pastikan akun memiliki izin Super Admin dan email target sudah diverifikasi."
            : params.error === "akun" ? "Akun tidak ditemukan atau sudah dihapus."
            : "Perubahan keanggotaan gagal disimpan. Periksa status akun dan coba lagi."}
        </p>
      )}
      {params.saved && (
        <p role="status" className="rounded-lg border border-success/30 bg-success/10 p-3 text-sm">
          {params.saved === "tambah" ? "Keanggotaan admin berhasil ditambahkan."
            : params.saved === "aktifkan" ? "Akun admin berhasil diaktifkan."
            : "Keanggotaan admin berhasil dicabut."}
        </p>
      )}

      {hasError ? (
        <ErrorState title="Gagal memuat daftar pengguna" description="Periksa koneksi database dan izin Super Admin." />
      ) : users.length === 0 ? (
        <EmptyState title="Belum ada akun" description="Akun baru akan muncul setelah dibuat di Supabase Authentication." />
      ) : (
        <Card>
          <CardContent className="overflow-x-auto p-0">
            <table className="w-full min-w-[900px] text-left text-sm">
              <thead className="border-b border-border bg-muted/50 text-muted-foreground">
                <tr>
                  <th className="px-5 py-3 font-medium">Akun</th>
                  <th className="px-5 py-3 font-medium">Status</th>
                  <th className="px-5 py-3 font-medium">Keanggotaan</th>
                  <th className="px-5 py-3 font-medium">Tambah role admin</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-border">
                {users.map((user) => {
                  const userRoles = membershipsByUser.get(user.id) ?? [];
                  const isStudent = userRoles.some((role) => role.slug === "siswa");
                  const hasAdminRole = userRoles.some((role) => ADMIN_ROLE_SLUGS.includes(role.slug as (typeof ADMIN_ROLE_SLUGS)[number]));
                  const availableRoles = adminRoles.filter(
                    (role) => !userRoles.some((assigned) => assigned.id === role.id),
                  );

                  return (
                    <tr key={user.id} className="align-top">
                      <td className="px-5 py-4">
                        <p className="font-semibold">{user.full_name || "Nama belum diisi"}</p>
                        <p className="mt-1 text-xs text-muted-foreground">{user.email}</p>
                      </td>
                      <td className="px-5 py-4">
                        <div className="flex flex-col items-start gap-2">
                          <span className="rounded-full bg-muted px-2.5 py-1 text-xs font-medium">
                            {user.deleted_at ? "Dihapus" : user.is_active ? "Aktif" : "Belum aktif"}
                          </span>
                          {!user.deleted_at && hasAdminRole && !user.is_active && (
                            <form action={activateAdminUser}>
                              <input type="hidden" name="user_id" value={user.id} />
                              <Button type="submit" size="sm" variant="outline">Aktifkan</Button>
                            </form>
                          )}
                        </div>
                      </td>
                      <td className="px-5 py-4">
                        {userRoles.length ? (
                          <div className="flex max-w-sm flex-wrap gap-2">
                            {userRoles.map((role) => (
                              <span key={role.id} className="inline-flex items-center gap-2 rounded-full border border-border px-2.5 py-1 text-xs">
                                {role.name}
                                {ADMIN_ROLE_SLUGS.includes(role.slug as (typeof ADMIN_ROLE_SLUGS)[number]) && (
                                  <form action={removeAdminRole}>
                                    <input type="hidden" name="user_id" value={user.id} />
                                    <input type="hidden" name="role_id" value={role.id} />
                                    <button type="submit" className="font-bold text-danger hover:underline" aria-label={"Cabut role " + role.name + " dari " + user.email}>×</button>
                                  </form>
                                )}
                              </span>
                            ))}
                          </div>
                        ) : <span className="text-muted-foreground">Belum memiliki role</span>}
                      </td>
                      <td className="px-5 py-4">
                        {user.deleted_at || isStudent ? (
                          <span className="text-xs text-muted-foreground">
                            {user.deleted_at ? "Akun dihapus" : "Akun siswa dikelola melalui Portal Siswa"}
                          </span>
                        ) : availableRoles.length === 0 ? (
                          <span className="text-xs text-muted-foreground">Semua role admin tersedia sudah dimiliki</span>
                        ) : (
                          <form action={assignAdminRole} className="flex items-center gap-2">
                            <input type="hidden" name="user_id" value={user.id} />
                            <select
                              name="role_id"
                              required
                              defaultValue=""
                              aria-label={"Pilih role admin untuk " + user.email}
                              className="min-h-10 min-w-44 rounded-lg border border-border bg-background px-3 text-sm"
                            >
                              <option value="" disabled>Pilih role…</option>
                              {availableRoles.map((role) => (
                                <option key={role.id} value={role.id}>{role.name}</option>
                              ))}
                            </select>
                            <Button type="submit" size="sm">Tambah</Button>
                          </form>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </CardContent>
        </Card>
      )}
    </div>
  );
}
