import { describe, expect, it } from "vitest";
import { canInSchool, parseSchoolAccess } from "@/lib/rbac/school-access";

const schoolA = "c1000000-0000-4000-8000-000000000001";
const schoolB = "c1000000-0000-4000-8000-000000000002";
const membershipA = "c3000000-0000-4000-8000-000000000001";

const validAccess = {
  school_id: schoolA,
  school_slug: "sekolah-a",
  school_name: "Sekolah A",
  membership_id: membershipA,
  roles: ["admin_sekolah"],
  permissions: ["students:read", "students:update"],
};

describe("parseSchoolAccess", () => {
  it("accepts a well-formed membership response for the resolved school", () => {
    expect(parseSchoolAccess(validAccess, schoolA)).toEqual(validAccess);
  });

  it("rejects null when the user has no active membership", () => {
    expect(parseSchoolAccess(null, schoolA)).toBeNull();
  });

  it("rejects a response belonging to another school", () => {
    expect(parseSchoolAccess(validAccess, schoolB)).toBeNull();
  });

  it("rejects malformed or incomplete RPC payloads", () => {
    expect(parseSchoolAccess({ ...validAccess, membership_id: null }, schoolA)).toBeNull();
    expect(parseSchoolAccess({ ...validAccess, permissions: "students:read" }, schoolA)).toBeNull();
    expect(parseSchoolAccess({ ...validAccess, school_id: "not-a-uuid" }, schoolA)).toBeNull();
  });
});

describe("canInSchool", () => {
  it("allows only permissions present in the current school's membership", () => {
    const access = parseSchoolAccess(validAccess, schoolA);
    expect(access).not.toBeNull();
    expect(canInSchool(access!, "students:read")).toBe(true);
    expect(canInSchool(access!, "students:delete")).toBe(false);
  });

  it("does not treat a super-admin role string as a permission bypass", () => {
    const access = parseSchoolAccess({
      ...validAccess,
      roles: ["super_admin"],
      permissions: [],
    }, schoolA);
    expect(access).not.toBeNull();
    expect(canInSchool(access!, "students:delete")).toBe(false);
  });

  it("rejects an empty permission code", () => {
    const access = parseSchoolAccess(validAccess, schoolA);
    expect(access).not.toBeNull();
    expect(canInSchool(access!, "")).toBe(false);
  });
});
