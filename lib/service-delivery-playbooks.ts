import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import { hasExactOwnDataKeys, isCanonicalIsoTimestamp } from "@/lib/validation";

export const PLAYBOOK_STATES = ["draft", "active", "retired"] as const;
export const PLAYBOOK_ROLES = ["owner", "administrator"] as const;
export const PLAYBOOK_SCHEDULES = ["one_time", "weekly", "monthly"] as const;
export const PLAYBOOK_REQUEST_KINDS = ["information", "asset", "document", "approval", "confirmation"] as const;
export const PLAYBOOK_CHANNELS = ["email", "phone", "meeting", "other"] as const;
export const PLAYBOOK_SENSITIVITIES = ["standard", "restricted"] as const;

export type PlaybookState = typeof PLAYBOOK_STATES[number];
export type PlaybookRole = typeof PLAYBOOK_ROLES[number];
export type PlaybookSchedule = typeof PLAYBOOK_SCHEDULES[number];
export type PlaybookRequestKind = typeof PLAYBOOK_REQUEST_KINDS[number];
export type PlaybookChannel = typeof PLAYBOOK_CHANNELS[number];
export type PlaybookSensitivity = typeof PLAYBOOK_SENSITIVITIES[number];

export type PlaybookObligationTemplate = {
  familyCode: string;
  title: string;
  instructions: string | null;
  scheduleType: PlaybookSchedule;
  firstDueOffsetDays: number;
  completionEvidenceRequired: true;
  responsibleRole: PlaybookRole;
  displayOrder: number;
};

export type PlaybookRequestTemplate = {
  familyCode: string;
  kind: PlaybookRequestKind;
  title: string;
  instructions: string;
  channel: PlaybookChannel;
  sensitivity: PlaybookSensitivity;
  firstDueOffsetDays: number;
  responsibleRole: PlaybookRole;
  displayOrder: number;
};

export type ServiceDeliveryPlaybookVersion = {
  serviceCode: string;
  playbookKey: string;
  version: number;
  state: PlaybookState;
  revision: number;
  name: string;
  description: string | null;
  obligationTemplates: PlaybookObligationTemplate[];
  requestTemplates: PlaybookRequestTemplate[];
  canReplace: boolean;
  canActivate: boolean;
  createdAt: string;
  activatedAt: string | null;
  retiredAt: string | null;
};

export type PlaybookApplicationOptions = {
  serviceCode: string;
  version: number;
  revision: number;
  clients: Array<{ clientKey: string; name: string }>;
  owners: Array<{ ownerKey: string; displayName: string; role: PlaybookRole }>;
};

export type PlaybookVersionCommandResult = {
  serviceCode: string;
  playbookKey: string;
  version: number;
  state: PlaybookState;
  revision: number;
  name: string;
  description: string | null;
  obligationTemplateCount: number;
  requestTemplateCount: number;
  replayed: boolean;
};

export type PlaybookApplicationCommandResult = {
  serviceCode: string;
  version: number;
  clientServiceStatus: "active";
  obligationCount: number;
  requestCount: number;
  replayed: boolean;
};

export type PlaybookCommandFailure =
  | "NOT_AUTHORIZED"
  | "SERVICE_PLAYBOOK_INVALID_INPUT"
  | "SERVICE_PLAYBOOK_INVALID_TEMPLATES"
  | "SERVICE_PLAYBOOK_SERVICE_INACTIVE"
  | "SERVICE_PLAYBOOK_DRAFT_EXISTS"
  | "SERVICE_PLAYBOOK_OPERATION_CONFLICT"
  | "SERVICE_PLAYBOOK_STALE_VERSION"
  | "SERVICE_PLAYBOOK_VERSION_IMMUTABLE"
  | "SERVICE_PLAYBOOK_INVALID_STATE"
  | "SERVICE_PLAYBOOK_TEMPLATES_REQUIRED"
  | "SERVICE_PLAYBOOK_FIRST_DUE_INVALID"
  | "SERVICE_PLAYBOOK_ALREADY_APPLIED"
  | "SERVICE_PLAYBOOK_COMMAND_FAILED";

export type PlaybookVersionCommand =
  | "create_service_delivery_playbook_draft"
  | "replace_service_delivery_playbook_draft"
  | "activate_service_delivery_playbook_version";

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const SERVICE_CODE = /^[a-z][a-z0-9_]{0,63}$/;
const FAMILY_CODE = /^[a-z][a-z0-9_]{0,39}$/;
const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const SECRET_TEXT = /(?:password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)\s*[:=]|(?:^|\D)\d[\d -]{11,23}\d(?:\D|$)|(?:^|[^A-Za-z0-9])(?:sk|pk|rk)_[A-Za-z0-9_-]{16,}|eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/iu;
const VERSION_KEYS = [
  "service_code", "playbook_key", "playbook_version", "playbook_state",
  "playbook_revision", "name", "description", "obligation_templates",
  "request_templates", "can_replace", "can_activate", "created_at",
  "activated_at", "retired_at",
] as const;
const VERSION_RESULT_KEYS = [
  "service_code", "playbook_key", "playbook_version", "playbook_state",
  "playbook_revision", "name", "description", "obligation_template_count",
  "request_template_count", "replayed",
] as const;
const OPTION_KEYS = [
  "service_code", "playbook_version", "playbook_revision", "eligible_clients",
  "eligible_owners",
] as const;
const APPLICATION_RESULT_KEYS = [
  "service_code", "playbook_version", "application_key", "client_service_status",
  "obligation_count", "request_count", "replayed",
] as const;

function exact(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  if (!hasExactOwnDataKeys(value, keys)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return keys.every((key) => descriptors[key]?.enumerable === true);
}

function safeText(value: unknown, maximum: number): value is string {
  return typeof value === "string"
    && value === value.normalize("NFKC").trim()
    && [...value].length >= 1
    && [...value].length <= maximum
    && !UNSAFE_TEXT.test(value)
    && !SECRET_TEXT.test(value);
}

function safeNullableText(value: unknown, maximum: number): value is string | null {
  return value === null || safeText(value, maximum);
}

function safeInteger(value: unknown, minimum = 1, maximum = Number.MAX_SAFE_INTEGER): value is number {
  return Number.isSafeInteger(value) && Number(value) >= minimum && Number(value) <= maximum;
}

function member<T extends string>(value: unknown, values: readonly T[]): value is T {
  return typeof value === "string" && values.includes(value as T);
}

function obligationTemplate(value: unknown): PlaybookObligationTemplate {
  const keys = [
    "family_code", "title", "instructions", "schedule_type",
    "first_due_offset_days", "completion_evidence_required", "responsible_role",
    "display_order",
  ] as const;
  if (!exact(value, keys)
    || typeof value.family_code !== "string" || !FAMILY_CODE.test(value.family_code)
    || !safeText(value.title, 160)
    || !safeNullableText(value.instructions, 1_000)
    || !member(value.schedule_type, PLAYBOOK_SCHEDULES)
    || !safeInteger(value.first_due_offset_days, 0, 3_650)
    || value.completion_evidence_required !== true
    || !member(value.responsible_role, PLAYBOOK_ROLES)
    || !safeInteger(value.display_order, 1, 1_000)) {
    throw new ApplicationQueryError("service delivery playbooks");
  }
  return {
    familyCode: value.family_code,
    title: value.title,
    instructions: value.instructions,
    scheduleType: value.schedule_type,
    firstDueOffsetDays: value.first_due_offset_days,
    completionEvidenceRequired: true,
    responsibleRole: value.responsible_role,
    displayOrder: value.display_order,
  };
}

function requestTemplate(value: unknown): PlaybookRequestTemplate {
  const keys = [
    "family_code", "kind", "title", "instructions", "channel", "sensitivity",
    "first_due_offset_days", "responsible_role", "display_order",
  ] as const;
  if (!exact(value, keys)
    || typeof value.family_code !== "string" || !FAMILY_CODE.test(value.family_code)
    || !member(value.kind, PLAYBOOK_REQUEST_KINDS)
    || !safeText(value.title, 200)
    || !safeText(value.instructions, 4_000)
    || !member(value.channel, PLAYBOOK_CHANNELS)
    || !member(value.sensitivity, PLAYBOOK_SENSITIVITIES)
    || !safeInteger(value.first_due_offset_days, 0, 3_650)
    || !member(value.responsible_role, PLAYBOOK_ROLES)
    || !safeInteger(value.display_order, 1, 1_000)) {
    throw new ApplicationQueryError("service delivery playbooks");
  }
  return {
    familyCode: value.family_code,
    kind: value.kind,
    title: value.title,
    instructions: value.instructions,
    channel: value.channel,
    sensitivity: value.sensitivity,
    firstDueOffsetDays: value.first_due_offset_days,
    responsibleRole: value.responsible_role,
    displayOrder: value.display_order,
  };
}

function validateTemplateOrder<T extends { familyCode: string; displayOrder: number }>(items: T[]): T[] {
  const families = new Set<string>();
  const orders = new Set<number>();
  for (const item of items) {
    if (families.has(item.familyCode) || orders.has(item.displayOrder)) {
      throw new ApplicationQueryError("service delivery playbooks");
    }
    families.add(item.familyCode);
    orders.add(item.displayOrder);
  }
  return items;
}

function versionFromDatabase(value: unknown): ServiceDeliveryPlaybookVersion {
  if (!exact(value, VERSION_KEYS)
    || typeof value.service_code !== "string" || !SERVICE_CODE.test(value.service_code)
    || typeof value.playbook_key !== "string" || !OPAQUE_KEY.test(value.playbook_key)
    || !safeInteger(value.playbook_version)
    || !member(value.playbook_state, PLAYBOOK_STATES)
    || !safeInteger(value.playbook_revision)
    || !safeText(value.name, 160)
    || !safeNullableText(value.description, 2_000)
    || !Array.isArray(value.obligation_templates) || value.obligation_templates.length > 50
    || !Array.isArray(value.request_templates) || value.request_templates.length > 25
    || typeof value.can_replace !== "boolean" || typeof value.can_activate !== "boolean"
    || !isCanonicalIsoTimestamp(value.created_at)
    || !(value.activated_at === null || isCanonicalIsoTimestamp(value.activated_at))
    || !(value.retired_at === null || isCanonicalIsoTimestamp(value.retired_at))) {
    throw new ApplicationQueryError("service delivery playbooks");
  }
  const obligations = validateTemplateOrder(value.obligation_templates.map(obligationTemplate));
  const requests = validateTemplateOrder(value.request_templates.map(requestTemplate));
  if ((value.playbook_state === "draft") !== value.can_replace
    || (value.playbook_state === "draft") !== value.can_activate) {
    throw new ApplicationQueryError("service delivery playbooks");
  }
  return {
    serviceCode: value.service_code,
    playbookKey: value.playbook_key,
    version: value.playbook_version,
    state: value.playbook_state,
    revision: value.playbook_revision,
    name: value.name,
    description: value.description,
    obligationTemplates: obligations,
    requestTemplates: requests,
    canReplace: value.can_replace,
    canActivate: value.can_activate,
    createdAt: value.created_at,
    activatedAt: value.activated_at,
    retiredAt: value.retired_at,
  };
}

function versionResult(value: unknown): PlaybookVersionCommandResult {
  if (!exact(value, VERSION_RESULT_KEYS)
    || typeof value.service_code !== "string" || !SERVICE_CODE.test(value.service_code)
    || typeof value.playbook_key !== "string" || !OPAQUE_KEY.test(value.playbook_key)
    || !safeInteger(value.playbook_version)
    || !member(value.playbook_state, PLAYBOOK_STATES)
    || !safeInteger(value.playbook_revision)
    || !safeText(value.name, 160)
    || !safeNullableText(value.description, 2_000)
    || !safeInteger(value.obligation_template_count, 0, 50)
    || !safeInteger(value.request_template_count, 0, 25)
    || typeof value.replayed !== "boolean") {
    throw new ApplicationQueryError("service delivery playbook command");
  }
  return {
    serviceCode: value.service_code,
    playbookKey: value.playbook_key,
    version: value.playbook_version,
    state: value.playbook_state,
    revision: value.playbook_revision,
    name: value.name,
    description: value.description,
    obligationTemplateCount: value.obligation_template_count,
    requestTemplateCount: value.request_template_count,
    replayed: value.replayed,
  };
}

function optionsFromDatabase(value: unknown): PlaybookApplicationOptions {
  if (!exact(value, OPTION_KEYS)
    || typeof value.service_code !== "string" || !SERVICE_CODE.test(value.service_code)
    || !safeInteger(value.playbook_version) || !safeInteger(value.playbook_revision)
    || !Array.isArray(value.eligible_clients) || value.eligible_clients.length > 200
    || !Array.isArray(value.eligible_owners) || value.eligible_owners.length > 200) {
    throw new ApplicationQueryError("service delivery playbook application options");
  }
  const clients = value.eligible_clients.map((item) => {
    if (!exact(item, ["client_key", "name"])
      || typeof item.client_key !== "string" || !OPAQUE_KEY.test(item.client_key)
      || !safeText(item.name, 200)) {
      throw new ApplicationQueryError("service delivery playbook application options");
    }
    return { clientKey: item.client_key, name: item.name };
  });
  const owners = value.eligible_owners.map((item) => {
    if (!exact(item, ["owner_key", "display_name", "role"])
      || typeof item.owner_key !== "string" || !OPAQUE_KEY.test(item.owner_key)
      || !safeText(item.display_name, 200) || !member(item.role, PLAYBOOK_ROLES)) {
      throw new ApplicationQueryError("service delivery playbook application options");
    }
    return { ownerKey: item.owner_key, displayName: item.display_name, role: item.role };
  });
  if (new Set(clients.map((item) => item.clientKey)).size !== clients.length
    || new Set(owners.map((item) => item.ownerKey)).size !== owners.length) {
    throw new ApplicationQueryError("service delivery playbook application options");
  }
  return {
    serviceCode: value.service_code,
    version: value.playbook_version,
    revision: value.playbook_revision,
    clients,
    owners,
  };
}

function applicationResult(value: unknown): PlaybookApplicationCommandResult {
  if (!exact(value, APPLICATION_RESULT_KEYS)
    || typeof value.service_code !== "string" || !SERVICE_CODE.test(value.service_code)
    || !safeInteger(value.playbook_version)
    || typeof value.application_key !== "string" || !OPAQUE_KEY.test(value.application_key)
    || value.client_service_status !== "active"
    || !safeInteger(value.obligation_count, 0, 50)
    || !safeInteger(value.request_count, 0, 25)
    || typeof value.replayed !== "boolean") {
    throw new ApplicationQueryError("service delivery playbook application");
  }
  return {
    serviceCode: value.service_code,
    version: value.playbook_version,
    clientServiceStatus: "active",
    obligationCount: value.obligation_count,
    requestCount: value.request_count,
    replayed: value.replayed,
  };
}

function validServiceCode(value: unknown): value is string {
  return typeof value === "string" && SERVICE_CODE.test(value);
}

export async function loadServiceDeliveryPlaybooks(serviceCode: string): Promise<ServiceDeliveryPlaybookVersion[]> {
  if (!validServiceCode(serviceCode)) throw new ApplicationQueryError("service delivery playbooks");
  const { supabase, organizationId } = await getCurrentContext();
  const raw = requireQueryArrayData(
    "service delivery playbooks",
    await (supabase as unknown as RpcClient).rpc("get_service_delivery_playbooks", {
      p_org_id: organizationId,
      p_service_code: serviceCode,
    }),
    200,
  );
  const rows = raw.map(versionFromDatabase);
  if (rows.some((row) => row.serviceCode !== serviceCode)
    || rows.some((row, index) => index > 0 && rows[index - 1].version <= row.version)
    || rows.filter((row) => row.state === "draft").length > 1
    || rows.filter((row) => row.state === "active").length > 1) {
    throw new ApplicationQueryError("service delivery playbooks");
  }
  return rows;
}

export async function loadPlaybookApplicationOptions(
  serviceCode: string,
  playbookKey: string,
): Promise<PlaybookApplicationOptions> {
  if (!validServiceCode(serviceCode) || !OPAQUE_KEY.test(playbookKey)) {
    throw new ApplicationQueryError("service delivery playbook application options");
  }
  const { supabase, organizationId } = await getCurrentContext();
  const raw = requireQueryArrayData(
    "service delivery playbook application options",
    await (supabase as unknown as RpcClient).rpc("get_service_delivery_playbook_application_options", {
      p_org_id: organizationId,
      p_service_code: serviceCode,
      p_playbook_key: playbookKey,
      p_limit: 200,
    }),
    1,
  );
  if (raw.length !== 1) throw new ApplicationQueryError("service delivery playbook application options");
  const options = optionsFromDatabase(raw[0]);
  if (options.serviceCode !== serviceCode) {
    throw new ApplicationQueryError("service delivery playbook application options");
  }
  return options;
}

export async function executePlaybookVersionCommand(
  command: PlaybookVersionCommand,
  args: Record<string, unknown>,
): Promise<PlaybookVersionCommandResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(command, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new ApplicationQueryError("service delivery playbook command");
  }
  return versionResult(result.data[0]);
}

export async function executeApplyPlaybookCommand(
  args: Record<string, unknown>,
): Promise<PlaybookApplicationCommandResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc("apply_service_delivery_playbook", {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) throw result.error;
  if (!Array.isArray(result.data) || result.data.length !== 1) {
    throw new ApplicationQueryError("service delivery playbook application");
  }
  return applicationResult(result.data[0]);
}

export function playbookCommandFailure(error: unknown): PlaybookCommandFailure {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message) : "";
  for (const token of [
    "SERVICE_PLAYBOOK_OPERATION_CONFLICT",
    "SERVICE_PLAYBOOK_ALREADY_APPLIED",
    "SERVICE_PLAYBOOK_FIRST_DUE_INVALID",
    "SERVICE_PLAYBOOK_TEMPLATES_REQUIRED",
    "SERVICE_PLAYBOOK_VERSION_IMMUTABLE",
    "SERVICE_PLAYBOOK_STALE_VERSION",
    "SERVICE_PLAYBOOK_SERVICE_INACTIVE",
    "SERVICE_PLAYBOOK_INVALID_TEMPLATES",
    "SERVICE_PLAYBOOK_INVALID_STATE",
    "SERVICE_PLAYBOOK_INVALID_INPUT",
    "SERVICE_PLAYBOOK_DRAFT_EXISTS",
    "NOT_AUTHORIZED",
  ] as const) {
    if (message.includes(token)) return token;
  }
  return "SERVICE_PLAYBOOK_COMMAND_FAILED";
}
