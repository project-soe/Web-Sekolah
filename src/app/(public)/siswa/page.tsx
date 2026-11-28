import type { Metadata } from "next";
import Link from "next/link";
import { ArrowRight, Bell, BookOpen, GraduationCap, LockKeyhole, UserRound } from "lucide-react";
import { getPublicDepartments } from "@/features/content/public-queries";

export const metadata: Metadata = {
  title: "Informasi Siswa",
  description: "Informasi layanan peserta didik dan akses Portal Siswa.",
};
export const revalidate = 300;

export default async function StudentsInformationPage() {
  const departments = await getPublicDepartments();
  return (
    <div className="mx-auto max-w-6xl px-4 py-14 sm:py-20">
      <header className="mx-auto mb-12 max-w-3xl text-center">
        <span className="mx-auto grid size-14 place-items-center rounded-2xl bg-secondary text-primary">
          <GraduationCap className="size-7" aria-hidden />
        </span>
        <p className="mt-5 text-sm font-bold tracking-widest text-primary uppercase">Peserta Didik</p>
        <h1 className="mt-2 text-3xl font-bold tracking-tight sm:text-4xl">Informasi Siswa</h1>
        <p className="mt-4 leading-relaxed text-muted-foreground">
          Akses layanan peserta didik, informasi akademik, dan pengumuman resmi sekolah melalui halaman berikut.
        </p>
      </header>

      <section className="grid gap-5 md:grid-cols-2">
        <article className="rounded-2xl border border-border bg-card p-6 sm:p-8">
          <span className="grid size-11 place-items-center rounded-xl bg-secondary text-primary"><UserRound className="size-5" aria-hidden /></span>
          <h2 className="mt-5 text-xl font-bold">Portal Siswa</h2>
          <p className="mt-3 text-sm leading-relaxed text-muted-foreground">
            Siswa yang datanya telah terdaftar dan ditautkan oleh sekolah dapat mengakses layanan Portal Siswa menggunakan akun masing-masing.
          </p>
          <div className="mt-5 flex flex-wrap gap-2">
            <Link href="/login" className="inline-flex min-h-10 items-center gap-2 rounded-lg bg-primary px-4 text-sm font-semibold text-primary-foreground hover:opacity-90">Masuk Portal <ArrowRight className="size-4" aria-hidden /></Link>
            <Link href="/portal/daftar" className="inline-flex min-h-10 items-center rounded-lg border border-border px-4 text-sm font-semibold hover:bg-muted">Daftar akun Portal</Link>
          </div>
        </article>

        <article className="rounded-2xl border border-border bg-card p-6 sm:p-8">
          <span className="grid size-11 place-items-center rounded-xl bg-secondary text-primary"><Bell className="size-5" aria-hidden /></span>
          <h2 className="mt-5 text-xl font-bold">Pengumuman sekolah</h2>
          <p className="mt-3 text-sm leading-relaxed text-muted-foreground">
            Ikuti informasi resmi sekolah, termasuk pemberitahuan akademik dan informasi penting bagi peserta didik.
          </p>
          <Link href="/pengumuman" className="mt-5 inline-flex min-h-10 items-center gap-2 text-sm font-semibold text-primary hover:underline">Lihat pengumuman <ArrowRight className="size-4" aria-hidden /></Link>
        </article>
      </section>

      <section className="mt-8 rounded-2xl border border-border bg-muted/30 p-6 sm:p-8">
        <div className="flex items-start gap-3">
          <LockKeyhole className="mt-1 size-5 shrink-0 text-primary" aria-hidden />
          <div>
            <h2 className="font-semibold">Privasi data peserta didik</h2>
            <p className="mt-2 text-sm leading-relaxed text-muted-foreground">
              Data pribadi siswa, seperti nama lengkap, NIS, alamat, dan riwayat akademik, hanya dapat diakses oleh siswa yang bersangkutan dan petugas sekolah sesuai hak akses. Halaman publik ini tidak menampilkan daftar atau data pribadi siswa.
            </p>
          </div>
        </div>
      </section>

      <section className="mt-12">
        <div className="flex flex-wrap items-end justify-between gap-3">
          <div>
            <p className="text-sm font-bold tracking-widest text-primary uppercase">Akademik</p>
            <h2 className="mt-2 text-2xl font-bold">Program keahlian</h2>
          </div>
          <Link href="/jurusan" className="inline-flex min-h-10 items-center gap-2 text-sm font-semibold text-primary hover:underline">Semua program <ArrowRight className="size-4" aria-hidden /></Link>
        </div>
        {departments.length === 0 ? (
          <p className="mt-4 rounded-xl border border-dashed border-border p-5 text-sm text-muted-foreground">Informasi program keahlian belum dipublikasikan.</p>
        ) : (
          <div className="mt-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
            {departments.slice(0, 6).map((department) => (
              <article key={department.id} className="rounded-xl border border-border bg-card p-5">
                <BookOpen className="size-5 text-primary" aria-hidden />
                <h3 className="mt-3 font-semibold">{department.name}</h3>
                {department.description && <p className="mt-2 line-clamp-3 text-sm text-muted-foreground">{department.description}</p>}
              </article>
            ))}
          </div>
        )}
      </section>
    </div>
  );
}
