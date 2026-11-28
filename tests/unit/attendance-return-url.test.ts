import { describe, expect, it } from "vitest";
import { buildAttendanceRedirect } from "@/features/attendance/attendance-return-url";

describe("buildAttendanceRedirect", () => {
  it("preserves valid daily and monthly filters after an action", () => {
    expect(buildAttendanceRedirect(
      { date: "2026-11-21", month: "2026-10" },
      "saved",
      "koreksi",
    )).toBe("/admin/absensi?date=2026-11-21&month=2026-10&saved=koreksi");
  });

  it("preserves valid filters when an action fails", () => {
    expect(buildAttendanceRedirect(
      { date: "2024-02-29", month: "2024-02" },
      "error",
      "kunci",
    )).toBe("/admin/absensi?date=2024-02-29&month=2024-02&error=kunci");
  });

  it("drops invalid filter values rather than reflecting them into the redirect", () => {
    expect(buildAttendanceRedirect(
      { date: "2026-02-30", month: "0000-11" },
      "error",
      "validasi",
    )).toBe("/admin/absensi?error=validasi");
  });
});
