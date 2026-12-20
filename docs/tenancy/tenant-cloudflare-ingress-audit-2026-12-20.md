# Tenant hostname ingress and Cloudflare/OpenNext audit

Date: 2026-12-20  
Status: read-only architecture and source audit; deployed header behavior remains an explicit verification gate

## Scope and safety

This audit follows the tenant identity, public-read, write-path, and legacy-ownership audits. It examines the hostname trust boundary between Cloudflare Workers, the OpenNext adapter, Next.js request handling, and the existing school resolver.

No production schema, data, RLS policy, grant, Storage object, Worker configuration, application code, or tenant activation was changed. No school was selected or activated. The shared Supabase database architecture remains unchanged.

## Executive findings

1. The current hostname helper reads only the request `Host` header. It deliberately ignores `x-forwarded-host`.
2. The server-only school resolver normalizes the supplied hostname and asks the database resolver to return a school only for an active school/domain mapping. It does not grant membership or permissions.
3. Request-scoped context exists but is opt-in. It is not wired into global routing or public query paths.
4. The deployed application is a Next.js 16.4.6 application built with `@opennextjs/cloudflare ^1.20.18` and deployed as a Cloudflare Worker. Source inspection alone does not prove which hostname value reaches Next.js for every domain/deployment path.
5. Do not start trusting `x-forwarded-host` in application code until the actual Cloudflare Worker ingress contract is verified. A forwarded header is not trustworthy merely because it has a familiar name.
6. Next.js Server Actions have a separate Origin/host CSRF check. Its documented comparison uses `x-forwarded-host` when present and falls back to `host`; any ingress change must preserve this security behavior and must not broadly relax `allowedOrigins`.
7. Tenant resolution must remain inactive globally until hostname ingress, public reads, write paths, RLS, Storage, legacy ownership, and rollback behavior are ready.

## 1. Current source behavior

### Hostname normalization

`src/lib/tenancy/hostname.ts`:
- rejects empty/oversized values, whitespace, URL paths, query/fragment, slash/backslash, comma, credentials, localhost, IP literals, and malformed DNS labels;
- canonicalizes case, IDN/punycode, optional port handling, and a trailing dot;
- reads only `Host` through `schoolHostnameFromHeaders()`;
- explicitly ignores forwarded-host headers pending verification of a trusted proxy boundary.

Normalization is input hygiene, not proof that a domain belongs to a school.

### School resolution

`src/lib/tenancy/context.ts` obtains the normalized hostname from the request headers and calls the supplied resolver.

`src/lib/tenancy/resolve-school.ts` is server-only. It calls `resolve_school_by_hostname`, validates the returned identity, and returns null on invalid input, database errors, or unexpected results. The database resolver is responsible for verified/active domain mapping.

A resolved public school identity is not an authenticated membership and is not an authorization decision.

### Request context

`src/lib/tenancy/request-context.ts` uses React `cache()` around Next.js `headers()` and the resolver. It is request/render-scoped memoization, not a persistent cross-request cache.

The helper documentation says it is intentionally opt-in. Source search and prior query audits found no global routing integration and no tenant filter in the current public query modules.

### Deployment configuration

Inspected repository configuration:
- Next.js: `16.4.6`
- OpenNext Cloudflare adapter: `^1.20.18`
- Worker entry point: `.open-next/worker.js`
- Wrangler compatibility date: `2026-11-19`
- Worker name: `web-sekolah`
- OpenNext configuration: `defineCloudflareConfig()`
- No active `src/proxy.ts` was found; `src/proxy.ts.off` is an inactive file and must not be treated as deployed middleware/proxy behavior.
- `next.config.ts` currently sets Server Actions body size but does not configure `serverActions.allowedOrigins`.

## 2. Trust boundary: what is known and what is not

### Known from source

- Application code currently trusts the raw `Host` header as its only hostname candidate after normalization.
- Application code does not trust `x-forwarded-host`.
- Cloudflare Worker receives an incoming Request, but this repository audit does not instrument or observe the exact Request headers passed through OpenNext into Next.js.
- OpenNext is the adapter between Next.js output and the Worker runtime.
- The hostname resolver is not globally activated.

### Not yet proven in the deployed runtime

The following must be observed using a safe diagnostic path before changing hostname extraction:

- Whether `Host` inside the Next.js request is the original custom hostname, the `workers.dev` hostname, or another normalized value.
- Whether `x-forwarded-host` is present, and whether it is overwritten by Cloudflare/OpenNext or can be supplied by a client.
- Whether behavior differs between the production `workers.dev` URL, any configured custom domain, preview deployments, and deployment version-skew handling.
- Whether a proxy or Worker route exists in front of the Worker and, if so, exactly which component overwrites forwarded headers.
- Whether redirects, Server Components, Route Handlers, and Server Actions observe the same effective host contract.

Do not infer these facts from a browser URL, DNS configuration, or local development behavior.

## 3. Server Actions CSRF interaction

Next.js documentation describes Server Actions Origin validation against the request host: `x-forwarded-host` is used when present, otherwise `host` is used. This is separate from tenant identity resolution.

Consequences:
- Do not strip or rewrite `x-forwarded-host` casually.
- Do not add broad `allowedOrigins` entries to work around a host mismatch.
- Do not make tenant identity depend on a header that the Server Actions CSRF check may also consume unless the trusted ingress boundary is explicit.
- Any proxy/header normalization must be tested for both legitimate same-origin actions and cross-origin rejection.
- Missing Origin behavior must be tested separately; do not assume the CSRF check covers requests that omit Origin.

Reference: [Next.js Server Actions configuration and allowed origins](https://nextjs.org/docs/app/api-reference/config/next-config-js/serverActions).

## 4. Required runtime verification

Before implementing forwarded-host support, create a temporary, access-controlled diagnostic that reports only sanitized header metadata. It must not return cookies, authorization headers, Supabase keys, tokens, IP addresses, or arbitrary request headers. Remove the diagnostic after the test.

Test the actual deployed Worker in each available ingress mode:

| Case | Request path | Required observation |
|---|---|---|
| A | Production `workers.dev` hostname | Effective Host and forwarded-host presence/value |
| B | Each configured school/custom domain | Effective Host and forwarded-host presence/value |
| C | Preview deployment hostname | Confirm preview host cannot resolve a production school |
| D | Client supplies forged `x-forwarded-host` | Determine whether edge overwrites it; forged value must never select another tenant |
| E | Duplicate/comma-separated forwarded host | Reject as ambiguous |
| F | Unknown hostname | Resolver returns no school |
| G | Pending/unverified domain | Resolver returns no school |
| H | Inactive domain/school | Resolver returns no school |
| I | Malformed hostname / IP / localhost | Reject before database lookup |
| J | Legitimate Server Action | Same-origin action succeeds |
| K | Cross-origin Server Action | Origin mismatch remains rejected |
| L | Deployment/version-skew window | Host contract remains safe during old/new asset or Worker routing |

Record observations for each ingress path and deployment version. Do not store raw sensitive headers in logs.

## 5. Acceptable implementation patterns after verification

Choose only one explicit trusted boundary; do not combine ambiguous fallbacks.

### Pattern 1: original Host is preserved

If runtime evidence proves that `Host` is the original requested hostname for every supported production ingress path, retain the current Host-only helper. Add integration tests for the proven behavior. This is the simplest and preferred outcome.

### Pattern 2: Cloudflare-controlled canonical host

If OpenNext does not preserve the original host, establish a canonical hostname value at a boundary that is demonstrably controlled by Cloudflare:
- the edge must overwrite the canonical value, never pass through a client-supplied value;
- the application must accept it only on the documented trusted Worker path;
- direct requests and preview hosts must not be able to inject it;
- reject multiple values, comma-separated values, malformed values, and disagreement with the edge's trusted request metadata;
- keep Server Actions Origin validation intact and test it end-to-end.

Do not implement this pattern until the exact Cloudflare/OpenNext mechanism and deployment configuration are documented and tested.

### Prohibited shortcuts

- Blindly preferring `x-forwarded-host` over `Host`.
- Trusting `x-original-host`, `forwarded`, or another client-visible header without an edge overwrite guarantee.
- Falling back to an arbitrary first/last forwarded-host value.
- Treating `workers.dev`, preview, or an unknown host as a default school.
- Adding all school domains to `allowedOrigins` as a substitute for a correct ingress boundary.
- Enabling global tenant routing before public reads, RLS, writes, Storage, and legacy data ownership are tenant-safe.

## 6. Tenant-resolution acceptance criteria

A future implementation may be considered only when all of the following hold:

- Exactly one canonical hostname is derived from a documented trusted source.
- Unknown, pending, unverified, inactive, malformed, and preview hosts resolve to no school.
- Client-supplied forwarded headers cannot select or spoof a school.
- Verified school domains resolve only to their mapped active school.
- Hostname resolution does not grant a user membership or permission.
- Server Actions same-origin requests continue to work and cross-origin requests continue to fail.
- Route Handlers, Server Components, Server Actions, and public PPDB entry points share the same request-scoped school identity.
- Tenant identity is passed to database writes from trusted server context, never from form fields or client JSON.
- Public reads, staff writes, RLS policies, RPCs, and Storage paths enforce the same school boundary.
- Preview and rollback behavior cannot expose production tenant data.

## 7. Implementation sequence and release gates

1. Complete the runtime observation matrix without changing tenant routing.
2. Document the chosen trusted ingress contract and add automated tests that reproduce it.
3. Implement a single canonical-host extraction function; retain fail-closed behavior.
4. Add request-context integration at server boundaries, initially in tests or non-sensitive diagnostic paths.
5. Complete tenant-aware public read, staff write, RPC, RLS, and Storage changes from the preceding audits.
6. Verify legacy ownership mapping and rollback before assigning any of the 334 unassigned legacy rows.
7. Only after all gates pass, plan a separately reviewed tenant-routing cutover.

No tenant backfill, first-school selection, membership migration, global routing activation, RLS cutover, or Storage object movement is authorized by this audit.

## References

- [Next.js Server Actions configuration](https://nextjs.org/docs/app/api-reference/config/next-config-js/serverActions)
- [Cloudflare Workers Request API](https://developers.cloudflare.com/workers/runtime-apis/request/)
- [Cloudflare OpenNext guide](https://developers.cloudflare.com/workers/framework-guides/web-apps/nextjs/)
- [OpenNext Cloudflare adapter](https://opennext.js.org/cloudflare)
