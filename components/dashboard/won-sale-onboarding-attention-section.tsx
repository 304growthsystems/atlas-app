import Link from "next/link";

import type { WonSaleOnboardingPortfolio } from "@/lib/won-sale-onboarding-portfolio";

export function WonSaleOnboardingAttentionSection({
  portfolio,
  available,
  operationalDetails,
}: {
  portfolio: WonSaleOnboardingPortfolio;
  available: boolean;
  operationalDetails: boolean;
}) {
  return <section className="mt-5 rounded-2xl border border-amber-200 bg-white p-5 shadow-sm">
    <div className="flex items-center justify-between gap-3"><div><h2 className="text-xl font-bold">Won-Sale Onboarding</h2><p className="mt-1 text-sm text-slate-600">Decision and Service activation attention after a won sale.</p></div><span className="rounded-full bg-amber-50 px-3 py-1 text-sm font-bold text-amber-950">{portfolio.isTruncated ? `${portfolio.items.length}+` : portfolio.items.length}</span></div>
    {!available || !portfolio.resultsComplete ? <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-sm font-semibold text-amber-950">Won-Sale onboarding attention is unavailable or incomplete. Do not rely on this section as a complete health signal.</p> : null}
    {portfolio.items.length === 0 ? <p className="mt-4 text-sm text-slate-600">{available && portfolio.resultsComplete ? "No won sales require an onboarding decision or Service handoff. No-onboarding and completed outcomes are terminal." : "No onboarding rows were returned, but completeness is not confirmed."}</p> : <ul className="mt-4 grid gap-3 lg:grid-cols-2">{portfolio.items.map((item) => {
      const blocked = item.state !== "decision_required" && !operationalDetails;
      const label = item.state === "decision_required" ? "Decision required"
        : blocked ? "Service Delivery review required"
          : item.state === "partially_handed_off" ? "Partially handed off" : "Sold Services confirmed";
      return <li key={item.opportunityKey} className="rounded-xl border border-slate-200 p-4">
        <span className="rounded-full bg-amber-50 px-2 py-1 text-xs font-bold text-amber-900">{label}</span>
        <h3 className="mt-3 text-lg font-black text-slate-950">{item.opportunityTitle}</h3>
        <p className="mt-1 text-sm font-semibold text-slate-700">{item.clientName}</p>
        <p className="mt-3 text-sm text-slate-700">{item.state === "decision_required" ? "Decide whether managed Service onboarding is required." : blocked ? "An authorized Service Delivery operator must review the remaining onboarding work." : item.state === "partially_handed_off" ? "Complete the remaining sold Service handoffs." : "Begin the confirmed sold Service handoffs."}</p>
        {operationalDetails && item.operationalDetailsAvailable
          && item.state !== "decision_required" && item.handoffCount !== null
          ? <p className="mt-2 text-xs text-slate-600">{item.handoffCount} of {item.soldServiceCount} sold Services handed off</p> : null}
        <Link href={`/sales-opportunities/${item.opportunityKey}`} className="mt-4 inline-flex rounded-lg bg-slate-950 px-4 py-2 text-sm font-bold text-white">Open Opportunity</Link>
      </li>;
    })}</ul>}
  </section>;
}
