"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";

import { isManagedLeadPortfolioItemKey } from "@/lib/managed-lead-portfolio";
import { createClient } from "@/lib/supabase/server";
import type { ActionState } from "@/lib/validation";

function unavailable(): ActionState {
  return { message: "This managed lead is no longer available. Refresh the Portfolio and try again." };
}

export async function enterManagedLeadPortfolioItem(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const itemKey = formData.get("itemKey");
  if (!isManagedLeadPortfolioItemKey(itemKey)) return unavailable();
  try {
    const supabase = await createClient();
    const result = await (supabase as unknown as {
      rpc: (name: string, args: Record<string, unknown>) => Promise<{
        data: unknown;
        error: unknown;
      }>;
    }).rpc("enter_managed_lead_portfolio_item", { p_item_key: itemKey });
    const row = Array.isArray(result.data) && result.data.length === 1
      ? result.data[0] : null;
    if (result.error || !row || typeof row !== "object"
      || Object.keys(row).length !== 2
      || (row as Record<string, unknown>).item_key !== itemKey
      || (row as Record<string, unknown>).destination_kind !== "managed_lead") {
      return unavailable();
    }
  } catch {
    return unavailable();
  }
  revalidatePath("/", "layout");
  redirect(`/managed-leads/${itemKey}`);
}
