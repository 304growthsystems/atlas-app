import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { MetricCard } from "@/components/dashboard/metric-card";
import { getCurrentContext } from "@/lib/auth";
import { loadAdvertisingReportMetrics } from "@/lib/legacy-advertising-read-models";
import { formatCurrency } from "@/lib/money";
import { requireQueryData } from "@/lib/query";
import { canViewCampaignFinancials } from "@/lib/security";

export default async function ReportsPage() {
  const { supabase, organizationId, membership } = await getCurrentContext();
  const financial = canViewCampaignFinancials(membership.role);
  const campaignQuery = financial
    ? supabase.from("campaigns").select("status,configured_slot_count,standard_slot_price_cents,estimated_printing_cost_cents,estimated_postage_cost_cents").eq("organization_id", organizationId)
    : supabase.from("campaigns").select("status,configured_slot_count,standard_slot_price_cents").eq("organization_id", organizationId);
  const [advertising, c, s] = await Promise.all([
    loadAdvertisingReportMetrics(),
    campaignQuery,
    supabase.from("campaign_slots").select("status").eq("organization_id", organizationId),
  ]);
  const campaigns = requireQueryData("report campaigns", c), slots = requireQueryData("report slots", s);
  const available = slots.filter((x) => x.status === "available").length, reserved = slots.filter((x) => ["held", "reserved", "sold"].includes(x.status)).length;
  const estimatedRevenue = campaigns.reduce((n, x) => n + x.configured_slot_count * x.standard_slot_price_cents, 0);
  const base: Array<[string, string | number]> = [["Total advertisers", advertising.totalAdvertisers], ["Active advertisers", advertising.activeAdvertisers], ["Active campaigns", campaigns.filter((x) => !["completed", "canceled"].includes(x.status)).length], ["Campaigns selling", campaigns.filter((x) => x.status === "selling").length], ["Total slots", slots.length], ["Available slots", available], ["Reserved slots", reserved], ["Occupancy", slots.length ? `${Math.round(reserved * 100 / slots.length)}%` : "0%"], ["Reserved revenue", advertising.reservedRevenueCents === null ? "Not available" : formatCurrency(advertising.reservedRevenueCents)], ["Estimated revenue", formatCurrency(estimatedRevenue)]];
  if (financial) { const costs = campaigns.reduce((n, x) => n + ("estimated_printing_cost_cents" in x ? Number(x.estimated_printing_cost_cents) : 0) + ("estimated_postage_cost_cents" in x ? Number(x.estimated_postage_cost_cents) : 0), 0); base.push(["Estimated gross margin", formatCurrency(estimatedRevenue - costs)]); }
  const metrics = base.map(([label, value], i) => ({ id: String(i), label, value: String(value), detail: "Current organization only" }));
  const stages = Object.entries(advertising.opportunityStages);
  return <><ApplicationHeader title="Reports"/><PageContainer><div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">{metrics.map((x) => <MetricCard key={x.id} metric={x}/>)}</div><section className="rounded-2xl border bg-white p-5"><h2 className="text-xl font-bold">Opportunities by status</h2>{stages.length ? <ul className="mt-3 grid gap-2 sm:grid-cols-2">{stages.map(([stage, count]) => <li key={stage} className="flex justify-between rounded bg-slate-50 p-3 capitalize"><span>{stage.replaceAll("_", " ")}</span><strong>{count}</strong></li>)}</ul> : <p className="mt-2 text-sm text-slate-500">No opportunities yet.</p>}</section></PageContainer></>;
}
