import "server-only";

export const OPERATIONAL_SUMMARY_CODES = [
  "active_campaigns",
  "inventory_finalized",
  "artwork_print_ready",
  "financially_satisfied_placements",
  "production_packages_prepared",
  "printer_handoffs_recorded",
  "mailed_or_published_campaigns",
] as const;

export const OPERATIONAL_SUMMARY_KINDS = [
  "general",
  "sales",
  "artwork",
  "financial",
  "production",
] as const;

export type OperationalSummaryCode =
  (typeof OPERATIONAL_SUMMARY_CODES)[number];
export type OperationalSummaryKind =
  (typeof OPERATIONAL_SUMMARY_KINDS)[number];

type OperationalSummaryRole =
  | "owner"
  | "administrator"
  | "finance"
  | "sales_manager"
  | "designer"
  | "salesperson";

export type OperationalSummaryRawRow = {
  summary_code: OperationalSummaryCode;
  kind: OperationalSummaryKind;
  display_label: string;
  count: string | number | bigint;
};

export type OperationalSummary = {
  summaryCode: OperationalSummaryCode;
  kind: OperationalSummaryKind;
  displayLabel: string;
  count: string;
  countNumber: number | null;
};

const ROW_KEYS = ["summary_code", "kind", "display_label", "count"] as const;
const CODE_SET = new Set<string>(OPERATIONAL_SUMMARY_CODES);
const KIND_SET = new Set<string>(OPERATIONAL_SUMMARY_KINDS);
const ROLE_SET = new Set<OperationalSummaryRole>([
  "owner",
  "administrator",
  "finance",
  "sales_manager",
  "designer",
  "salesperson",
]);
const SUMMARY_CODE_ORDER = new Map<string, number>(
  OPERATIONAL_SUMMARY_CODES.map((code, index) => [code, index]),
);
const UNSAFE_TEXT = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]|(?:https?:\/\/|www\.)|(?:sqlstate|membership_id|actor_id|storage_object|receipt_id|allocation_id|waiver_id)/i;

const ROLE_ALLOWED_CODES: Record<OperationalSummaryRole, readonly OperationalSummaryCode[]> = {
  owner: OPERATIONAL_SUMMARY_CODES,
  administrator: OPERATIONAL_SUMMARY_CODES,
  finance: ["active_campaigns", "financially_satisfied_placements"],
  sales_manager: [
    "active_campaigns",
    "inventory_finalized",
    "artwork_print_ready",
    "production_packages_prepared",
    "printer_handoffs_recorded",
  ],
  designer: [
    "active_campaigns",
    "artwork_print_ready",
    "production_packages_prepared",
    "printer_handoffs_recorded",
    "mailed_or_published_campaigns",
  ],
  salesperson: [],
};

const CANONICAL_BIGINT = /^(0|[1-9][0-9]{0,30})$/;

function isKnown<T extends string>(value: unknown, values: Set<string>): value is T {
  return typeof value === "string" && values.has(value);
}

function isExactDataRecord(value: unknown): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null) return false;
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;
  if (Object.getOwnPropertySymbols(value).length !== 0) return false;
  const names = Object.getOwnPropertyNames(value);
  if (names.length !== ROW_KEYS.length) return false;
  const expected = new Set<string>(ROW_KEYS);
  if (!names.every((name) => expected.has(name))) return false;
  return names.every((name) => {
    const descriptor = Object.getOwnPropertyDescriptor(value, name);
    return descriptor !== undefined && "value" in descriptor;
  });
}

function isSafeLabel(value: unknown): value is string {
  return typeof value === "string"
    && value.length >= 1
    && value.length <= 120
    && value.trim() === value
    && !UNSAFE_TEXT.test(value);
}

function toCanonicalCount(value: unknown): string | null {
  if (typeof value === "bigint") {
    return value >= BigInt(0) ? value.toString() : null;
  }
  if (typeof value === "number") {
    if (!Number.isSafeInteger(value) || value < 0) return null;
    return String(value);
  }
  if (typeof value === "string" && CANONICAL_BIGINT.test(value)) {
    return value;
  }
  return null;
}

function toSafeNumber(value: string): number | null {
  const numeric = BigInt(value);
  return numeric <= BigInt(Number.MAX_SAFE_INTEGER) ? Number(numeric) : null;
}

function validateSummaryRow(
  value: unknown,
  role: OperationalSummaryRole,
): OperationalSummary | null {
  if (!isExactDataRecord(value)
    || !isKnown<OperationalSummaryCode>(value.summary_code, CODE_SET)
    || !isKnown<OperationalSummaryKind>(value.kind, KIND_SET)
    || !isSafeLabel(value.display_label)) {
    return null;
  }

  const count = toCanonicalCount(value.count);
  if (count === null) return null;

  if (!ROLE_ALLOWED_CODES[role].includes(value.summary_code)) {
    return null;
  }

  return {
    summaryCode: value.summary_code,
    kind: value.kind,
    displayLabel: value.display_label,
    count,
    countNumber: toSafeNumber(count),
  };
}

function validateSummaryRows(
  value: unknown,
  role: OperationalSummaryRole,
): OperationalSummary[] {
  if (!Array.isArray(value) || value.length > OPERATIONAL_SUMMARY_CODES.length) {
    throw new OperationalSummaryQueryError();
  }

  const seenCodes = new Set<OperationalSummaryCode>();
  let previousCodeOrder = -1;
  const rows: OperationalSummary[] = [];

  for (const candidate of value) {
    const row = validateSummaryRow(candidate, role);
    if (!row || seenCodes.has(row.summaryCode)) {
      throw new OperationalSummaryQueryError();
    }

    const order = SUMMARY_CODE_ORDER.get(row.summaryCode);
    if (order === undefined || order < previousCodeOrder) {
      throw new OperationalSummaryQueryError();
    }

    previousCodeOrder = order;
    seenCodes.add(row.summaryCode);
    rows.push(row);
  }

  return rows;
}

export class OperationalSummaryQueryError extends Error {
  constructor() {
    super("Operational summary could not be loaded.");
    this.name = "OperationalSummaryQueryError";
  }
}

export async function loadOperationalSummary(): Promise<OperationalSummary[]> {
  const { getCurrentContext } = await import("@/lib/auth");
  const context = await getCurrentContext();
  const role = context.membership?.role;
  if (!ROLE_SET.has(role as OperationalSummaryRole)) {
    throw new OperationalSummaryQueryError();
  }

  const result = await (context.supabase as unknown as {
    rpc: (
      name: string,
      parameters: Record<string, unknown>,
    ) => Promise<{ data: unknown; error: unknown }>;
  }).rpc("get_operational_summary", {
    p_org_id: context.organizationId,
  });

  if (result.error) throw new OperationalSummaryQueryError();
  return validateSummaryRows(result.data, role as OperationalSummaryRole);
}
