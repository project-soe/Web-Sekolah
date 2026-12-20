import { describe, expect, it } from "vitest";
import {
  hasPlatformRole,
  parsePlatformAccess,
} from "@/lib/rbac/platform-access";

describe("parsePlatformAccess", () => {
  it("accepts known platform roles", () => {
    expect(parsePlatformAccess({ role_codes: ["super_admin"] })).toEqual({
      role_codes: ["super_admin"],
    });
    expect(parsePlatformAccess({ role_codes: ["platform_support"] })).toEqual({
      role_codes: ["platform_support"],
    });
  });

  it("rejects missing, empty, malformed, or unknown role payloads", () => {
    expect(parsePlatformAccess(null)).toBeNull();
    expect(parsePlatformAccess({ role_codes: [] })).toBeNull();
    expect(parsePlatformAccess({ role_codes: "super_admin" })).toBeNull();
    expect(parsePlatformAccess({ role_codes: ["school_admin"] })).toBeNull();
  });

  it("checks exact platform roles without granting school permissions", () => {
    const access = parsePlatformAccess({ role_codes: ["super_admin"] });
    expect(access).not.toBeNull();
    expect(hasPlatformRole(access!, "super_admin")).toBe(true);
    expect(hasPlatformRole(access!, "platform_support")).toBe(false);
  });
});

 
describe("platform role guard contract", () => {
  it("does not treat a school-only role as a platform role", () => {
    expect(parsePlatformAccess({ role_codes: ["school_admin"] })).toBeNull();
  });

  it("does not treat super_admin and platform_support as interchangeable", () => {
    const support = parsePlatformAccess({ role_codes: ["platform_support"] });
    expect(support).not.toBeNull();
    expect(hasPlatformRole(support!, "platform_support")).toBe(true);
    expect(hasPlatformRole(support!, "super_admin")).toBe(false);
  });
});
