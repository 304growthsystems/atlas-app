"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";

import {
  clientCommandFailure,
  executeClientCommand,
  type ClientCommandFailure,
  type ClientCommandResult,
} from "@/lib/client-access";

export type ClientActionResult =
  | { ok: true; client: ClientCommandResult }
  | { ok: false; code: ClientCommandFailure };

const uuid = z.uuid();
const clientName = z.string().trim().min(1).max(160)
  .refine((value) => !/[<>\u0000-\u001f\u007f]/u.test(value));
const createInput = z.object({
  operationId: uuid,
  name: clientName,
  primaryAccountOwnerMembershipId: uuid.nullable().optional(),
}).strict();
const identityInput = z.object({
  operationId: uuid,
  clientId: uuid,
  name: clientName,
}).strict();
const ownerInput = z.object({
  operationId: uuid,
  clientId: uuid,
  primaryAccountOwnerMembershipId: uuid.nullable(),
}).strict();
const lifecycleInput = z.object({ operationId: uuid, clientId: uuid }).strict();

async function run(
  rpcName: Parameters<typeof executeClientCommand>[0],
  args: Record<string, unknown>,
): Promise<ClientActionResult> {
  try {
    const client = await executeClientCommand(rpcName, args);
    revalidatePath("/clients");
    return { ok: true, client };
  } catch (error) {
    return { ok: false, code: clientCommandFailure(error) };
  }
}

export async function createClientAction(input: unknown): Promise<ClientActionResult> {
  const parsed = createInput.safeParse(input);
  if (!parsed.success) return { ok: false, code: "CLIENT_INVALID_INPUT" };
  return run("create_client", {
    p_operation_id: parsed.data.operationId,
    p_name: parsed.data.name,
    p_primary_account_owner_membership_id:
      parsed.data.primaryAccountOwnerMembershipId ?? null,
  });
}

export async function updateClientIdentityAction(input: unknown): Promise<ClientActionResult> {
  const parsed = identityInput.safeParse(input);
  if (!parsed.success) return { ok: false, code: "CLIENT_INVALID_INPUT" };
  return run("update_client_identity", {
    p_client_id: parsed.data.clientId,
    p_operation_id: parsed.data.operationId,
    p_name: parsed.data.name,
  });
}

export async function setClientAccountOwnerAction(input: unknown): Promise<ClientActionResult> {
  const parsed = ownerInput.safeParse(input);
  if (!parsed.success) return { ok: false, code: "CLIENT_INVALID_INPUT" };
  return run("set_client_account_owner", {
    p_client_id: parsed.data.clientId,
    p_operation_id: parsed.data.operationId,
    p_primary_account_owner_membership_id:
      parsed.data.primaryAccountOwnerMembershipId,
  });
}

export async function archiveClientAction(input: unknown): Promise<ClientActionResult> {
  const parsed = lifecycleInput.safeParse(input);
  if (!parsed.success) return { ok: false, code: "CLIENT_INVALID_INPUT" };
  return run("archive_client", {
    p_client_id: parsed.data.clientId,
    p_operation_id: parsed.data.operationId,
  });
}

export async function restoreClientAction(input: unknown): Promise<ClientActionResult> {
  const parsed = lifecycleInput.safeParse(input);
  if (!parsed.success) return { ok: false, code: "CLIENT_INVALID_INPUT" };
  return run("restore_client", {
    p_client_id: parsed.data.clientId,
    p_operation_id: parsed.data.operationId,
  });
}

