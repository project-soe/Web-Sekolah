/**
 * Canonicalize a request hostname for lookup in school_domains.
 *
 * This helper only normalizes a hostname; it does not verify domain ownership,
 * resolve a school, or grant access to a tenant. Those checks must happen on
 * the server against verified school_domains records.
 */
export function normalizeSchoolHostname(input: string | null | undefined): string | null {
  if (typeof input !== "string") return null;

  const raw = input.trim();
  if (
    raw.length === 0 ||
    raw.length > 512 ||
    /[\s/@?#\\\\,%]/.test(raw) ||
    raw.includes("://")
  ) {
    return null;
  }

  try {
    // URL.hostname handles case folding, IDN -> punycode, and optional ports.
    const parsed = new URL(`http://${raw}`);
    if (parsed.username || parsed.password || parsed.pathname !== "/" || parsed.search || parsed.hash) {
      return null;
    }

    const hostname = parsed.hostname.toLowerCase().replace(/\.$/, "");
    if (
      hostname.length === 0 ||
      hostname.length > 253 ||
      hostname === "localhost" ||
      hostname.startsWith("[") ||
      /^\d{1,3}(?:\.\d{1,3}){3}$/.test(hostname)
    ) {
      return null;
    }

    const labels = hostname.split(".");
    if (
      labels.length < 2 ||
      labels.some((label) =>
        label.length === 0 ||
        label.length > 63 ||
        !/^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$/.test(label)
      )
    ) {
      return null;
    }

    return hostname;
  } catch {
    return null;
  }
}


/**
 * Read only the Host header. Forwarded host headers are intentionally ignored
 * until the deployment's trusted proxy boundary is explicitly configured.
 */
export function schoolHostnameFromHeaders(
  requestHeaders: Pick<Headers, "get">,
): string | null {
  return normalizeSchoolHostname(requestHeaders.get("host"));
}
