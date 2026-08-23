"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";

import { isManagedPortfolioItemKey } from "@/lib/managed-client-portfolio";
import { createClient } from "@/lib/supabase/server";
import type { ActionState } from "@/lib/validation";
import { isCanonicalUuid } from "@/lib/validation";

type RpcResult = { data: unknown; error: unknown };
const unsafeText = /[<>\u0000-\u001f\u007f-\u009f]/u;

async function rpc(name: string, args: Record<string, unknown>): Promise<RpcResult> {
  const supabase = await createClient();
  return (supabase as unknown as {
    rpc: (rpcName: string, input: Record<string, unknown>) => Promise<RpcResult>;
  }).rpc(name, args);
}

function logFailure(operation: string, error: unknown): void {
  const code = typeof error === "object" && error !== null && "code" in error
    && /^[A-Z0-9_]{1,20}$/u.test(String(error.code))
    ? String(error.code)
    : "UNEXPECTED";
  console.error(`${operation} failed`, { code });
}

function safeFailure(): ActionState {
  return { message: "This managed work item is no longer available. Refresh the Portfolio and try again." };
}

export async function enterManagedPortfolioItem(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const itemKey = formData.get("itemKey");
  if (!isManagedPortfolioItemKey(itemKey)) return safeFailure();
  try {
    const result = await rpc("enter_managed_client_portfolio_item", { p_item_key: itemKey });
    const row = Array.isArray(result.data) && result.data.length === 1 ? result.data[0] : null;
    if (result.error || typeof row !== "object" || row === null
      || Object.keys(row).length !== 2
      || (row as Record<string, unknown>).item_key !== itemKey
      || (row as Record<string, unknown>).destination_kind !== "managed_service_work") {
      logFailure("Managed Portfolio entry", result.error);
      return safeFailure();
    }
  } catch (error) {
    logFailure("Managed Portfolio entry", error);
    return safeFailure();
  }
  revalidatePath("/", "layout");
  redirect(`/managed-work/${itemKey}`);
}

export async function resolveManagedPortfolioOccurrence(
  itemKey: string,
  operationId: string,
  resolution: "satisfy" | "waive",
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const rawSummary = formData.get("summary");
  const summary = typeof rawSummary === "string" ? rawSummary.normalize("NFKC").trim() : "";
  if (!isManagedPortfolioItemKey(itemKey)
    || !isCanonicalUuid(operationId) || operationId !== operationId.toLowerCase()
    || (resolution !== "satisfy" && resolution !== "waive")
    || [...summary].length < 1 || [...summary].length > 1000
    || unsafeText.test(summary)) return { message: "Review the resolution note and try again." };
  try {
    const result = await rpc("resolve_managed_client_portfolio_occurrence", {
      p_item_key: itemKey,
      p_operation_id: operationId,
      p_summary: summary,
      p_resolution: resolution,
    });
    const row = Array.isArray(result.data) && result.data.length === 1 ? result.data[0] : null;
    if (result.error || typeof row !== "object" || row === null
      || typeof (row as Record<string, unknown>).replayed !== "boolean"
      || !["satisfied", "waived"].includes(String((row as Record<string, unknown>).status))) {
      logFailure("Managed Portfolio resolution", result.error);
      return safeFailure();
    }
  } catch (error) {
    logFailure("Managed Portfolio resolution", error);
    return safeFailure();
  }
  revalidatePath("/managed-portfolio");
  revalidatePath(`/managed-work/${itemKey}`);
  return {
    success: true,
    message: resolution === "satisfy" ? "Service work completed." : "Service work waived.",
  };
}
