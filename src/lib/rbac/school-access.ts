import { z } from "zod";

export const schoolAccessSchema = z.object({
  school_id: z.uuid(),
  school_slug: z.string().min(1),
  school_name: z.string().min(1),
  membership_id: z.uuid(),
  roles: z.array(z.string().min(1)),
  permissions: z.array(z.string().min(1)),
});

export type SchoolAccess = z.infer<typeof schoolAccessSchema>;

/**
 * Parse the membership-scoped RPC response and bind it to the resolved school.
 * A valid response for a different school is never accepted.
 */
export function parseSchoolAccess(
  value: unknown,
  expectedSchoolId: string,
): SchoolAccess | null {
  const parsed = schoolAccessSchema.safeParse(value);
  if (!parsed.success || parsed.data.school_id !== expectedSchoolId) return null;
  return parsed.data;
}

/** School permissions never inherit platform-admin bypasses. */
export function canInSchool(access: SchoolAccess, permission: string): boolean {
  return permission.length > 0 && access.permissions.includes(permission);
}
