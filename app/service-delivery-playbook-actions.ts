"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";

import {
  PLAYBOOK_CHANNELS,
  PLAYBOOK_REQUEST_KINDS,
  PLAYBOOK_ROLES,
  PLAYBOOK_SCHEDULES,
  PLAYBOOK_SENSITIVITIES,
  executeApplyPlaybookCommand,
  executePlaybookVersionCommand,
  playbookCommandFailure,
  type PlaybookApplicationCommandResult,
  type PlaybookCommandFailure,
  type PlaybookVersionCommandResult,
} from "@/lib/service-delivery-playbooks";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

export type PlaybookVersionActionResult =
  | { ok: true; playbook: PlaybookVersionCommandResult }
  | { ok: false; code: PlaybookCommandFailure };

export type ApplyPlaybookActionResult =
  | { ok: true; application: PlaybookApplicationCommandResult }
  | { ok: false; code: PlaybookCommandFailure };

const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const SECRET_TEXT = /(?:password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)\s*[:=]|(?:^|\D)\d[\d -]{11,23}\d(?:\D|$)|(?:^|[^A-Za-z0-9])(?:sk|pk|rk)_[A-Za-z0-9_-]{16,}|eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/iu;
const uuid = z.string().refine(isCanonicalUuid);
const opaqueKey = z.string().regex(/^msp1_[0-9a-f]{64}$/);
const serviceCode = z.string().regex(/^[a-z][a-z0-9_]{0,63}$/);
const familyCode = z.string().regex(/^[a-z][a-z0-9_]{0,39}$/);
const revision = z.number().int().safe().min(1);

function canonicalText(maximum: number) {
  return z.string()
    .transform((value) => value.normalize("NFKC").trim())
    .refine((value) => [...value].length >= 1 && [...value].length <= maximum)
    .refine((value) => !UNSAFE_TEXT.test(value) && !SECRET_TEXT.test(value));
}

const nullableText = (maximum: number) => canonicalText(maximum).nullable();

const obligationTemplate = z.object({
  familyCode,
  title: canonicalText(160),
  instructions: nullableText(1_000),
  scheduleType: z.enum(PLAYBOOK_SCHEDULES),
  firstDueOffsetDays: z.number().int().safe().min(0).max(3_650),
  completionEvidenceRequired: z.literal(true),
  responsibleRole: z.enum(PLAYBOOK_ROLES),
  displayOrder: z.number().int().safe().min(1).max(1_000),
}).strict();

const requestTemplate = z.object({
  familyCode,
  kind: z.enum(PLAYBOOK_REQUEST_KINDS),
  title: canonicalText(200),
  instructions: canonicalText(4_000),
  channel: z.enum(PLAYBOOK_CHANNELS),
  sensitivity: z.enum(PLAYBOOK_SENSITIVITIES),
  firstDueOffsetDays: z.number().int().safe().min(0).max(3_650),
  responsibleRole: z.enum(PLAYBOOK_ROLES),
  displayOrder: z.number().int().safe().min(1).max(1_000),
}).strict();

const createInput = z.object({
  serviceCode,
  operationId: uuid,
  name: canonicalText(160),
  description: nullableText(2_000),
}).strict();

const replaceInput = z.object({
  serviceCode,
  playbookKey: opaqueKey,
  expectedRevision: revision,
  operationId: uuid,
  name: canonicalText(160),
  description: nullableText(2_000),
  obligationTemplates: z.array(obligationTemplate).min(1).max(50),
  requestTemplates: z.array(requestTemplate).max(25),
}).strict().superRefine((value, context) => {
  const templates = [...value.obligationTemplates, ...value.requestTemplates];
  const families = new Set(value.obligationTemplates.map((item) => item.familyCode));
  const obligationOrders = new Set(value.obligationTemplates.map((item) => item.displayOrder));
  const requestFamilies = new Set(value.requestTemplates.map((item) => item.familyCode));
  const requestOrders = new Set(value.requestTemplates.map((item) => item.displayOrder));
  if (families.size !== value.obligationTemplates.length
    || obligationOrders.size !== value.obligationTemplates.length
    || requestFamilies.size !== value.requestTemplates.length
    || requestOrders.size !== value.requestTemplates.length
    || new Set(templates.map((item) => item.responsibleRole)).size !== 1) {
    context.addIssue({ code: "custom", message: "Invalid Playbook templates." });
  }
});

const activateInput = z.object({
  serviceCode,
  playbookKey: opaqueKey,
  expectedRevision: revision,
  operationId: uuid,
}).strict();

const applyInput = z.object({
  serviceCode,
  playbookKey: opaqueKey,
  expectedRevision: revision,
  clientKey: opaqueKey,
  primaryOwnerKey: opaqueKey,
  firstDueOn: z.iso.date(),
  operationId: uuid,
}).strict();

function safeInput<T extends z.ZodType>(
  schema: T,
  value: unknown,
  keys: readonly string[],
): z.output<T> | null {
  if (!hasExactOwnDataKeys(value, keys)) return null;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  if (keys.some((key) => descriptors[key]?.enumerable !== true)) return null;
  const parsed = schema.safeParse(value);
  return parsed.success ? parsed.data : null;
}

function refreshPlaybooks(serviceCode: string): void {
  revalidatePath("/services");
  revalidatePath(`/services/${serviceCode}/playbooks`);
}

async function runVersion(
  command: Parameters<typeof executePlaybookVersionCommand>[0],
  serviceCodeValue: string,
  args: Record<string, unknown>,
): Promise<PlaybookVersionActionResult> {
  try {
    const playbook = await executePlaybookVersionCommand(command, args);
    refreshPlaybooks(serviceCodeValue);
    return { ok: true, playbook };
  } catch (error) {
    return { ok: false, code: playbookCommandFailure(error) };
  }
}

export async function createServiceDeliveryPlaybookDraftAction(
  input: unknown,
): Promise<PlaybookVersionActionResult> {
  const parsed = safeInput(createInput, input, [
    "serviceCode", "operationId", "name", "description",
  ]);
  if (!parsed) return { ok: false, code: "SERVICE_PLAYBOOK_INVALID_INPUT" };
  return runVersion("create_service_delivery_playbook_draft", parsed.serviceCode, {
    p_service_code: parsed.serviceCode,
    p_operation_id: parsed.operationId,
    p_name: parsed.name,
    p_description: parsed.description,
  });
}

export async function replaceServiceDeliveryPlaybookDraftAction(
  input: unknown,
): Promise<PlaybookVersionActionResult> {
  const parsed = safeInput(replaceInput, input, [
    "serviceCode", "playbookKey", "expectedRevision", "operationId", "name",
    "description", "obligationTemplates", "requestTemplates",
  ]);
  if (!parsed) return { ok: false, code: "SERVICE_PLAYBOOK_INVALID_INPUT" };
  return runVersion("replace_service_delivery_playbook_draft", parsed.serviceCode, {
    p_service_code: parsed.serviceCode,
    p_playbook_key: parsed.playbookKey,
    p_expected_revision: parsed.expectedRevision,
    p_operation_id: parsed.operationId,
    p_name: parsed.name,
    p_description: parsed.description,
    p_obligation_templates: parsed.obligationTemplates.map((template) => ({
      family_code: template.familyCode,
      title: template.title,
      instructions: template.instructions,
      schedule_type: template.scheduleType,
      first_due_offset_days: template.firstDueOffsetDays,
      completion_evidence_required: true,
      responsible_role: template.responsibleRole,
      display_order: template.displayOrder,
    })),
    p_request_templates: parsed.requestTemplates.map((template) => ({
      family_code: template.familyCode,
      kind: template.kind,
      title: template.title,
      instructions: template.instructions,
      channel: template.channel,
      sensitivity: template.sensitivity,
      first_due_offset_days: template.firstDueOffsetDays,
      responsible_role: template.responsibleRole,
      display_order: template.displayOrder,
    })),
  });
}

export async function activateServiceDeliveryPlaybookVersionAction(
  input: unknown,
): Promise<PlaybookVersionActionResult> {
  const parsed = safeInput(activateInput, input, [
    "serviceCode", "playbookKey", "expectedRevision", "operationId",
  ]);
  if (!parsed) return { ok: false, code: "SERVICE_PLAYBOOK_INVALID_INPUT" };
  return runVersion("activate_service_delivery_playbook_version", parsed.serviceCode, {
    p_service_code: parsed.serviceCode,
    p_playbook_key: parsed.playbookKey,
    p_expected_revision: parsed.expectedRevision,
    p_operation_id: parsed.operationId,
  });
}

export async function applyServiceDeliveryPlaybookAction(
  input: unknown,
): Promise<ApplyPlaybookActionResult> {
  const parsed = safeInput(applyInput, input, [
    "serviceCode", "playbookKey", "expectedRevision", "clientKey",
    "primaryOwnerKey", "firstDueOn", "operationId",
  ]);
  if (!parsed) return { ok: false, code: "SERVICE_PLAYBOOK_INVALID_INPUT" };
  try {
    const application = await executeApplyPlaybookCommand({
      p_service_code: parsed.serviceCode,
      p_playbook_key: parsed.playbookKey,
      p_expected_revision: parsed.expectedRevision,
      p_client_key: parsed.clientKey,
      p_primary_owner_key: parsed.primaryOwnerKey,
      p_first_due_on: parsed.firstDueOn,
      p_operation_id: parsed.operationId,
    });
    refreshPlaybooks(parsed.serviceCode);
    revalidatePath("/clients");
    revalidatePath("/dashboard");
    revalidatePath("/managed-portfolio");
    return { ok: true, application };
  } catch (error) {
    return { ok: false, code: playbookCommandFailure(error) };
  }
}
