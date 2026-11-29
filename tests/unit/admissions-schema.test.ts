import {describe,expect,it} from "vitest";
import {admissionApplicationSchema,admissionStatusSchema,admissionTrackingSchema,admissionDocumentSchema,admissionDocumentDeleteSchema,applicantAdmissionDocumentSchema} from "@/features/admissions/schema";
const valid={full_name:"Calon Siswa",gender:"male",birth_place:"Depok",birth_date:"2010-01-01",origin_school:"SMP Negeri 1",address:"Jalan Merdeka nomor 1",guardian_name:"Orang Tua",guardian_phone:"081234567890",email:"",department_id:"",website:"",consent:"on"};
describe("admissionApplicationSchema",()=>{
 it("accepts a valid application",()=>expect(admissionApplicationSchema.safeParse(valid).success).toBe(true));
 it("rejects impossible and future birth dates",()=>{expect(admissionApplicationSchema.safeParse({...valid,birth_date:"2010-02-31"}).success).toBe(false);expect(admissionApplicationSchema.safeParse({...valid,birth_date:"2999-01-01"}).success).toBe(false);});
 it("rejects invalid gender and guardian phone",()=>{expect(admissionApplicationSchema.safeParse({...valid,gender:"other"}).success).toBe(false);expect(admissionApplicationSchema.safeParse({...valid,guardian_phone:"call-me"}).success).toBe(false);});
 it("rejects oversized text and malformed department IDs",()=>{expect(admissionApplicationSchema.safeParse({...valid,address:"x".repeat(1001)}).success).toBe(false);expect(admissionApplicationSchema.safeParse({...valid,department_id:"nope"}).success).toBe(false);});
 it("accepts consent and flags the honeypot field for server-side silent handling",()=>{expect(admissionApplicationSchema.safeParse({...valid,consent:"on"}).success).toBe(true);expect(admissionApplicationSchema.safeParse({...valid,consent:""}).success).toBe(false);expect(admissionApplicationSchema.safeParse({...valid,website:"spam",consent:"on"}).success).toBe(true);});
});
describe("admissionStatusSchema",()=>{it("allows workflow states only and bounded notes",()=>{const id="11111111-1111-4111-8111-111111111111";expect(admissionStatusSchema.safeParse({id,status:"verified"}).success).toBe(true);expect(admissionStatusSchema.safeParse({id,status:"submitted"}).success).toBe(false);expect(admissionStatusSchema.safeParse({id,status:"accepted",admin_notes:"x".repeat(3001)}).success).toBe(false);});});

describe("admissionTrackingSchema",()=>{
 const valid={application_number:"SPMB-2026-000001",tracking_token:"a".repeat(64)};
 it("accepts a valid application number and 256-bit hex token",()=>expect(admissionTrackingSchema.safeParse(valid).success).toBe(true));
 it("rejects malformed application numbers and short tokens",()=>{
  expect(admissionTrackingSchema.safeParse({...valid,application_number:"SPMB-26-1"}).success).toBe(false);
  expect(admissionTrackingSchema.safeParse({...valid,tracking_token:"abc"}).success).toBe(false);
 });
});

describe("admissionDocumentSchema",()=>{
 const application_id="11111111-1111-4111-8111-111111111111";
 it("accepts supported document categories",()=>expect(admissionDocumentSchema.safeParse({application_id,document_type:"family_card"}).success).toBe(true));
 it("rejects unknown categories and malformed application IDs",()=>{
  expect(admissionDocumentSchema.safeParse({application_id,document_type:"passport"}).success).toBe(false);
  expect(admissionDocumentSchema.safeParse({application_id:"invalid",document_type:"family_card"}).success).toBe(false);
 });
});

describe("admissionDocumentDeleteSchema",()=>{
 it("accepts a valid document UUID",()=>{
  expect(admissionDocumentDeleteSchema.safeParse({document_id:"11111111-1111-4111-8111-111111111111"}).success).toBe(true);
 });
 it("rejects malformed document IDs",()=>{
  expect(admissionDocumentDeleteSchema.safeParse({document_id:"not-a-uuid"}).success).toBe(false);
 });
});

describe("applicantAdmissionDocumentSchema",()=>{
 const valid={application_number:"SPMB-2026-000001",tracking_token:"a".repeat(64),document_type:"family_card"};
 it("accepts verified tracking credentials and supported document types",()=>{
  expect(applicantAdmissionDocumentSchema.safeParse(valid).success).toBe(true);
 });
 it("rejects malformed credentials and unsupported document types",()=>{
  expect(applicantAdmissionDocumentSchema.safeParse({...valid,tracking_token:"short"}).success).toBe(false);
  expect(applicantAdmissionDocumentSchema.safeParse({...valid,application_number:"wrong"}).success).toBe(false);
  expect(applicantAdmissionDocumentSchema.safeParse({...valid,document_type:"executable"}).success).toBe(false);
 });
});
