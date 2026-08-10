import "server-only";

export type ServiceOccurrenceTaskAssignee = {
  membershipId: string;
  displayName: string;
  role: "owner" | "administrator";
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const UNSAFE_TEXT = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f<>]/;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i;
const INTERNAL_TOKEN = /(?:sqlstate|organization_id|membership_id|profile_id|user_id|operation_id|event_id|evidence_id)/i;
const ROW_KEYS = ["membership_id", "display_name", "role"] as const;

function exactRecord(value: unknown): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false;
  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) return false;
  const keys = Reflect.ownKeys(value);
  if (keys.length !== ROW_KEYS.length
    || keys.some((key) => typeof key !== "string"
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

function safeDisplayName(value: unknown): value is string {
  return typeof value === "string"
    && value.length >= 1
    && value.length <= 160
    && value.trim() === value
    && value.normalize("NFKC") === value
    && !UNSAFE_TEXT.test(value)
    && !UUID_IN_TEXT.test(value)
    && !INTERNAL_TOKEN.test(value)
    && !value.includes("@");
}

export class ServiceOccurrenceTaskAssigneeError extends Error {
  constructor() {
    super("Service occurrence task assignees could not be loaded.");
    this.name = "ServiceOccurrenceTaskAssigneeError";
  }
}

export async function loadServiceOccurrenceTaskAssignees(
  occurrenceId: string,
): Promise<ServiceOccurrenceTaskAssignee[]> {
  if (!UUID.test(occurrenceId)) throw new ServiceOccurrenceTaskAssigneeError();
  const { getCurrentContext } = await import("@/lib/auth");
  const context = await getCurrentContext();
  if (!UUID.test(context.organizationId)
    || !["owner", "administrator"].includes(context.membership?.role ?? "")) {
    throw new ServiceOccurrenceTaskAssigneeError();
  }
  const result = await (context.supabase as unknown as {
    rpc: (
      name: string,
      parameters: Record<string, unknown>,
    ) => Promise<{ data: unknown; error: unknown }>;
  }).rpc("get_service_occurrence_task_assignee_options", {
    p_org_id: context.organizationId,
    p_occurrence_id: occurrenceId,
  });
  if (result.error || !Array.isArray(result.data) || result.data.length > 10_000) {
    throw new ServiceOccurrenceTaskAssigneeError();
  }
  const ids = new Set<string>();
  return result.data.map((candidate) => {
    if (!exactRecord(candidate)
      || typeof candidate.membership_id !== "string"
      || !UUID.test(candidate.membership_id)
      || !safeDisplayName(candidate.display_name)
      || (candidate.role !== "owner" && candidate.role !== "administrator")
      || ids.has(candidate.membership_id)) {
      throw new ServiceOccurrenceTaskAssigneeError();
    }
    ids.add(candidate.membership_id);
    return {
      membershipId: candidate.membership_id,
      displayName: candidate.display_name,
      role: candidate.role,
    };
  });
}
