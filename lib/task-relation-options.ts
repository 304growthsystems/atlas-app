import "server-only";

export const TASK_RELATION_TYPES = [
  "campaign",
  "advertiser",
  "opportunity",
  "placement",
  "artwork_package",
  "payment_receipt",
  "production_package",
  "printer_submission",
  "client",
  "client_service",
  "service_obligation",
] as const;

export type TaskRelationType = (typeof TASK_RELATION_TYPES)[number];
export type TaskRelationOption = {
  relationType: TaskRelationType;
  relationId: string;
  displayLabel: string;
  secondaryLabel: string | null;
};

type InternalRole =
  | "owner"
  | "administrator"
  | "sales_manager"
  | "salesperson"
  | "designer"
  | "finance";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i;
const UNSAFE_TEXT = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f<>]/;
const INTERNAL_TOKEN = /(?:sqlstate|organization_id|membership_id|profile_id|user_id|receipt_id|operation_id|event_id|attention_key|evidence_id|storage|sha(?:256)?|allocation_id)/i;
const ROW_KEYS = [
  "relation_type", "relation_id", "display_label", "secondary_label",
] as const;
const TYPE_SET = new Set<string>(TASK_RELATION_TYPES);
const ROLE_SET = new Set<InternalRole>([
  "owner", "administrator", "sales_manager", "salesperson", "designer", "finance",
]);

const ROLE_TYPES: Record<InternalRole, readonly TaskRelationType[]> = {
  owner: TASK_RELATION_TYPES,
  administrator: TASK_RELATION_TYPES,
  finance: [
    "campaign", "advertiser", "opportunity", "placement", "payment_receipt",
    "client", "client_service",
  ],
  sales_manager: [
    "campaign", "advertiser", "opportunity", "placement", "artwork_package",
    "client", "client_service", "service_obligation",
  ],
  designer: ["campaign", "placement", "artwork_package", "production_package", "printer_submission"],
  salesperson: [
    "campaign", "advertiser", "opportunity", "placement", "artwork_package",
    "client", "client_service", "service_obligation",
  ],
};

function exactRecord(value: unknown): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false;
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;
  const ownKeys = Reflect.ownKeys(value);
  if (ownKeys.length !== ROW_KEYS.length
    || ownKeys.some((key) => typeof key !== "string"
      || !ROW_KEYS.includes(key as (typeof ROW_KEYS)[number]))) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return ROW_KEYS.every((key) => {
    const descriptor = descriptors[key];
    return descriptor !== undefined
      && Object.hasOwn(descriptor, "value")
      && descriptor.enumerable === true
      && descriptor.get === undefined
      && descriptor.set === undefined;
  });
}

function safeLabel(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value.length >= 1
    && value.length <= maximum
    && value.trim() === value
    && value.normalize("NFKC") === value
    && !UNSAFE_TEXT.test(value)
    && !UUID_IN_TEXT.test(value)
    && !INTERNAL_TOKEN.test(value)
    && !/(?:https?:\/\/|www\.)/i.test(value);
}

function isUuid(value: unknown): value is string {
  return typeof value === "string" && UUID.test(value);
}

function compareOptions(left: TaskRelationOption, right: TaskRelationOption): number {
  const leftLabel = left.displayLabel.toLocaleLowerCase("en-US");
  const rightLabel = right.displayLabel.toLocaleLowerCase("en-US");
  return leftLabel < rightLabel ? -1 : leftLabel > rightLabel ? 1
    : left.relationId.localeCompare(right.relationId);
}

export class TaskRelationOptionsError extends Error {
  constructor() {
    super("Task relation options could not be loaded.");
    this.name = "TaskRelationOptionsError";
  }
}

type RpcContext = {
  organizationId: string;
  membership: { id: string; role: string };
  supabase: {
    rpc: (
      name: string,
      parameters: Record<string, unknown>,
    ) => Promise<{ data: unknown; error: unknown }>;
  };
};

async function trustedContext(): Promise<RpcContext> {
  const { getCurrentContext } = await import("@/lib/auth");
  const context = await getCurrentContext();
  if (!isUuid(context.organizationId)
    || !isUuid(context.membership?.id)
    || !ROLE_SET.has(context.membership?.role as InternalRole)) {
    throw new TaskRelationOptionsError();
  }
  return context as unknown as RpcContext;
}

export function taskRelationTypesForRole(role: string): TaskRelationType[] {
  if (!ROLE_SET.has(role as InternalRole)) return [];
  return [...ROLE_TYPES[role as InternalRole]];
}

export async function loadTaskRelationOptions(
  relationType: TaskRelationType,
  limit = 100,
): Promise<TaskRelationOption[]> {
  if (!TYPE_SET.has(relationType)
    || !Number.isInteger(limit)
    || limit < 1
    || limit > 200) throw new TaskRelationOptionsError();

  const context = await trustedContext();
  const role = context.membership.role as InternalRole;
  if (!ROLE_TYPES[role].includes(relationType)) throw new TaskRelationOptionsError();

  const result = await context.supabase.rpc("get_task_relation_options", {
    p_org_id: context.organizationId,
    p_relation_type: relationType,
    p_limit: limit,
  });
  if (result.error || !Array.isArray(result.data)
    || result.data.length > limit || result.data.length > 200) {
    throw new TaskRelationOptionsError();
  }

  const ids = new Set<string>();
  const options: TaskRelationOption[] = [];
  for (const candidate of result.data) {
    if (!exactRecord(candidate)
      || candidate.relation_type !== relationType
      || !isUuid(candidate.relation_id)
      || !safeLabel(candidate.display_label, 500)
      || !(candidate.secondary_label === null
        || safeLabel(candidate.secondary_label, 200))
      || ids.has(candidate.relation_id)) {
      throw new TaskRelationOptionsError();
    }
    const option: TaskRelationOption = {
      relationType,
      relationId: candidate.relation_id,
      displayLabel: candidate.display_label,
      secondaryLabel: candidate.secondary_label,
    };
    if (options.length > 0
      && compareOptions(options[options.length - 1], option) > 0) {
      throw new TaskRelationOptionsError();
    }
    ids.add(option.relationId);
    options.push(option);
  }
  return options;
}
