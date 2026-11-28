"use server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { logActivity } from "@/lib/activity/log";
import { getSession } from "@/lib/auth/session";
import { can } from "@/lib/rbac/access";
import { createClient } from "@/lib/supabase/server";
import { admissionApplicationSchema, admissionStatusSchema } from "./schema";

export async function submitAdmission(formData: FormData): Promise<void> {
  const parsed = admissionApplicationSchema.safeParse(Object.fromEntries(formData.entries()));
  if (!parsed.success) redirect("/ppdb?error=validasi");
  const input = parsed.data;
  if (input.website) redirect("/ppdb?submitted=1");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("submit_admission_application", {
    p_full_name: input.full_name, p_gender: input.gender, p_birth_place: input.birth_place,
    p_birth_date: input.birth_date, p_origin_school: input.origin_school, p_address: input.address,
    p_guardian_name: input.guardian_name, p_guardian_phone: input.guardian_phone,
    p_email: input.email || null, p_department_id: input.department_id || null,
  });
  if (error || typeof data !== "string") {
    console.error("public_admission_submit_failed", error?.code ?? "invalid_result");
    redirect(error?.code === "55000" ? "/ppdb?error=ditutup" : "/ppdb?error=kirim");
  }
  redirect("/ppdb?submitted=1&number=" + encodeURIComponent(data));
}

export async function saveAdmissionsSettings(formData: FormData): Promise<void> {
  const session = await getSession();
  if (!session) redirect("/login");
  if (!can(session.access, "admissions:update")) redirect("/admin/ppdb?error=akses");
  const isOpen = formData.get("is_open") === "on";
  const opensAt = String(formData.get("opens_at") ?? "").trim();
  const closesAt = String(formData.get("closes_at") ?? "").trim();
  const instructions = String(formData.get("instructions") ?? "").trim();
  const parseDate = (value: string) => {
    if (!value) return null;
    if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(value)) return undefined;
    const parsed = new Date(value + ":00+07:00");
    return Number.isNaN(parsed.getTime()) ? undefined : parsed.toISOString();
  };
  const start = parseDate(opensAt); const end = parseDate(closesAt);
  if (start === undefined || end === undefined || instructions.length > 10000 || (start && end && end <= start))
    redirect("/admin/ppdb?error=jadwal");
  const supabase = await createClient();
  const { error } = await supabase.from("admissions_settings").update({
    is_open: isOpen, opens_at: start, closes_at: end, instructions: instructions || "", updated_by: session.userId,
  }).eq("id", true);
  if (error) { console.error("admissions_settings_save_failed", error.code); redirect("/admin/ppdb?error=simpan"); }
  await logActivity(supabase, { action: "update", module: "admissions", entityType: "admissions_settings", summary: isOpen ? "Membuka pendaftaran PPDB" : "Memperbarui pengaturan PPDB", changes: { is_open: isOpen, opens_at: start, closes_at: end } });
  revalidatePath("/ppdb"); revalidatePath("/admin/ppdb");
  redirect("/admin/ppdb?saved=settings");
}

export async function updateAdmissionStatus(formData: FormData): Promise<void> {
  const parsed = admissionStatusSchema.safeParse(Object.fromEntries(formData.entries()));
  if (!parsed.success) redirect("/admin/ppdb?error=validasi");
  const session = await getSession();
  if (!session) redirect("/login");
  const decision = ["accepted", "rejected", "waitlisted"].includes(parsed.data.status);
  if (!can(session.access, decision ? "admissions:decide" : "admissions:verify")) redirect("/admin/ppdb?error=akses");
  const supabase = await createClient();
  const { data: existing, error: readError } = await supabase.from("admission_applications").select("id, application_number, status").eq("id", parsed.data.id).maybeSingle();
  if (readError || !existing) redirect("/admin/ppdb?error=tidak_ditemukan");
  const { error } = await supabase.from("admission_applications").update({
    status: parsed.data.status, admin_notes: parsed.data.admin_notes || null, reviewed_at: new Date().toISOString(), reviewed_by: session.userId,
  }).eq("id", parsed.data.id);
  if (error) { console.error("admission_status_update_failed", error.code); redirect("/admin/ppdb?error=simpan"); }
  await logActivity(supabase, { action: "status_change", module: "admissions", entityType: "admission_application", entityId: parsed.data.id, summary: "Memperbarui status pengajuan PPDB", changes: { from: existing.status, to: parsed.data.status } });
  revalidatePath("/admin/ppdb");
  redirect("/admin/ppdb?saved=status");
}
