"use client";

import { useRef, useState, useSyncExternalStore } from "react";
import { useRouter } from "next/navigation";

import { finalizeClientServiceReportAction } from "@/app/client-service-report-actions";
import type {
  ClientServiceReportEvidence,
  FinalizedReport,
  ReportPreview,
  ReportingOption,
} from "@/lib/client-service-reports";

const field = "w-full rounded-xl border border-slate-300 bg-white px-3 py-2.5 text-sm disabled:bg-slate-100";
const labels = { overdue: "Overdue", attention: "Needs attention", exception: "Exception recorded", healthy: "On track", no_evidence: "No scheduled evidence", incomplete: "Incomplete" } as const;

export function ClientServiceReportingWorkspace({ providerMode, options, preview, reports }: {
  providerMode: boolean; options: ReportingOption[]; preview: ReportPreview | null; reports: FinalizedReport[];
}) {
  return <div className="space-y-6">
    {providerMode ? <ProviderReportBuilder options={options} preview={preview} /> : null}
    <FinalizedReports reports={reports} />
  </div>;
}

function ProviderReportBuilder({ options, preview }: { options: ReportingOption[]; preview: ReportPreview | null }) {
  const router = useRouter();
  const hydrated = useSyncExternalStore(() => () => {}, () => true, () => false);
  const lock = useRef(false);
  const attempt = useRef<{ fingerprint: string; operationId: string } | null>(null);
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState("");
  const [success, setSuccess] = useState(false);
  const canFinalize = Boolean(preview?.evaluationComplete && !preview.isTruncated
    && preview.onboardingEvidence.complete);
  async function finalize(form: HTMLFormElement) {
    if (!preview || lock.current || !canFinalize) return;
    const data = new FormData(form);
    const operatorSummary = String(data.get("operatorSummary") ?? "").normalize("NFKC").trim();
    const operatorPriorities = String(data.get("operatorPriorities") ?? "").normalize("NFKC").trim();
    const fingerprint = JSON.stringify({ operatorSummary, operatorPriorities, revision: preview.currentReportRevision,
      key: preview.clientServiceKey, today: preview.localToday });
    const operationId = attempt.current?.fingerprint === fingerprint ? attempt.current.operationId : crypto.randomUUID();
    attempt.current = { fingerprint, operationId }; lock.current = true; setPending(true); setSuccess(false); setMessage("Finalizing...");
    try {
      const result = await finalizeClientServiceReportAction({ clientServiceKey: preview.clientServiceKey,
        windowStart: String(data.get("windowStart")), windowEnd: String(data.get("windowEnd")),
        operatorSummary, operatorPriorities, expectedRevision: preview.currentReportRevision, operationId });
      if (result.ok) {
        setSuccess(true); setMessage(result.replayed ? "The finalized report was safely replayed." : "Report finalized.");
        attempt.current = null; router.refresh();
      } else {
        const messages = { INVALID_INPUT: "Review the summary and priorities.", NOT_AUTHORIZED: "Reporting access is no longer available.",
          INCOMPLETE: "The source window is incomplete and cannot be finalized.", STALE: "This report changed. Refresh before finalizing.",
          CONFLICT: "This attempt conflicts with an earlier finalization.", FAILED: "The report could not be finalized safely." };
        setMessage(messages[result.code]);
      }
    } catch { setMessage("The report could not be finalized safely."); }
    finally { setPending(false); lock.current = false; }
  }
  return <section className="overflow-hidden rounded-3xl border border-slate-900 bg-white shadow-sm print:hidden">
    <header className="bg-[radial-gradient(circle_at_top_right,_#155e75,_#0f172a_58%)] p-6 text-white">
      <p className="text-xs font-bold uppercase tracking-[0.18em] text-cyan-200">304 reporting workspace</p>
      <h2 className="mt-2 text-2xl font-black">Build from authoritative delivery evidence</h2>
      <p className="mt-2 max-w-3xl text-sm text-slate-200">Choose a Client Service and Client-local window. Finalization re-derives the bounded source and refuses incomplete evidence.</p>
    </header>
    <div className="space-y-5 p-5 sm:p-6">
      <form method="get" className="grid gap-4 lg:grid-cols-4 lg:items-end">
        <label className="grid gap-1.5 text-sm font-bold lg:col-span-2">Client Service<select className={field} name="service" required defaultValue={preview?.clientServiceKey ?? ""}><option value="" disabled>Select a Client Service</option>{options.map((item) => <option key={item.clientServiceKey} value={item.clientServiceKey}>{item.clientName} / {item.serviceName}</option>)}</select></label>
        <label className="grid gap-1.5 text-sm font-bold">Window start<input className={field} type="date" name="start" required defaultValue={preview ? undefined : ""} /></label>
        <label className="grid gap-1.5 text-sm font-bold">Window end<input className={field} type="date" name="end" required max={preview?.localToday ?? undefined} defaultValue={preview ? undefined : ""} /></label>
        <button className="rounded-xl bg-slate-950 px-4 py-2.5 text-sm font-bold text-white lg:col-span-4 lg:justify-self-start">Preview report</button>
      </form>
      {preview ? <article className="rounded-2xl border border-slate-200 bg-slate-50 p-5">
        <div className="flex flex-wrap items-start justify-between gap-3"><div><p className="text-xs font-bold uppercase tracking-wide text-slate-500">{preview.clientName}</p><h3 className="mt-1 text-xl font-black">{preview.serviceName}</h3></div><span className="rounded-full bg-cyan-100 px-3 py-1 text-sm font-bold text-cyan-950">{labels[preview.priority]}</span></div>
        <p className="mt-4 text-sm text-slate-700">{preview.derivedSummary}</p>
        <dl className="mt-4 grid gap-3 sm:grid-cols-3"><Metric label="Completed" value={preview.satisfiedCount ?? "Unavailable"} /><Metric label="Open" value={preview.openCount ?? "Unavailable"} /><Metric label="Standard requests" value={preview.standardRequestCount ?? "Unavailable"} /></dl>
        <EvidenceSections evidence={preview} />
        {!canFinalize ? <p className="mt-4 rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm text-amber-950">This preview is incomplete and cannot be finalized.</p> :
        <form className="mt-5 grid gap-4" onSubmit={(event) => { event.preventDefault(); void finalize(event.currentTarget); }}>
          <input type="hidden" name="windowStart" value={new URLSearchParams(globalThis.location?.search ?? "").get("start") ?? ""} />
          <input type="hidden" name="windowEnd" value={new URLSearchParams(globalThis.location?.search ?? "").get("end") ?? ""} />
          <label className="grid gap-1.5 text-sm font-bold">Client summary<textarea className={field} name="operatorSummary" rows={4} required maxLength={1000} disabled={!hydrated || pending} /></label>
          <label className="grid gap-1.5 text-sm font-bold">Priorities for the next period<textarea className={field} name="operatorPriorities" rows={4} required maxLength={1000} disabled={!hydrated || pending} /></label>
          {message ? <p role="status" className={`rounded-xl p-3 text-sm ${success ? "bg-emerald-50 text-emerald-900" : "bg-rose-50 text-rose-900"}`}>{message}</p> : null}
          <button disabled={!hydrated || pending} className="justify-self-start rounded-xl bg-red-700 px-4 py-2.5 text-sm font-bold text-white disabled:opacity-50">{pending ? "Finalizing..." : "Finalize immutable report"}</button>
        </form>}
      </article> : null}
    </div>
  </section>;
}

function Metric({ label, value }: { label: string; value: number | string }) { return <div className="rounded-xl bg-white p-3"><dt className="text-xs font-bold uppercase tracking-wide text-slate-500">{label}</dt><dd className="mt-1 text-xl font-black">{value}</dd></div>; }
function EvidenceSections({ evidence }: { evidence: ClientServiceReportEvidence }) {
  const sales = evidence.salesEvidence;
  const onboarding = evidence.onboardingEvidence;
  const stages = sales.opportunityStageDistribution;
  return <div className="mt-5 grid gap-4 xl:grid-cols-2">
    <section className="rounded-2xl border border-slate-200 bg-white p-4" aria-labelledby="sales-evidence-heading">
      <h4 id="sales-evidence-heading" className="font-black">Sales activity</h4>
      {!sales.applicable ? <p className="mt-2 text-sm text-slate-600">Sales activity is not included because this report has no applicable Sales source.</p> :
      !sales.complete || !stages ? <p className="mt-2 text-sm text-slate-600">Sales activity is incomplete for this reporting window.</p> : <>
        <h5 className="mt-4 text-xs font-bold uppercase tracking-wide text-slate-500">Leads</h5>
        <dl className="mt-2 grid gap-2 sm:grid-cols-2">
          <Metric label="Leads received" value={sales.leadReceivedCount as number} />
          <Metric label="First contacts completed" value={sales.firstContactCompletedCount as number} />
          <Metric label="Awaiting first contact" value={sales.awaitingFirstContactCount as number} />
          <Metric label="Overdue first contacts" value={sales.overdueFirstContactCount as number} />
          <Metric label="Follow-ups completed" value={sales.followUpCompletedCount as number} />
          <Metric label="Overdue follow-ups" value={sales.overdueFollowUpCount as number} />
          <Metric label="Leads qualified" value={sales.leadQualifiedCount as number} />
          <Metric label="Leads disqualified" value={sales.leadDisqualifiedCount as number} />
          <Metric label="Leads converted" value={sales.leadConvertedCount as number} />
        </dl>
        <h5 className="mt-4 text-xs font-bold uppercase tracking-wide text-slate-500">Opportunities</h5>
        <dl className="mt-2 grid gap-2 sm:grid-cols-2">
          <Metric label="Opportunities created" value={sales.opportunityCreatedCount as number} />
          <Metric label="Open opportunities" value={sales.opportunityOpenCount as number} />
          <Metric label="Opportunities won" value={sales.opportunityWonCount as number} />
          <Metric label="Opportunities lost" value={sales.opportunityLostCount as number} />
          <Metric label="Overdue Sales next actions" value={sales.opportunityOverdueNextActionCount as number} />
        </dl>
        <h5 className="mt-4 text-xs font-bold uppercase tracking-wide text-slate-500">Current stages</h5>
        <dl className="mt-2 grid grid-cols-2 gap-2 sm:grid-cols-3">
          <Metric label="New" value={stages.new} />
          <Metric label="Qualified" value={stages.qualified} />
          <Metric label="Proposal" value={stages.proposal} />
          <Metric label="Decision" value={stages.decision} />
          <Metric label="Won" value={stages.won} />
          <Metric label="Lost" value={stages.lost} />
        </dl>
      </>}
    </section>
    <section className="rounded-2xl border border-slate-200 bg-white p-4" aria-labelledby="onboarding-evidence-heading">
      <h4 id="onboarding-evidence-heading" className="font-black">Service onboarding</h4>
      {!onboarding.applicable ? <p className="mt-2 text-sm text-slate-600">Service onboarding is not applicable to this report.</p> :
      !onboarding.complete ? <p className="mt-2 text-sm text-slate-600">Service onboarding evidence is incomplete because Service Delivery access is not available.</p> :
      <dl className="mt-3 grid gap-2 sm:grid-cols-2">
        <Metric label="Decisions required" value={onboarding.decisionRequiredCount as number} />
        <Metric label="No onboarding required" value={onboarding.noOnboardingDecisionCount as number} />
        <Metric label="Sold Services confirmed" value={onboarding.soldServiceConfirmedCount as number} />
        <Metric label="Service handoffs pending" value={onboarding.serviceHandoffPendingCount as number} />
        <Metric label="Service handoffs completed" value={onboarding.serviceHandoffCompletedCount as number} />
        <Metric label="Existing Services linked" value={onboarding.existingServiceLinkedCount as number} />
      </dl>}
    </section>
  </div>;
}
function FinalizedReports({ reports }: { reports: FinalizedReport[] }) {
  return <section aria-labelledby="finalized-reports-heading" className="space-y-4">
    <div><h2 id="finalized-reports-heading" className="text-2xl font-black">Finalized Service reports</h2><p className="mt-1 text-sm text-slate-600">Immutable delivery snapshots. A correction creates a new superseding revision.</p></div>
    {reports.length === 0 ? <p className="rounded-2xl border border-slate-200 bg-white p-5 text-sm text-slate-600">No finalized Service reports are available.</p> :
    <div className="grid gap-5">{reports.map((report) => <article key={report.snapshotKey} className="break-inside-avoid rounded-3xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7">
      <header className="flex flex-col gap-3 border-b border-slate-200 pb-5 sm:flex-row sm:items-start sm:justify-between"><div><p className="text-xs font-bold uppercase tracking-[0.16em] text-red-700">{report.clientName}</p><h3 className="mt-1 text-2xl font-black">{report.serviceName}</h3><p className="mt-1 text-sm text-slate-600">{report.windowStart} through {report.windowEnd} / {report.organizationTimezone}</p></div><div className="flex gap-2"><span className="rounded-full bg-cyan-100 px-3 py-1 text-xs font-bold text-cyan-950">{labels[report.priority]}</span>{!report.isCurrent ? <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-bold">Superseded</span> : null}</div></header>
      <div className="mt-5 grid gap-5 lg:grid-cols-2"><section><h4 className="font-black">Summary</h4><p className="mt-2 whitespace-pre-wrap text-sm leading-6 text-slate-700">{report.operatorSummary}</p></section><section><h4 className="font-black">Priorities</h4><p className="mt-2 whitespace-pre-wrap text-sm leading-6 text-slate-700">{report.operatorPriorities}</p></section></div>
      <p className="mt-5 rounded-xl bg-slate-50 p-4 text-sm text-slate-700">{report.derivedSummary}</p>
      <dl className="mt-4 grid gap-3 sm:grid-cols-4"><Metric label="Scheduled" value={report.expectedCount ?? "Unavailable"} /><Metric label="Completed" value={report.satisfiedCount ?? "Unavailable"} /><Metric label="Open" value={report.openCount ?? "Unavailable"} /><Metric label="Requests" value={report.standardRequestCount ?? "Unavailable"} /></dl>
      <EvidenceSections evidence={report} />
      <p className="mt-4 text-xs text-slate-500">Finalized {new Date(report.finalizedAt).toLocaleString("en-US", { timeZone: report.organizationTimezone })} / revision {report.revision}</p>
    </article>)}</div>}
  </section>;
}
