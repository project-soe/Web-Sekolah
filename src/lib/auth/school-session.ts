import "server-only";

import { cache } from "react";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { getCurrentSchoolContext } from "@/lib/tenancy/request-context";
import { canInSchool, parseSchoolAccess, type SchoolAccess } from "@/lib/rbac/school-access";

export type SchoolSession = {
  userId: string;
  email: string;
  school: {
    school_id: string;
    school_slug: string;
    school_name: string;
  };
  access: SchoolAccess;
};

/**
 * Tenant-scoped session, intentionally parallel to the legacy global session.
 *
 * Hostname resolution selects a school but does not grant membership. The
 * membership RPC is the sole source of school roles and permissions. Errors,
 * missing context, and mismatched RPC responses fail closed without fallback.
 */
export const getSchoolSession = cache(async (): Promise<SchoolSession | null> => {
  const school = await getCurrentSchoolContext();
  if (!school) return null;

  const supabase = await createClient();
  const {
    data: { user },
    error: userError,
  } = await supabase.auth.getUser();

  if (userError || !user) return null;

  try {
    const { data, error } = await supabase.rpc("my_school_access", {
      p_school_id: school.school_id,
    });

    if (error) return null;

    const access = parseSchoolAccess(data, school.school_id);
    if (!access) return null;

    return {
      userId: user.id,
      email: user.email ?? "",
      school,
      access,
    };
  } catch {
    return null;
  }
});

/** Require an authenticated user with an active membership on this hostname. */
export async function requireSchoolSession(): Promise<SchoolSession> {
  const session = await getSchoolSession();
  if (!session) redirect("/login");
  return session;
}

/**
 * Require a permission granted by this school's active membership.
 * Platform roles and legacy global permissions do not bypass this check.
 */
export async function requireSchoolPermission(permission: string): Promise<SchoolSession> {
  const session = await requireSchoolSession();
  if (!canInSchool(session.access, permission)) {
    redirect("/admin?akses=ditolak");
  }
  return session;
}
