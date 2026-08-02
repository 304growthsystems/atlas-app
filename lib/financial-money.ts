const POSTGRES_BIGINT_MAX = "9223372036854775807";

const INVALID_FINANCIAL_AMOUNT =
  "Enter a positive dollar amount with no more than two decimal places.";
const FINANCIAL_AMOUNT_TOO_LARGE =
  "Dollar amount exceeds the PostgreSQL bigint range.";

/**
 * Converts strict decimal-dollar text to a canonical cents string.
 *
 * A string result is intentional: Supabase/PostgREST accepts a JSON string for
 * a PostgreSQL bigint RPC argument without routing the value through a
 * JavaScript numeric representation.
 */
export function parsePositiveFinancialAmountToCents(
  value: unknown,
): string {
  if (typeof value !== "string") {
    throw new Error(INVALID_FINANCIAL_AMOUNT);
  }

  const normalized = value.trim();
  if (!/^\d+(?:\.\d{1,2})?$/.test(normalized)) {
    throw new Error(INVALID_FINANCIAL_AMOUNT);
  }

  const [whole, fraction = ""] = normalized.split(".");
  const canonicalWhole = whole.replace(/^0+/, "") || "0";
  const cents = `${canonicalWhole}${fraction.padEnd(2, "0")}`
    .replace(/^0+/, "") || "0";

  if (cents === "0") {
    throw new Error(INVALID_FINANCIAL_AMOUNT);
  }

  if (
    cents.length > POSTGRES_BIGINT_MAX.length
    || (
      cents.length === POSTGRES_BIGINT_MAX.length
      && cents > POSTGRES_BIGINT_MAX
    )
  ) {
    throw new Error(FINANCIAL_AMOUNT_TOO_LARGE);
  }

  return cents;
}
