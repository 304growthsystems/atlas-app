import Link from "next/link";

import { formatDate, StatusBadge } from "@/components/clients/read-workspace";
import type {
  ClientSalesServiceLineageSnapshot,
  ClientSalesServiceOnboardingStatus,
} from "@/lib/client-sales-service-lineage";

const STATUS_LABELS: Record<ClientSalesServiceOnboardingStatus, string> = {
  decision_required: "Decision required",
  no_onboarding: "No onboarding required",
  service_handoff_required: "Service handoff required",
  playbook_handoff_completed: "Playbook handoff complete",
  existing_service_linked: "Existing Service linked",
};

function humanize(value: string): string {
  return value.replaceAll("_", " ").replace(/^./u, (letter) => letter.toUpperCase());
}

function linkedServiceLabel(
  serviceName: string,
  status: ClientSalesServiceOnboardingStatus,
): string {
  if (status === "playbook_handoff_completed") {
    return `${serviceName} (created by Playbook handoff)`;
  }
  if (status === "existing_service_linked") {
    return `${serviceName} (existing Service preserved)`;
  }
  return "Not linked yet";
}

export function ClientSalesServiceLineage({
  snapshot,
}: { snapshot: ClientSalesServiceLineageSnapshot }) {
  return <section aria-labelledby="sales-service-lineage-heading" className="mt-5 overflow-hidden rounded-2xl border border-cyan-200 bg-white shadow-sm">
    <header className="bg-[linear-gradient(120deg,#083344,#0f172a)] p-5 text-white">
      <p className="text-xs font-black uppercase tracking-[0.16em] text-cyan-200">Sales to delivery</p>
      <h2 id="sales-service-lineage-heading" className="mt-1 text-xl font-black">Won-Sale Service lineage</h2>
      <p className="mt-1 max-w-3xl text-sm text-cyan-50">Trace explicit sold-Service decisions into delivery without treating sales interest as operational work.</p>
    </header>
    {!snapshot.evaluationComplete || snapshot.isTruncated ? <p className="m-5 rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm font-semibold text-amber-950">Lineage evidence is incomplete. Do not rely on this section as the complete won-sale history.</p> : null}
    {snapshot.opportunities.length === 0 ? <p className="m-5 text-sm text-slate-600">{snapshot.evaluationComplete && !snapshot.isTruncated ? "No Won Opportunities with Service onboarding lineage are visible for this Client." : "No lineage rows were returned, but completeness is not confirmed."}</p> : <div className="grid gap-4 p-5">{snapshot.opportunities.map((opportunity) => <article key={opportunity.opportunityKey} className="rounded-2xl border border-slate-200 p-5">
      <div className="flex flex-wrap items-center gap-2"><span className="text-xs font-semibold text-slate-600">Won {formatDate(opportunity.wonAt)}</span>{opportunity.onboardingStatus ? <StatusBadge value={STATUS_LABELS[opportunity.onboardingStatus]} warning={opportunity.onboardingStatus === "decision_required"} /> : null}</div>
      <h3 className="mt-3 text-lg font-black text-slate-950">{opportunity.opportunityTitle}</h3>
      <p className="mt-1 text-sm text-slate-600">Sales owner: {opportunity.ownerName ?? "Not available in this lineage view"}</p>
      <p className="mt-1 text-sm text-slate-600">Decision recorded: {formatDate(opportunity.decisionRecordedAt)}</p>
      {opportunity.decisionOutcome === null ? <p className="mt-4 rounded-xl border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">The authoritative sold-Service decision has not been recorded.</p> : opportunity.decisionOutcome === "no_onboarding" ? <p className="mt-4 rounded-xl border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-950">An explicit no-onboarding decision closed this sale without creating delivery work.</p> : opportunity.services.length === 0 ? <p className="mt-4 rounded-xl border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">Sold Services were confirmed, but no Service detail is available in this bounded view.</p> : <ul className="mt-4 grid gap-3 lg:grid-cols-2">{opportunity.services.map((service) => <li key={service.serviceName} className="rounded-xl bg-slate-50 p-4">
        <div className="flex flex-wrap items-center gap-2"><h4 className="font-black text-slate-950">{service.serviceName}</h4><StatusBadge value={STATUS_LABELS[service.onboardingStatus]} warning={service.onboardingStatus === "service_handoff_required"} /></div>
        <dl className="mt-3 grid gap-1 text-sm text-slate-700">
          <div><dt className="inline font-bold">Linked Client Service: </dt><dd className="inline">{linkedServiceLabel(service.serviceName, service.onboardingStatus)}</dd></div>
          <div><dt className="inline font-bold">Service state: </dt><dd className="inline">{service.clientServiceStatus ? humanize(service.clientServiceStatus) : "Not started"}</dd></div>
          <div><dt className="inline font-bold">Playbook: </dt><dd className="inline">{service.playbookName ?? (service.onboardingStatus === "existing_service_linked" ? "Existing configuration preserved" : "Not applied")}</dd></div>
          <div><dt className="inline font-bold">Playbook version: </dt><dd className="inline">{service.playbookVersion ?? "Not applicable"}</dd></div>
          <div><dt className="inline font-bold">First due date: </dt><dd className="inline">{formatDate(service.firstDueOn)}</dd></div>
          <div><dt className="inline font-bold">Current obligation state: </dt><dd className="inline">{service.currentObligationState ? humanize(service.currentObligationState) : "Not available"}</dd></div>
        </dl>
      </li>)}</ul>}
      <Link href={`/sales-opportunities/${opportunity.opportunityKey}`} className="mt-4 inline-flex rounded-lg bg-slate-950 px-4 py-2 text-sm font-bold text-white">Open Won Opportunity</Link>
    </article>)}</div>}
  </section>;
}
