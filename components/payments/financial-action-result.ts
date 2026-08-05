import type { FinancialMutationActionResult } from "@/app/actions";
import { hasExactOwnDataKeys, isStrictPlainObject } from "@/lib/validation";

export const MALFORMED_FINANCIAL_ACTION_RESULT_MESSAGE =
  "The payment action result could not be verified.";

const successKeys = [
  "message",
  "ok",
  "refreshRecommended",
  "replayed",
] as const;

const failureKeySets = [
  ["message", "ok", "refreshRecommended"],
  ["fieldErrors", "message", "ok", "refreshRecommended"],
  ["formErrors", "message", "ok", "refreshRecommended"],
  ["fieldErrors", "formErrors", "message", "ok", "refreshRecommended"],
] as const;

function malformedResult(
  message = MALFORMED_FINANCIAL_ACTION_RESULT_MESSAGE,
): FinancialMutationActionResult {
  return {
    ok: false,
    message,
    refreshRecommended: false,
  };
}

function isSafeMessage(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}

function isStringArray(value: unknown): value is string[] {
  return Array.isArray(value)
    && value.every((entry) => typeof entry === "string" && entry.length > 0);
}

function isSafeFieldErrors(
  value: unknown,
): value is Record<string, string[]> {
  if (!isStrictPlainObject(value)) return false;
  if (Object.getOwnPropertySymbols(value).length > 0) return false;

  const descriptors = Object.getOwnPropertyDescriptors(value);
  return Object.keys(descriptors).every((key) => {
    const descriptor = descriptors[key];
    return descriptor !== undefined
      && Object.hasOwn(descriptor, "value")
      && typeof descriptor.get === "undefined"
      && typeof descriptor.set === "undefined"
      && isStringArray(descriptor.value);
  });
}

export function validateFinancialMutationActionResult(
  value: unknown,
): FinancialMutationActionResult {
  if (
    hasExactOwnDataKeys(value, successKeys)
    && value.ok === true
    && isSafeMessage(value.message)
    && typeof value.replayed === "boolean"
    && value.refreshRecommended === true
  ) {
    return value as FinancialMutationActionResult;
  }

  for (const failureKeys of failureKeySets) {
    if (!hasExactOwnDataKeys(value, failureKeys)) continue;
    if (value.ok !== false || !isSafeMessage(value.message)) {
      return malformedResult();
    }
    if (typeof value.refreshRecommended !== "boolean") {
      return malformedResult();
    }
    if (
      ("fieldErrors" in value && !isSafeFieldErrors(value.fieldErrors))
      || ("formErrors" in value && !isStringArray(value.formErrors))
    ) {
      return malformedResult();
    }

    return value as FinancialMutationActionResult;
  }

  return malformedResult();
}
