import type { TaskActionResult } from "@/app/task-actions";
import { hasExactOwnDataKeys } from "@/lib/validation";

const successKeys = ["ok", "message", "replayed", "refreshRecommended"] as const;
const failureKeys = ["ok", "message", "refreshRecommended"] as const;

function safeMessage(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}

export function invalidTaskActionResult(
  message = "The task action result could not be verified.",
): TaskActionResult {
  return {
    ok: false,
    message,
    refreshRecommended: false,
  };
}

export function validateTaskActionResult(
  value: unknown,
  message?: string,
): TaskActionResult {
  if (
    hasExactOwnDataKeys(value, successKeys)
    && value.ok === true
    && safeMessage(value.message)
    && typeof value.replayed === "boolean"
    && value.refreshRecommended === true
  ) {
    return value as TaskActionResult;
  }

  if (
    hasExactOwnDataKeys(value, failureKeys)
    && value.ok === false
    && safeMessage(value.message)
    && value.refreshRecommended === false
  ) {
    return value as TaskActionResult;
  }

  return invalidTaskActionResult(message);
}

export function localDateTimeValueToIsoUtc(value: string): string | null {
  const match = value.match(
    /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,3}))?)?$/,
  );
  if (!match) return null;

  const [
    ,
    year,
    month,
    day,
    hour,
    minute,
    second = "00",
    millisecond = "0",
  ] = match;

  const parsed = new Date(
    Number(year),
    Number(month) - 1,
    Number(day),
    Number(hour),
    Number(minute),
    Number(second),
    Number(millisecond.padEnd(3, "0")),
  );

  if (
    Number.isNaN(parsed.getTime())
    || parsed.getFullYear() !== Number(year)
    || parsed.getMonth() !== Number(month) - 1
    || parsed.getDate() !== Number(day)
    || parsed.getHours() !== Number(hour)
    || parsed.getMinutes() !== Number(minute)
    || parsed.getSeconds() !== Number(second)
  ) {
    return null;
  }

  return parsed.toISOString();
}

export function isoUtcToLocalDateTimeValue(value: string | null): string {
  if (!value) return "";
  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) return "";

  const pad = (part: number) => String(part).padStart(2, "0");
  const year = parsed.getFullYear();
  const month = pad(parsed.getMonth() + 1);
  const day = pad(parsed.getDate());
  const hour = pad(parsed.getHours());
  const minute = pad(parsed.getMinutes());

  return `${year}-${month}-${day}T${hour}:${minute}`;
}

export function formatUtcDateTime(value: string): string {
  return new Date(value).toLocaleString("en-US", {
    dateStyle: "medium",
    timeStyle: "short",
    timeZone: "UTC",
  });
}
