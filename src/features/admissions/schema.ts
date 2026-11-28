import { z } from "zod";
const email = z.union([z.email().trim().max(254), z.literal("")]).optional().default("");
export const admissionApplicationSchema = z.object({
  full_name: z.string().trim().min(2).max(150),
  gender: z.enum(["male", "female"]),
  birth_place: z.string().trim().min(2).max(100),
  birth_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).refine((value) => {
    const date = new Date(value + "T00:00:00.000Z");
    return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value && value < new Date().toISOString().slice(0, 10);
  }, "Tanggal lahir tidak valid"),
  origin_school: z.string().trim().min(2).max(200),
  address: z.string().trim().min(5).max(1000),
  guardian_name: z.string().trim().min(2).max(150),
  guardian_phone: z.string().trim().regex(/^[0-9+().\-\s]{8,30}$/),
  email,
  department_id: z.union([z.string().uuid(), z.literal("")]).optional().default(""),
  website: z.string().max(0).optional().default(""),
});
export const admissionStatusSchema = z.object({
  id: z.string().uuid(),
  status: z.enum(["verified", "accepted", "rejected", "waitlisted"]),
  admin_notes: z.string().trim().max(3000).optional().default(""),
});
export type AdmissionApplicationInput = z.infer<typeof admissionApplicationSchema>;
