import { describe, expect, it } from "vitest";

import {
  MALFORMED_FINANCIAL_ACTION_RESULT_MESSAGE,
  validateFinancialMutationActionResult,
} from "./financial-action-result";

describe("validateFinancialMutationActionResult", () => {
  it("accepts a valid first success result", () => {
    expect(validateFinancialMutationActionResult({
      ok: true,
      message: "Payment receipt recorded.",
      replayed: false,
      refreshRecommended: true,
    })).toEqual({
      ok: true,
      message: "Payment receipt recorded.",
      replayed: false,
      refreshRecommended: true,
    });
  });

  it("accepts a valid replay success result", () => {
    expect(validateFinancialMutationActionResult({
      ok: true,
      message: "This payment receipt was already recorded.",
      replayed: true,
      refreshRecommended: true,
    })).toEqual({
      ok: true,
      message: "This payment receipt was already recorded.",
      replayed: true,
      refreshRecommended: true,
    });
  });

  it("accepts a valid safe failure result with field and form errors", () => {
    expect(validateFinancialMutationActionResult({
      ok: false,
      message: "Review the financial transaction details.",
      refreshRecommended: false,
      fieldErrors: { grossAmount: ["Enter a gross amount."] },
      formErrors: ["Review the highlighted fields."],
    })).toEqual({
      ok: false,
      message: "Review the financial transaction details.",
      refreshRecommended: false,
      fieldErrors: { grossAmount: ["Enter a gross amount."] },
      formErrors: ["Review the highlighted fields."] ,
    });
  });

  it.each([
    ["null", null],
    ["primitive", "bad result"],
    ["array", []],
    ["missing key", { ok: true, message: "x", replayed: false }],
    ["extra key", { ok: true, message: "x", replayed: false, refreshRecommended: true, extra: true }],
    ["accessor", Object.defineProperty({}, "ok", { enumerable: true, get: () => true })],
    ["inherited enumerable field", Object.assign(Object.create({ sqlstate: "23505" }), {
      ok: true,
      message: "x",
      replayed: false,
      refreshRecommended: true,
    })],
    ["symbol-keyed field", (() => {
      const symbol = Symbol("secret");
      return { ok: true, message: "x", replayed: false, refreshRecommended: true, [symbol]: "secret" };
    })()],
    ["invalid boolean", { ok: true, message: "x", replayed: "no", refreshRecommended: true }],
    ["invalid message", { ok: true, message: "", replayed: false, refreshRecommended: true }],
    ["raw SQLSTATE field", { ok: false, message: "x", refreshRecommended: false, sqlstate: "23505" }],
    ["raw database token field", { ok: false, message: "x", refreshRecommended: false, token: "PAYMENT_RECEIPT_NOT_FOUND" }],
    ["evidence id field", { ok: false, message: "x", refreshRecommended: false, evidenceId: "00000000-0000-4000-8000-000000000001" }],
  ])("rejects %s", (_label, value) => {
    expect(validateFinancialMutationActionResult(value)).toEqual({
      ok: false,
      message: MALFORMED_FINANCIAL_ACTION_RESULT_MESSAGE,
      refreshRecommended: false,
    });
  });
});
