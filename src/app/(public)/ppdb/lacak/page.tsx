import type {Metadata} from "next";
import Link from "next/link";
import {TrackingForm} from "@/features/admissions/tracking-form";

export const metadata:Metadata={title:"Lacak Pendaftaran PPDB / SPMB"};
export const dynamic="force-dynamic";
export default function TrackAdmissionPage(){
 return <div className="mx-auto max-w-xl px-4 py-12">
  <header className="text-center"><p className="text-sm font-bold uppercase tracking-widest text-primary">PPDB / SPMB</p><h1 className="mt-2 text-3xl font-bold">Lacak status pendaftaran</h1><p className="mt-3 text-sm text-muted-foreground">Masukkan nomor pendaftaran dan kode rahasia yang diberikan saat pengajuan berhasil.</p></header>
  <TrackingForm/>
  <p className="mt-5 text-center text-sm"><Link href="/ppdb" className="font-semibold text-primary underline">Kembali ke halaman PPDB</Link></p>
 </div>;
}
