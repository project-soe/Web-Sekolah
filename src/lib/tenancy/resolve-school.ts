import "server-only";

import { z } from "zod";
import { createPublicClient } from "@/lib/supabase/public";
import { normalizeSchoolHostname } from "./hostname";

const resolvedSchoolSchema = z.object({
  school_id: z.uuid(),
  school_slug: z.string().min(1),
  school_name: z.string().min(1),
});

export type ResolvedSchool = z.infer<typeof resolvedSchoolSchema>;

/**
 * Resolve public school identity through the database's verified-domain
 * resolver. Hostname resolution does not grant user membership or permissions.
 *
 * This function is intentionally not wired into global routing yet. Public
 * queries and operational RLS must become tenant-aware before activation.
 */
export async function resolveSchoolByHostname(
  input: string | null | undefined,
): Promise<ResolvedSchool | null> {
  const hostname = normalizeSchoolHostname(input);
  if (!hostname) return null;

  try {
    const { data, error } = await createPublicClient().rpc(
      "resolve_school_by_hostname",
      { p_hostname: hostname },
    );

    if (error || !Array.isArray(data) || data.length !== 1) return null;
    const parsed = resolvedSchoolSchema.safeParse(data[0]);
    return parsed.success ? parsed.data : null;
  } catch {
    return null;
  }
}
