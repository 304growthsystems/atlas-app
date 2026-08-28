"use client";

import { useActionState } from "react";

import {
  issueInitialClientAccessInvitation,
  type InitialClientAccessIssueState,
} from "@/app/initial-client-access-actions";
import type { InitialClientAccessCandidate } from "@/lib/initial-client-access";

export function InitialClientAccessIssueForm({
  operationId,
  candidates,
}: {
  operationId: string;
  candidates: readonly InitialClientAccessCandidate[];
}) {
  const [state, formAction, pending] = useActionState<InitialClientAccessIssueState, FormData>(
    issueInitialClientAccessInvitation.bind(null, operationId, candidates),
    {},
  );
  return (
    <form action={formAction} className="mt-5 grid gap-4">
      <label className="grid gap-2 text-sm font-semibold">
        Managed Client
        <select name="candidateIndex" defaultValue="" required className="rounded-lg border border-slate-300 bg-white p-3 font-normal">
          <option value="" disabled>Select a provisioned Client</option>
          {candidates.map((candidate, index) => (
            <option key={candidate.key} value={index}>
              {candidate.organizationName} / Owner {candidate.ownerStatus.replaceAll("_", " ")}
            </option>
          ))}
        </select>
      </label>
      <label className="grid gap-2 text-sm font-semibold">
        Fixed invitation role
        <select name="invitedRole" defaultValue="owner" required className="rounded-lg border border-slate-300 bg-white p-3 font-normal">
          <option value="owner">Initial Owner (prepared email)</option>
          <option value="administrator">Initial Administrator</option>
        </select>
      </label>
      <label className="grid gap-2 text-sm font-semibold">
        Administrator email, only when Administrator is selected
        <input name="administratorEmail" type="email" maxLength={320} autoComplete="off" className="rounded-lg border border-slate-300 bg-white p-3 font-normal" />
      </label>
      <p className="text-xs text-slate-600">
        The invitation expires in seven days. Atlas does not send email; secure manual delivery is required.
      </p>
      {state.message ? (
        <p role="status" className={`rounded-lg p-3 text-sm ${state.success ? "bg-emerald-50 text-emerald-900" : "bg-red-50 text-red-800"}`}>
          {state.message}
        </p>
      ) : null}
      {state.invitationUrl ? (
        <label className="grid gap-2 rounded-xl border border-emerald-300 bg-emerald-50 p-4 text-sm font-bold text-emerald-950">
          One-time invitation link
          <input aria-label="One-time invitation link" readOnly value={state.invitationUrl} className="rounded-lg border border-emerald-300 bg-white p-3 font-mono text-xs font-normal" />
          <span className="font-normal">Copy it now. Refreshing or replaying this action will not reveal it again.</span>
        </label>
      ) : null}
      <button disabled={pending || candidates.length === 0} className="w-fit rounded-lg bg-amber-700 px-4 py-2.5 font-bold text-white disabled:opacity-60">
        {pending ? "Issuing…" : "Issue one-time invitation"}
      </button>
    </form>
  );
}
