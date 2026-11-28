import { isCalendarDate } from "@/features/attendance/date";

type AttendanceRedirectResult = "error" | "saved";

export function buildAttendanceRedirect(
  filters: { date?: string | null; month?: string | null },
  result: AttendanceRedirectResult,
  value: string,
): string {
  const params = new URLSearchParams();
  if (filters.date && isCalendarDate(filters.date)) params.set("date", filters.date);
  if (filters.month && /^\\d{4}-(0[1-9]|1[0-2])$/.test(filters.month) && Number(filters.month.slice(0, 4)) >= 1) {
    params.set("month", filters.month);
  }
  params.set(result, value);
  return `/admin/absensi?${params.toString()}`;
}
