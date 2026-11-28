import type { Metadata } from "next";
import { getPublicDepartments } from "@/features/content/public-queries";
import { getSchoolSettings } from "@/features/school/queries";
import { createPublicClient } from "@/lib/supabase/public";
import { submitAdmission } from "@/features/admissions/actions";
import { buttonVariants } from "@/components/ui/button";
import Link from "next/link";
import { ArrowRight, BellRing, ClipboardList, Mail, MapPin, Phone } from "lucide-react";
export const metadata: Metadata = { title: "PPDB / SPMB", description: "Informasi resmi penerimaan murid baru dan pendaftaran sekolah." };
export const dynamic = "force-dynamic";
export default async function AdmissionsPage({ searchParams }: { searchParams: Promise<{ submitted?: string; number?: string; error?: string }> }) {
  const [school, departments, params, settingsResult] = await Promise.all([getSchoolSettings(), getPublicDepartments(), searchParams, createPublicClient().from("admissions_settings").select("is_open, opens_at, closes_at, instructions").eq("id", true).maybeSingle()]);
  const settings = settingsResult.data;
  const now = Date.now();
  const isOpen = Boolean(settings?.is_open && (!settings.opens_at || new Date(settings.opens_at).getTime() <= now) && (!settings.closes_at || new Date(settings.closes_at).getTime() > now));
  const phone = school?.whatsapp || school?.phone;
  const address = [school?.address, school?.kecamatan, school?.kabupaten_kota, school?.provinsi].filter(Boolean).join(", ");
  return <div className="mx-auto max-w-4xl px-4 py-12 sm:py-16"><header className="text-center"><span className="mx-auto grid size-14 place-items-center rounded-2xl bg-secondary text-primary"><ClipboardList className="size-7" aria-hidden /></span><p className="mt-5 text-sm font-bold tracking-widest text-primary uppercase">Penerimaan Murid Baru</p><h1 className="mt-2 text-3xl font-bold sm:text-4xl">PPDB / SPMB</h1><p className="mt-4 text-muted-foreground">Informasi dan pendaftaran resmi {school?.name || "sekolah"}.</p></header>
    {params.submitted === "1" ? <section role="status" className="mt-8 rounded-2xl border border-success/30 bg-success/5 p-6 text-center"><h2 className="text-xl font-bold">Pengajuan berhasil dikirim</h2><p className="mt-2 text-sm text-muted-foreground">Simpan nomor pendaftaran berikut untuk komunikasi dengan petugas sekolah.</p>{params.number && <p className="mt-4 font-mono text-2xl font-bold">{params.number}</p>}<p className="mt-3 text-sm text-muted-foreground">Status pengajuan akan diperiksa oleh petugas PPDB. Halaman ini belum menyediakan pelacakan status mandiri.</p></section> : <section className="mt-8 rounded-2xl border border-border bg-card p-5 sm:p-8">
      <div className="flex items-start gap-3"><BellRing className="mt-1 size-5 shrink-0 text-primary" /><div><h2 className="font-semibold">{isOpen ? "Pendaftaran sedang dibuka" : "Pendaftaran belum dibuka"}</h2><p className="mt-1 whitespace-pre-wrap text-sm leading-relaxed text-muted-foreground">{settings?.instructions || "Jadwal dan persyaratan resmi belum diumumkan oleh sekolah."}</p></div></div>
      {params.error && <p role="alert" className="mt-4 rounded-lg border border-danger/30 bg-danger/10 p-3 text-sm text-danger">{params.error === "validasi" ? "Data belum valid. Periksa kembali formulir." : params.error === "ditutup" ? "Pendaftaran sedang tidak dibuka." : "Pengajuan gagal dikirim. Silakan coba lagi atau hubungi sekolah."}</p>}
      {isOpen ? <form action={submitAdmission} className="mt-6 grid gap-4 sm:grid-cols-2">
        <label className="grid gap-1 text-sm font-medium sm:col-span-2">Nama lengkap calon siswa<input required name="full_name" minLength={2} maxLength={150} autoComplete="name" className="min-h-11 rounded-lg border border-border bg-background px-3" /></label>
        <label className="grid gap-1 text-sm font-medium">Jenis kelamin<select required name="gender" className="min-h-11 rounded-lg border border-border bg-background px-3"><option value="">Pilih</option><option value="male">Laki-laki</option><option value="female">Perempuan</option></select></label>
        <label className="grid gap-1 text-sm font-medium">Tempat lahir<input required name="birth_place" maxLength={100} className="min-h-11 rounded-lg border border-border bg-background px-3" /></label>
        <label className="grid gap-1 text-sm font-medium">Tanggal lahir<input required type="date" name="birth_date" max={new Date().toISOString().slice(0,10)} className="min-h-11 rounded-lg border border-border bg-background px-3" /></label>
        <label className="grid gap-1 text-sm font-medium">Asal sekolah<input required name="origin_school" maxLength={200} className="min-h-11 rounded-lg border border-border bg-background px-3" /></label>
        <label className="grid gap-1 text-sm font-medium">Pilihan program keahlian<select name="department_id" defaultValue="" className="min-h-11 rounded-lg border border-border bg-background px-3"><option value="">Belum menentukan</option>{departments.map(d => <option key={d.id} value={d.id}>{d.name}</option>)}</select></label>
        <label className="grid gap-1 text-sm font-medium">Nama orang tua/wali<input required name="guardian_name" maxLength={150} autoComplete="name" className="min-h-11 rounded-lg border border-border bg-background px-3" /></label>
        <label className="grid gap-1 text-sm font-medium">Nomor telepon orang tua/wali<input required name="guardian_phone" type="tel" minLength={8} maxLength={30} autoComplete="tel" className="min-h-11 rounded-lg border border-border bg-background px-3" /></label>
        <label className="grid gap-1 text-sm font-medium">Email (opsional)<input name="email" type="email" maxLength={254} autoComplete="email" className="min-h-11 rounded-lg border border-border bg-background px-3" /></label>
        <label className="grid gap-1 text-sm font-medium sm:col-span-2">Alamat lengkap<input required name="address" minLength={5} maxLength={1000} autoComplete="street-address" className="min-h-11 rounded-lg border border-border bg-background px-3" /></label>
        <label aria-hidden="true" className="absolute -left-[10000px] h-px w-px overflow-hidden">Website<input tabIndex={-1} autoComplete="off" name="website" /></label>
        <p className="text-xs leading-relaxed text-muted-foreground sm:col-span-2">Data digunakan sekolah hanya untuk proses penerimaan murid baru dan hanya dapat diakses petugas berwenang. Dengan mengirim formulir, orang tua/wali menyetujui pemrosesan data untuk keperluan tersebut.</p>
        <button type="submit" className={buttonVariants({ size: "lg" })}>Kirim pendaftaran <ArrowRight className="size-4" /></button>
      </form> : <p className="mt-5 rounded-lg bg-muted p-4 text-sm text-muted-foreground">Formulir pendaftaran belum tersedia. Silakan periksa pengumuman resmi atau hubungi sekolah.</p>}
    </section>}
    <section className="mt-8 grid gap-4 rounded-2xl border border-border p-5 sm:grid-cols-2"><div><h2 className="font-semibold">Program keahlian</h2><ul className="mt-2 space-y-1 text-sm text-muted-foreground">{departments.map(d => <li key={d.id}>{d.name}</li>)}</ul><Link href="/jurusan" className="mt-3 inline-flex items-center gap-2 text-sm font-semibold text-primary">Lihat semua <ArrowRight className="size-4" /></Link></div><div><h2 className="font-semibold">Kontak sekolah</h2><div className="mt-2 space-y-2 text-sm">{phone && <p className="flex items-center gap-2"><Phone className="size-4" />{phone}</p>}{school?.email && <p className="flex items-center gap-2"><Mail className="size-4" />{school.email}</p>}{address && <p className="flex items-start gap-2"><MapPin className="size-4 shrink-0" />{address}</p>}</div></div></section>
  </div>;
}
