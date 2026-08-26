"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";

import { isWonSaleOnboardingPortfolioItemKey } from "@/lib/won-sale-onboarding-portfolio";
import { createClient } from "@/lib/supabase/server";
import { hasExactOwnDataKeys, type ActionState } from "@/lib/validation";

const RESULT_KEYS = ["item_key", "destination_kind"] as const;

function unavailable(): ActionState {
  return { message: "This won-sale onboarding item is no longer available. Refresh the Portfolio and try again." };
}

export async function enterProviderWonSaleOnboardingPortfolioItem(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const itemKey = formData.get("itemKey");
  if (!isWonSaleOnboardingPortfolioItemKey(itemKey)) return unavailable();
  let opportunityKey: string;
  try {
    const supabase = await createClient();
    const result = await (supabase as unknown as {
      rpc: (name: string, args: Record<string, unknown>) => Promise<{
        data: unknown;
        error: unknown;
      }>;
    }).rpc("enter_provider_won_sale_onboarding_portfolio_item", {
      p_item_key: itemKey,
    });
    const row = Array.isArray(result.data) && result.data.length === 1
      ? result.data[0] : null;
    if (result.error || !hasExactOwnDataKeys(row, RESULT_KEYS)
      || row.item_key !== itemKey
      || row.destination_kind !== "general_sales_opportunity") return unavailable();
    opportunityKey = row.item_key;
  } catch {
    return unavailable();
  }
  revalidatePath("/", "layout");
  redirect(`/sales-opportunities/${opportunityKey}`);
}
