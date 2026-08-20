import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  revalidatePath: vi.fn(),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));

import { updateOrganizationTimezone } from "./actions";

const organizationId = "00000000-0000-4000-8000-000000000001";
const contextKey = `ccn1_${"a".repeat(64)}`;

function timezoneForm(
  timezone = "America/New_York",
  expectedTimezone = "Invalid/Timezone",
  expectedConfirmed = false,
) {
  const form = new FormData();
  form.set("timezone", timezone);
  form.set("expectedTimezone", expectedTimezone);
  form.set("expectedConfirmed", String(expectedConfirmed));
  form.set("contextKey", contextKey);
  form.set("organizationId", "00000000-0000-4000-8000-000000000999");
  form.set("role", "owner");
  return form;
}

describe("updateOrganizationTimezone", () => {
  beforeEach(() => vi.clearAllMocks());

  it("uses only trusted Organization and role context for a successful correction", async () => {
    const rpc = vi.fn().mockResolvedValue({
      data: [{ timezone: "America/New_York", changed: true, replayed: false }],
      error: null,
    });
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId,
      membership: { role: "owner" },
    });

    await expect(updateOrganizationTimezone({}, timezoneForm())).resolves.toEqual({
      success: true,
      message: "Timezone confirmed. Command Center dates now use this timezone.",
    });
    expect(rpc).toHaveBeenCalledWith("update_selected_organization_timezone", {
      p_org_id: organizationId,
      p_context_key: contextKey,
      p_expected_timezone: "Invalid/Timezone",
      p_expected_confirmed: false,
      p_timezone: "America/New_York",
    });
    expect(mocks.revalidatePath.mock.calls).toEqual([
      ["/dashboard"],
      ["/organizations/settings"],
    ]);
  });

  it("preserves idempotent replay and stale-write behavior", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({
        data: [{ timezone: "UTC", changed: false, replayed: true }],
        error: null,
      })
      .mockResolvedValueOnce({
        data: null,
        error: { code: "40001", message: "ORGANIZATION_TIMEZONE_STALE: hidden" },
      });
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId,
      membership: { role: "administrator" },
    });

    await expect(updateOrganizationTimezone({}, timezoneForm("UTC", "Invalid/Timezone", true))).resolves.toEqual({
      success: true,
      message: "Timezone already confirmed. Command Center dates use this timezone.",
    });
    const stale = await updateOrganizationTimezone(
      {},
      timezoneForm("America/Chicago", "Invalid/Timezone", true),
    );
    expect(stale).toEqual({
      values: { timezone: "America/Chicago" },
      message: "The timezone changed in another session. Refresh and try again.",
    });
    expect(JSON.stringify(stale)).not.toContain("hidden");
  });

  it("redacts a stale selected-Organization context rejection", async () => {
    const rpc = vi.fn().mockResolvedValue({
      data: null,
      error: { code: "40001", message: "ORGANIZATION_CONTEXT_STALE: hidden org" },
    });
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId,
      membership: { role: "owner" },
    });

    const result = await updateOrganizationTimezone({}, timezoneForm());
    expect(result.message).toBe("The timezone changed in another session. Refresh and try again.");
    expect(JSON.stringify(result)).not.toContain("hidden org");
  });

  it("distinguishes a deliberate update from first confirmation", async () => {
    const rpc = vi.fn().mockResolvedValue({
      data: [{ timezone: "America/Chicago", changed: true, replayed: false }],
      error: null,
    });
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId,
      membership: { role: "owner" },
    });

    await expect(updateOrganizationTimezone(
      {},
      timezoneForm("America/Chicago", "America/New_York", true),
    )).resolves.toEqual({
      success: true,
      message: "Timezone updated. Command Center dates now use this timezone.",
    });
  });

  it("rejects invalid input and unauthorized roles before the RPC", async () => {
    const rpc = vi.fn();
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId,
      membership: { role: "finance" },
    });

    const invalid = await updateOrganizationTimezone({}, timezoneForm("../UTC"));
    expect(invalid.errors?.timezone).toEqual([
      "Invalid value.",
    ]);
    expect(mocks.context).not.toHaveBeenCalled();

    const unauthorized = await updateOrganizationTimezone({}, timezoneForm());
    expect(unauthorized).toEqual({
      message: "You are not authorized to manage Organization settings.",
    });
    expect(rpc).not.toHaveBeenCalled();
  });

  it("redacts raw backend failures and rejects malformed success DTOs", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({
        data: null,
        error: { code: "XX000", message: "secret SQL receipt_id" },
      })
      .mockResolvedValueOnce({
        data: [{ timezone: "America/New_York", changed: true, replayed: true }],
        error: null,
      })
      .mockResolvedValueOnce({
        data: [{
          timezone: "America/New_York",
          changed: true,
          replayed: false,
          organization_id: "hidden",
        }],
        error: null,
      });
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId,
      membership: { role: "owner" },
    });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const failed = await updateOrganizationTimezone({}, timezoneForm());
    expect(failed.message).toBe("The timezone could not be updated. Please try again.");
    expect(JSON.stringify(failed)).not.toContain("receipt_id");
    expect(consoleError).toHaveBeenCalledWith(
      "Organization timezone update failed",
      { code: "XX000" },
    );

    const malformed = await updateOrganizationTimezone({}, timezoneForm());
    expect(malformed.message).toBe("The timezone could not be verified. Please refresh and try again.");
    const overProjected = await updateOrganizationTimezone({}, timezoneForm());
    expect(overProjected.message).toBe("The timezone could not be verified. Please refresh and try again.");
    expect(JSON.stringify(overProjected)).not.toContain("organization_id");
    consoleError.mockRestore();
  });
});
