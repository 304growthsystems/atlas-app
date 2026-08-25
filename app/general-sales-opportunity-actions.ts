"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";

import {
  GENERAL_SALES_OPPORTUNITY_SOURCES,
  GENERAL_SALES_OPPORTUNITY_STAGES,
  executeCreateGeneralSalesOpportunity,
  executeUpdateGeneralSalesOpportunity,
  executeUpdateGeneralSalesOpportunityDetail,
  executeWinGeneralSalesOpportunity,
  generalSalesOpportunityCommandFailure,
  type GeneralSalesOpportunityCommandFailure,
  type GeneralSalesOpportunityCommandResult,
} from "@/lib/general-sales-opportunities";
import {
  hasExactOwnDataKeys,
  isCanonicalCurrencyCode,
  isCanonicalIsoTimestamp,
  isCanonicalNonNegativeBigintString,
  isCanonicalUuid,
} from "@/lib/validation";

export type GeneralSalesOpportunityActionResult =
  | { ok: true; opportunity: GeneralSalesOpportunityCommandResult }
  | { ok: false; code: GeneralSalesOpportunityCommandFailure };

const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/u;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const UUID_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TEXT = /(?:msp1_|org1_|[0-9a-f]{64}|organization_id|membership_id|relationship_id|assignment_id|operation_id|sqlstate|storage\/)/iu;
const SECRET_TEXT = /(?:password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)\s*[:=]|(?:^|\D)\d[\d -]{11,23}\d(?:\D|$)|(?:^|[^A-Za-z0-9])(?:sk|pk|rk)_[A-Za-z0-9_-]{16,}|eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/iu;

function canonicalText(maximum: number) {
  return z.string()
    .transform((value) => value.normalize("NFKC").trim())
    .refine((value) => [...value].length >= 1 && [...value].length <= maximum)
    .refine((value) => !UNSAFE_TEXT.test(value) && !UUID_TEXT.test(value)
      && !INTERNAL_TEXT.test(value) && !SECRET_TEXT.test(value));
}

const opaqueKey = z.string().regex(OPAQUE_KEY);
const nullableOpaqueKey = opaqueKey.nullable();
const timestamp = z.string().refine(isCanonicalIsoTimestamp);
const nullableTimestamp = timestamp.nullable();
const valueCents = z.string().refine(isCanonicalNonNegativeBigintString).nullable();
const currency = z.string().refine(isCanonicalCurrencyCode).nullable();
const nullableAction = canonicalText(500).nullable();

const createInput = z.object({
  operationId: z.string().refine(isCanonicalUuid),
  title: canonicalText(160),
  sourceType: z.enum(GENERAL_SALES_OPPORTUNITY_SOURCES),
  clientKey: nullableOpaqueKey,
  prospectName: canonicalText(160).nullable(),
  ownerKey: opaqueKey,
  nextAction: canonicalText(500),
  nextActionDueAt: timestamp,
  estimatedValueCents: valueCents,
  currency,
  primaryServiceKey: nullableOpaqueKey,
  additionalServiceKeys: z.array(opaqueKey).max(20),
}).strict()
  .refine((value) => (value.clientKey === null) !== (value.prospectName === null))
  .refine((value) => (value.estimatedValueCents === null) === (value.currency === null))
  .refine((value) => new Set(value.additionalServiceKeys).size
    === value.additionalServiceKeys.length)
  .refine((value) => value.primaryServiceKey === null
    || !value.additionalServiceKeys.includes(value.primaryServiceKey));

const updateInput = z.object({
  opportunityKey: opaqueKey,
  operationId: z.string().refine(isCanonicalUuid),
  expectedVersion: z.number().int().safe().min(1),
  targetStage: z.enum(GENERAL_SALES_OPPORTUNITY_STAGES),
  ownerKey: opaqueKey,
  nextAction: nullableAction,
  nextActionDueAt: nullableTimestamp,
}).strict().refine((value) => {
  const terminal = value.targetStage === "won" || value.targetStage === "lost";
  return terminal
    ? value.nextAction === null && value.nextActionDueAt === null
    : value.nextAction !== null && value.nextActionDueAt !== null;
}).refine((value) => value.targetStage !== "won");

const winInput = z.object({
  opportunityKey: opaqueKey,
  operationId: z.string().refine(isCanonicalUuid),
  expectedVersion: z.number().int().safe().min(1),
  resolution: z.enum(["existing_client", "new_client"]),
  clientKey: nullableOpaqueKey,
  newClientName: canonicalText(160).nullable(),
  createSeparateConfirmed: z.boolean(),
}).strict().refine((value) => value.resolution === "existing_client"
  ? value.clientKey !== null && value.newClientName === null
    && !value.createSeparateConfirmed
  : value.clientKey === null && value.newClientName !== null);

const CREATE_KEYS = [
  "operationId", "title", "sourceType", "clientKey", "prospectName", "ownerKey",
  "nextAction", "nextActionDueAt", "estimatedValueCents", "currency",
  "primaryServiceKey", "additionalServiceKeys",
] as const;
const UPDATE_KEYS = [
  "opportunityKey", "operationId", "expectedVersion", "targetStage", "ownerKey",
  "nextAction", "nextActionDueAt",
] as const;
const DETAIL_UPDATE_KEYS = [
  "opportunityKey", "operationId", "expectedVersion", "ownerKey", "nextAction",
  "nextActionDueAt", "primaryServiceKey", "additionalServiceKeys",
  "estimatedValueCents", "currency",
] as const;
const WIN_KEYS = [
  "opportunityKey", "operationId", "expectedVersion", "resolution",
  "clientKey", "newClientName", "createSeparateConfirmed",
] as const;

const detailUpdateInput = z.object({
  opportunityKey: opaqueKey,
  operationId: z.string().refine(isCanonicalUuid),
  expectedVersion: z.number().int().safe().min(1),
  ownerKey: opaqueKey,
  nextAction: canonicalText(500),
  nextActionDueAt: timestamp,
  primaryServiceKey: nullableOpaqueKey,
  additionalServiceKeys: z.array(opaqueKey).max(20),
  estimatedValueCents: valueCents,
  currency,
}).strict()
  .refine((value) => (value.estimatedValueCents === null) === (value.currency === null))
  .refine((value) => new Set(value.additionalServiceKeys).size
    === value.additionalServiceKeys.length)
  .refine((value) => value.primaryServiceKey === null
    || !value.additionalServiceKeys.includes(value.primaryServiceKey));

function exactDataArray(value: unknown): value is unknown[] {
  if (!Array.isArray(value) || Object.getPrototypeOf(value) !== Array.prototype
    || Object.getOwnPropertySymbols(value).length > 0) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value) as Record<string, PropertyDescriptor>;
  if (Object.keys(descriptors).length !== value.length + 1
    || descriptors["length"]?.value !== value.length) return false;
  for (let index = 0; index < value.length; index += 1) {
    const descriptor = descriptors[String(index)];
    if (descriptor?.enumerable !== true || !Object.hasOwn(descriptor, "value")) return false;
  }
  return true;
}

function safeInput<T extends z.ZodType>(
  schema: T,
  value: unknown,
  keys: readonly string[],
  arrayKey?: string,
): z.output<T> | null {
  if (!hasExactOwnDataKeys(value, keys)) return null;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  if (keys.some((key) => descriptors[key]?.enumerable !== true)
    || arrayKey && !exactDataArray(descriptors[arrayKey]?.value)) return null;
  const parsed = schema.safeParse(value);
  return parsed.success ? parsed.data : null;
}

async function run(
  command: () => Promise<GeneralSalesOpportunityCommandResult>,
): Promise<GeneralSalesOpportunityActionResult> {
  try {
    const opportunity = await command();
    revalidatePath("/sales-opportunities");
    revalidatePath(`/sales-opportunities/${opportunity.opportunityKey}`);
    revalidatePath("/dashboard");
    revalidatePath("/managed-portfolio");
    revalidatePath("/pipeline");
    return { ok: true, opportunity };
  } catch (error) {
    return { ok: false, code: generalSalesOpportunityCommandFailure(error) };
  }
}

export async function createGeneralSalesOpportunityAction(
  input: unknown,
): Promise<GeneralSalesOpportunityActionResult> {
  const parsed = safeInput(createInput, input, CREATE_KEYS, "additionalServiceKeys");
  if (!parsed) return { ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT" };
  return run(() => executeCreateGeneralSalesOpportunity(parsed));
}

export async function updateGeneralSalesOpportunityAction(
  input: unknown,
): Promise<GeneralSalesOpportunityActionResult> {
  const parsed = safeInput(updateInput, input, UPDATE_KEYS);
  if (!parsed) return { ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT" };
  return run(() => executeUpdateGeneralSalesOpportunity(parsed));
}

export async function updateGeneralSalesOpportunityDetailAction(
  input: unknown,
): Promise<GeneralSalesOpportunityActionResult> {
  const parsed = safeInput(
    detailUpdateInput,
    input,
    DETAIL_UPDATE_KEYS,
    "additionalServiceKeys",
  );
  if (!parsed) return { ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT" };
  return run(() => executeUpdateGeneralSalesOpportunityDetail(parsed));
}

export async function winGeneralSalesOpportunityAction(
  input: unknown,
): Promise<GeneralSalesOpportunityActionResult> {
  const parsed = safeInput(winInput, input, WIN_KEYS);
  if (!parsed) return { ok: false, code: "GENERAL_SALES_OPPORTUNITY_INVALID_INPUT" };
  return run(() => executeWinGeneralSalesOpportunity(parsed));
}
