"use client";

import { useRouter } from "next/navigation";
import Link from "next/link";
import { type FormEvent, useRef, useState, useSyncExternalStore } from "react";

import {
  createGeneralSalesOpportunityAction,
  updateGeneralSalesOpportunityAction,
  type GeneralSalesOpportunityActionResult,
} from "@/app/general-sales-opportunity-actions";
import type {
  GeneralSalesOpportunityClientOption,
  GeneralSalesOpportunityOwner,
  GeneralSalesOpportunityServiceOption,
  GeneralSalesOpportunitySnapshot,
  GeneralSalesOpportunity,
} from "@/lib/general-sales-opportunities";

const FIELD = "rounded-xl border border-slate-300 bg-white px-3 py-2.5 text-sm text-slate-950 outline-none focus:border-emerald-700 disabled:bg-slate-100";

function value(data: FormData, name: string): string {
  return String(data.get(name) ?? "").normalize("NFKC").trim();
}

function nullable(data: FormData, name: string): string | null {
  return value(data, name) || null;
}

function utcTimestamp(value: string): string | null {
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/u.test(value)) return null;
  const parsed = new Date(`${value}:00Z`);
  return Number.isFinite(parsed.getTime()) ? parsed.toISOString() : null;
}

function resultMessage(result: GeneralSalesOpportunityActionResult, successMessage: string): string {
  if (result.ok) return result.opportunity.replayed ? "Opportunity already recorded." : successMessage;
  const messages: Record<string, string> = {
    GENERAL_SALES_OPPORTUNITY_INVALID_INPUT: "Review the Opportunity details and try again.",
    GENERAL_SALES_OPPORTUNITY_OPERATION_CONFLICT: "This submission identity was already used for different details.",
    GENERAL_SALES_OPPORTUNITY_STALE_VERSION: "This Opportunity changed after it loaded. Refresh before continuing.",
    GENERAL_SALES_OPPORTUNITY_INVALID_TRANSITION: "That stage change is no longer available.",
    NOT_AUTHORIZED: "You no longer have access to this Sales action.",
  };
  return messages[result.code] ?? "The Opportunity could not be saved safely.";
}

function stageLabel(value: string): string {
  return value.replaceAll("_", " ").replace(/\b\w/gu, (letter) => letter.toUpperCase());
}

function formatDue(value: string | null): string {
  if (!value) return "Due time unavailable";
  return new Intl.DateTimeFormat("en-US", { dateStyle: "medium", timeStyle: "short", timeZone: "UTC" }).format(new Date(value));
}

function CreateOpportunityForm({ owners, clients, services }: {
  owners: GeneralSalesOpportunityOwner[];
  clients: GeneralSalesOpportunityClientOption[];
  services: GeneralSalesOpportunityServiceOption[];
}) {
  const router = useRouter();
  const hydrated = useSyncExternalStore(() => () => {}, () => true, () => false);
  const locked = useRef(false);
  const attempt = useRef<{ fingerprint: string; operationId: string } | null>(null);
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState("");

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (locked.current) return;
    const form = event.currentTarget;
    const data = new FormData(form);
    const due = utcTimestamp(value(data, "nextActionDueAt"));
    const input = {
      title: value(data, "title"), sourceType: value(data, "sourceType"),
      clientKey: nullable(data, "clientKey"), prospectName: nullable(data, "prospectName"),
      ownerKey: value(data, "ownerKey"), nextAction: value(data, "nextAction"),
      nextActionDueAt: due ?? "", estimatedValueCents: nullable(data, "estimatedValueCents"),
      currency: nullable(data, "currency"), primaryServiceKey: nullable(data, "primaryServiceKey"),
      additionalServiceKeys: data.getAll("additionalServiceKeys").map(String),
    };
    const fingerprint = JSON.stringify(input);
    const operationId = attempt.current?.fingerprint === fingerprint ? attempt.current.operationId : crypto.randomUUID();
    attempt.current = { fingerprint, operationId };
    locked.current = true;
    setPending(true);
    setMessage("Saving Opportunity...");
    try {
      const result = await createGeneralSalesOpportunityAction({ ...input, operationId });
      setMessage(resultMessage(result, "Opportunity saved."));
      if (result.ok) {
        attempt.current = null;
        form.reset();
        router.refresh();
      }
    } catch {
      setMessage("The Opportunity result could not be verified. Try again.");
    } finally {
      locked.current = false;
      setPending(false);
    }
  }

  return <section className="rounded-3xl border border-emerald-200 bg-white p-5 shadow-sm sm:p-7">
    <p className="text-xs font-black uppercase tracking-[0.18em] text-emerald-800">New commercial work</p>
    <h2 className="mt-1 text-2xl font-black text-slate-950">Create an Opportunity</h2>
    <p className="mt-2 max-w-3xl text-sm text-slate-600">Choose an accountable owner and a real next action. Service interests are sales context only and create no delivery work.</p>
    {owners.length === 0 ? <p className="mt-4 rounded-xl bg-amber-50 p-4 text-sm font-bold text-amber-950">No eligible Sales owner is available.</p> : <form className="mt-5 grid gap-4 md:grid-cols-2" onSubmit={submit}>
      <label className="grid gap-1.5 text-sm font-bold">Opportunity title<input className={FIELD} name="title" required maxLength={160} disabled={!hydrated || pending} /></label>
      <label className="grid gap-1.5 text-sm font-bold">Source<select className={FIELD} name="sourceType" defaultValue="manual" disabled={!hydrated || pending}><option value="manual">Manual</option><option value="referral">Referral</option><option value="inbound">Inbound</option><option value="outbound">Outbound</option><option value="website">Website</option></select></label>
      <label className="grid gap-1.5 text-sm font-bold">Existing Client (optional)<select className={FIELD} name="clientKey" defaultValue="" disabled={!hydrated || pending}><option value="">Use prospect context</option>{clients.map((item) => <option key={item.clientKey} value={item.clientKey}>{item.clientName}</option>)}</select></label>
      <label className="grid gap-1.5 text-sm font-bold">Prospect name (required without Client)<input className={FIELD} name="prospectName" maxLength={160} disabled={!hydrated || pending} /></label>
      <label className="grid gap-1.5 text-sm font-bold">Sales owner<select className={FIELD} name="ownerKey" required defaultValue={owners.length === 1 ? owners[0].ownerKey : ""} disabled={!hydrated || pending}><option value="" disabled>Select an owner</option>{owners.map((item) => <option key={item.ownerKey} value={item.ownerKey}>{item.ownerName}</option>)}</select></label>
      <label className="grid gap-1.5 text-sm font-bold">Next action<input className={FIELD} name="nextAction" required maxLength={500} disabled={!hydrated || pending} /></label>
      <label className="grid gap-1.5 text-sm font-bold">Due date and time (UTC)<input className={FIELD} name="nextActionDueAt" type="datetime-local" required disabled={!hydrated || pending} /></label>
      <label className="grid gap-1.5 text-sm font-bold">Primary Service interest (optional)<select className={FIELD} name="primaryServiceKey" defaultValue="" disabled={!hydrated || pending}><option value="">No primary Service</option>{services.map((item) => <option key={item.serviceKey} value={item.serviceKey}>{item.serviceName}</option>)}</select></label>
      <label className="grid gap-1.5 text-sm font-bold">Additional Service interests<select className={`${FIELD} min-h-24`} name="additionalServiceKeys" multiple disabled={!hydrated || pending}>{services.map((item) => <option key={item.serviceKey} value={item.serviceKey}>{item.serviceName}</option>)}</select></label>
      <div className="grid gap-4 sm:grid-cols-2"><label className="grid gap-1.5 text-sm font-bold">Estimated value (minor units)<input className={FIELD} name="estimatedValueCents" inputMode="numeric" pattern="[0-9]+" disabled={!hydrated || pending} /></label><label className="grid gap-1.5 text-sm font-bold">Currency<input className={FIELD} name="currency" maxLength={3} pattern="[A-Z]{3}" placeholder="USD" disabled={!hydrated || pending} /></label></div>
      <div className="flex items-center gap-3 md:col-span-2"><button className="rounded-xl bg-emerald-800 px-5 py-3 text-sm font-black text-white disabled:bg-slate-300" disabled={!hydrated || pending}>{pending ? "Saving..." : "Create Opportunity"}</button>{message ? <p role="status" className="text-sm font-bold text-slate-700">{message}</p> : null}</div>
    </form>}
  </section>;
}

function OpportunityCard({ opportunity, owners }: { opportunity: GeneralSalesOpportunity; owners: GeneralSalesOpportunityOwner[] }) {
  const router = useRouter();
  const hydrated = useSyncExternalStore(() => () => {}, () => true, () => false);
  const locked = useRef(false);
  const attempt = useRef<{ fingerprint: string; operationId: string } | null>(null);
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState("");
  const terminal = opportunity.stage === "won" || opportunity.stage === "lost";
  const nextStages: Record<string, string[]> = { new: ["qualified", "lost"], qualified: ["proposal", "lost"], proposal: ["decision", "lost"], decision: ["lost"] };

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (locked.current || terminal) return;
    const data = new FormData(event.currentTarget);
    const targetStage = value(data, "targetStage");
    const isTerminal = targetStage === "won" || targetStage === "lost";
    const input = { opportunityKey: opportunity.opportunityKey, expectedVersion: opportunity.version, targetStage, ownerKey: value(data, "ownerKey"), nextAction: isTerminal ? null : nullable(data, "nextAction"), nextActionDueAt: isTerminal ? null : utcTimestamp(value(data, "nextActionDueAt")) };
    const fingerprint = JSON.stringify(input);
    const operationId = attempt.current?.fingerprint === fingerprint ? attempt.current.operationId : crypto.randomUUID();
    attempt.current = { fingerprint, operationId };
    locked.current = true;
    setPending(true);
    setMessage("Updating Opportunity...");
    try {
      const result = await updateGeneralSalesOpportunityAction({ ...input, operationId });
      setMessage(resultMessage(result, "Opportunity updated."));
      if (result.ok) { attempt.current = null; router.refresh(); }
    } catch { setMessage("The Opportunity result could not be verified. Try again."); }
    finally { locked.current = false; setPending(false); }
  }

  return <li className="rounded-3xl border border-slate-200 bg-white p-5 shadow-sm">
    <div className="flex flex-wrap items-center gap-2"><span className={opportunity.urgency === "overdue" ? "rounded-full bg-rose-100 px-2.5 py-1 text-xs font-black uppercase text-rose-800" : "rounded-full bg-emerald-50 px-2.5 py-1 text-xs font-black uppercase text-emerald-900"}>{stageLabel(opportunity.urgency)}</span><span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs font-black uppercase text-slate-700">{stageLabel(opportunity.stage)}</span></div>
    <h3 className="mt-3 text-xl font-black text-slate-950">{opportunity.title}</h3><p className="mt-1 text-sm font-bold text-slate-600">{opportunity.partyName}</p><Link className="mt-3 inline-flex text-sm font-black text-emerald-800 underline" href={`/sales-opportunities/${opportunity.opportunityKey}`}>{opportunity.stage === "decision" ? "Review customer and complete sale" : "Open Opportunity details"}</Link>
    <dl className="mt-4 grid gap-2 text-sm sm:grid-cols-2"><div><dt className="font-bold text-slate-500">Owner</dt><dd>{opportunity.ownerName}</dd></div><div><dt className="font-bold text-slate-500">Due</dt><dd>{terminal ? "Closed" : formatDue(opportunity.nextActionDueAt)}</dd></div><div className="sm:col-span-2"><dt className="font-bold text-slate-500">Next action</dt><dd>{opportunity.nextAction ?? "No active action"}</dd></div><div><dt className="font-bold text-slate-500">Primary Service</dt><dd>{opportunity.primaryServiceName ?? "Not selected"}</dd></div>{opportunity.canViewValue && opportunity.estimatedValueCents ? <div><dt className="font-bold text-slate-500">Estimated value</dt><dd>{opportunity.currency} {opportunity.estimatedValueCents} minor units</dd></div> : null}</dl>
    {!terminal ? <form className="mt-5 grid gap-3 border-t border-slate-200 pt-4 sm:grid-cols-2" onSubmit={submit}><label className="grid gap-1 text-sm font-bold">Stage<select className={FIELD} name="targetStage" disabled={!hydrated || pending}>{nextStages[opportunity.stage]?.map((stage) => <option key={stage} value={stage}>{stageLabel(stage)}</option>)}</select></label><label className="grid gap-1 text-sm font-bold">Owner<select className={FIELD} name="ownerKey" required disabled={!hydrated || pending}><option value="" disabled>Select an owner</option>{owners.map((owner) => <option key={owner.ownerKey} value={owner.ownerKey}>{owner.ownerName}</option>)}</select></label><label className="grid gap-1 text-sm font-bold">Next action<input className={FIELD} name="nextAction" maxLength={500} disabled={!hydrated || pending} /></label><label className="grid gap-1 text-sm font-bold">Due date and time (UTC)<input className={FIELD} name="nextActionDueAt" type="datetime-local" disabled={!hydrated || pending} /></label><div className="flex items-center gap-3 sm:col-span-2"><button className="rounded-xl bg-slate-950 px-4 py-2.5 text-sm font-black text-white disabled:bg-slate-300" disabled={!hydrated || pending}>{pending ? "Updating..." : "Advance Opportunity"}</button>{message ? <p role="status" className="text-sm font-bold text-slate-700">{message}</p> : null}</div></form> : <p className="mt-4 rounded-xl bg-slate-100 p-3 text-sm font-semibold text-slate-700">Terminal history is read-only. A later sales effort starts a new Opportunity.</p>}
  </li>;
}

export function GeneralSalesOpportunityWorkspace({ snapshot, owners, clients, services }: { snapshot: GeneralSalesOpportunitySnapshot; owners: GeneralSalesOpportunityOwner[]; clients: GeneralSalesOpportunityClientOption[]; services: GeneralSalesOpportunityServiceOption[] }) {
  return <div className="space-y-7"><CreateOpportunityForm owners={owners} clients={clients} services={services} />{!snapshot.evaluationComplete ? <section className="rounded-2xl border border-amber-300 bg-amber-50 p-5 text-amber-950"><h2 className="font-black">Opportunity results are incomplete</h2><p className="mt-1 text-sm">Refresh before treating this pipeline as complete.</p></section> : null}<section><div className="flex items-end justify-between gap-3"><div><h2 className="text-2xl font-black text-slate-950">Opportunity pipeline</h2><p className="mt-1 text-sm text-slate-600">Active work is ordered by authoritative next-action due time.</p></div><span className="rounded-full bg-slate-950 px-3 py-1 text-sm font-bold text-white">{snapshot.opportunities.length}</span></div>{snapshot.opportunities.length === 0 ? <p className="mt-4 rounded-2xl border bg-white p-5 text-sm text-slate-700">{snapshot.evaluationComplete ? "No general Sales Opportunities need attention." : "No rows were returned, but completeness is not confirmed."}</p> : <ul className="mt-4 grid gap-4 xl:grid-cols-2">{snapshot.opportunities.map((item) => <OpportunityCard key={item.opportunityKey} opportunity={item} owners={owners} />)}</ul>}</section></div>;
}
