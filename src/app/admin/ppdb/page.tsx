import type { Metadata } from "next";
import { requirePermission } from "@/lib/auth/session";
import { can } from "@/lib/rbac/access";
import { createClient } from "@/lib/supabase/server";
import { saveAdmissionsSettings, updateAdmissionStatus } from "@/features/admissions/actions";
import { buttonVariants } from "@/components/ui/button";
export const metadata: Metadata = { title: "PPDB / SPMB" };
export const dynamic = "force-dynamic";
const statusLabels: Record<string, string> = { submitted: "Diajukan", verified: "Terverifikasi", accepted: "Diterima", rejected: "Tidak diterima", waitlisted: "Daftar tunggu" };
export default async function AdminAdmissionsPage({ searchParams }: { searchParams: Promise<{ error?: string; saved?: string }> }) {
  const session = await requirePermission("admissions:view");
  const params = await searchParams;
  const supabase = await createClient();
  const [{ data: settings, error: settingsError }, { data: applications, error: applicationsError }] = await Promise.all([
    supabase.from("admissions_settings").select("is_open, opens_at, closes_at, instructions").eq("id", true).single(),
    supabase.from("admission_applications").select("id, application_number, full_name, gender, origin_school, guardian_name, guardian_phone, email, status, admin_notes, created_at").order("created_at", { ascending: false }).limit(200),
  ]);
  const canConfigure = can(session.access, "admissions:update");
  const canVerify = can(session.access, "admissions:verify");
  const canDecide = can(session.access, "admissions:decide");
  const toLocal = (value?: string | null) => value ? new Date(value).toLocaleString("sv-SE", { timeZone: "Asia/Jakarta" }).replace(" ", "T").slice(0,16) : "";
  return <div className="flex flex-col gap-6">
    <header><h1 className="text-2xl font-bold">PPDB / SPMB</h1><p className="mt-1 text-sm text-muted-foreground">Pengaturan penerimaan dan verifikasi pengajuan calon murid baru.</p></header>
    {params.error && <p role="alert" className="rounded-lg border border-danger/30 bg-danger/10 p-3 text-sm text-danger">{params.error === "akses" ? "Akses tidak diizinkan." : params.error === "jadwal" ? "Rentang waktu atau instruksi tidak valid." : params.error === "tidak_ditemukan" ? "Pengajuan tidak ditemukan." : "Operasi gagal. Periksa data dan izin akun."}</p>}
    {params.saved && <p role="status" className="rounded-lg border border-success/30 bg-success/10 p-3 text-sm">Perubahan berhasil disimpan.</p>}
    {settingsError ? <p role="alert" className="text-sm text-danger">Pengaturan PPDB gagal dimuat.</p> : settings && <section className="rounded-xl border border-border bg-card p-5"><h2 className="font-semibold">Pengaturan pendaftaran</h2><p className="mt-1 text-sm text-muted-foreground">Pendaftaran baru selalu tertutup secara default. Isi ketentuan resmi sebelum membuka formulir.</p>
      {canConfigure ? <form action={saveAdmissionsSettings} className="mt-4 grid gap-4">
        <label className="flex items-center gap-3 text-sm font-medium"><input type="checkbox" name="is_open" defaultChecked={settings.is_open} className="size-4" /> Buka penerimaan pengajuan publik</label>
        <div className="grid gap-4 sm:grid-cols-2"><label className="grid gap-1 text-sm">Mulai pendaftaran (WIB)<input type="datetime-local" name="opens_at" defaultValue={toLocal(settings.opens_at)} className="min-h-10 rounded-lg border border-border bg-background px-3" /></label><label className="grid gap-1 text-sm">Akhir pendaftaran (WIB)<input type="datetime-local" name="closes_at" defaultValue={toLocal(settings.closes_at)} className="min-h-10 rounded-lg border border-border bg-background px-3" /></label></div>
        <label className="grid gap-1 text-sm">Informasi resmi, persyaratan, dan ketentuan<textarea name="instructions" rows={5} maxLength={10000} defaultValue={settings.instructions} className="rounded-lg border border-border bg-background p-3" placeholder="Isi hanya ketentuan yang telah disahkan sekolah." /></label>
        <button className={buttonVariants({ size: "md" })} type="submit">Simpan pengaturan</button>
      </form> : <p className="mt-3 text-sm">Status: {settings.is_open ? "Dibuka" : "Ditutup"}. Anda tidak memiliki izin mengubah pengaturan.</p>}</section>}
    <section className="flex flex-col gap-3"><div><h2 className="text-lg font-semibold">Pengajuan masuk</h2><p className="text-sm text-muted-foreground">Maksimal 200 pengajuan terbaru. Data pribadi hanya terlihat bagi petugas berwenang.</p></div>
      {applicationsError ? <p role="alert" className="text-sm text-danger">Pengajuan gagal dimuat. Periksa koneksi database dan permission.</p> : !applications?.length ? <p className="rounded-xl border border-dashed border-border p-6 text-sm text-muted-foreground">Belum ada pengajuan.</p> : <div className="overflow-x-auto rounded-xl border border-border"><table className="w-full min-w-[1000px] text-left text-sm"><thead className="bg-muted/50"><tr>{["Nomor","Calon siswa","Asal sekolah","Wali dan kontak","Status","Tindakan"].map(x => <th key={x} className="px-4 py-3 font-medium">{x}</th>)}</tr></thead><tbody className="divide-y divide-border">{applications.map(app => <tr key={app.id}><td className="px-4 py-3 font-mono text-xs">{app.application_number}<p className="mt-1 text-muted-foreground">{new Date(app.created_at).toLocaleDateString("id-ID")}</p></td><td className="px-4 py-3"><p className="font-semibold">{app.full_name}</p><p className="text-xs text-muted-foreground">{app.gender === "male" ? "Laki-laki" : "Perempuan"}</p>{app.email && <p className="text-xs">{app.email}</p>}</td><td className="px-4 py-3">{app.origin_school}</td><td className="px-4 py-3">{app.guardian_name}<p className="text-xs text-muted-foreground">{app.guardian_phone}</p></td><td className="px-4 py-3">{statusLabels[app.status] ?? app.status}</td><td className="px-4 py-3">{(canVerify || canDecide) && <form action={updateAdmissionStatus} className="flex min-w-56 flex-col gap-2"><input type="hidden" name="id" value={app.id} /><select name="status" defaultValue={app.status === "submitted" ? "verified" : app.status} className="min-h-9 rounded-md border border-border bg-background px-2 text-xs">{canVerify && <option value="verified">Terverifikasi</option>}{canDecide && <><option value="accepted">Diterima</option><option value="rejected">Tidak diterima</option><option value="waitlisted">Daftar tunggu</option></>}</select><input name="admin_notes" defaultValue={app.admin_notes ?? ""} maxLength={3000} placeholder="Catatan internal (opsional)" className="min-h-9 rounded-md border border-border bg-background px-2 text-xs" /><button type="submit" className={buttonVariants({ size: "sm", variant: "outline" })}>Perbarui status</button></form>}</td></tr>)}</tbody></table></div>}</section>
  </div>;
}
