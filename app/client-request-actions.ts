"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { z } from "zod";

import {
  CLIENT_REQUEST_CHANNELS,
  CLIENT_REQUEST_KINDS,
  CLIENT_REQUEST_RESPONSE_OUTCOMES,
  CLIENT_REQUEST_SENSITIVITIES,
  clientRequestCommandFailure,
  executeCreateClientRequest,
  executeTransitionClientRequest,
  type ClientRequestCommandFailure,
  type ClientRequestCommandResult,
} from "@/lib/client-requests";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";
import type { ActionState } from "@/lib/validation";
import { createClient } from "@/lib/supabase/server";

export type ClientRequestActionResult =
  | { ok: true; request: ClientRequestCommandResult }
  | { ok: false; code: ClientRequestCommandFailure };

const UNSAFE_TEXT = /[<>\p{Cc}\p{Cf}]/u;
const SECRET_TEXT = /(?:password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)\s*[:=]|(?:^|\D)\d[\d -]{11,23}\d(?:\D|$)|(?:^|[^A-Za-z0-9])(?:sk|pk|rk)_[A-Za-z0-9_-]{16,}|eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/iu;
const REQUEST_KEY = /^msp1_[0-9a-f]{64}$/;
const SOURCE_SYSTEM = /^[a-z][a-z0-9_.-]*$/;
const uuid = z.string().refine(isCanonicalUuid);
const nullableUuid = uuid.nullable();
const nullableDate = z.iso.date().nullable();

function canonicalText(maximum: number) {
  return z.string()
    .transform((value) => value.normalize("NFKC").replace(/^ +| +$/gu, ""))
    .refine((value) => [...value].length >= 1 && [...value].length <= maximum)
    .refine((value) => !UNSAFE_TEXT.test(value) && !SECRET_TEXT.test(value));
}

const nullableCanonicalText = (maximum: number) => canonicalText(maximum).nullable();

const createInput = z.object({
  clientId: uuid,
  kind: z.enum(CLIENT_REQUEST_KINDS),
  title: canonicalText(200),
  instructions: canonicalText(4_000),
  responsibleOwnerMembershipId: uuid,
  clientContactId: nullableUuid,
  channel: z.enum(CLIENT_REQUEST_CHANNELS),
  dueOn: nullableDate,
  sensitivity: z.enum(CLIENT_REQUEST_SENSITIVITIES),
  linkedTaskId: z.null(),
  sourceSystem: canonicalText(80).transform((value) => value.toLowerCase())
    .refine((value) => SOURCE_SYSTEM.test(value)).nullable(),
  sourceReference: nullableCanonicalText(240),
  operationId: uuid,
}).strict().refine(
  (value) => (value.sourceSystem === null) === (value.sourceReference === null),
);

const responseInput = z.object({
  requestKey: z.string().regex(REQUEST_KEY),
  responseOutcome: z.enum(CLIENT_REQUEST_RESPONSE_OUTCOMES),
  responseNote: nullableCanonicalText(4_000),
  operationId: uuid,
  expectedVersion: z.number().int().safe().min(1),
}).strict();

const transitionInput = z.object({
  requestKey: z.string().regex(REQUEST_KEY),
  operationId: uuid,
  expectedVersion: z.number().int().safe().min(1),
}).strict();

function safeInput<T extends z.ZodType>(
  schema: T,
  value: unknown,
  keys: readonly string[],
): z.output<T> | null {
  if (!hasExactOwnDataKeys(value, keys)) return null;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  if (keys.some((key) => descriptors[key]?.enumerable !== true
    || "get" in descriptors[key] || "set" in descriptors[key])) return null;
  const parsed = schema.safeParse(value);
  return parsed.success ? parsed.data : null;
}

function refreshClientRequestSurfaces(): void {
  revalidatePath("/clients");
  revalidatePath("/client-home");
  revalidatePath("/dashboard");
  revalidatePath("/managed-portfolio");
}

async function run(
  command: () => Promise<ClientRequestCommandResult>,
): Promise<ClientRequestActionResult> {
  try {
    const request = await command();
    refreshClientRequestSurfaces();
    return { ok: true, request };
  } catch (error) {
    return { ok: false, code: clientRequestCommandFailure(error) };
  }
}

export async function createClientRequestAction(
  input: unknown,
): Promise<ClientRequestActionResult> {
  const parsed = safeInput(createInput, input, [
    "clientId", "kind", "title", "instructions",
    "responsibleOwnerMembershipId", "clientContactId", "channel", "dueOn",
    "sensitivity", "linkedTaskId", "sourceSystem", "sourceReference",
    "operationId",
  ]);
  if (!parsed) return { ok: false, code: "CLIENT_REQUEST_INVALID_INPUT" };
  return run(() => executeCreateClientRequest(parsed));
}

export async function recordClientRequestResponseAction(
  input: unknown,
): Promise<ClientRequestActionResult> {
  const parsed = safeInput(responseInput, input, [
    "requestKey", "responseOutcome", "responseNote", "operationId",
    "expectedVersion",
  ]);
  if (!parsed) return { ok: false, code: "CLIENT_REQUEST_INVALID_INPUT" };
  return run(() => executeTransitionClientRequest({
    ...parsed,
    action: "record_response",
  }));
}

async function terminalAction(
  input: unknown,
  action: "resolve_request" | "cancel_request",
): Promise<ClientRequestActionResult> {
  const parsed = safeInput(transitionInput, input, [
    "requestKey", "operationId", "expectedVersion",
  ]);
  if (!parsed) return { ok: false, code: "CLIENT_REQUEST_INVALID_INPUT" };
  return run(() => executeTransitionClientRequest({
    ...parsed,
    action,
    responseOutcome: null,
    responseNote: null,
  }));
}

export async function resolveClientRequestAction(
  input: unknown,
): Promise<ClientRequestActionResult> {
  return terminalAction(input, "resolve_request");
}

export async function cancelClientRequestAction(
  input: unknown,
): Promise<ClientRequestActionResult> {
  return terminalAction(input, "cancel_request");
}

function unavailablePortfolioItem(): ActionState {
  return {
    message: "This Client Request is no longer available. Refresh the Portfolio and try again.",
  };
}

export async function enterManagedClientRequestPortfolioItem(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const itemKey = formData.get("itemKey");
  if (typeof itemKey !== "string" || !REQUEST_KEY.test(itemKey)) {
    return unavailablePortfolioItem();
  }
  try {
    const supabase = await createClient();
    const result = await (supabase as unknown as {
      rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
        data: unknown;
        error: unknown;
      }>;
    }).rpc("enter_managed_client_request_portfolio_item", {
      p_item_key: itemKey,
    });
    const row = Array.isArray(result.data) && result.data.length === 1
      ? result.data[0] : null;
    if (result.error || !hasExactOwnDataKeys(row, ["item_key", "destination_kind"])
      || Object.getOwnPropertyDescriptor(row, "item_key")?.enumerable !== true
      || Object.getOwnPropertyDescriptor(row, "destination_kind")?.enumerable !== true
      || row.item_key !== itemKey || row.destination_kind !== "client_request") {
      return unavailablePortfolioItem();
    }
  } catch {
    return unavailablePortfolioItem();
  }
  revalidatePath("/", "layout");
  redirect(`/client-requests/${itemKey}`);
}
