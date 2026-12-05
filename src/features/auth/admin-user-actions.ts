"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { logActivity } from "@/lib/activity/log";
import { requirePermission } from "@/lib/auth/session";
import { createClient } from "@/lib/supabase/server";

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function getIds(formData: FormData) {
  const userId = String(formData.get("user_id") ?? "");
  const roleId = String(formData.get("role_id") ?? "");
  if (!UUID_PATTERN.test(userId) || !UUID_PATTERN.test(roleId)) return null;
  return { userId, roleId };
}

export async function assignAdminRole(formData: FormData): Promise<void> {
  const ids = getIds(formData);
  if (!ids) redirect("/admin/pengguna?error=validasi");

  await requirePermission("users:assign_roles");
  const supabase = await createClient();
  const { error } = await supabase.rpc("admin_assign_user_role", {
    p_user_id: ids.userId,
    p_role_id: ids.roleId,
  });

  if (error) {
    console.error("[admin:users] Role assignment failed:", error.code);
    redirect("/admin/pengguna?error=" + (error.code === "42501" ? "ditolak" : error.code === "P0002" ? "akun" : "simpan"));
  }

  await logActivity(supabase, {
    action: "create",
    module: "users",
    entityType: "user",
    entityId: ids.userId,
    summary: "Menambahkan keanggotaan admin",
  });
  revalidatePath("/admin/pengguna");
  redirect("/admin/pengguna?saved=tambah");
}

export async function removeAdminRole(formData: FormData): Promise<void> {
  const ids = getIds(formData);
  if (!ids) redirect("/admin/pengguna?error=validasi");

  await requirePermission("users:assign_roles");
  const supabase = await createClient();
  const { error } = await supabase.rpc("admin_remove_user_role", {
    p_user_id: ids.userId,
    p_role_id: ids.roleId,
  });

  if (error) {
    console.error("[admin:users] Role removal failed:", error.code);
    redirect("/admin/pengguna?error=" + (error.code === "42501" ? "ditolak" : "simpan"));
  }

  await logActivity(supabase, {
    action: "delete",
    module: "users",
    entityType: "user",
    entityId: ids.userId,
    summary: "Mencabut keanggotaan admin",
  });
  revalidatePath("/admin/pengguna");
  redirect("/admin/pengguna?saved=hapus");
}
export async function activateAdminUser(formData: FormData): Promise<void> {
  const userId = String(formData.get("user_id") ?? "");
  if (!UUID_PATTERN.test(userId)) redirect("/admin/pengguna?error=validasi");

  await requirePermission("users:update");
  const supabase = await createClient();
  const { error } = await supabase.rpc("admin_activate_user_account", {
    p_user_id: userId,
  });

  if (error) {
    console.error("[admin:users] Account activation failed:", error.code);
    redirect("/admin/pengguna?error=" + (error.code === "42501" ? "ditolak" : error.code === "P0002" ? "akun" : "simpan"));
  }

  await logActivity(supabase, {
    action: "update",
    module: "users",
    entityType: "user",
    entityId: userId,
    summary: "Mengaktifkan akun admin",
  });
  revalidatePath("/admin/pengguna");
  redirect("/admin/pengguna?saved=aktifkan");
}
