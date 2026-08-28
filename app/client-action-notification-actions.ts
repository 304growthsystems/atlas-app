"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";

import {
  CLIENT_ACTION_NOTIFICATION_ACTIONS,
  clientActionNotificationCommandFailure,
  executeClientActionNotificationTransition,
  resolveClientActionNotificationDestination,
  type ClientActionNotificationCommandFailure,
  type ClientActionNotificationCommandResult,
} from "@/lib/client-action-notifications";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

export type ClientActionNotificationActionResult =
  | { ok: true; notification: ClientActionNotificationCommandResult }
  | { ok: false; code: ClientActionNotificationCommandFailure };

export type ClientActionNotificationDestinationResult =
  | { ok: true; destination: string }
  | { ok: false; message: string };

const KEY = /^msp1_[0-9a-f]{64}$/u;
const transitionInput = z.object({
  notificationKey: z.string().regex(KEY),
  action: z.enum(CLIENT_ACTION_NOTIFICATION_ACTIONS),
  operationId: z.string().refine(isCanonicalUuid),
  expectedVersion: z.number().int().safe().min(1),
}).strict();
const destinationInput = z.object({
  notificationKey: z.string().regex(KEY),
}).strict();

function exactInput<T extends z.ZodType>(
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

export async function transitionClientActionNotificationAction(
  input: unknown,
): Promise<ClientActionNotificationActionResult> {
  const parsed = exactInput(transitionInput, input, [
    "notificationKey", "action", "operationId", "expectedVersion",
  ]);
  if (!parsed) {
    return { ok: false, code: "CLIENT_ACTION_NOTIFICATION_INVALID_INPUT" };
  }
  try {
    const notification = await executeClientActionNotificationTransition(parsed);
    revalidatePath("/notifications");
    return { ok: true, notification };
  } catch (error) {
    return { ok: false, code: clientActionNotificationCommandFailure(error) };
  }
}

export async function enterClientActionNotificationAction(
  input: unknown,
): Promise<ClientActionNotificationDestinationResult> {
  const parsed = exactInput(destinationInput, input, ["notificationKey"]);
  if (!parsed) {
    return { ok: false, message: "This notification is no longer available." };
  }
  try {
    const destination = await resolveClientActionNotificationDestination(
      parsed.notificationKey,
    );
    revalidatePath("/", "layout");
    return { ok: true, destination };
  } catch {
    return { ok: false, message: "This notification is no longer available." };
  }
}
