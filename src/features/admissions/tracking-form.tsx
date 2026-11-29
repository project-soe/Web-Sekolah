"use client";
import {useState} from "react";
import {trackAdmission} from "@/features/admissions/actions";
import {buttonVariants} from "@/components/ui/button";

const labels:Record<string,string>={submitted:"Pengajuan diterima",verified:"Berkas terverifikasi",accepted:"Diterima",rejected:"Belum diterima",waitlisted:"Daftar tunggu"};
type TrackingResult={ok:true;applicationNumber:string;status:string;createdAt:string;statusHistory:{status:string;createdAt:string}[]}|{ok:false;rateLimited?:boolean}|null;
export function TrackingForm(){
 const [result,setResult]=useState<TrackingResult>(null);
 const [loading,setLoading]=useState(false);
 async function submit(formData:FormData){
  setLoading(true);
  try{setResult(await trackAdmission(formData));}
  finally{setLoading(false);}
 }
 const date=result?.ok&&Number.isFinite(Date.parse(result.createdAt))?new Date(result.createdAt).toLocaleString("id-ID",{dateStyle:"long",timeStyle:"short",timeZone:"Asia/Jakarta"}):null;
 return <div className="mt-6">
  {result&&!result.ok&&<p role="alert" className="mb-4 rounded-lg border border-danger/30 bg-danger/10 p-3 text-sm text-danger">{result.rateLimited?"Terlalu banyak percobaan. Silakan tunggu sebentar sebelum mencoba lagi.":"Data pelacakan tidak cocok. Periksa kembali nomor dan kode rahasia."}</p>}
  {result?.ok&&<section role="status" className="mb-4 rounded-xl border border-border bg-card p-5"><p className="text-xs font-semibold uppercase tracking-wide text-muted-foreground">Status terbaru</p><h2 className="mt-2 text-2xl font-bold">{labels[result.status]}</h2><p className="mt-2 font-mono text-sm">{result.applicationNumber}</p>{date&&<p className="mt-1 text-xs text-muted-foreground">Diajukan {date}</p>}
   <div className="mt-5 border-t border-border pt-4"><h3 className="text-sm font-semibold">Riwayat status</h3>
    {result.statusHistory.length?<ol className="mt-3 space-y-3">{result.statusHistory.map((event,index)=><li key={index} className="flex gap-3 text-sm"><span className="mt-1 size-2 shrink-0 rounded-full bg-primary"/><div><p className="font-medium">{labels[event.status]??event.status}</p><p className="text-xs text-muted-foreground">{new Date(event.createdAt).toLocaleString("id-ID",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Jakarta"})}</p></div></li>)}</ol>:<p className="mt-2 text-xs text-muted-foreground">Riwayat status belum tersedia.</p>}
   </div><p className="mt-4 text-sm text-muted-foreground">Informasi ini hanya menampilkan status pengajuan. Untuk pertanyaan lebih lanjut, hubungi sekolah.</p></section>}
  <form action={submit} className="grid gap-4 rounded-xl border border-border bg-card p-5">
   <label className="grid gap-1 text-sm font-medium">Nomor pendaftaran<input required name="application_number" placeholder="SPMB-2026-000001" autoComplete="off" maxLength={16} className="min-h-11 rounded-lg border border-border bg-background px-3 font-mono"/></label>
   <label className="grid gap-1 text-sm font-medium">Kode rahasia pelacakan<input required name="tracking_token" type="password" autoComplete="off" minLength={64} maxLength={64} pattern="[a-fA-F0-9]{64}" className="min-h-11 rounded-lg border border-border bg-background px-3 font-mono"/></label>
   <button type="submit" disabled={loading} className={buttonVariants({size:"lg"})}>{loading?"Memeriksa...":"Periksa status"}</button>
  </form>
 </div>;
}
