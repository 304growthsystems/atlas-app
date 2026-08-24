import { enterManagedLeadPortfolioItem } from "@/app/managed-lead-portfolio-actions";
import { ActionForm } from "@/components/forms/action-form";
import type {
  ManagedLeadPortfolio,
  ManagedLeadPortfolioItem,
} from "@/lib/managed-lead-portfolio";

function urgencyLabel(item: ManagedLeadPortfolioItem): string {
  if (item.urgency === "overdue") return "Overdue";
  if (item.urgency === "due_today") return "Due today";
  return "Next 7 days";
}

function attentionLabel(item: ManagedLeadPortfolioItem): string {
  const labels: Record<ManagedLeadPortfolioItem["attention"], string> = {
    new_lead: "New lead",
    first_contact_overdue: "First contact overdue",
    follow_up_upcoming: "Follow-up upcoming",
    follow_up_overdue: "Follow-up overdue",
    qualified_sales_action_required: "Qualified - sales action required",
  };
  return labels[item.attention];
}

export function ManagedLeadPortfolioSection({
  portfolio,
  items,
  filtered,
}: {
  portfolio: ManagedLeadPortfolio;
  items: ManagedLeadPortfolioItem[];
  filtered: boolean;
}) {
  if (!portfolio.isApplicable) {
    return (
      <section className="rounded-2xl border border-dashed border-slate-300 bg-slate-50 p-5">
        <h2 className="text-lg font-black text-slate-800">Managed Lead Attention</h2>
        <p className="mt-1 text-sm text-slate-600">
          Not applicable without a current delegated Sales assignment.
        </p>
      </section>
    );
  }

  return (
    <section className="rounded-2xl border border-amber-200 bg-white p-5 shadow-sm">
      <div className="flex items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-black text-slate-950">Managed Lead Attention</h2>
          <p className="mt-1 text-sm text-slate-600">Due and upcoming follow-up across current Sales assignments.</p>
        </div>
        <span className="rounded-full bg-amber-50 px-3 py-1 text-sm font-bold text-amber-950">{items.length}</span>
      </div>
      {!portfolio.resultsComplete ? (
        <p className="mt-4 rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm font-semibold text-amber-950">
          Lead attention is incomplete. Review managed Client workspaces before relying on an empty result.
        </p>
      ) : null}
      {items.length === 0 ? (
        <p className="mt-4 text-sm text-slate-600">
          {filtered
            ? "No managed leads match the current filters."
            : portfolio.resultsComplete
              ? "No managed leads need attention in the next seven days."
              : "No lead rows were returned, but completeness is not confirmed."}
        </p>
      ) : (
        <ul className="mt-4 grid gap-3 lg:grid-cols-2">
          {items.map((item) => (
            <li key={item.itemKey} className="rounded-2xl border border-slate-200 p-4">
              <div className="flex flex-wrap gap-2">
                <span className={`rounded-full px-2.5 py-1 text-xs font-bold ${
                  item.urgency === "overdue"
                    ? "bg-rose-100 text-rose-800"
                    : "bg-amber-50 text-amber-950"
                }`}>{urgencyLabel(item)}</span>
                <span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs font-bold text-slate-700">
                  {attentionLabel(item)}
                </span>
              </div>
              <p className="mt-3 text-xs font-bold uppercase tracking-[0.14em] text-slate-500">
                {item.managedClientName}
              </p>
              <h3 className="mt-1 break-words text-lg font-black text-slate-950 [overflow-wrap:anywhere]">
                {item.businessName}
              </h3>
              <dl className="mt-3 grid gap-1 text-xs text-slate-600">
                <div><dt className="inline font-bold">Assigned 304 operator: </dt><dd className="inline">{item.assignedOperatorName}</dd></div>
                <div><dt className="inline font-bold">Source: </dt><dd className="inline">{item.sourceLabel}</dd></div>
                <div><dt className="inline font-bold">Client-local follow-up: </dt><dd className="inline">{item.nextFollowUpOn}</dd></div>
              </dl>
              <ActionForm action={enterManagedLeadPortfolioItem} submitLabel="Open managed lead" className="mt-4">
                <input type="hidden" name="itemKey" value={item.itemKey} />
              </ActionForm>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
