import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  loadCurrentManagedServiceContext: vi.fn(),
  notFound: vi.fn(() => {
    throw new Error("NOT_FOUND");
  }),
  timezoneForm: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("@/lib/managed-service", () => ({
  loadCurrentManagedServiceContext: mocks.loadCurrentManagedServiceContext,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));
vi.mock("@/components/organizations/organization-timezone-form", () => ({
  OrganizationTimezoneForm: (props: unknown) => {
    mocks.timezoneForm(props);
    return <div>Timezone correction form</div>;
  },
}));

import { ApplicationQueryError } from "@/lib/query";
import OrganizationSettingsPage from "./page";

function supabaseFor(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  return { supabase: { rpc }, rpc };
}

describe("Organization settings page", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mocks.loadCurrentManagedServiceContext.mockResolvedValue(null);
  });

  it.each(["owner", "administrator"])(
    "loads only the selected Organization timezone for %s",
    async (role) => {
      const query = supabaseFor([{
        timezone: "Invalid/Primary",
        timezone_confirmed: false,
        context_key: `ccn1_${"a".repeat(64)}`,
      }]);
      mocks.context.mockResolvedValue({
        supabase: query.supabase,
        organizationId: "00000000-0000-4000-8000-000000000001",
        membership: { role },
      });

      const html = renderToStaticMarkup(await OrganizationSettingsPage());
      expect(html).toContain("Organization Settings");
      expect(html).toContain("Timezone correction form");
      expect(mocks.timezoneForm).toHaveBeenCalledWith({
        contextKey: `ccn1_${"a".repeat(64)}`,
        currentTimezone: "Invalid/Primary",
        timezoneConfirmed: false,
      });
      expect(query.rpc).toHaveBeenCalledWith(
        "get_selected_organization_timezone_configuration",
        { p_org_id: "00000000-0000-4000-8000-000000000001" },
      );
    },
  );

  it("fails unauthorized direct route access before reading settings", async () => {
    const query = supabaseFor([{
      timezone: "UTC",
      timezone_confirmed: true,
      context_key: `ccn1_${"a".repeat(64)}`,
    }]);
    mocks.context.mockResolvedValue({
      supabase: query.supabase,
      organizationId: "00000000-0000-4000-8000-000000000001",
      membership: { role: "finance" },
    });

    await expect(OrganizationSettingsPage()).rejects.toThrow("NOT_FOUND");
    expect(query.rpc).not.toHaveBeenCalled();
  });

  it("fails managed direct route access before reading settings", async () => {
    const query = supabaseFor([]);
    mocks.context.mockResolvedValue({
      supabase: query.supabase,
      organizationId: "00000000-0000-4000-8000-000000000001",
      membership: { role: "administrator" },
    });
    mocks.loadCurrentManagedServiceContext.mockResolvedValueOnce({
      providerName: "Northstar Managed Services",
      clientName: "Juniper Family Dental",
      effectiveRole: "administrator",
      scopes: ["service_delivery"],
    });

    await expect(OrganizationSettingsPage()).rejects.toThrow("NOT_FOUND");
    expect(query.rpc).not.toHaveBeenCalled();
  });

  it("fails closed on malformed or over-projected settings data", async () => {
    const query = supabaseFor([{
      timezone: "UTC",
      timezone_confirmed: true,
      context_key: `ccn1_${"a".repeat(64)}`,
      organization_id: "hidden",
    }]);
    mocks.context.mockResolvedValue({
      supabase: query.supabase,
      organizationId: "00000000-0000-4000-8000-000000000001",
      membership: { role: "owner" },
    });

    await expect(OrganizationSettingsPage())
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });
});
