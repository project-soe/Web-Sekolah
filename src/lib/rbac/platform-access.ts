import { z } from "zod";

export const platformAccessSchema = z.object({
  role_codes: z.array(
    z.enum(["super_admin", "superadmin", "platform_support"]),
  ),
});

export type PlatformAccess = z.infer<typeof platformAccessSchema>;
export type PlatformRole = PlatformAccess["role_codes"][number];

/** Parse the platform-only RPC response; malformed data fails closed. */
export function parsePlatformAccess(value: unknown): PlatformAccess | null {
  const parsed = platformAccessSchema.safeParse(value);
  if (!parsed.success || parsed.data.role_codes.length === 0) return null;
  return parsed.data;
}

export function hasPlatformRole(
  access: PlatformAccess,
  role: PlatformRole,
): boolean {
  return access.role_codes.includes(role);
}
