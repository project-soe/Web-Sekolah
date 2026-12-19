import { schoolHostnameFromHeaders } from "./hostname";
import type { ResolvedSchool } from "./resolve-school";

export type SchoolResolver = (hostname: string) => Promise<ResolvedSchool | null>;

/**
 * Resolve a tenant only from the request Host header.
 * Forwarded headers are deliberately excluded until the deployment proxy
 * boundary is explicitly verified and configured.
 */
export async function resolveSchoolContextFromHeaders(
  requestHeaders: Pick<Headers, "get">,
  resolver: SchoolResolver,
): Promise<ResolvedSchool | null> {
  const hostname = schoolHostnameFromHeaders(requestHeaders);
  if (!hostname) return null;
  return resolver(hostname);
}
