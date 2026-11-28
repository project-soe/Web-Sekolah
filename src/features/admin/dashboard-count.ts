export type DashboardCountResult = {
  count: number | null;
  error: boolean;
};

type CountResponse = {
  count: number | null;
  error: { message: string } | null;
};

/**
 * Load a dashboard count without conflating a legitimate zero with a failed
 * query. Accept a factory so synchronous query-construction errors are caught
 * alongside rejected promises and Supabase error responses.
 */
export async function loadDashboardCount(
  query: () => PromiseLike<CountResponse>,
): Promise<DashboardCountResult> {
  try {
    const result = await query();
    return result.error
      ? { count: null, error: true }
      : { count: result.count ?? 0, error: false };
  } catch {
    return { count: null, error: true };
  }
}
