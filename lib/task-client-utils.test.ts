import { describe, expect, it } from "vitest";

import {
  localDateTimeValueToIsoUtc,
  validateTaskActionResult,
} from "@/lib/task-client-utils";

describe("task client utils", () => {
  it("converts datetime-local value to explicit UTC ISO", () => {
    const result = localDateTimeValueToIsoUtc("2026-08-08T10:30");
    expect(result).toMatch(/^2026-08-08T/);
    expect(result?.endsWith("Z")).toBe(true);
  });

  it("rejects invalid datetime-local values", () => {
    expect(localDateTimeValueToIsoUtc("2026-02-30T10:30")).toBeNull();
    expect(localDateTimeValueToIsoUtc("2026-08-08")).toBeNull();
  });

  it("rejects malformed action results with extra keys", () => {
    const parsed = validateTaskActionResult({
      ok: false,
      message: "Nope",
      refreshRecommended: false,
      extra: "x",
    });

    expect(parsed).toEqual({
      ok: false,
      message: "The task action result could not be verified.",
      refreshRecommended: false,
    });
  });
});
