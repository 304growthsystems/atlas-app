import { enterManagedSalesOpportunityPortfolioItem } from "@/app/managed-sales-opportunity-portfolio-actions";
import { ActionForm } from "@/components/forms/action-form";
import type {
  ManagedSalesOpportunityPortfolio,
  ManagedSalesOpportunityPortfolioItem,
} from "@/lib/managed-sales-opportunity-portfolio";

function label(value: string): string {
  return value.replaceAll("_", " ").replace(/\b\w/gu, (letter) => letter.toUpperCase());
}

function dueLabel(item: ManagedSalesOpportunityPortfolioItem): string {
  if (item.urgency === "overdue") return "Overdue";
  if (item.urgency === "due_today") return "Due today";
  return "Upcoming";
}

export function ManagedSalesOpportunityPortfolioSection({
  portfolio,
  items,
  filtered,
}: {
  portfolio: ManagedSalesOpportunityPortfolio;
  items: ManagedSalesOpportunityPortfolioItem[];
  filtered: boolean;
}) {
  if (!portfolio.isApplicable) {
    return <section className="rounded-2xl border border-dashed border-slate-300 bg-slate-50 p-5">
      <h2 className="text-lg font-black text-slate-800">Managed Opportunity Attention</h2>
      <p className="mt-1 text-sm text-slate-600">Not applicable without a current delegated Sales assignment.</p>
    </section>;
  }

  return <section className="rounded-2xl border border-emerald-200 bg-white p-5 shadow-sm">
    <div className="flex items-center justify-between gap-3">
      <div><h2 className="text-xl font-black text-slate-950">Managed Opportunity Attention</h2><p className="mt-1 text-sm text-slate-600">Authoritative next actions across current managed Sales assignments.</p></div>
      <span className="rounded-full bg-emerald-50 px-3 py-1 text-sm font-bold text-emerald-950">{items.length}</span>
    </div>
    {!portfolio.resultsComplete ? <p className="mt-4 rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm font-semibold text-amber-950">Opportunity attention is incomplete. Review managed Client workspaces before relying on an empty result.</p> : null}
    {items.length === 0 ? <p className="mt-4 text-sm text-slate-600">{filtered ? "No managed Opportunities match the current filters." : portfolio.resultsComplete ? "No managed Opportunities need active attention." : "No Opportunity rows were returned, but completeness is not confirmed."}</p> : <ul className="mt-4 grid gap-3 lg:grid-cols-2">{items.map((item) => <li key={item.itemKey} className="rounded-2xl border border-slate-200 p-4">
      <div className="flex flex-wrap gap-2"><span className={`rounded-full px-2.5 py-1 text-xs font-bold ${item.urgency === "overdue" ? "bg-rose-100 text-rose-800" : "bg-emerald-50 text-emerald-900"}`}>{dueLabel(item)}</span><span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs font-bold text-slate-700">{label(item.stage)}</span></div>
      <p className="mt-3 text-xs font-bold uppercase tracking-[0.14em] text-slate-500">{item.managedClientName}</p>
      <h3 className="mt-1 break-words text-lg font-black text-slate-950 [overflow-wrap:anywhere]">{item.title}</h3>
      <p className="mt-1 text-sm font-semibold text-slate-700">{item.partyName}</p>
      <p className="mt-3 text-sm text-slate-700">{item.nextAction}</p>
      <dl className="mt-3 grid gap-1 text-xs text-slate-600"><div><dt className="inline font-bold">Owner: </dt><dd className="inline">{item.ownerName}</dd></div><div><dt className="inline font-bold">Due: </dt><dd className="inline">{new Intl.DateTimeFormat("en-US", { dateStyle: "medium", timeStyle: "short", timeZone: "UTC" }).format(new Date(item.nextActionDueAt))}</dd></div><div><dt className="inline font-bold">Primary Service: </dt><dd className="inline">{item.primaryServiceName ?? "Not selected"}</dd></div>{item.correlation === "converted_lead" ? <div><dt className="inline font-bold">Lineage: </dt><dd className="inline">Converted Lead</dd></div> : null}</dl>
      <ActionForm action={enterManagedSalesOpportunityPortfolioItem} submitLabel="Open Opportunity" className="mt-4"><input type="hidden" name="itemKey" value={item.itemKey} /></ActionForm>
    </li>)}</ul>}
  </section>;
}
