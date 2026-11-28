import { describe, expect, it, vi } from "vitest";
import { loadDashboardCount } from "@/features/admin/dashboard-count";

describe("loadDashboardCount", () => {
  it("preserves a legitimate zero result", async () => {
    await expect(loadDashboardCount(() => Promise.resolve({ count: 0, error: null }))).resolves.toEqual({
      count: 0,
      error: false,
    });
  });

  it("returns a successful non-zero count", async () => {
    await expect(loadDashboardCount(() => Promise.resolve({ count: 12, error: null }))).resolves.toEqual({
      count: 12,
      error: false,
    });
  });

  it("does not turn a Supabase query error into zero", async () => {
    await expect(loadDashboardCount(() => Promise.resolve({
      count: null,
      error: { message: "permission denied" },
    }))).resolves.toEqual({ count: null, error: true });
  });

  it("handles a rejected query promise", async () => {
    await expect(loadDashboardCount(() => Promise.reject(new Error("network unavailable")))).resolves.toEqual({
      count: null,
      error: true,
    });
  });

  it("handles a synchronous exception while constructing the query", async () => {
    const query = vi.fn(() => { throw new Error("query construction failed"); });
    await expect(loadDashboardCount(query)).resolves.toEqual({ count: null, error: true });
    expect(query).toHaveBeenCalledOnce();
  });
});
