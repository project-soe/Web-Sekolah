import "server-only";

import { cache } from "react";
import { headers } from "next/headers";
import { resolveSchoolByHostname, type ResolvedSchool } from "./resolve-school";
import { resolveSchoolContextFromHeaders } from "./context";

/**
 * Request-scoped school identity for Server Components and server actions.
 *
 * This helper is intentionally opt-in: do not wire it into global routing or
 * tenant-filtered queries until operational school_id constraints, RLS,
 * trusted-host deployment behavior, and the legacy-host migration are ready.
 * Hostname resolution identifies a public school; it never grants membership.
 */
export const getCurrentSchoolContext = cache(
  async (): Promise<ResolvedSchool | null> => {
    const requestHeaders = await headers();
    return resolveSchoolContextFromHeaders(requestHeaders, resolveSchoolByHostname);
  },
);
