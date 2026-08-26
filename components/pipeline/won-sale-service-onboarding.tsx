"use client";

import { useRouter } from "next/navigation";
import { type FormEvent, useRef, useState, useSyncExternalStore } from "react";

import {
  completeWonSaleServiceHandoffAction,
  linkWonSaleToExistingClientServiceAction,
  recordWonSaleOnboardingDecisionAction,
} from "@/app/won-sale-service-onboarding-actions";
import type {
  WonSaleHandoffOption,
  WonSaleExistingServiceLinkOption,
  WonSaleOnboardingFailure,
  WonSaleOnboardingStatus,
} from "@/lib/won-sale-service-onboarding";

const FIELD = "rounded-xl border border-slate-300 bg-white px-3 py-2.5 text-sm text-slate-950 disabled:bg-slate-100";

function failureMessage(code: WonSaleOnboardingFailure): string {
  const messages: Partial<Record<WonSaleOnboardingFailure, string>> = {
    WON_SALE_ONBOARDING_INVALID_INPUT: "Review the onboarding choices and try again.",
    WON_SALE_ONBOARDING_OPERATION_CONFLICT: "This retry no longer matches the original request.",
    WON_SALE_ONBOARDING_STALE_VERSION: "The Won Opportunity changed. Refresh before continuing.",
    WON_SALE_PLAYBOOK_STALE_VERSION: "The delivery Playbook changed. Refresh before continuing.",
    WON_SALE_ONBOARDING_REQUIRES_WON: "This Opportunity is no longer eligible for onboarding.",
    WON_SALE_ONBOARDING_ALREADY_DECIDED: "An onboarding decision has already been recorded.",
    WON_SALE_ONBOARDING_DECISION_REQUIRED: "Record the sold-Service decision before handoff.",
    WON_SALE_SERVICE_HANDOFF_ALREADY_COMPLETE: "This Service handoff is already complete.",
    WON_SALE_SERVICE_ALREADY_RESOLVED: "This sold Service has already been reconciled.",
    SERVICE_PLAYBOOK_ALREADY_APPLIED: "This Playbook is already active for the customer.",
    SERVICE_PLAYBOOK_FIRST_DUE_INVALID: "Choose an eligible first delivery date.",
    NOT_AUTHORIZED: "You no longer have access to this onboarding action.",
  };
  return messages[code] ?? "The onboarding result could not be verified safely.";
}

function blockerMessage(option: WonSaleHandoffOption): string | null {
  if (option.blockerCode === "handoff_complete") return "Handoff complete.";
  if (option.blockerCode === "service_already_current") {
    return "This customer already has a current instance of this Service. No duplicate was created.";
  }
  if (option.blockerCode === "active_playbook_required") {
    return "Activate a delivery Playbook for this Service before handoff.";
  }
  if (option.eligibleOwners.length === 0) {
    return "No eligible Service owner currently satisfies the Playbook responsibilities.";
  }
  return null;
}

export function WonSaleServiceOnboarding({
  status,
  handoffOptions,
  existingServiceLinkOptions,
}: {
  status: WonSaleOnboardingStatus;
  handoffOptions: Record<string, WonSaleHandoffOption | null>;
  existingServiceLinkOptions: Record<string, WonSaleExistingServiceLinkOption | null>;
}) {
  const router = useRouter();
  const hydrated = useSyncExternalStore(() => () => {}, () => true, () => false);
  const locked = useRef(false);
  const attempt = useRef<{ fingerprint: string; operationId: string } | null>(null);
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState("");

  function operationId(fingerprint: string): string {
    const id = attempt.current?.fingerprint === fingerprint
      ? attempt.current.operationId : crypto.randomUUID();
    attempt.current = { fingerprint, operationId: id };
    return id;
  }

  async function recordDecision(
    event: FormEvent<HTMLFormElement>,
    outcome: "no_onboarding" | "services_confirmed",
  ) {
    event.preventDefault();
    if (locked.current) return;
    const data = new FormData(event.currentTarget);
    const soldServiceKeys = outcome === "services_confirmed"
      ? data.getAll("soldServiceKeys").map(String) : [];
    const input = {
      opportunityKey: status.opportunityKey,
      expectedWonVersion: status.wonVersion,
      outcome,
      soldServiceKeys,
    };
    const fingerprint = `decision:${JSON.stringify(input)}`;
    locked.current = true;
    setPending(true);
    setMessage("Recording the explicit onboarding decision...");
    try {
      const result = await recordWonSaleOnboardingDecisionAction({
        ...input,
        operationId: operationId(fingerprint),
      });
      if (!result.ok) {
        setMessage(failureMessage(result.code));
        return;
      }
      attempt.current = null;
      setMessage(result.decision.replayed
        ? "The established onboarding decision was confirmed."
        : "The onboarding decision was recorded.");
      router.refresh();
    } catch {
      setMessage("The onboarding decision could not be verified. Try again.");
    } finally {
      locked.current = false;
      setPending(false);
    }
  }

  async function completeHandoff(
    event: FormEvent<HTMLFormElement>,
    serviceKey: string,
    option: WonSaleHandoffOption,
  ) {
    event.preventDefault();
    if (locked.current || !option.playbookKey || option.playbookRevision === null) return;
    const data = new FormData(event.currentTarget);
    const input = {
      opportunityKey: status.opportunityKey,
      serviceKey,
      expectedWonVersion: status.wonVersion,
      playbookKey: option.playbookKey,
      expectedPlaybookRevision: option.playbookRevision,
      primaryOwnerKey: String(data.get("primaryOwnerKey") ?? ""),
      firstDueOn: String(data.get("firstDueOn") ?? ""),
    };
    const fingerprint = `handoff:${JSON.stringify(input)}`;
    locked.current = true;
    setPending(true);
    setMessage(`Starting ${option.serviceName} delivery...`);
    try {
      const result = await completeWonSaleServiceHandoffAction({
        ...input,
        operationId: operationId(fingerprint),
      });
      if (!result.ok) {
        setMessage(failureMessage(result.code));
        return;
      }
      attempt.current = null;
      setMessage(result.handoff.replayed
        ? "The established Service handoff was confirmed."
        : `${option.serviceName} delivery is active.`);
      router.refresh();
    } catch {
      setMessage("The Service handoff could not be verified. Try again.");
    } finally {
      locked.current = false;
      setPending(false);
    }
  }

  async function linkExistingService(
    event: FormEvent<HTMLFormElement>,
    serviceKey: string,
    option: WonSaleExistingServiceLinkOption,
  ) {
    event.preventDefault();
    if (locked.current || option.blockerCode !== null) return;
    const data = new FormData(event.currentTarget);
    const input = {
      opportunityKey: status.opportunityKey,
      serviceKey,
      clientServiceKey: String(data.get("clientServiceKey") ?? ""),
      expectedWonVersion: status.wonVersion,
    };
    const fingerprint = `existing-service:${JSON.stringify(input)}`;
    locked.current = true;
    setPending(true);
    setMessage(`Reconciling ${option.serviceName} with the existing Service...`);
    try {
      const result = await linkWonSaleToExistingClientServiceAction({
        ...input,
        operationId: operationId(fingerprint),
      });
      if (!result.ok) {
        setMessage(failureMessage(result.code));
        return;
      }
      attempt.current = null;
      setMessage(result.link.replayed
        ? "The established existing-Service reconciliation was confirmed."
        : `${option.serviceName} was linked to the Won sale without changing delivery.`);
      router.refresh();
    } catch {
      setMessage("The existing-Service reconciliation could not be verified. Try again.");
    } finally {
      locked.current = false;
      setPending(false);
    }
  }

  const confirmedServices = status.services.filter((service) => service.isConfirmedSold);

  return <section className="overflow-hidden rounded-3xl border border-cyan-200 bg-white shadow-sm">
    <header className="bg-[radial-gradient(circle_at_top_right,_#67e8f9,_transparent_34%),linear-gradient(130deg,#083344,#0f172a)] p-6 text-white">
      <p className="text-xs font-black uppercase tracking-[0.18em] text-cyan-100">Won sale to delivery</p>
      <h2 className="mt-2 text-2xl font-black">Confirm what was sold before operational work begins.</h2>
      <p className="mt-2 max-w-3xl text-sm text-cyan-50">Service interests are suggestions only. This explicit decision creates no Service, obligation, Request, or delivery work until an authorized handoff applies an active Playbook.</p>
    </header>

    {!status.evaluationComplete ? <p className="m-6 rounded-xl border border-amber-300 bg-amber-50 p-4 text-sm font-bold text-amber-950">Onboarding evidence is incomplete. Do not rely on this result until the authoritative read is complete.</p> : null}

    {status.decisionOutcome === null ? <div className="grid gap-5 p-6 lg:grid-cols-2">
      <form className="rounded-2xl border border-slate-200 p-5" onSubmit={(event) => recordDecision(event, "services_confirmed")}>
        <h3 className="font-black text-slate-950">Confirm sold Services</h3>
        <p className="mt-2 text-sm text-slate-600">Select only Services explicitly included in the won agreement.</p>
        <fieldset className="mt-4 grid gap-2" disabled={!hydrated || pending}>
          <legend className="sr-only">Sold Services</legend>
          {status.services.map((service) => <label key={service.serviceKey} className="flex items-start gap-3 rounded-xl border border-slate-200 p-3 text-sm font-bold text-slate-800">
            <input className="mt-1" type="checkbox" name="soldServiceKeys" value={service.serviceKey} />
            <span>{service.serviceName}{service.wasSuggested ? <small className="ml-2 rounded-full bg-cyan-50 px-2 py-1 font-bold text-cyan-900">Sales interest</small> : null}</span>
          </label>)}
        </fieldset>
        <button className="mt-5 rounded-xl bg-cyan-800 px-4 py-2.5 text-sm font-black text-white disabled:opacity-50" disabled={!hydrated || pending || !status.evaluationComplete || status.services.length === 0}>{pending ? "Recording..." : "Record sold Services"}</button>
      </form>
      <form className="rounded-2xl border border-slate-200 p-5" onSubmit={(event) => recordDecision(event, "no_onboarding")}>
        <h3 className="font-black text-slate-950">No Service onboarding</h3>
        <p className="mt-2 text-sm text-slate-600">Use this only when the won sale requires no managed Service activation. The immutable decision closes this attention item without creating operational state.</p>
        <button className="mt-5 rounded-xl border border-slate-400 bg-white px-4 py-2.5 text-sm font-black text-slate-800 disabled:opacity-50" disabled={!hydrated || pending || !status.evaluationComplete}>{pending ? "Recording..." : "Confirm no onboarding"}</button>
      </form>
    </div> : null}

    {status.decisionOutcome === "no_onboarding" ? <div className="p-6"><div className="rounded-2xl border border-emerald-200 bg-emerald-50 p-5"><h3 className="font-black text-emerald-950">No Service onboarding required</h3><p className="mt-2 text-sm text-emerald-900">The explicit decision is recorded and this sale has no remaining Service handoff attention.</p></div></div> : null}

    {status.decisionOutcome === "services_confirmed" ? <div className="grid gap-4 p-6 lg:grid-cols-2">{confirmedServices.map((service) => {
      const option = handoffOptions[service.serviceKey] ?? null;
      if (service.handoffCompleted) return <article key={service.serviceKey} className="rounded-2xl border border-emerald-200 bg-emerald-50 p-5"><p className="text-xs font-black uppercase tracking-wide text-emerald-800">Handoff complete</p><h3 className="mt-2 text-lg font-black text-slate-950">{service.serviceName}</h3><p className="mt-2 text-sm text-emerald-900">Delivery was activated from the exact Won lineage and immutable Playbook application.</p></article>;
      if (!option) return <article key={service.serviceKey} className="rounded-2xl border border-amber-200 bg-amber-50 p-5"><h3 className="font-black text-slate-950">{service.serviceName}</h3><p className="mt-2 text-sm text-amber-950">An authorized Sales and Service Delivery owner must complete this handoff.</p></article>;
      if (option.blockerCode === "service_already_current") {
        const existing = existingServiceLinkOptions[service.serviceKey] ?? null;
        if (!existing) return <article key={service.serviceKey} className="rounded-2xl border border-amber-200 bg-amber-50 p-5"><h3 className="font-black text-slate-950">{service.serviceName}</h3><p className="mt-2 text-sm text-amber-950">An authorized Sales and Service Delivery owner must reconcile this existing Service.</p></article>;
        if (existing.blockerCode) return <article key={service.serviceKey} className="rounded-2xl border border-emerald-200 bg-emerald-50 p-5"><h3 className="font-black text-slate-950">{service.serviceName}</h3><p className="mt-2 text-sm text-emerald-900">This sold Service has already been reconciled.</p></article>;
        return <form key={service.serviceKey} className="rounded-2xl border border-amber-300 bg-amber-50 p-5" onSubmit={(event) => linkExistingService(event, service.serviceKey, existing)}>
          <input type="hidden" name="clientServiceKey" value={existing.clientServiceKey} />
          <p className="text-xs font-black uppercase tracking-wide text-amber-800">Existing active Service</p>
          <h3 className="mt-2 text-lg font-black text-slate-950">{existing.serviceName}</h3>
          <dl className="mt-3 grid gap-2 text-sm text-slate-700"><div><dt className="inline font-bold">Status: </dt><dd className="inline">Active</dd></div><div><dt className="inline font-bold">Primary owner: </dt><dd className="inline">{existing.primaryOwnerName}</dd></div><div><dt className="inline font-bold">Started: </dt><dd className="inline">{existing.startedOn}</dd></div></dl>
          <p className="mt-4 text-sm font-bold text-amber-950">Confirming links the Won sale to this Service. It does not change the existing Playbook, owner, dates, obligations, Requests, or history.</p>
          <button className="mt-5 rounded-xl bg-amber-800 px-4 py-2.5 text-sm font-black text-white disabled:opacity-50" disabled={!hydrated || pending}>{pending ? "Confirming..." : "Link sale to existing Service"}</button>
        </form>;
      }
      const blocker = blockerMessage(option);
      if (blocker) return <article key={service.serviceKey} className="rounded-2xl border border-amber-200 bg-amber-50 p-5"><h3 className="font-black text-slate-950">{service.serviceName}</h3><p className="mt-2 text-sm text-amber-950">{blocker}</p></article>;
      return <form key={service.serviceKey} className="rounded-2xl border border-cyan-200 p-5" onSubmit={(event) => completeHandoff(event, service.serviceKey, option)}>
        <p className="text-xs font-black uppercase tracking-wide text-cyan-800">Explicit Service handoff</p>
        <h3 className="mt-2 text-lg font-black text-slate-950">{service.serviceName}</h3>
        <p className="mt-1 text-sm text-slate-600">Active Playbook: {option.playbookName} (version {option.playbookVersion})</p>
        <label className="mt-4 grid gap-1 text-sm font-bold">Primary Service owner<select className={FIELD} name="primaryOwnerKey" required disabled={!hydrated || pending} defaultValue=""><option value="">Choose an owner</option>{option.eligibleOwners.map((owner) => <option key={owner.ownerKey} value={owner.ownerKey}>{owner.displayName} ({owner.role})</option>)}</select></label>
        <label className="mt-3 grid gap-1 text-sm font-bold">First delivery due date<input className={FIELD} type="date" name="firstDueOn" required disabled={!hydrated || pending} /></label>
        <button className="mt-5 rounded-xl bg-cyan-800 px-4 py-2.5 text-sm font-black text-white disabled:opacity-50" disabled={!hydrated || pending}>{pending ? "Starting delivery..." : "Start Service delivery"}</button>
      </form>;
    })}</div> : null}

    {message ? <p role="status" className="mx-6 mb-6 rounded-xl border border-slate-200 bg-slate-50 p-4 text-sm font-bold text-slate-700">{message}</p> : null}
  </section>;
}
