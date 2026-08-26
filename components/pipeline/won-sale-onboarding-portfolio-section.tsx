import { enterProviderWonSaleOnboardingPortfolioItem } from "@/app/won-sale-onboarding-portfolio-actions";
import { ActionForm } from "@/components/forms/action-form";
import type {
  ProviderWonSaleOnboardingPortfolio,
  ProviderWonSaleOnboardingPortfolioItem,
} from "@/lib/won-sale-onboarding-portfolio";

function stateLabel(item: ProviderWonSaleOnboardingPortfolioItem): string {
  if (item.state === "decision_required") return "Onboarding decision required";
  if (!item.operationalDetailsAvailable) return "Onboarding blocked";
  if (item.state === "partially_handed_off") return "Partially handed off";
  return "Sold Services confirmed";
}

function nextStep(item: ProviderWonSaleOnboardingPortfolioItem): string {
  if (item.state === "decision_required") {
    return "Record whether this won sale requires managed Service onboarding.";
  }
  if (!item.operationalDetailsAvailable) {
    return "An authorized Service Delivery operator must review the remaining onboarding work.";
  }
  return item.state === "partially_handed_off"
    ? "Complete the remaining sold Service handoffs."
    : "Start the confirmed sold Service handoffs.";
}

export function WonSaleOnboardingPortfolioSection({
  portfolio,
  items,
  filtered,
}: {
  portfolio: ProviderWonSaleOnboardingPortfolio;
  items: ProviderWonSaleOnboardingPortfolioItem[];
  filtered: boolean;
}) {
  if (!portfolio.isApplicable) {
    return <section className="rounded-2xl border border-dashed border-slate-300 bg-slate-50 p-5">
      <h2 className="text-lg font-black text-slate-800">Won-Sale Onboarding Attention</h2>
      <p className="mt-1 text-sm text-slate-600">Not applicable without a current delegated Sales assignment.</p>
    </section>;
  }
  return <section className="rounded-2xl border border-amber-200 bg-white p-5 shadow-sm">
    <div className="flex items-center justify-between gap-3">
      <div><h2 className="text-xl font-black">Won-Sale Onboarding Attention</h2><p className="mt-1 text-sm text-slate-600">One authoritative next step per won Opportunity.</p></div>
      <span className="rounded-full bg-amber-50 px-3 py-1 text-sm font-bold text-amber-950">{portfolio.isTruncated ? `${items.length}+` : items.length}</span>
    </div>
    {!portfolio.resultsComplete ? <p className="mt-4 rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm font-semibold text-amber-950">Won-Sale onboarding attention is incomplete. Open the relevant Client workspaces before relying on an empty result.</p> : null}
    {items.length === 0 ? <p className="mt-4 text-sm text-slate-600">{filtered ? "No won-sale onboarding items match the current filters." : portfolio.resultsComplete ? "No won sales require an onboarding decision or Service handoff. No-onboarding and completed outcomes are terminal and do not remain in this attention queue." : "No onboarding rows were returned, but completeness is not confirmed."}</p> : <ul className="mt-4 grid gap-3 lg:grid-cols-2">{items.map((item) => <li key={item.itemKey} className="rounded-2xl border border-slate-200 p-4">
      <span className="rounded-full bg-amber-50 px-2.5 py-1 text-xs font-bold text-amber-950">{stateLabel(item)}</span>
      <p className="mt-3 text-xs font-bold uppercase tracking-[0.14em] text-slate-500">{item.clientName}</p>
      <h3 className="mt-1 text-lg font-black text-slate-950">{item.opportunityTitle}</h3>
      <p className="mt-3 text-sm text-slate-700">{nextStep(item)}</p>
      {item.operationalDetailsAvailable && item.state !== "decision_required" && item.handoffCount !== null ? <p className="mt-2 text-xs font-semibold text-slate-600">{item.handoffCount} of {item.soldServiceCount} sold Services handed off</p> : null}
      <ActionForm action={enterProviderWonSaleOnboardingPortfolioItem} submitLabel="Open Opportunity" className="mt-4"><input type="hidden" name="itemKey" value={item.itemKey} /></ActionForm>
    </li>)}</ul>}
  </section>;
}
