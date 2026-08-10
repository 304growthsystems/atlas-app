"use server";

import { z } from "zod";

import {
  executeServiceOccurrenceMaterialization,
  executeServiceOccurrenceResolution,
  serviceOccurrenceCommandFailure,
  type ServiceOccurrenceCommandFailure,
  type ServiceOccurrenceMaterializationResult,
  type ServiceOccurrenceResolutionResult,
} from "@/lib/service-obligation-occurrences";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

export type ServiceOccurrenceMaterializeActionResult =
  | { ok: true; materialization: ServiceOccurrenceMaterializationResult }
  | { ok: false; code: ServiceOccurrenceCommandFailure };
export type ServiceOccurrenceResolutionActionResult =
  | { ok: true; resolution: ServiceOccurrenceResolutionResult }
  | { ok: false; code: ServiceOccurrenceCommandFailure };

const uuid = z.string().refine(isCanonicalUuid);
const unsafeText = /[<>\u0000-\u001f\u007f-\u009f]/u;
const summary = z.string()
  .transform((value) => value.normalize("NFKC").trim())
  .pipe(z.string().refine(
    (value) => [...value].length >= 1
      && [...value].length <= 1000
      && !unsafeText.test(value),
  ));
const materializeInput = z.object({
  operationId: uuid,
  serviceObligationId: uuid,
  limit: z.number().int().min(1).max(200).default(100),
}).strict();
const resolutionInput = z.object({
  operationId: uuid,
  occurrenceId: uuid,
  summary,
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

export async function materializeServiceObligationOccurrencesAction(
  input: unknown,
): Promise<ServiceOccurrenceMaterializeActionResult> {
  const keys = hasExactOwnDataKeys(input, [
    "operationId", "serviceObligationId",
  ]) ? ["operationId", "serviceObligationId"] : [
    "operationId", "serviceObligationId", "limit",
  ];
  const parsed = safeInput(materializeInput, input, keys);
  if (!parsed) return { ok: false, code: "SERVICE_OCCURRENCE_INVALID_INPUT" };
  try {
    const materialization = await executeServiceOccurrenceMaterialization({
      p_operation_id: parsed.operationId,
      p_service_obligation_id: parsed.serviceObligationId,
      p_limit: parsed.limit,
    }, parsed.limit);
    return { ok: true, materialization };
  } catch (error) {
    return { ok: false, code: serviceOccurrenceCommandFailure(error) };
  }
}

async function resolutionAction(
  rpcName:
    | "satisfy_service_obligation_occurrence"
    | "waive_service_obligation_occurrence",
  input: unknown,
): Promise<ServiceOccurrenceResolutionActionResult> {
  const parsed = safeInput(resolutionInput, input, [
    "operationId", "occurrenceId", "summary",
  ]);
  if (!parsed) return { ok: false, code: "SERVICE_OCCURRENCE_INVALID_INPUT" };
  try {
    const resolution = await executeServiceOccurrenceResolution(rpcName, {
      p_occurrence_id: parsed.occurrenceId,
      p_operation_id: parsed.operationId,
      p_summary: parsed.summary,
    });
    return { ok: true, resolution };
  } catch (error) {
    return { ok: false, code: serviceOccurrenceCommandFailure(error) };
  }
}

export async function satisfyServiceObligationOccurrenceAction(
  input: unknown,
): Promise<ServiceOccurrenceResolutionActionResult> {
  return resolutionAction("satisfy_service_obligation_occurrence", input);
}

export async function waiveServiceObligationOccurrenceAction(
  input: unknown,
): Promise<ServiceOccurrenceResolutionActionResult> {
  return resolutionAction("waive_service_obligation_occurrence", input);
}
