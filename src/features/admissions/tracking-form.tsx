"use client";
import {useState} from "react";
import {trackAdmission,uploadApplicantAdmissionDocument} from "@/features/admissions/actions";
import {buttonVariants} from "@/components/ui/button";

const labels:Record<string,string>={submitted:"Pengajuan diterima",verified:"Berkas terverifikasi",accepted:"Diterima",rejected:"Belum diterima",waitlisted:"Daftar tunggu"};
type TrackingResult={ok:true;applicationNumber:string;status:string;createdAt:string;statusHistory:{status:string;createdAt:string}[]}|{ok:false;rateLimited?:boolean}|null;
export function TrackingForm(){
 const [result,setResult]=useState<TrackingResult>(null);
 const [loading,setLoading]=useState(false);
 const [credentials,setCredentials]=useState<{applicationNumber:string;trackingToken:string}|null>(null);
 const [uploadResult,setUploadResult]=useState<{ok:boolean;message?:string}|null>(null);
 const [uploading,setUploading]=useState(false);
 async function submit(formData:FormData){
  setLoading(true);
  try{
   const applicationNumber=String(formData.get("application_number")??"").trim().toUpperCase();
   const trackingToken=String(formData.get("tracking_token")??"").trim().toLowerCase();
   const next=await trackAdmission(formData);
   setResult(next);
   setCredentials(next.ok?{applicationNumber,trackingToken}:null);
   setUploadResult(null);
  }finally{setLoading(false);}
 }
 const date=result?.ok&&Number.isFinite(Date.parse(result.createdAt))?new Date(result.createdAt).toLocaleString("id-ID",{dateStyle:"long",timeStyle:"short",timeZone:"Asia/Jakarta"}):null;
 return <div className="mt-6">
  {result&&!result.ok&&<p role="alert" className="mb-4 rounded-lg border border-danger/30 bg-danger/10 p-3 text-sm text-danger">{result.rateLimited?"Terlalu banyak percobaan. Silakan tunggu sebentar sebelum mencoba lagi.":"Data pelacakan tidak cocok. Periksa kembali nomor dan kode rahasia."}</p>}
  {result?.ok&&<section role="status" className="mb-4 rounded-xl border border-border bg-card p-5"><p className="text-xs font-semibold uppercase tracking-wide text-muted-foreground">Status terbaru</p><h2 className="mt-2 text-2xl font-bold">{labels[result.status]}</h2><p className="mt-2 font-mono text-sm">{result.applicationNumber}</p>{date&&<p className="mt-1 text-xs text-muted-foreground">Diajukan {date}</p>}
   <div className="mt-5 border-t border-border pt-4"><h3 className="text-sm font-semibold">Riwayat status</h3>
    {result.statusHistory.length?<ol className="mt-3 space-y-3">{result.statusHistory.map((event,index)=><li key={index} className="flex gap-3 text-sm"><span className="mt-1 size-2 shrink-0 rounded-full bg-primary"/><div><p className="font-medium">{labels[event.status]??event.status}</p><p className="text-xs text-muted-foreground">{new Date(event.createdAt).toLocaleString("id-ID",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Jakarta"})}</p></div></li>)}</ol>:<p className="mt-2 text-xs text-muted-foreground">Riwayat status belum tersedia.</p>}
   </div><p className="mt-4 text-sm text-muted-foreground">Informasi ini hanya menampilkan status pengajuan. Untuk pertanyaan lebih lanjut, hubungi sekolah.</p></section>}
  {result?.ok&&credentials&&["submitted","verified"].includes(result.status)&&<section className="mb-4 rounded-xl border border-border bg-card p-5"><h2 className="font-semibold">Lengkapi atau perbaiki dokumen</h2><p className="mt-1 text-sm text-muted-foreground">Pilih dokumen yang akan dikirim kepada petugas. File tetap privat dan akan diperiksa sekolah.</p>{uploadResult&&<p role={uploadResult.ok?"status":"alert"} className={`mt-3 rounded-lg border p-3 text-sm ${uploadResult.ok?"border-success/30 bg-success/10 text-success":"border-danger/30 bg-danger/10 text-danger"}`}>{uploadResult.message}</p>}<form action={async(formData)=>{setUploading(true);try{setUploadResult(await uploadApplicantAdmissionDocument(formData));}finally{setUploading(false);}}} encType="multipart/form-data" className="mt-4 grid gap-3"><input type="hidden" name="application_number" value={credentials.applicationNumber}/><input type="hidden" name="tracking_token" value={credentials.trackingToken}/><label className="grid gap-1 text-sm font-medium">Jenis dokumen<select name="document_type" required className="min-h-11 rounded-lg border border-border bg-background px-3"><option value="family_card">Kartu keluarga</option><option value="identity_card">KTP / kartu identitas</option><option value="birth_certificate">Akta kelahiran</option><option value="diploma">Ijazah / surat keterangan lulus</option><option value="photo">Pas foto</option><option value="other">Dokumen lain</option></select></label><label className="grid gap-2 text-sm font-medium">Pilih file<input required type="file" name="file" accept=".pdf,.jpg,.jpeg,.png,.webp,application/pdf,image/jpeg,image/png,image/webp" className="block min-h-12 w-full cursor-pointer rounded-lg border border-dashed border-primary/40 bg-background text-sm file:mr-3 file:min-h-12 file:cursor-pointer file:border-0 file:bg-primary file:px-4 file:font-semibold file:text-primary-foreground hover:file:bg-primary/90"/></label><p className="text-xs text-muted-foreground">PDF, JPG, PNG, WEBP · maksimal 2 MB per file.</p><button type="submit" disabled={uploading} className={buttonVariants({size:"lg"})}>{uploading?"Mengunggah...":"Unggah dokumen"}</button></form></section>}
  <form action={submit} className="grid gap-4 rounded-xl border border-border bg-card p-5">
   <label className="grid gap-1 text-sm font-medium">Nomor pendaftaran<input required name="application_number" placeholder="SPMB-2026-000001" autoComplete="off" maxLength={16} className="min-h-11 rounded-lg border border-border bg-background px-3 font-mono"/></label>
   <label className="grid gap-1 text-sm font-medium">Kode rahasia pelacakan<input required name="tracking_token" type="password" autoComplete="off" minLength={64} maxLength={64} pattern="[a-fA-F0-9]{64}" className="min-h-11 rounded-lg border border-border bg-background px-3 font-mono"/></label>
   <button type="submit" disabled={loading} className={buttonVariants({size:"lg"})}>{loading?"Memeriksa...":"Periksa status"}</button>
  </form>
 </div>;
}
