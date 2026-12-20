import "server-only";

import { cache } from "react";
import { createClient } from "@/lib/supabase/server";
import {
  parsePlatformAccess,
  type PlatformAccess,
} from "@/lib/rbac/platform-access";

export type PlatformSession = {
  userId: string;
  email: string;
  access: PlatformAccess;
};

/**
 * Platform identity is independent from hostname and school membership.
 * A platform role never creates or implies access to any school tenant.
 */
export const getPlatformSession = cache(async (): Promise<PlatformSession | null> => {
  const supabase = await createClient();
  const {
    data: { user },
    error: userError,
  } = await supabase.auth.getUser();

  if (userError || !user) return null;

  try {
    const { data, error } = await supabase.rpc("my_platform_access");
    if (error) return null;

    const access = parsePlatformAccess(data);
    if (!access) return null;

    return {
      userId: user.id,
      email: user.email ?? "",
      access,
    };
  } catch {
    return null;
  }
});
