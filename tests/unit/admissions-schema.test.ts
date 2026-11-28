import { describe, expect, it } from "vitest";
import { admissionApplicationSchema, admissionStatusSchema } from "@/features/admissions/schema";
const valid = { full_name: "Calon Siswa", gender: "male", birth_place: "Depok", birth_date: "2010-01-01", origin_school: "SMP Negeri 1", address: "Jalan Merdeka nomor 1", guardian_name: "Orang Tua", guardian_phone: "081234567890", email: "", department_id: "", website: "" };
describe("admissionApplicationSchema", () => {
  it("accepts a valid application", () => expect(admissionApplicationSchema.safeParse(valid).success).toBe(true));
  it("rejects an impossible birth date", () => expect(admissionApplicationSchema.safeParse({ ...valid, birth_date: "2010-02-31" }).success).toBe(false));
  it("rejects a future birth date", () => expect(admissionApplicationSchema.safeParse({ ...valid, birth_date: "2999-01-01" }).success).toBe(false));
  it("rejects an unknown gender and malformed guardian phone", () => {
    expect(admissionApplicationSchema.safeParse({ ...valid, gender: "other" }).success).toBe(false);
    expect(admissionApplicationSchema.safeParse({ ...valid, guardian_phone: "call-me" }).success).toBe(false);
  });
  it("rejects oversized text and malformed department IDs", () => {
    expect(admissionApplicationSchema.safeParse({ ...valid, address: "x".repeat(1001) }).success).toBe(false);
    expect(admissionApplicationSchema.safeParse({ ...valid, department_id: "not-a-uuid" }).success).toBe(false);
  });
  it("accepts the honeypot only when empty", () => {
    expect(admissionApplicationSchema.safeParse({ ...valid, website: "spam" }).success).toBe(false);
  });
});
describe("admissionStatusSchema", () => {
  it("allows only workflow statuses and bounded notes", () => {
    expect(admissionStatusSchema.safeParse({ id: "11111111-1111-4111-8111-111111111111", status: "verified" }).success).toBe(true);
    expect(admissionStatusSchema.safeParse({ id: "11111111-1111-4111-8111-111111111111", status: "submitted" }).success).toBe(false);
    expect(admissionStatusSchema.safeParse({ id: "11111111-1111-4111-8111-111111111111", status: "accepted", admin_notes: "x".repeat(3001) }).success).toBe(false);
  });
});
