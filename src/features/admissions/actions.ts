"use server";
import {revalidatePath} from "next/cache";
import {redirect} from "next/navigation";
import {logActivity} from "@/lib/activity/log";
import {getSession} from "@/lib/auth/session";
import {can} from "@/lib/rbac/access";
import {createClient} from "@/lib/supabase/server";
import {admissionApplicationSchema,admissionStatusSchema} from "./schema";
export async function submitAdmission(formData:FormData):Promise<void>{
 const parsed=admissionApplicationSchema.safeParse(Object.fromEntries(formData.entries()));
 if(!parsed.success) redirect("/ppdb?error=validasi");
 const v=parsed.data;if(v.website) redirect("/ppdb?submitted=1");
 const bytes=new Uint8Array(32);globalThis.crypto.getRandomValues(bytes);
 const trackingToken=Array.from(bytes,b=>b.toString(16).padStart(2,"0")).join("");
 const db=await createClient();
 const {data,error}=await db.rpc("submit_admission_application",{p_full_name:v.full_name,p_gender:v.gender,p_birth_place:v.birth_place,p_birth_date:v.birth_date,p_origin_school:v.origin_school,p_address:v.address,p_guardian_name:v.guardian_name,p_guardian_phone:v.guardian_phone,p_email:v.email||null,p_department_id:v.department_id||null,p_tracking_token:trackingToken});
 if(error||typeof data!=="string"){console.error("public_admission_submit_failed",error?.code??"invalid_result");redirect(error?.code==="55000"?"/ppdb?error=ditutup":"/ppdb?error=kirim");}
 redirect("/ppdb?submitted=1&number="+encodeURIComponent(data)+"#token="+trackingToken);
}

export async function trackAdmission(formData:FormData):Promise<void>{
 const applicationNumber=String(formData.get("application_number")??"").trim().toUpperCase();
 const trackingToken=String(formData.get("tracking_token")??"").trim().toLowerCase();
 if(!/^SPMB-[0-9]{4}-[0-9]{6}$/.test(applicationNumber)||! /^[0-9a-f]{64}$/.test(trackingToken))
  redirect("/ppdb/lacak?error=tidak_ditemukan");
 const db=await createClient();
 const {data,error}=await db.rpc("track_admission_application",{p_application_number:applicationNumber,p_tracking_token:trackingToken});
 if(error||!data||typeof data!=="object"||!["submitted","verified","accepted","rejected","waitlisted"].includes(data.status))
  redirect("/ppdb/lacak?error=tidak_ditemukan");
 const date=typeof data.created_at==="string"?data.created_at:"";
 redirect("/ppdb/lacak?number="+encodeURIComponent(data.application_number)+"&status="+encodeURIComponent(data.status)+"&date="+encodeURIComponent(date));
}

export async function saveAdmissionsSettings(formData:FormData):Promise<void>{
 const session=await getSession();if(!session)redirect("/login");if(!can(session.access,"admissions:update"))redirect("/admin/ppdb?error=akses");
 const open=formData.get("is_open")==="on",a=String(formData.get("opens_at")??"").trim(),b=String(formData.get("closes_at")??"").trim(),instructions=String(formData.get("instructions")??"").trim();
 const parse=(v:string)=>{if(!v)return null;if(!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(v))return undefined;const d=new Date(v+":00+07:00");return Number.isNaN(d.getTime())?undefined:d.toISOString();};
 const start=parse(a),end=parse(b);if(start===undefined||end===undefined||instructions.length>10000||(start&&end&&end<=start))redirect("/admin/ppdb?error=jadwal");
 const db=await createClient();const {error}=await db.from("admissions_settings").update({is_open:open,opens_at:start,closes_at:end,instructions,updated_by:session.userId}).eq("id",true);
 if(error){console.error("admissions_settings_save_failed",error.code);redirect("/admin/ppdb?error=simpan");}
 await logActivity(db,{action:"update",module:"admissions",entityType:"admissions_settings",summary:open?"Membuka pendaftaran PPDB":"Memperbarui pengaturan PPDB",changes:{is_open:open,opens_at:start,closes_at:end}});
 revalidatePath("/ppdb");revalidatePath("/admin/ppdb");redirect("/admin/ppdb?saved=settings");
}
export async function updateAdmissionStatus(formData:FormData):Promise<void>{
 const parsed=admissionStatusSchema.safeParse(Object.fromEntries(formData.entries()));if(!parsed.success)redirect("/admin/ppdb?error=validasi");
 const session=await getSession();if(!session)redirect("/login");const decision=["accepted","rejected","waitlisted"].includes(parsed.data.status);
 if(!can(session.access,decision?"admissions:decide":"admissions:verify"))redirect("/admin/ppdb?error=akses");
 const db=await createClient();const {data:old,error:readError}=await db.from("admission_applications").select("id,status").eq("id",parsed.data.id).maybeSingle();
 if(readError||!old)redirect("/admin/ppdb?error=tidak_ditemukan");
 const {error}=await db.from("admission_applications").update({status:parsed.data.status,admin_notes:parsed.data.admin_notes||null,reviewed_at:new Date().toISOString(),reviewed_by:session.userId}).eq("id",parsed.data.id);
 if(error){console.error("admission_status_update_failed",error.code);redirect("/admin/ppdb?error=simpan");}
 await logActivity(db,{action:"status_change",module:"admissions",entityType:"admission_application",entityId:parsed.data.id,summary:"Memperbarui status pengajuan PPDB",changes:{from:old.status,to:parsed.data.status}});
 revalidatePath("/admin/ppdb");redirect("/admin/ppdb?saved=status");
}
