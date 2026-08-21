import { ApplicationHeader } from "@/components/application-shell/application-header";
import { requireDirectMailAccess } from "@/components/application-shell/direct-mail-boundary";
import { PageContainer } from "@/components/application-shell/page-container";
import { MetricCard } from "@/components/dashboard/metric-card";
import { getCurrentContext } from "@/lib/auth";
import { loadAdvertisingReportMetrics, loadCampaignReportMetrics } from "@/lib/legacy-advertising-read-models";
import { formatCurrency } from "@/lib/money";

export default async function ReportsPage() {
	await requireDirectMailAccess();
  await getCurrentContext();
  const [advertising, campaigns] = await Promise.all([
    loadAdvertisingReportMetrics(),
    loadCampaignReportMetrics(),
  ]);
  const base: Array<[string, string | number]> = [["Total advertisers", advertising.totalAdvertisers], ["Active advertisers", advertising.activeAdvertisers], ["Active campaigns", campaigns.activeCampaigns], ["Campaigns selling", campaigns.sellingCampaigns], ["Total slots", campaigns.totalSlots], ["Available slots", campaigns.availableSlots], ["Reserved slots", campaigns.reservedSlots], ["Occupancy", campaigns.totalSlots ? `${Math.round(campaigns.reservedSlots * 100 / campaigns.totalSlots)}%` : "0%"]];
  if (advertising.reservedRevenueCents !== null) base.push(["Reserved revenue", formatCurrency(advertising.reservedRevenueCents)]);
  if (campaigns.estimatedRevenueCents !== null && campaigns.estimatedCostCents !== null) {
    base.push(["Estimated revenue", formatCurrency(campaigns.estimatedRevenueCents)]);
    base.push(["Estimated gross margin", formatCurrency(campaigns.estimatedRevenueCents - campaigns.estimatedCostCents)]);
  }
  const metrics = base.map(([label, value], i) => ({ id: String(i), label, value: String(value), detail: "Current organization only" }));
  const stages = Object.entries(advertising.opportunityStages);
  return <><ApplicationHeader title="Reports"/><PageContainer><div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">{metrics.map((x) => <MetricCard key={x.id} metric={x}/>)}</div><section className="rounded-2xl border bg-white p-5"><h2 className="text-xl font-bold">Opportunities by status</h2>{stages.length ? <ul className="mt-3 grid gap-2 sm:grid-cols-2">{stages.map(([stage, count]) => <li key={stage} className="flex justify-between rounded bg-slate-50 p-3 capitalize"><span>{stage.replaceAll("_", " ")}</span><strong>{count}</strong></li>)}</ul> : <p className="mt-2 text-sm text-slate-500">No opportunities yet.</p>}</section></PageContainer></>;
}
