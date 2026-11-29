"use server";
import {revalidatePath} from "next/cache";
import {redirect} from "next/navigation";
import {logActivity} from "@/lib/activity/log";
import {getSession} from "@/lib/auth/session";
import {can} from "@/lib/rbac/access";
import {createClient} from "@/lib/supabase/server";
import {admissionApplicationSchema,admissionStatusSchema,admissionTrackingSchema,admissionDocumentSchema,admissionDocumentDeleteSchema,applicantAdmissionDocumentSchema} from "./schema";
import {validateUpload,randomObjectPath} from "@/lib/storage/validate";

const applicantDocumentTypes=["identity_card","family_card","birth_certificate","diploma","photo","other"] as const;
async function storeApplicantDocument(
 db:Awaited<ReturnType<typeof createClient>>,
 applicationNumber:string,
 trackingToken:string,
 documentType:typeof applicantDocumentTypes[number],
 file:File
):Promise<boolean>{
 const bytes=new Uint8Array(await file.arrayBuffer());
 const checked=validateUpload("admissionDocs",{size:file.size,declaredMime:file.type,head:bytes.subarray(0,16)});
 if(!checked.ok)return false;
 const {data:path,error:authorizationError}=await db.rpc("create_admission_document_upload",{
  p_application_number:applicationNumber,p_tracking_token:trackingToken,
  p_document_type:documentType,p_extension:checked.ext
 });
 if(authorizationError||typeof path!=="string")return false;
 const {error:uploadError}=await db.storage.from("admission-docs").upload(path,file,{contentType:checked.mime,upsert:false});
 if(uploadError){
  await db.storage.from("admission-docs").remove([path]);
  return false;
 }
 const {error:finalizeError}=await db.rpc("finalize_admission_document_upload",{
  p_application_number:applicationNumber,p_tracking_token:trackingToken,
  p_object_path:path,p_mime_type:checked.mime,p_size_bytes:file.size
 });
 if(finalizeError){
  await db.storage.from("admission-docs").remove([path]);
  return false;
 }
 return true;
}

export async function submitAdmission(formData:FormData):Promise<void>{
 const parsed=admissionApplicationSchema.safeParse(Object.fromEntries(formData.entries()));
 if(!parsed.success) redirect("/ppdb?error=validasi");
 const v=parsed.data;if(v.website) redirect("/ppdb?submitted=1");
 const bytes=new Uint8Array(32);globalThis.crypto.getRandomValues(bytes);
 const trackingToken=Array.from(bytes,b=>b.toString(16).padStart(2,"0")).join("");
 const db=await createClient();
 const {data,error}=await db.rpc("submit_admission_application",{p_full_name:v.full_name,p_gender:v.gender,p_birth_place:v.birth_place,p_birth_date:v.birth_date,p_origin_school:v.origin_school,p_address:v.address,p_guardian_name:v.guardian_name,p_guardian_phone:v.guardian_phone,p_email:v.email||null,p_department_id:v.department_id||null,p_tracking_token:trackingToken});
 if(error||typeof data!=="string"){console.error("public_admission_submit_failed",error?.code??"invalid_result");redirect(error?.code==="55000"?"/ppdb?error=ditutup":error?.code==="P0001"?"/ppdb?error=terlalu_banyak":"/ppdb?error=kirim");}
 const uploadFields=[
  ["document_identity_card","identity_card"],["document_family_card","family_card"],
  ["document_birth_certificate","birth_certificate"],["document_diploma","diploma"],
  ["document_photo","photo"],["document_other","other"]
 ] as const;
 let uploadFailed=false;
 for(const [field,type] of uploadFields){
  const file=formData.get(field);
  if(file instanceof File&&file.size>0){
   if(!await storeApplicantDocument(db,data,trackingToken,type,file))uploadFailed=true;
  }
 }
 redirect("/ppdb?submitted=1&number="+encodeURIComponent(data)+(uploadFailed?"&upload=failed":"")+"#token="+trackingToken);
}

export async function trackAdmission(formData:FormData):Promise<{ok:true;applicationNumber:string;status:string;createdAt:string;statusHistory:{status:string;createdAt:string}[]}|{ok:false;rateLimited?:boolean}>{
 const parsed=admissionTrackingSchema.safeParse(Object.fromEntries(formData.entries()));
 if(!parsed.success)return {ok:false};
 const {application_number:applicationNumber,tracking_token:trackingToken}=parsed.data;
 const db=await createClient();
 const {data,error}=await db.rpc("track_admission_application",{p_application_number:applicationNumber,p_tracking_token:trackingToken});
 if(error?.code==="P0001")return {ok:false,rateLimited:true};
 if(error||!data||typeof data!=="object"||!["submitted","verified","accepted","rejected","waitlisted"].includes(data.status)
  ||!Array.isArray(data.status_history)) return {ok:false};
 const statusHistory=data.status_history.flatMap((event:unknown)=>{
  if(!event||typeof event!=="object")return [];
  const item=event as {status?:unknown;created_at?:unknown};
  if(typeof item.status!=="string"||!["submitted","verified","accepted","rejected","waitlisted"].includes(item.status)
   ||typeof item.created_at!=="string"||!Number.isFinite(Date.parse(item.created_at)))return [];
  return [{status:item.status,createdAt:item.created_at}];
 });
 return {ok:true,applicationNumber:data.application_number,status:data.status,createdAt:data.created_at,statusHistory};
}


export async function uploadApplicantAdmissionDocument(formData:FormData):Promise<{ok:boolean;message?:string}>{
 const parsed=applicantAdmissionDocumentSchema.safeParse({
  application_number:formData.get("application_number"),
  tracking_token:formData.get("tracking_token"),
  document_type:formData.get("document_type")
 });
 if(!parsed.success)return {ok:false,message:"Data pelacakan atau jenis dokumen tidak valid."};
 const file=formData.get("file");
 if(!(file instanceof File)||file.size<=0)return {ok:false,message:"Pilih file dokumen terlebih dahulu."};
 const db=await createClient();
 const ok=await storeApplicantDocument(db,parsed.data.application_number,parsed.data.tracking_token,parsed.data.document_type,file);
 if(!ok)return {ok:false,message:"Dokumen gagal diunggah. Periksa format dan ukuran file, atau coba lagi."};
 revalidatePath("/ppdb/lacak");
 return {ok:true,message:"Dokumen berhasil diunggah dan menunggu pemeriksaan petugas."};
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

export async function uploadAdmissionDocument(formData:FormData):Promise<void>{
 const parsed=admissionDocumentSchema.safeParse({
  application_id:formData.get("application_id"),
  document_type:formData.get("document_type")
 });
 if(!parsed.success)redirect("/admin/ppdb?error=validasi");
 const session=await getSession();
 if(!session)redirect("/login");
 if(!can(session.access,"admissions:documents")||!can(session.access,"admissions:view"))
  redirect("/admin/ppdb?error=akses");
 const file=formData.get("file");
 if(!(file instanceof File)||file.size<=0)redirect("/admin/ppdb?error=dokumen");
 const buffer=await file.arrayBuffer();
 const bytes=new Uint8Array(buffer);
 const checked=validateUpload("admissionDocs",{
  size:file.size,declaredMime:file.type,head:bytes.subarray(0,16)
 });
 if(!checked.ok)redirect("/admin/ppdb?error=dokumen");
 const db=await createClient();
 const {data:application,error:applicationError}=await db.from("admission_applications")
  .select("id,application_number").eq("id",parsed.data.application_id).maybeSingle();
 if(applicationError||!application)redirect("/admin/ppdb?error=tidak_ditemukan");
 const objectPath=randomObjectPath(application.id,checked.ext);
 const {error:uploadError}=await db.storage.from("admission-docs").upload(objectPath,file,{
  contentType:checked.mime,upsert:false
 });
 if(uploadError){console.error("admission_document_upload_failed",uploadError.message);redirect("/admin/ppdb?error=unggah");}
 const {error:recordError}=await db.from("admission_documents").insert({
  application_id:application.id,document_type:parsed.data.document_type,
  object_path:objectPath,mime_type:checked.mime,size_bytes:file.size,uploaded_by:session.userId
 });
 if(recordError){
  await db.storage.from("admission-docs").remove([objectPath]);
  console.error("admission_document_record_failed",recordError.code);
  redirect("/admin/ppdb?error=simpan");
 }
 await logActivity(db,{action:"upload",module:"admissions",entityType:"admission_document",entityId:application.id,
  summary:"Mengunggah dokumen pengajuan PPDB",changes:{application_number:application.application_number,document_type:parsed.data.document_type,mime_type:checked.mime,size_bytes:file.size}});
 revalidatePath("/admin/ppdb");
 redirect("/admin/ppdb?saved=document");
}


export async function deleteAdmissionDocument(formData:FormData):Promise<void>{
 const parsed=admissionDocumentDeleteSchema.safeParse({document_id:formData.get("document_id")});
 if(!parsed.success)redirect("/admin/ppdb?error=validasi");
 const session=await getSession();
 if(!session)redirect("/login");
 if(!can(session.access,"admissions:delete")||!can(session.access,"admissions:documents")||!can(session.access,"admissions:view"))
  redirect("/admin/ppdb?error=akses");
 const db=await createClient();
 const {data:document,error:readError}=await db.from("admission_documents")
  .select("id,application_id,object_path,document_type").eq("id",parsed.data.document_id).maybeSingle();
 if(readError||!document)redirect("/admin/ppdb?error=document_delete");
 const {error:storageError}=await db.storage.from("admission-docs").remove([document.object_path]);
 if(storageError){
  console.error("admission_document_storage_delete_failed",storageError.message);
  redirect("/admin/ppdb?error=document_delete");
 }
 const {data:deleted,error:deleteError}=await db.from("admission_documents")
  .delete().eq("id",document.id).select("id").maybeSingle();
 if(deleteError||!deleted){
  console.error("admission_document_metadata_delete_failed",deleteError?.code??"not_deleted");
  redirect("/admin/ppdb?error=document_delete");
 }
 await logActivity(db,{action:"delete",module:"admissions",entityType:"admission_document",entityId:document.application_id,
  summary:"Menghapus dokumen pengajuan PPDB",changes:{document_type:document.document_type}});
 revalidatePath("/admin/ppdb");
 redirect("/admin/ppdb?saved=document_deleted");
}
