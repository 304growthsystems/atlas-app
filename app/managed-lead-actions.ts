"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";

import {
  MANAGED_LEAD_CONTACT_CHANNELS,
  MANAGED_LEAD_CONTACT_OUTCOMES,
  executeConvertManagedLead,
  executeCreateManagedLead,
  executeRecordManagedLeadAttempt,
  managedLeadCommandFailure,
  type ManagedLeadCommandFailure,
  type ManagedLeadCommandResult,
  type ManagedLeadConversionResult,
} from "@/lib/managed-leads";
import {
  hasExactOwnDataKeys,
  isCanonicalCurrencyCode,
  isCanonicalIsoTimestamp,
  isCanonicalNonNegativeBigintString,
  isCanonicalUuid,
} from "@/lib/validation";

export type ManagedLeadActionResult =
  | { ok: true; lead: ManagedLeadCommandResult }
  | { ok: false; code: ManagedLeadCommandFailure };

export type ManagedLeadConversionActionResult =
  | { ok: true; conversion: ManagedLeadConversionResult }
  | { ok: false; code: ManagedLeadCommandFailure };

const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/;
const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const SECRET_TEXT = /(?:password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)\s*[:=]|(?:^|\D)\d[\d -]{11,23}\d(?:\D|$)|(?:^|[^A-Za-z0-9])(?:sk|pk|rk)_[A-Za-z0-9_-]{16,}|eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/iu;
const PHONE = /^\+?[0-9() .-]{7,40}$/;

function canonicalText(maximum: number) {
  return z.string()
    .transform((value) => value.normalize("NFKC").trim())
    .refine((value) => [...value].length >= 1 && [...value].length <= maximum)
    .refine((value) => !UNSAFE_TEXT.test(value) && !SECRET_TEXT.test(value));
}

const nullableText = (maximum: number) => canonicalText(maximum).nullable();
const uuid = z.string().refine(isCanonicalUuid);
const opaqueKey = z.string().regex(OPAQUE_KEY);
const date = z.iso.date();

const createInput = z.object({
  assigneeKey: opaqueKey,
  businessName: canonicalText(160),
  contactName: canonicalText(160),
  contactEmail: z.email().max(320).transform((value) => value.normalize("NFKC").toLowerCase()).nullable(),
  contactPhone: canonicalText(40).refine((value) => PHONE.test(value)).nullable(),
  sourceLabel: canonicalText(80),
  contextNote: nullableText(2_000),
  nextFollowUpOn: date,
  operationId: uuid,
}).strict().refine((value) => value.contactEmail !== null || value.contactPhone !== null);

const attemptInput = z.object({
  leadKey: opaqueKey,
  channel: z.enum(MANAGED_LEAD_CONTACT_CHANNELS),
  outcome: z.enum(MANAGED_LEAD_CONTACT_OUTCOMES),
  summary: canonicalText(2_000),
  resultingStage: z.enum(["follow_up", "qualified", "closed_won", "closed_lost"]),
  nextFollowUpOn: date.nullable(),
  operationId: uuid,
  expectedVersion: z.number().int().safe().min(1),
}).strict().refine((value) => (
  ["follow_up", "qualified"].includes(value.resultingStage)
) === (value.nextFollowUpOn !== null));

const conversionInput = z.object({
  leadKey: opaqueKey,
  operationId: uuid,
  expectedVersion: z.number().int().safe().min(1),
  ownerKey: opaqueKey,
  nextAction: canonicalText(500),
  nextActionDueAt: z.string().refine(isCanonicalIsoTimestamp),
  estimatedValueCents: z.string().refine(isCanonicalNonNegativeBigintString).nullable(),
  currency: z.string().refine(isCanonicalCurrencyCode).nullable(),
  primaryServiceKey: opaqueKey.nullable(),
  additionalServiceKeys: z.array(opaqueKey).max(20),
}).strict()
  .refine((value) => (value.estimatedValueCents === null) === (value.currency === null))
  .refine((value) => new Set(value.additionalServiceKeys).size
    === value.additionalServiceKeys.length)
  .refine((value) => value.primaryServiceKey === null
    || !value.additionalServiceKeys.includes(value.primaryServiceKey));

function safeInput<T extends z.ZodType>(schema: T, value: unknown,
  keys: readonly string[]): z.output<T> | null {
  if (!hasExactOwnDataKeys(value, keys)) return null;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  if (keys.some((key) => descriptors[key]?.enumerable !== true
    || "get" in descriptors[key] || "set" in descriptors[key])) return null;
  const parsed = schema.safeParse(value);
  return parsed.success ? parsed.data : null;
}

async function run(command: () => Promise<ManagedLeadCommandResult>): Promise<ManagedLeadActionResult> {
  try {
    const lead = await command();
    revalidatePath("/managed-leads");
    return { ok: true, lead };
  } catch (error) {
    return { ok: false, code: managedLeadCommandFailure(error) };
  }
}

async function runConversion(
  command: () => Promise<ManagedLeadConversionResult>,
): Promise<ManagedLeadConversionActionResult> {
  try {
    const conversion = await command();
    revalidatePath("/managed-leads");
    revalidatePath("/sales-opportunities");
    return { ok: true, conversion };
  } catch (error) {
    return { ok: false, code: managedLeadCommandFailure(error) };
  }
}

export async function createManagedLeadAction(input: unknown): Promise<ManagedLeadActionResult> {
  const parsed = safeInput(createInput, input, [
    "assigneeKey", "businessName", "contactName", "contactEmail", "contactPhone",
    "sourceLabel", "contextNote", "nextFollowUpOn", "operationId",
  ]);
  if (!parsed) return { ok: false, code: "MANAGED_LEAD_INVALID_INPUT" };
  return run(() => executeCreateManagedLead(parsed));
}

export async function recordManagedLeadAttemptAction(
  input: unknown,
): Promise<ManagedLeadActionResult> {
  const parsed = safeInput(attemptInput, input, [
    "leadKey", "channel", "outcome", "summary", "resultingStage",
    "nextFollowUpOn", "operationId", "expectedVersion",
  ]);
  if (!parsed) return { ok: false, code: "MANAGED_LEAD_INVALID_INPUT" };
  return run(() => executeRecordManagedLeadAttempt(parsed));
}

function exactDataArray(value: unknown): value is unknown[] {
  if (!Array.isArray(value) || Object.getPrototypeOf(value) !== Array.prototype
    || Object.getOwnPropertySymbols(value).length > 0) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value) as Record<string, PropertyDescriptor>;
  if (Object.keys(descriptors).length !== value.length + 1
    || descriptors.length?.value !== value.length) return false;
  return value.every((_item, index) => {
    const descriptor = descriptors[String(index)];
    return descriptor?.enumerable === true && Object.hasOwn(descriptor, "value");
  });
}

export async function convertManagedLeadToOpportunityAction(
  input: unknown,
): Promise<ManagedLeadConversionActionResult> {
  const keys = [
    "leadKey", "operationId", "expectedVersion", "ownerKey", "nextAction",
    "nextActionDueAt", "estimatedValueCents", "currency", "primaryServiceKey",
    "additionalServiceKeys",
  ] as const;
  if (!hasExactOwnDataKeys(input, keys)) {
    return { ok: false, code: "MANAGED_LEAD_INVALID_INPUT" };
  }
  const descriptors = Object.getOwnPropertyDescriptors(input);
  if (keys.some((key) => descriptors[key]?.enumerable !== true
      || "get" in descriptors[key] || "set" in descriptors[key])
    || !exactDataArray(descriptors.additionalServiceKeys?.value)) {
    return { ok: false, code: "MANAGED_LEAD_INVALID_INPUT" };
  }
  const parsed = conversionInput.safeParse(input);
  if (!parsed.success) return { ok: false, code: "MANAGED_LEAD_INVALID_INPUT" };
  return runConversion(() => executeConvertManagedLead(parsed.data));
}
