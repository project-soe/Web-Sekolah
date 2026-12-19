import { describe, expect, it } from "vitest";
import {
  normalizeSchoolHostname,
  schoolHostnameFromHeaders,
} from "@/lib/tenancy/hostname";

describe("normalizeSchoolHostname", () => {
  it("lowercases DNS names and removes an optional port and trailing dot", () => {
    expect(normalizeSchoolHostname("SMK2.Example.sch.id:443")).toBe(
      "smk2.example.sch.id",
    );
    expect(normalizeSchoolHostname("smk2.example.sch.id.")).toBe(
      "smk2.example.sch.id",
    );
  });

  it.each([
    "",
    "localhost",
    "https://school.example.sch.id",
    "school.example.sch.id/path",
    "user@school.example.sch.id",
    "school..example.sch.id",
    "-bad.example.sch.id",
    "bad-.example.sch.id",
    "bad host.example.sch.id",
    "school.example.sch.id:invalid",
    "127.0.0.1",
    "[::1]",
    "a".repeat(64) + ".example.sch.id",
  ])("rejects invalid host %s", (host) => {
    expect(normalizeSchoolHostname(host)).toBeNull();
  });

  it("returns null for missing values", () => {
    expect(normalizeSchoolHostname(null)).toBeNull();
    expect(normalizeSchoolHostname(undefined)).toBeNull();
  });
});

describe("schoolHostnameFromHeaders", () => {
  it("uses Host and never falls back to x-forwarded-host", () => {
    const headers = new Headers({
      "x-forwarded-host": "school-a.example.sch.id",
    });
    expect(schoolHostnameFromHeaders(headers)).toBeNull();

    headers.set("host", "school-b.example.sch.id");
    expect(schoolHostnameFromHeaders(headers)).toBe("school-b.example.sch.id");
  });
});
