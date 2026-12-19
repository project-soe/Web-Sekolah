import { describe, expect, it, vi } from "vitest";
import { resolveSchoolContextFromHeaders } from "@/lib/tenancy/context";

const school = {
  school_id: "123e4567-e89b-42d3-a456-426614174000",
  school_slug: "school-a",
  school_name: "School A",
};

describe("resolveSchoolContextFromHeaders", () => {
  it("resolves only the canonical Host header", async () => {
    const resolver = vi.fn().mockResolvedValue(school);
    const requestHeaders = new Headers({
      host: "SCHOOL-A.example.sch.id:443",
      "x-forwarded-host": "school-b.example.sch.id",
    });

    await expect(resolveSchoolContextFromHeaders(requestHeaders, resolver)).resolves.toEqual(school);
    expect(resolver).toHaveBeenCalledOnce();
    expect(resolver).toHaveBeenCalledWith("school-a.example.sch.id");
  });

  it("does not call the resolver when Host is absent or invalid", async () => {
    const resolver = vi.fn().mockResolvedValue(school);

    await expect(
      resolveSchoolContextFromHeaders(
        new Headers({ "x-forwarded-host": "school-a.example.sch.id" }),
        resolver,
      ),
    ).resolves.toBeNull();
    await expect(
      resolveSchoolContextFromHeaders(new Headers({ host: "invalid host" }), resolver),
    ).resolves.toBeNull();
    expect(resolver).not.toHaveBeenCalled();
  });

  it("returns null when the verified hostname has no active school mapping", async () => {
    const resolver = vi.fn().mockResolvedValue(null);

    await expect(
      resolveSchoolContextFromHeaders(
        new Headers({ host: "unknown.example.sch.id" }),
        resolver,
      ),
    ).resolves.toBeNull();
    expect(resolver).toHaveBeenCalledWith("unknown.example.sch.id");
  });
});
