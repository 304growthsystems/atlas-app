"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { type FormEvent, useRef, useState, useSyncExternalStore } from "react";

import {
  updateGeneralSalesOpportunityAction,
  updateGeneralSalesOpportunityDetailAction,
} from "@/app/general-sales-opportunity-actions";
import type {
  GeneralSalesOpportunityDetail,
  GeneralSalesOpportunityOwner,
  GeneralSalesOpportunityServiceOption,
  GeneralSalesOpportunityStage,
} from "@/lib/general-sales-opportunities";

const FIELD = "rounded-xl border border-slate-300 bg-white px-3 py-2.5 text-sm text-slate-950 disabled:bg-slate-100";

function label(value: string): string {
  return value.replaceAll("_", " ").replace(/\b\w/gu, (letter) => letter.toUpperCase());
}

function localInput(value: string | null): string {
  return value ? new Date(value).toISOString().slice(0, 16) : "";
}

function resultMessage(result: Awaited<ReturnType<typeof updateGeneralSalesOpportunityAction>>): string {
  if (result.ok) return result.opportunity.replayed ? "The established result was confirmed." : "Opportunity updated.";
  const messages: Record<string, string> = {
    GENERAL_SALES_OPPORTUNITY_INVALID_INPUT: "Review the Opportunity details and try again.",
    GENERAL_SALES_OPPORTUNITY_OPERATION_CONFLICT: "This retry no longer matches the original request.",
    GENERAL_SALES_OPPORTUNITY_STALE_VERSION: "This Opportunity changed. Refresh before continuing.",
    GENERAL_SALES_OPPORTUNITY_INVALID_TRANSITION: "That action is no longer available.",
    NOT_AUTHORIZED: "You no longer have access to this Sales action.",
  };
  return messages[result.code] ?? "The Opportunity could not be saved safely.";
}

export function GeneralSalesOpportunityDetailWorkspace({
  detail,
  owners,
  services,
}: {
  detail: GeneralSalesOpportunityDetail;
  owners: GeneralSalesOpportunityOwner[];
  services: GeneralSalesOpportunityServiceOption[];
}) {
  const router = useRouter();
  const hydrated = useSyncExternalStore(() => () => {}, () => true, () => false);
  const locked = useRef(false);
  const attempt = useRef<{ fingerprint: string; operationId: string } | null>(null);
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState("");
  const terminal = detail.stage === "won" || detail.stage === "lost";
  const canAct = !terminal && detail.ownerKey !== null && detail.evaluationComplete;

  async function perform(
    fingerprint: string,
    command: (operationId: string) => ReturnType<typeof updateGeneralSalesOpportunityAction>,
  ) {
    if (locked.current) return;
    const operationId = attempt.current?.fingerprint === fingerprint
      ? attempt.current.operationId : crypto.randomUUID();
    attempt.current = { fingerprint, operationId };
    locked.current = true;
    setPending(true);
    setMessage("Updating Opportunity...");
    try {
      const result = await command(operationId);
      setMessage(resultMessage(result));
      if (result.ok) {
        attempt.current = null;
        router.refresh();
      }
    } catch {
      setMessage("The Opportunity result could not be verified. Try again.");
    } finally {
      locked.current = false;
      setPending(false);
    }
  }

  async function updateDetails(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const data = new FormData(event.currentTarget);
    const estimated = detail.canViewValue ? String(data.get("estimatedValueCents") ?? "").trim() : "";
    const currency = detail.canViewValue ? String(data.get("currency") ?? "").trim().toUpperCase() : "";
    const input = {
      opportunityKey: detail.opportunityKey,
      expectedVersion: detail.version,
      ownerKey: String(data.get("ownerKey") ?? ""),
      nextAction: String(data.get("nextAction") ?? ""),
      nextActionDueAt: new Date(String(data.get("nextActionDueAt") ?? "")).toISOString(),
      primaryServiceKey: String(data.get("primaryServiceKey") ?? "") || null,
      additionalServiceKeys: data.getAll("additionalServiceKeys").map(String),
      estimatedValueCents: estimated || null,
      currency: currency || null,
    };
    const fingerprint = `detail:${JSON.stringify(input)}`;
    await perform(fingerprint, (operationId) => updateGeneralSalesOpportunityDetailAction({
      ...input, operationId,
    }));
  }

  async function transition(targetStage: GeneralSalesOpportunityStage) {
    if (!detail.ownerKey) return;
    const terminalTarget = targetStage === "won" || targetStage === "lost";
    const input = {
      opportunityKey: detail.opportunityKey,
      expectedVersion: detail.version,
      targetStage,
      ownerKey: detail.ownerKey,
      nextAction: terminalTarget ? null : detail.nextAction,
      nextActionDueAt: terminalTarget ? null : detail.nextActionDueAt,
    };
    await perform(`stage:${JSON.stringify(input)}`, (operationId) =>
      updateGeneralSalesOpportunityAction({ ...input, operationId }));
  }

  return <div className="space-y-6">
    <article className="overflow-hidden rounded-3xl border border-slate-200 bg-white shadow-sm">
      <header className="bg-[radial-gradient(circle_at_top_right,_#34d399,_transparent_35%),linear-gradient(135deg,#052e16,#0f172a)] p-6 text-white">
        <div className="flex flex-wrap gap-2"><span className="rounded-full bg-white/10 px-2.5 py-1 text-xs font-black uppercase">{label(detail.stage)}</span><span className="rounded-full bg-white/10 px-2.5 py-1 text-xs font-black uppercase">{label(detail.urgency)}</span></div>
        <h1 className="mt-3 text-3xl font-black">{detail.title}</h1><p className="mt-1 text-sm text-emerald-100">{label(detail.partyKind)}: {detail.partyName}</p>
      </header>
      <div className="grid gap-5 p-6 lg:grid-cols-2">
        <dl className="grid gap-3 text-sm"><div><dt className="font-bold text-slate-500">Owner</dt><dd>{detail.ownerName}</dd></div><div><dt className="font-bold text-slate-500">Next action</dt><dd>{detail.nextAction ?? "Closed"}</dd></div><div><dt className="font-bold text-slate-500">Client-local due date</dt><dd>{detail.localDueOn ?? "Unavailable"}</dd></div><div><dt className="font-bold text-slate-500">Service interests</dt><dd>{detail.serviceNames.join(", ") || "None selected"}</dd></div>{detail.canViewValue ? <div><dt className="font-bold text-slate-500">Estimated value, not realized revenue</dt><dd>{detail.estimatedValueCents === null ? "Not recorded" : `${detail.currency} ${detail.estimatedValueCents} minor units`}</dd></div> : null}</dl>
        <div>{detail.sourceLeadKey ? <div className="rounded-2xl border border-emerald-200 bg-emerald-50 p-4"><p className="text-xs font-black uppercase tracking-wide text-emerald-900">Exact converted Lead lineage</p><p className="mt-1 font-bold text-slate-950">{detail.sourceLeadLabel}</p><Link className="mt-3 inline-flex text-sm font-bold text-emerald-900 underline" href={`/managed-leads/${detail.sourceLeadKey}`}>Open Lead history</Link></div> : null}{detail.blockers.length ? <div className="mt-4 rounded-2xl border border-amber-300 bg-amber-50 p-4"><h2 className="font-black text-amber-950">Current blockers</h2><ul className="mt-2 list-disc pl-5 text-sm text-amber-950">{detail.blockers.map((blocker) => <li key={blocker}>{label(blocker)}</li>)}</ul></div> : null}</div>
      </div>
    </article>

    {canAct ? <section className="rounded-3xl border border-slate-200 bg-white p-6 shadow-sm"><h2 className="text-xl font-black">Update focused next action</h2><form className="mt-4 grid gap-4 md:grid-cols-2" onSubmit={updateDetails}><label className="grid gap-1 text-sm font-bold">Owner<select className={FIELD} name="ownerKey" defaultValue={detail.ownerKey ?? ""} disabled={!hydrated || pending}>{owners.map((owner) => <option key={owner.ownerKey} value={owner.ownerKey}>{owner.ownerName}</option>)}</select></label><label className="grid gap-1 text-sm font-bold">Due date and time (UTC)<input className={FIELD} type="datetime-local" name="nextActionDueAt" required defaultValue={localInput(detail.nextActionDueAt)} disabled={!hydrated || pending} /></label><label className="grid gap-1 text-sm font-bold md:col-span-2">Next action<input className={FIELD} name="nextAction" required maxLength={500} defaultValue={detail.nextAction ?? ""} disabled={!hydrated || pending} /></label><label className="grid gap-1 text-sm font-bold">Primary Service<select className={FIELD} name="primaryServiceKey" defaultValue={detail.primaryServiceKey ?? ""} disabled={!hydrated || pending}><option value="">No primary Service</option>{services.map((service) => <option key={service.serviceKey} value={service.serviceKey}>{service.serviceName}</option>)}</select></label><label className="grid gap-1 text-sm font-bold">Additional Services<select className={`${FIELD} min-h-24`} multiple name="additionalServiceKeys" defaultValue={detail.additionalServiceKeys} disabled={!hydrated || pending}>{services.filter((service) => service.serviceKey !== detail.primaryServiceKey).map((service) => <option key={service.serviceKey} value={service.serviceKey}>{service.serviceName}</option>)}</select></label>{detail.canViewValue ? <><label className="grid gap-1 text-sm font-bold">Estimated value (minor units)<input className={FIELD} name="estimatedValueCents" inputMode="numeric" pattern="[0-9]+" defaultValue={detail.estimatedValueCents ?? ""} disabled={!hydrated || pending} /></label><label className="grid gap-1 text-sm font-bold">Currency<input className={FIELD} name="currency" maxLength={3} pattern="[A-Z]{3}" defaultValue={detail.currency ?? ""} disabled={!hydrated || pending} /></label></> : null}<button className="rounded-xl bg-emerald-800 px-5 py-3 text-sm font-black text-white disabled:bg-slate-300 md:col-span-2" disabled={!hydrated || pending}>{pending ? "Updating..." : "Save Opportunity details"}</button></form></section> : null}

    {canAct && detail.validTransitions.length ? <section className="rounded-3xl border border-slate-200 bg-white p-6 shadow-sm"><h2 className="text-xl font-black">Advance or close</h2><p className="mt-1 text-sm text-slate-600">Every transition is version-checked. Won and Lost are terminal.</p><div className="mt-4 flex flex-wrap gap-3">{detail.validTransitions.map((stage) => <button key={stage} type="button" disabled={!hydrated || pending} onClick={() => transition(stage)} className={stage === "lost" ? "rounded-xl border border-rose-300 px-4 py-2.5 text-sm font-black text-rose-800 disabled:opacity-50" : "rounded-xl bg-slate-950 px-4 py-2.5 text-sm font-black text-white disabled:opacity-50"}>{stage === "lost" ? "Mark Lost" : `Advance to ${label(stage)}`}</button>)}</div></section> : null}

    {message ? <p role="status" className="rounded-xl border border-slate-200 bg-white p-4 text-sm font-bold text-slate-700">{message}</p> : null}
    <section className="rounded-3xl border border-slate-200 bg-white p-6 shadow-sm"><div className="flex items-center justify-between gap-3"><h2 className="text-xl font-black">Immutable Opportunity history</h2><span className="rounded-full bg-slate-100 px-3 py-1 text-sm font-bold">{detail.historyTruncated ? `${detail.history.length}+` : detail.history.length}</span></div>{!detail.evaluationComplete ? <p className="mt-3 rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm font-semibold text-amber-950">History or current action eligibility is incomplete.</p> : null}<ol className="mt-4 space-y-3">{detail.history.map((item) => <li key={item.version} className="rounded-xl border border-slate-200 p-4"><div className="flex flex-wrap gap-2"><span className="text-xs font-black uppercase text-slate-500">Version {item.version}</span><span className="text-xs font-black uppercase text-emerald-800">{label(item.eventType)}</span></div><p className="mt-2 text-sm font-bold">{label(item.stage)} / {item.ownerName}</p><p className="mt-1 text-sm text-slate-600">{item.nextAction ?? "No active next action"}</p><p className="mt-2 text-xs text-slate-500">{new Intl.DateTimeFormat("en-US", { dateStyle: "medium", timeStyle: "short", timeZone: "UTC" }).format(new Date(item.occurredAt))} UTC</p></li>)}</ol></section>
  </div>;
}
