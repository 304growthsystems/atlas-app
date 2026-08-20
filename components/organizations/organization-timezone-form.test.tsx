import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ useActionState: vi.fn() }));

vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});
vi.mock("@/app/(workspace)/organizations/settings/actions", () => ({
  updateOrganizationTimezone: vi.fn(),
}));

import { OrganizationTimezoneForm } from "./organization-timezone-form";

describe("OrganizationTimezoneForm", () => {
  beforeEach(() => vi.clearAllMocks());

  it("renders the selected Organization value without exposing Organization authority fields", () => {
    mocks.useActionState.mockReturnValue([{}, vi.fn(), false]);
    const html = renderToStaticMarkup(
      <OrganizationTimezoneForm contextKey={`ccn1_${"a".repeat(64)}`} currentTimezone="Invalid/Primary" timezoneConfirmed={false} />,
    );

    expect(html).toContain('name="expectedTimezone" value="Invalid/Primary"');
    expect(html).toContain(`name="contextKey" value="ccn1_${"a".repeat(64)}"`);
    expect(html).toContain('name="expectedConfirmed" value="false"');
    expect(html).toContain('name="timezone"');
    expect(html).toContain("Confirmation required");
    expect(html).toContain("Confirm timezone");
    expect(html).not.toContain('name="organizationId"');
    expect(html).not.toContain('name="role"');
  });

  it("locks the form while pending and after authoritative success", () => {
    mocks.useActionState.mockReturnValueOnce([{}, vi.fn(), true]);
    const pending = renderToStaticMarkup(
      <OrganizationTimezoneForm contextKey={`ccn1_${"a".repeat(64)}`} currentTimezone="UTC" timezoneConfirmed />,
    );
    expect(pending).toContain("Saving...");
    expect(pending.match(/disabled=""/g)?.length).toBeGreaterThanOrEqual(2);

    mocks.useActionState.mockReturnValueOnce([
      { success: true, message: "Timezone updated." },
      vi.fn(),
      false,
    ]);
    const terminal = renderToStaticMarkup(
      <OrganizationTimezoneForm contextKey={`ccn1_${"a".repeat(64)}`} currentTimezone="UTC" timezoneConfirmed />,
    );
    expect(terminal).toContain("Timezone saved");
    expect(terminal).toContain("Timezone updated.");
    expect(terminal.match(/disabled=""/g)?.length).toBeGreaterThanOrEqual(2);
  });

  it("renders field errors without reflecting hidden backend context", () => {
    mocks.useActionState.mockReturnValue([
      {
        values: { timezone: "Not/A_Timezone" },
        errors: { timezone: ["Choose a timezone recognized by the database."] },
        message: "Review the timezone and try again.",
      },
      vi.fn(),
      false,
    ]);
    const html = renderToStaticMarkup(
      <OrganizationTimezoneForm contextKey={`ccn1_${"a".repeat(64)}`} currentTimezone="Invalid/Primary" timezoneConfirmed={false} />,
    );
    expect(html).toContain("Choose a timezone recognized by the database.");
    expect(html).toContain("Review the timezone and try again.");
    expect(html).not.toContain("SQLSTATE");
  });
});
