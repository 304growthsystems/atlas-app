import type { Metadata } from "next";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { OrganizationTimezoneForm } from "@/components/organizations/organization-timezone-form";
import { getCurrentContext } from "@/lib/auth";
import { loadCurrentManagedServiceContext } from "@/lib/managed-service";
import { ApplicationQueryError, requireQueryData } from "@/lib/query";
import { canManageOrganizationSettings } from "@/lib/security";
import { hasExactOwnDataKeys } from "@/lib/validation";

export const metadata: Metadata = { title: "Organization Settings" };

export default async function OrganizationSettingsPage() {
  const { supabase, organizationId, membership } = await getCurrentContext();
  if (!canManageOrganizationSettings(membership.role)) notFound();
  if (await loadCurrentManagedServiceContext(supabase)) notFound();

  const rows: unknown = requireQueryData<unknown>(
    "selected Organization timezone settings",
    await supabase.rpc("get_selected_organization_timezone_configuration", {
      p_org_id: organizationId,
    }),
  );
  if (!Array.isArray(rows) || rows.length !== 1
    || !hasExactOwnDataKeys(
      rows[0],
      ["timezone", "timezone_confirmed", "context_key"] as const,
    )) {
    throw new ApplicationQueryError("selected Organization timezone settings");
  }
  const row = rows[0];
  if (typeof row.context_key !== "string"
    || !/^ccn1_[0-9a-f]{64}$/.test(row.context_key)
    || typeof row.timezone !== "string"
    || row.timezone.length < 1
    || row.timezone.length > 100
    || typeof row.timezone_confirmed !== "boolean") {
    throw new ApplicationQueryError("selected Organization timezone settings");
  }
  const currentTimezone = row.timezone;

  return (
    <>
      <ApplicationHeader title="Organization Settings" />
      <PageContainer>
        <section
          id="timezone"
          aria-labelledby="timezone-heading"
          className="max-w-3xl rounded-2xl border border-slate-200 bg-white p-6 shadow-sm"
        >
          <p className="text-xs font-bold uppercase tracking-[0.14em] text-red-700">Selected Organization</p>
          <h2 id="timezone-heading" className="mt-2 text-xl font-bold text-slate-900">Timezone</h2>
          <p className="mt-2 text-sm leading-6 text-slate-600">
            Command Center urgency and local calendar dates use this timezone. Correct invalid configuration before date-relative attention can resume.
          </p>
          <OrganizationTimezoneForm
            contextKey={row.context_key}
            currentTimezone={currentTimezone}
            timezoneConfirmed={row.timezone_confirmed}
          />
        </section>
      </PageContainer>
    </>
  );
}
