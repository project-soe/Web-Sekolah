import { describe, expect, it } from "vitest";
import { normalizeSchoolHostname } from "@/lib/tenancy/hostname";

describe("normalizeSchoolHostname", () => {
  it("normalizes case and a trailing DNS dot", () => {
    expect(normalizeSchoolHostname(" SMKN2BATUMARTA2.SCH.ID. ")).toBe("smkn2batumarta2.sch.id");
  });

  it("removes a request port before domain lookup", () => {
    expect(normalizeSchoolHostname("school.example.id:443")).toBe("school.example.id");
  });

  it("converts internationalized domain names to ASCII", () => {
    expect(normalizeSchoolHostname("sekolah.éxample")).toBe("xn--sekolah-9za.xn--xample-9ua");
  });

  it.each([
    "",
    "   ",
    "https://school.example.id",
    "school.example.id/path",
    "school.example.id?next=other",
    "user@school.example.id",
    "school.example.id,attacker.example",
    "localhost",
    "127.0.0.1",
    "[::1]",
    "-bad.example.id",
    "bad-.example.id",
    "bad..example.id",
  ])("rejects invalid or non-domain host input: %s", (input) => {
    expect(normalizeSchoolHostname(input)).toBeNull();
  });

  it("does not treat a valid hostname as tenant authorization", () => {
    // The helper returns only a lookup key. Verified-domain and membership
    // checks are deliberately outside this pure normalization function.
    expect(normalizeSchoolHostname("school.example.id")).toBe("school.example.id");
  });
});
