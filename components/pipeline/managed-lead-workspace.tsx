"use client";

import Link from "next/link";
import { useRef, useState, useSyncExternalStore, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import {
  createManagedLeadAction,
  recordManagedLeadAttemptAction,
  type ManagedLeadActionResult,
} from "@/app/managed-lead-actions";
import type {
  ManagedLead,
  ManagedLeadAssignee,
  ManagedLeadSnapshot,
  ManagedLeadStage,
} from "@/lib/managed-leads";

type AttemptIdentity = { fingerprint: string; operationId: string };

const FIELD = "w-full rounded-lg border border-slate-300 bg-white px-3 py-2.5 text-sm text-slate-950 disabled:bg-slate-100";
const ERROR_MESSAGES: Record<string, string> = {
  MANAGED_LEAD_INVALID_INPUT: "Review the lead details and try again.",
  MANAGED_LEAD_OPERATION_CONFLICT: "This attempt conflicts with an earlier submission. Review the details and try again.",
  MANAGED_LEAD_STALE_VERSION: "This lead changed after it loaded. Refresh before recording another attempt.",
  MANAGED_LEAD_INVALID_TRANSITION: "That follow-up action is no longer available for this lead.",
  NOT_AUTHORIZED: "This lead is no longer available with your current assignment.",
};

function exact(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  if (!value || typeof value !== "object") return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return Object.keys(descriptors).length === keys.length
    && keys.every((key) => descriptors[key]?.enumerable === true
      && !("get" in descriptors[key] || "set" in descriptors[key]));
}

function resultMessage(value: unknown, expectedKey: string | null,
  expectedVersion: number, expectedStage: ManagedLeadStage): { ok: boolean; message: string } {
  if (exact(value, ["ok", "lead"]) && value.ok === true
    && exact(value.lead, ["leadKey", "stage", "version", "replayed"])
    && typeof value.lead.leadKey === "string"
    && (expectedKey === null || value.lead.leadKey === expectedKey)
    && value.lead.stage === expectedStage
    && value.lead.version === expectedVersion
    && typeof value.lead.replayed === "boolean") {
    return {
      ok: true,
      message: value.lead.replayed
        ? "The earlier lead action was safely replayed."
        : expectedVersion === 1 ? "Lead added." : "Contact attempt recorded.",
    };
  }
  if (exact(value, ["ok", "code"]) && value.ok === false && typeof value.code === "string") {
    return {
      ok: false,
      message: ERROR_MESSAGES[value.code]
        ?? "The lead action could not be completed safely. Try again.",
    };
  }
  return { ok: false, message: "The lead result could not be verified. Try again." };
}

function value(data: FormData, name: string): string {
  return String(data.get(name) ?? "").normalize("NFKC").trim();
}

function nullable(data: FormData, name: string): string | null {
  return value(data, name) || null;
}

function refreshSafely(router: ReturnType<typeof useRouter>) {
  try { router.refresh(); } catch { /* Verified database success remains authoritative. */ }
}

function CreateLeadForm({ assignees }: { assignees: ManagedLeadAssignee[] }) {
  const router = useRouter();
  const hydrated = useSyncExternalStore(() => () => {}, () => true, () => false);
  const locked = useRef(false);
  const terminal = useRef(false);
  const attempt = useRef<AttemptIdentity | null>(null);
  const [pending, setPending] = useState(false);
  const [terminalLocked, setTerminalLocked] = useState(false);
  const [message, setMessage] = useState("");
  const [success, setSuccess] = useState(false);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (locked.current || terminal.current) return;
    const data = new FormData(event.currentTarget);
    const inputWithoutOperation = {
      assigneeKey: value(data, "assigneeKey"),
      businessName: value(data, "businessName"),
      contactName: value(data, "contactName"),
      contactEmail: nullable(data, "contactEmail"),
      contactPhone: nullable(data, "contactPhone"),
      sourceLabel: value(data, "sourceLabel"),
      contextNote: nullable(data, "contextNote"),
      nextFollowUpOn: value(data, "nextFollowUpOn"),
    };
    const fingerprint = JSON.stringify(inputWithoutOperation);
    const operationId = attempt.current?.fingerprint === fingerprint
      ? attempt.current.operationId : crypto.randomUUID();
    attempt.current = { fingerprint, operationId };
    locked.current = true;
    setPending(true);
    setSuccess(false);
    setMessage("Adding lead...");
    try {
      const raw = await createManagedLeadAction({ ...inputWithoutOperation, operationId });
      const result = resultMessage(raw, null, 1, "new");
      setMessage(result.message);
      setSuccess(result.ok);
      if (result.ok) {
        terminal.current = true;
        setTerminalLocked(true);
        attempt.current = null;
        refreshSafely(router);
      }
    } catch {
      setMessage("The lead result could not be verified. Try again.");
    } finally {
      setPending(false);
      if (!terminal.current) locked.current = false;
    }
  }

  return (
    <section className="rounded-3xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7">
      <h2 className="text-xl font-black text-slate-950">Add a managed lead</h2>
      <p className="mt-1 text-sm text-slate-600">Record a safe contact path, explicit 304 owner, source, and first follow-up date. Do not enter credentials or payment details.</p>
      {assignees.length === 0 ? (
        <p className="mt-4 rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm font-semibold text-amber-950">No active Sales-scoped assignee is available. Review the managed operator assignment before intake.</p>
      ) : (
        <form className="mt-5 grid gap-4 md:grid-cols-2" onSubmit={submit}>
          <label className="grid gap-1.5 text-sm font-bold">Business name<input className={FIELD} name="businessName" required maxLength={160} disabled={!hydrated || pending || terminalLocked} /></label>
          <label className="grid gap-1.5 text-sm font-bold">Contact name<input className={FIELD} name="contactName" required maxLength={160} disabled={!hydrated || pending || terminalLocked} /></label>
          <label className="grid gap-1.5 text-sm font-bold">Email<input className={FIELD} name="contactEmail" type="email" maxLength={320} disabled={!hydrated || pending || terminalLocked} /></label>
          <label className="grid gap-1.5 text-sm font-bold">Phone<input className={FIELD} name="contactPhone" type="tel" maxLength={40} disabled={!hydrated || pending || terminalLocked} /></label>
          <label className="grid gap-1.5 text-sm font-bold">Lead source<input className={FIELD} name="sourceLabel" required maxLength={80} disabled={!hydrated || pending || terminalLocked} /></label>
          <label className="grid gap-1.5 text-sm font-bold">Assigned 304 operator<select className={FIELD} name="assigneeKey" required defaultValue={assignees.find((item) => item.isCurrentActor)?.assigneeKey ?? ""} disabled={!hydrated || pending || terminalLocked}><option value="" disabled>Select an operator</option>{assignees.map((item) => <option key={item.assigneeKey} value={item.assigneeKey}>{item.assigneeName} ({item.effectiveRole.replaceAll("_", " ")})</option>)}</select></label>
          <label className="grid gap-1.5 text-sm font-bold">First follow-up date<input className={FIELD} name="nextFollowUpOn" type="date" required disabled={!hydrated || pending || terminalLocked} /></label>
          <label className="grid gap-1.5 text-sm font-bold md:col-span-2">Safe context note (optional)<textarea className={FIELD} name="contextNote" rows={3} maxLength={2000} disabled={!hydrated || pending || terminalLocked} /></label>
          <div className="flex items-center gap-3 md:col-span-2"><button className="rounded-lg bg-red-700 px-4 py-2.5 text-sm font-bold text-white disabled:bg-slate-300" disabled={!hydrated || pending || terminalLocked}>{pending ? "Adding..." : "Add lead"}</button>{message ? <p role={success ? "status" : "alert"} className="text-sm font-semibold text-slate-700">{message}</p> : null}</div>
        </form>
      )}
    </section>
  );
}

function AttemptForm({ lead }: { lead: ManagedLead }) {
  const router = useRouter();
  const hydrated = useSyncExternalStore(() => () => {}, () => true, () => false);
  const locked = useRef(false);
  const terminal = useRef(false);
  const attempt = useRef<AttemptIdentity | null>(null);
  const [pending, setPending] = useState(false);
  const [terminalLocked, setTerminalLocked] = useState(false);
  const [message, setMessage] = useState("");
  const [success, setSuccess] = useState(false);
  const [stage, setStage] = useState<Exclude<ManagedLeadStage, "new">>("follow_up");
  const isClosed = lead.stage === "closed_won" || lead.stage === "closed_lost";

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (locked.current || terminal.current) return;
    const data = new FormData(event.currentTarget);
    const resultingStage = value(data, "resultingStage") as Exclude<ManagedLeadStage, "new">;
    const inputWithoutOperation = {
      leadKey: lead.leadKey,
      channel: value(data, "channel"),
      outcome: value(data, "outcome"),
      summary: value(data, "summary"),
      resultingStage,
      nextFollowUpOn: resultingStage.startsWith("closed_") ? null : value(data, "nextFollowUpOn"),
      expectedVersion: lead.version,
    };
    const fingerprint = JSON.stringify(inputWithoutOperation);
    const operationId = attempt.current?.fingerprint === fingerprint
      ? attempt.current.operationId : crypto.randomUUID();
    attempt.current = { fingerprint, operationId };
    locked.current = true;
    setPending(true);
    setSuccess(false);
    setMessage("Recording evidence...");
    try {
      const raw = await recordManagedLeadAttemptAction({ ...inputWithoutOperation, operationId });
      const result = resultMessage(
        raw as ManagedLeadActionResult, lead.leadKey, lead.version + 1, resultingStage,
      );
      setMessage(result.message);
      setSuccess(result.ok);
      if (result.ok) {
        terminal.current = true;
        setTerminalLocked(true);
        attempt.current = null;
        refreshSafely(router);
      }
    } catch {
      setMessage("The lead result could not be verified. Try again.");
    } finally {
      setPending(false);
      if (!terminal.current) locked.current = false;
    }
  }

  if (isClosed) return <p className="mt-4 rounded-xl bg-slate-100 p-3 text-sm text-slate-700">This lead is closed. Its contact evidence is read-only.</p>;
  return (
    <form className="mt-5 grid gap-3 border-t border-slate-200 pt-5 sm:grid-cols-2" onSubmit={submit}>
      <label className="grid gap-1 text-sm font-bold">Channel<select className={FIELD} name="channel" required defaultValue="email" disabled={!hydrated || pending || terminalLocked}><option value="email">Email</option><option value="phone">Phone</option><option value="meeting">Meeting</option><option value="other">Other</option></select></label>
      <label className="grid gap-1 text-sm font-bold">Outcome<select className={FIELD} name="outcome" required defaultValue="email_sent" disabled={!hydrated || pending || terminalLocked}><option value="email_sent">Email sent</option><option value="connected">Connected</option><option value="left_message">Left message</option><option value="no_answer">No answer</option><option value="meeting_held">Meeting held</option><option value="other">Other</option></select></label>
      <label className="grid gap-1 text-sm font-bold">Resulting stage<select className={FIELD} name="resultingStage" value={stage} onChange={(event) => setStage(event.target.value as Exclude<ManagedLeadStage, "new">)} disabled={!hydrated || pending || terminalLocked}><option value="follow_up">Follow up</option><option value="qualified">Qualified</option><option value="closed_won">Closed won</option><option value="closed_lost">Closed lost</option></select></label>
      {!stage.startsWith("closed_") ? <label className="grid gap-1 text-sm font-bold">Next follow-up date<input className={FIELD} name="nextFollowUpOn" type="date" required disabled={!hydrated || pending || terminalLocked} /></label> : null}
      <label className="grid gap-1 text-sm font-bold sm:col-span-2">Attempt summary<textarea className={FIELD} name="summary" rows={3} maxLength={2000} required disabled={!hydrated || pending || terminalLocked} /></label>
      <div className="flex items-center gap-3 sm:col-span-2"><button className="rounded-lg bg-slate-950 px-4 py-2.5 text-sm font-bold text-white disabled:bg-slate-300" disabled={!hydrated || pending || terminalLocked}>{pending ? "Recording..." : "Record contact attempt"}</button>{message ? <p role={success ? "status" : "alert"} className="text-sm font-semibold text-slate-700">{message}</p> : null}</div>
    </form>
  );
}

function formatDate(value: string | null): string {
  if (!value) return "No further follow-up";
  return new Intl.DateTimeFormat("en-US", {
    year: "numeric", month: "short", day: "numeric", timeZone: "UTC",
  }).format(new Date(`${value}T00:00:00.000Z`));
}

function LeadCard({ lead }: { lead: ManagedLead }) {
  return (
    <li className="rounded-3xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
      <div className="flex flex-wrap items-center gap-2 text-xs font-bold uppercase tracking-[0.12em]"><span className={lead.urgency === "overdue" ? "rounded-full bg-rose-100 px-2.5 py-1 text-rose-800" : "rounded-full bg-cyan-50 px-2.5 py-1 text-cyan-900"}>{lead.urgency.replaceAll("_", " ")}</span><span className="rounded-full bg-slate-100 px-2.5 py-1 text-slate-700">{lead.stage.replaceAll("_", " ")}</span></div>
      <h3 className="mt-3 break-words text-xl font-black text-slate-950">{lead.businessName}</h3>
      <p className="mt-1 break-words text-sm font-semibold text-slate-700">{lead.contactName}</p>
      <dl className="mt-4 grid gap-2 text-sm text-slate-700 sm:grid-cols-2"><div><dt className="font-bold">Contact</dt><dd className="break-words [overflow-wrap:anywhere]">{lead.contactEmail ?? lead.contactPhone}</dd></div><div><dt className="font-bold">Assigned operator</dt><dd>{lead.assignedOperatorName}</dd></div><div><dt className="font-bold">Source</dt><dd>{lead.sourceLabel}</dd></div><div><dt className="font-bold">Next follow-up</dt><dd>{formatDate(lead.nextFollowUpOn)}</dd></div><div><dt className="font-bold">Contact attempts</dt><dd>{lead.contactAttemptCount}</dd></div></dl>
      {lead.contextNote ? <p className="mt-4 whitespace-pre-wrap break-words rounded-xl bg-slate-50 p-3 text-sm leading-6 text-slate-700 [overflow-wrap:anywhere]">{lead.contextNote}</p> : null}
      <Link className="mt-4 inline-flex rounded-lg border border-cyan-700 px-3 py-2 text-sm font-bold text-cyan-900 hover:bg-cyan-50" href={`/managed-leads/${lead.leadKey}`}>
        Open lead detail
      </Link>
      <AttemptForm lead={lead} />
    </li>
  );
}

export function ManagedLeadWorkspace({ snapshot, assignees }: {
  snapshot: ManagedLeadSnapshot;
  assignees: ManagedLeadAssignee[];
}) {
  return (
    <div className="space-y-6">
      <CreateLeadForm assignees={assignees} />
      {!snapshot.evaluationComplete ? (
        <section className="rounded-2xl border border-amber-300 bg-amber-50 p-5 text-amber-950"><h2 className="font-black">Lead results are incomplete</h2><p className="mt-1 text-sm">Refresh before treating this list as the complete follow-up queue.</p></section>
      ) : null}
      <section>
        <div className="flex items-end justify-between gap-3"><div><h2 className="text-2xl font-black text-slate-950">Managed follow-up queue</h2><p className="mt-1 text-sm text-slate-600">Dates and urgency use the selected Client Organization timezone.</p></div><span className="rounded-full bg-slate-950 px-3 py-1 text-sm font-bold text-white">{snapshot.leads.length}</span></div>
        {snapshot.leads.length === 0 ? (
          <p className="mt-4 rounded-2xl border border-slate-200 bg-white p-5 text-sm text-slate-700">{snapshot.evaluationComplete ? "No managed leads are recorded for this assignment." : "No lead rows were returned, but completeness is not confirmed."}</p>
        ) : <ul className="mt-4 grid gap-4 xl:grid-cols-2">{snapshot.leads.map((lead) => <LeadCard key={lead.leadKey} lead={lead} />)}</ul>}
      </section>
    </div>
  );
}
