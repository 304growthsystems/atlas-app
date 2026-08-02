import { describe, expect, it } from "vitest";

import { parsePositiveFinancialAmountToCents } from "./financial-money";

describe("parsePositiveFinancialAmountToCents", () => {
  it.each([
    ["1", "100"],
    ["1.0", "100"],
    ["1.00", "100"],
    ["0.01", "1"],
    ["100.5", "10050"],
    ["  42.09\r\n", "4209"],
    ["0001.05", "105"],
    ["92233720368547758.07", "9223372036854775807"],
  ])("converts %j to canonical cents %s", (value, expected) => {
    expect(parsePositiveFinancialAmountToCents(value)).toBe(expected);
  });

  it.each([
    null,
    undefined,
    1,
    0.01,
    {},
    [],
    true,
  ])("rejects non-string input %s", (value) => {
    expect(() => parsePositiveFinancialAmountToCents(value)).toThrow();
  });

  it.each([
    "",
    "   ",
    ".",
    "0",
    "0.0",
    "0.00",
    "000.00",
    "-1",
    "-0.01",
    "+1",
    "+0.01",
    "1,000",
    "$1",
    "USD 1",
    "1e2",
    "1E2",
    "1 0",
    "1 .00",
    "1. 00",
    "1\t.00",
    ".01",
    "1.",
    "1.001",
    "0.010",
    "NaN",
    "Infinity",
  ])("rejects invalid financial text %j", (value) => {
    expect(() => parsePositiveFinancialAmountToCents(value)).toThrow();
  });

  it.each([
    "92233720368547758.08",
    "92233720368547759",
    "999999999999999999999999999999999999999999999999999999999999",
  ])("rejects values above the PostgreSQL bigint maximum %j", (value) => {
    expect(() => parsePositiveFinancialAmountToCents(value)).toThrow(
      "Dollar amount exceeds the PostgreSQL bigint range.",
    );
  });
});
