import type {Metadata} from "next";
import Link from "next/link";
import {buttonVariants} from "@/components/ui/button";
import {trackAdmission} from "@/features/admissions/actions";

export const metadata:Metadata={title:"Lacak Pendaftaran PPDB / SPMB"};
export const dynamic="force-dynamic";
const labels:Record<string,string>={submitted:"Pengajuan diterima",verified:"Berkas terverifikasi",accepted:"Diterima",rejected:"Belum diterima",waitlisted:"Daftar tunggu"};
export default async function TrackAdmissionPage({searchParams}:{searchParams:Promise<{error?:string;number?:string;status?:string;date?:string}>}){
 const params=await searchParams;
 const status=params.status&&labels[params.status]?params.status:null;
 const date=params.date&&Number.isFinite(Date.parse(params.date))?new Date(params.date).toLocaleString("id-ID",{dateStyle:"long",timeStyle:"short",timeZone:"Asia/Jakarta"}):null;
 return <div className="mx-auto max-w-xl px-4 py-12">
  <header className="text-center"><p className="text-sm font-bold uppercase tracking-widest text-primary">PPDB / SPMB</p><h1 className="mt-2 text-3xl font-bold">Lacak status pendaftaran</h1><p className="mt-3 text-sm text-muted-foreground">Masukkan nomor pendaftaran dan kode rahasia yang diberikan saat pengajuan berhasil.</p></header>
  {params.error&&<p role="alert" className="mt-6 rounded-lg border border-danger/30 bg-danger/10 p-3 text-sm text-danger">Data pelacakan tidak cocok. Periksa kembali nomor dan kode rahasia.</p>}
  {status&&<section role="status" className="mt-6 rounded-xl border border-border bg-card p-5"><p className="text-xs font-semibold uppercase tracking-wide text-muted-foreground">Status terbaru</p><h2 className="mt-2 text-2xl font-bold">{labels[status]}</h2><p className="mt-2 font-mono text-sm">{params.number}</p>{date&&<p className="mt-1 text-xs text-muted-foreground">Diajukan {date}</p>}<p className="mt-3 text-sm text-muted-foreground">Informasi ini hanya menampilkan status pengajuan. Untuk pertanyaan lebih lanjut, hubungi sekolah.</p></section>}
  <form action={trackAdmission} className="mt-6 grid gap-4 rounded-xl border border-border bg-card p-5">
   <label className="grid gap-1 text-sm font-medium">Nomor pendaftaran<input required name="application_number" placeholder="SPMB-2026-000001" autoComplete="off" maxLength={16} className="min-h-11 rounded-lg border border-border bg-background px-3 font-mono"/></label>
   <label className="grid gap-1 text-sm font-medium">Kode rahasia pelacakan<input required name="tracking_token" type="password" autoComplete="off" minLength={64} maxLength={64} pattern="[a-fA-F0-9]{64}" className="min-h-11 rounded-lg border border-border bg-background px-3 font-mono"/></label>
   <button type="submit" className={buttonVariants({size:"lg"})}>Periksa status</button>
  </form>
  <p className="mt-5 text-center text-sm"><Link href="/ppdb" className="font-semibold text-primary underline">Kembali ke halaman PPDB</Link></p>
 </div>;
}
