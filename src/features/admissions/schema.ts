import { z } from "zod";
export const admissionApplicationSchema = z.object({
 full_name:z.string().trim().min(2).max(150), gender:z.enum(["male","female"]),
 birth_place:z.string().trim().min(2).max(100),
 birth_date:z.string().regex(/^\d{4}-\d{2}-\d{2}$/).refine(v=>{const d=new Date(v+"T00:00:00.000Z");return !Number.isNaN(d.getTime())&&d.toISOString().slice(0,10)===v&&v<new Date().toISOString().slice(0,10);}),
 origin_school:z.string().trim().min(2).max(200),address:z.string().trim().min(5).max(1000),
 guardian_name:z.string().trim().min(2).max(150),guardian_phone:z.string().trim().regex(/^[0-9+().\-\s]{8,30}$/),
 email:z.union([z.email().trim().max(254),z.literal("")]).optional().default(""),
 department_id:z.union([z.string().uuid(),z.literal("")]).optional().default(""),
 website:z.string().max(200).optional().default(""), consent:z.literal("on")
});
export const admissionStatusSchema=z.object({id:z.string().uuid(),status:z.enum(["verified","accepted","rejected","waitlisted"]),admin_notes:z.string().trim().max(3000).optional().default("")});

export function isAdmissionWindowOpen(settings: { is_open: boolean; opens_at: string | null; closes_at: string | null } | null, now = Date.now()) {
 return Boolean(settings?.is_open && (!settings.opens_at || new Date(settings.opens_at).getTime() <= now) && (!settings.closes_at || new Date(settings.closes_at).getTime() > now));
}

export const admissionTrackingSchema=z.object({
 application_number:z.string().trim().toUpperCase().regex(/^SPMB-[0-9]{4}-[0-9]{6}$/),
 tracking_token:z.string().trim().toLowerCase().regex(/^[0-9a-f]{64}$/)
});

export const admissionDocumentSchema=z.object({
 application_id:z.string().uuid(),
 document_type:z.enum(["identity_card","family_card","birth_certificate","diploma","photo","other"])
});

export const applicantAdmissionDocumentSchema=z.object({
 application_number:z.string().trim().toUpperCase().regex(/^SPMB-[0-9]{4}-[0-9]{6}$/),
 tracking_token:z.string().trim().toLowerCase().regex(/^[0-9a-f]{64}$/),
 document_type:z.enum(["identity_card","family_card","birth_certificate","diploma","photo","other"])
});
export const admissionDocumentDeleteSchema=z.object({
 document_id:z.string().uuid()
});
