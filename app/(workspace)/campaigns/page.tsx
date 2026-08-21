import Link from "next/link";
import { redirect } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { requireDirectMailAccess } from "@/components/application-shell/direct-mail-boundary";
import { PageContainer } from "@/components/application-shell/page-container";
import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData, requireQueryData } from "@/lib/query";
import { loadRenewalPipeline } from "@/lib/renewal-pipeline";
import { canManageFirstSlice } from "@/lib/security";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

type CampaignsPageProps = {
  searchParams?: Promise<{
    destination?: string | string[];
    renewal?: string | string[];
  }>;
};

export default async function Campaigns({ searchParams }: CampaignsPageProps) {
  await requireDirectMailAccess();
  const query = searchParams ? await searchParams : {};
  const requestedOpportunityKey = typeof query.renewal === "string"
    && /^cc1_[0-9a-f]{64}$/u.test(query.renewal)
    ? query.renewal
    : null;
  const requestedDestinationKey = typeof query.destination === "string"
    && /^ccn1_[0-9a-f]{64}$/u.test(query.destination)
    ? query.destination
    : null;
  const { supabase, organizationId, membership } = await getCurrentContext();
  if (requestedDestinationKey) {
    const destinations = requireQueryArrayData(
      "renewal Campaign navigation",
      await supabase.rpc("resolve_renewal_campaign_navigation", {
        p_org_id: organizationId,
        p_campaign_key: requestedDestinationKey,
      }),
      1,
    );
    if (destinations.length === 1
      && hasExactOwnDataKeys(destinations[0], ["campaign_id"])
      && isCanonicalUuid(destinations[0].campaign_id)) {
      redirect(`/campaigns/${destinations[0].campaign_id}`);
    }
    if (destinations.length !== 0) {
      throw new ApplicationQueryError("renewal Campaign navigation");
    }
  }
  const [campaignResponse, pipeline] = await Promise.all([
    supabase.from("campaigns")
      .select("id,name,territory,status,publication_date")
      .eq("organization_id", organizationId)
      .order("publication_date"),
    requestedOpportunityKey ? loadRenewalPipeline() : Promise.resolve(null),
  ]);
  const rows = requireQueryData("campaign list", campaignResponse);
  const focusedOpportunityKey = pipeline?.activeOpportunities.some(
    (opportunity) => opportunity.opportunityKey === requestedOpportunityKey
      && opportunity.stage !== "reserved",
  ) ? requestedOpportunityKey : null;

  return (
    <>
      <ApplicationHeader
        title="Campaigns"
        actions={canManageFirstSlice(membership.role)
          ? [{ label: "New campaign", variant: "primary", href: "/campaigns/new" }]
          : []}
      />
      <PageContainer>
        {focusedOpportunityKey ? (
          <section className="rounded-xl border border-emerald-200 bg-emerald-50 p-4 text-emerald-950">
            <h2 className="font-bold">Choose a selling Campaign</h2>
            <p className="mt-1 text-sm">
              Select the Campaign that should receive this Opportunity. Historical Campaigns remain unchanged.
            </p>
          </section>
        ) : null}
        {rows.length ? (
          <div className="grid gap-3">
            {rows.map((campaign) => {
              const renewalQuery = focusedOpportunityKey && campaign.status === "selling"
                ? `?renewal=${focusedOpportunityKey}`
                : "";
              return focusedOpportunityKey && campaign.status !== "selling" ? (
                <article
                  key={campaign.id}
                  className="rounded-xl border bg-slate-50 p-5 text-slate-600"
                >
                  <h2 className="font-bold text-slate-800">{campaign.name}</h2>
                  <p className="text-sm">
                    {campaign.territory} | {campaign.status.replaceAll("_", " ")} | {campaign.publication_date}
                  </p>
                  <p className="mt-2 text-xs font-semibold">Historical Campaign - not a renewal destination</p>
                </article>
              ) : (
                <Link
                  key={campaign.id}
                  href={`/campaigns/${campaign.id}${renewalQuery}`}
                  className="rounded-xl border bg-white p-5 hover:border-red-400"
                >
                  <h2 className="font-bold">{campaign.name}</h2>
                  <p className="text-sm text-slate-500">
                    {campaign.territory} | {campaign.status.replaceAll("_", " ")} | {campaign.publication_date}
                  </p>
                </Link>
              );
            })}
          </div>
        ) : (
          <div className="rounded-xl border bg-white p-8 text-center">No campaigns yet.</div>
        )}
      </PageContainer>
    </>
  );
}
