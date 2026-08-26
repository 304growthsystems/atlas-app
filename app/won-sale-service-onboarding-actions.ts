"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";

import {
  executeWonSaleOnboardingDecision,
  executeWonSaleExistingServiceLink,
  executeWonSaleServiceHandoff,
  wonSaleOnboardingFailure,
  type WonSaleOnboardingDecisionResult,
  type WonSaleExistingServiceLinkResult,
  type WonSaleOnboardingFailure,
  type WonSaleServiceHandoffResult,
} from "@/lib/won-sale-service-onboarding";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

export type WonSaleOnboardingDecisionActionResult =
  | { ok: true; decision: WonSaleOnboardingDecisionResult }
  | { ok: false; code: WonSaleOnboardingFailure };

export type WonSaleServiceHandoffActionResult =
  | { ok: true; handoff: WonSaleServiceHandoffResult }
  | { ok: false; code: WonSaleOnboardingFailure };

export type WonSaleExistingServiceLinkActionResult =
  | { ok: true; link: WonSaleExistingServiceLinkResult }
  | { ok: false; code: WonSaleOnboardingFailure };

const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/u;
const opaqueKey = z.string().regex(OPAQUE_KEY);

const decisionInput = z.object({
  opportunityKey: opaqueKey,
  operationId: z.string().refine(isCanonicalUuid),
  expectedWonVersion: z.number().int().safe().min(1),
  outcome: z.enum(["no_onboarding", "services_confirmed"]),
  soldServiceKeys: z.array(opaqueKey).max(50),
}).strict()
  .refine((value) => new Set(value.soldServiceKeys).size === value.soldServiceKeys.length)
  .refine((value) => value.outcome === "no_onboarding"
    ? value.soldServiceKeys.length === 0
    : value.soldServiceKeys.length > 0);

function canonicalDate(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/u.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return Number.isFinite(date.valueOf()) && date.toISOString().slice(0, 10) === value;
}

const handoffInput = z.object({
  opportunityKey: opaqueKey,
  serviceKey: opaqueKey,
  operationId: z.string().refine(isCanonicalUuid),
  expectedWonVersion: z.number().int().safe().min(1),
  playbookKey: opaqueKey,
  expectedPlaybookRevision: z.number().int().safe().min(1),
  primaryOwnerKey: opaqueKey,
  firstDueOn: z.string().refine(canonicalDate),
}).strict();

const existingServiceLinkInput = z.object({
  opportunityKey: opaqueKey,
  serviceKey: opaqueKey,
  clientServiceKey: opaqueKey,
  operationId: z.string().refine(isCanonicalUuid),
  expectedWonVersion: z.number().int().safe().min(1),
}).strict();

const DECISION_KEYS = [
  "opportunityKey", "operationId", "expectedWonVersion", "outcome",
  "soldServiceKeys",
] as const;
const HANDOFF_KEYS = [
  "opportunityKey", "serviceKey", "operationId", "expectedWonVersion",
  "playbookKey", "expectedPlaybookRevision", "primaryOwnerKey", "firstDueOn",
] as const;
const EXISTING_SERVICE_LINK_KEYS = [
  "opportunityKey", "serviceKey", "clientServiceKey", "operationId", "expectedWonVersion",
] as const;

function exactDataArray(value: unknown): value is unknown[] {
  if (!Array.isArray(value) || Object.getPrototypeOf(value) !== Array.prototype
    || Object.getOwnPropertySymbols(value).length > 0) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value) as Record<string, PropertyDescriptor>;
  if (Object.keys(descriptors).length !== value.length + 1
    || descriptors.length?.value !== value.length) return false;
  for (let index = 0; index < value.length; index += 1) {
    const descriptor = descriptors[String(index)];
    if (descriptor?.enumerable !== true || !Object.hasOwn(descriptor, "value")) return false;
  }
  return true;
}

function parse<T extends z.ZodType>(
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

function revalidate(opportunityKey: string): void {
  revalidatePath(`/sales-opportunities/${opportunityKey}`);
  revalidatePath("/sales-opportunities");
  revalidatePath("/managed-portfolio");
  revalidatePath("/managed-clients");
  revalidatePath("/clients");
  revalidatePath("/dashboard");
}

export async function recordWonSaleOnboardingDecisionAction(
  input: unknown,
): Promise<WonSaleOnboardingDecisionActionResult> {
  const parsed = parse(decisionInput, input, DECISION_KEYS, "soldServiceKeys");
  if (!parsed) return { ok: false, code: "WON_SALE_ONBOARDING_INVALID_INPUT" };
  try {
    const decision = await executeWonSaleOnboardingDecision({
      p_opportunity_key: parsed.opportunityKey,
      p_operation_id: parsed.operationId,
      p_expected_won_version: parsed.expectedWonVersion,
      p_outcome: parsed.outcome,
      p_sold_service_keys: parsed.soldServiceKeys,
    });
    revalidate(decision.opportunityKey);
    return { ok: true, decision };
  } catch (error) {
    return { ok: false, code: wonSaleOnboardingFailure(error) };
  }
}

export async function completeWonSaleServiceHandoffAction(
  input: unknown,
): Promise<WonSaleServiceHandoffActionResult> {
  const parsed = parse(handoffInput, input, HANDOFF_KEYS);
  if (!parsed) return { ok: false, code: "WON_SALE_ONBOARDING_INVALID_INPUT" };
  try {
    const handoff = await executeWonSaleServiceHandoff({
      p_opportunity_key: parsed.opportunityKey,
      p_service_key: parsed.serviceKey,
      p_operation_id: parsed.operationId,
      p_expected_won_version: parsed.expectedWonVersion,
      p_playbook_key: parsed.playbookKey,
      p_expected_playbook_revision: parsed.expectedPlaybookRevision,
      p_primary_owner_key: parsed.primaryOwnerKey,
      p_first_due_on: parsed.firstDueOn,
    });
    revalidate(handoff.opportunityKey);
    return { ok: true, handoff };
  } catch (error) {
    return { ok: false, code: wonSaleOnboardingFailure(error) };
  }
}

export async function linkWonSaleToExistingClientServiceAction(
  input: unknown,
): Promise<WonSaleExistingServiceLinkActionResult> {
  const parsed = parse(existingServiceLinkInput, input, EXISTING_SERVICE_LINK_KEYS);
  if (!parsed) return { ok: false, code: "WON_SALE_ONBOARDING_INVALID_INPUT" };
  try {
    const link = await executeWonSaleExistingServiceLink({
      p_opportunity_key: parsed.opportunityKey,
      p_service_key: parsed.serviceKey,
      p_client_service_key: parsed.clientServiceKey,
      p_operation_id: parsed.operationId,
      p_expected_won_version: parsed.expectedWonVersion,
    });
    revalidate(link.opportunityKey);
    return { ok: true, link };
  } catch (error) {
    return { ok: false, code: wonSaleOnboardingFailure(error) };
  }
}
