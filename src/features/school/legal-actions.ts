"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { z } from "zod";
import { logActivity } from "@/lib/activity/log";
import { getSession } from "@/lib/auth/session";
import { can } from "@/lib/rbac/access";
import { createClient } from "@/lib/supabase/server";

const nullableText = (max: number) => z.string().trim().max(max).transform(v => v || null);
const nullableDate = z.string().trim().refine(v => !v || /^\\d{4}-\\d{2}-\\d{2}$/.test(v), "Tanggal tidak valid").transform(v => v || null);
const schema = z.object({
  establishment_decree_number: nullableText(100),
  establishment_decree_date: nullableDate,
  establishment_issuer: nullableText(200),
  operational_decree_number: nullableText(100),
  operational_decree_date: nullableDate,
  operational_valid_until: nullableDate,
  operational_issuer: nullableText(200),
  accreditation_status: z.enum(["", "A", "B", "C", "Tidak Terakreditasi", "Belum Terakreditasi"]).transform(v => v || null),
  accreditation_score: z.string().trim().refine(v => !v || (/^\\d{1,3}(\\.\\d{1,2})?$/.test(v) && Number(v) <= 100), "Nilai harus antara 0 sampai 100").transform(v => v ? Number(v) : null),
  accreditation_decree_number: nullableText(100),
  accreditation_date: nullableDate,
  accreditation_valid_until: nullableDate,
  accreditation_issuer: nullableText(200),
});

export async function saveSchoolLegalInfo(formData: FormData): Promise<void> {
  const session = await getSession();
  if (!session || !can(session.access, "school:update")) redirect("/admin/identitas?error=akses");
  const raw = Object.fromEntries(Array.from(formData.entries()).filter((entry): entry is [string, string] => typeof entry[1] === "string"));
  const parsed = schema.safeParse(raw);
  if (!parsed.success) redirect("/admin/identitas?error=legalitas");
  const db = await createClient();
  const { data, error } = await db.from("school_settings").update(parsed.data).eq("id", true).select("id");
  if (error || !data?.length) {
    console.error("school_legal_save_failed", error?.code ?? "no_rows");
    redirect("/admin/identitas?error=simpan");
  }
  await logActivity(db, { action: "update", module: "school", entityType: "school_settings", summary: "Memperbarui legalitas dan akreditasi sekolah", changes: { fields: Object.keys(parsed.data) } });
  revalidatePath("/", "layout");
  redirect("/admin/identitas?saved=legalitas");
}
