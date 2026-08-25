import Link from "next/link";

import type { GeneralSalesOpportunitySnapshot } from "@/lib/general-sales-opportunities";

function label(value: string): string {
  return value.replaceAll("_", " ").replace(/\b\w/gu, (letter) => letter.toUpperCase());
}

export function SalesOpportunityAttentionSection({
  snapshot,
  available,
}: {
  snapshot: GeneralSalesOpportunitySnapshot;
  available: boolean;
}) {
  return <section className="mt-5 rounded-2xl border border-emerald-200 bg-white p-5 shadow-sm">
    <div className="flex items-center justify-between gap-3"><div><h2 className="text-xl font-bold">Sales Opportunity Attention</h2><p className="mt-1 text-sm text-slate-600">Current owner, next action, and deadline from the authoritative Sales record.</p></div><span className="rounded-full bg-emerald-50 px-3 py-1 text-sm font-bold text-emerald-950">{snapshot.isTruncated ? `${snapshot.opportunities.length}+` : snapshot.opportunities.length}</span></div>
    {!available || !snapshot.evaluationComplete || snapshot.isTruncated ? <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-sm font-semibold text-amber-950">Opportunity attention is incomplete. Open General Opportunities before relying on an empty result.</p> : null}
    {snapshot.opportunities.length === 0 ? <p className="mt-4 text-sm text-slate-600">{available && snapshot.evaluationComplete && !snapshot.isTruncated ? "No active General Opportunities need attention." : "No Opportunity rows were returned, but completeness is not confirmed."}</p> : <ul className="mt-4 grid gap-3 lg:grid-cols-2">{snapshot.opportunities.map((item) => <li key={item.opportunityKey} className="rounded-xl border border-slate-200 p-4"><div className="flex flex-wrap gap-2"><span className={`rounded-full px-2 py-1 text-xs font-bold ${item.urgency === "overdue" ? "bg-rose-100 text-rose-800" : "bg-emerald-50 text-emerald-900"}`}>{label(item.urgency)}</span><span className="rounded-full bg-slate-100 px-2 py-1 text-xs font-bold text-slate-700">{label(item.stage)}</span></div><h3 className="mt-3 text-lg font-black text-slate-950">{item.title}</h3><p className="mt-1 text-sm font-semibold text-slate-700">{item.partyName}</p><p className="mt-3 text-sm text-slate-700">{item.nextAction ?? "No active action"}</p><p className="mt-2 text-xs text-slate-600">Owner: {item.ownerName}</p><Link href={`/sales-opportunities/${item.opportunityKey}`} className="mt-4 inline-flex rounded-lg bg-slate-950 px-4 py-2 text-sm font-bold text-white">Open Opportunity</Link></li>)}</ul>}
  </section>;
}
