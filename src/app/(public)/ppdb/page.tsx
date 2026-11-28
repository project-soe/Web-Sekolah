import type { Metadata } from "next";
import Link from "next/link";
import { ArrowRight, BellRing, ClipboardList, Mail, MapPin, Phone } from "lucide-react";
import { getSchoolSettings } from "@/features/school/queries";
import { getPublicDepartments } from "@/features/content/public-queries";

export const metadata: Metadata = {
  title: "PPDB / SPMB",
  description: "Informasi resmi penerimaan murid baru dan layanan pendaftaran sekolah.",
};
export const revalidate = 300;

export default async function AdmissionsPage() {
  const [school, departments] = await Promise.all([getSchoolSettings(), getPublicDepartments()]);
  const phone = school?.whatsapp || school?.phone;
  const phoneHref = phone ? `tel:${phone.replace(/[^+\\d]/g, "")}` : null;
  const address = [school?.address, school?.kecamatan, school?.kabupaten_kota, school?.provinsi]
    .filter(Boolean).join(", ");

  return (
    <div className="mx-auto max-w-6xl px-4 py-14 sm:py-20">
      <header className="mx-auto max-w-3xl text-center">
        <span className="mx-auto grid size-14 place-items-center rounded-2xl bg-secondary text-primary"><ClipboardList className="size-7" aria-hidden /></span>
        <p className="mt-5 text-sm font-bold tracking-widest text-primary uppercase">Penerimaan Murid Baru</p>
        <h1 className="mt-2 text-3xl font-bold tracking-tight sm:text-4xl">PPDB / SPMB</h1>
        <p className="mt-4 leading-relaxed text-muted-foreground">
          Halaman informasi penerimaan murid baru {school?.name || "sekolah"}.
        </p>
      </header>

      <section className="mt-10 rounded-2xl border border-border bg-card p-6 sm:p-8">
        <div className="flex items-start gap-4">
          <span className="grid size-11 shrink-0 place-items-center rounded-xl bg-muted text-primary"><BellRing className="size-5" aria-hidden /></span>
          <div>
            <h2 className="text-lg font-bold">Jadwal dan persyaratan pendaftaran</h2>
            <p className="mt-2 leading-relaxed text-muted-foreground">
              Jadwal, jalur seleksi, persyaratan, kuota, dan tautan pendaftaran resmi belum dipublikasikan pada halaman ini. Kami tidak ingin menampilkan tanggal atau ketentuan yang belum dikonfirmasi oleh sekolah.
            </p>
            <Link href="/pengumuman" className="mt-4 inline-flex min-h-10 items-center gap-2 text-sm font-semibold text-primary hover:underline">Periksa pengumuman resmi <ArrowRight className="size-4" aria-hidden /></Link>
          </div>
        </div>
      </section>

      <section className="mt-8 grid gap-5 md:grid-cols-2">
        <article className="rounded-2xl border border-border p-6">
          <h2 className="text-lg font-bold">Kenali program keahlian</h2>
          <p className="mt-2 text-sm leading-relaxed text-muted-foreground">Pelajari program keahlian yang telah dipublikasikan sekolah sebelum menentukan pilihan pendidikan.</p>
          {departments.length > 0 && <ul className="mt-4 space-y-2 text-sm">{departments.slice(0, 5).map((item) => <li key={item.id} className="flex items-center gap-2"><span className="size-1.5 rounded-full bg-primary" />{item.name}</li>)}</ul>}
          <Link href="/jurusan" className="mt-5 inline-flex min-h-10 items-center gap-2 text-sm font-semibold text-primary hover:underline">Lihat semua program <ArrowRight className="size-4" aria-hidden /></Link>
        </article>
        <article className="rounded-2xl border border-border p-6">
          <h2 className="text-lg font-bold">Hubungi sekolah</h2>
          <p className="mt-2 text-sm leading-relaxed text-muted-foreground">Untuk memastikan informasi penerimaan murid baru, silakan menghubungi sekolah melalui kontak resmi berikut.</p>
          <div className="mt-4 space-y-3 text-sm">
            {phoneHref && <a href={phoneHref} className="flex items-center gap-2 text-primary hover:underline"><Phone className="size-4" aria-hidden />{phone}</a>}
            {school?.email && <a href={`mailto:${school.email}`} className="flex items-center gap-2 text-primary hover:underline"><Mail className="size-4" aria-hidden />{school.email}</a>}
            {address && <p className="flex items-start gap-2 text-muted-foreground"><MapPin className="mt-0.5 size-4 shrink-0" aria-hidden />{address}</p>}
            {!phoneHref && !school?.email && !address && <p className="text-muted-foreground">Kontak sekolah belum dilengkapi. Silakan buka halaman kontak untuk informasi lebih lanjut.</p>}
          </div>
          <Link href="/kontak" className="mt-5 inline-flex min-h-10 items-center gap-2 text-sm font-semibold text-primary hover:underline">Halaman kontak <ArrowRight className="size-4" aria-hidden /></Link>
        </article>
      </section>
    </div>
  );
}
