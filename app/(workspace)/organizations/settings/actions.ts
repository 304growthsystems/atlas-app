"use server";

import { revalidatePath } from "next/cache";

import { getCurrentContext } from "@/lib/auth";
import { canManageOrganizationSettings } from "@/lib/security";
import {
  hasExactOwnDataKeys,
  organizationTimezoneSchema,
  pathKeyedValidationErrors,
  type ActionState,
} from "@/lib/validation";

type TimezoneUpdateRow = {
  timezone: string;
  changed: boolean;
  replayed: boolean;
};

const TIMEZONE_RESULT_KEYS = ["timezone", "changed", "replayed"] as const;

function parseTimezoneUpdateResult(value: unknown): TimezoneUpdateRow | null {
  if (!Array.isArray(value) || value.length !== 1) return null;
  const row = value[0];
  if (!hasExactOwnDataKeys(row, TIMEZONE_RESULT_KEYS)
    || typeof row.timezone !== "string"
    || row.timezone.length < 1
    || row.timezone.length > 100
    || typeof row.changed !== "boolean"
    || typeof row.replayed !== "boolean"
    || row.changed === row.replayed) {
    return null;
  }
  return row as TimezoneUpdateRow;
}

function errorToken(error: unknown): string {
  return typeof error === "object" && error !== null && "message" in error
    ? String(error.message)
    : "";
}

export async function updateOrganizationTimezone(
  _state: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const values = { timezone: String(formData.get("timezone") ?? "") };
  const parsed = organizationTimezoneSchema.safeParse({
    contextKey: formData.get("contextKey"),
    expectedTimezone: formData.get("expectedTimezone"),
    expectedConfirmed: formData.get("expectedConfirmed"),
    timezone: values.timezone,
  });
  if (!parsed.success) {
    return {
      ...pathKeyedValidationErrors(parsed.error),
      values,
      message: "Review the timezone and try again.",
    };
  }

  const { supabase, organizationId, membership } = await getCurrentContext();
  if (!canManageOrganizationSettings(membership.role)) {
    return { message: "You are not authorized to manage Organization settings." };
  }

  const { data, error } = await supabase.rpc("update_selected_organization_timezone", {
    p_org_id: organizationId,
    p_context_key: parsed.data.contextKey,
    p_expected_timezone: parsed.data.expectedTimezone,
    p_expected_confirmed: parsed.data.expectedConfirmed,
    p_timezone: parsed.data.timezone,
  });
  if (error) {
    const token = errorToken(error);
    if (token.includes("ORGANIZATION_TIMEZONE_STALE")
      || token.includes("ORGANIZATION_CONTEXT_STALE")) {
      return {
        values,
        message: "The timezone changed in another session. Refresh and try again.",
      };
    }
    if (token.includes("ORGANIZATION_TIMEZONE_INVALID")) {
      return {
        errors: { timezone: ["Choose a timezone recognized by the database."] },
        values,
        message: "Review the timezone and try again.",
      };
    }
    if (token.includes("NOT_AUTHORIZED")) {
      return { message: "You are not authorized to manage Organization settings." };
    }
    const code = typeof error === "object" && error !== null && "code" in error
      ? String(error.code)
      : "UNKNOWN";
    console.error("Organization timezone update failed", { code });
    return { values, message: "The timezone could not be updated. Please try again." };
  }

  const result = parseTimezoneUpdateResult(data);
  if (!result || result.timezone !== parsed.data.timezone) {
    return { values, message: "The timezone could not be verified. Please refresh and try again." };
  }

  revalidatePath("/dashboard");
  revalidatePath("/organizations/settings");
  return {
    success: true,
    message: result.replayed
      ? "Timezone already confirmed. Command Center dates use this timezone."
      : parsed.data.expectedConfirmed
        ? "Timezone updated. Command Center dates now use this timezone."
        : "Timezone confirmed. Command Center dates now use this timezone.",
  };
}
