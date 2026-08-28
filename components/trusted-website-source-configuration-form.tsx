"use client";

import { useActionState } from "react";

import {
  configureTrustedWebsiteSource,
  type TrustedWebsiteSourceActionState,
} from "@/app/trusted-website-source-actions";
import type { TrustedWebsiteSourceWorkspace } from "@/lib/trusted-website-source-provisioning";

const TRUSTED_WEBSITE_SCHEMA_VERSION = "atlas.website-lead.v1";

export function TrustedWebsiteSourceConfigurationForm({
  operationId,
  workspace,
}: {
  operationId: string;
  workspace: TrustedWebsiteSourceWorkspace;
}) {
  const [state, action, pending] = useActionState<TrustedWebsiteSourceActionState, FormData>(
    configureTrustedWebsiteSource.bind(
      null, operationId, workspace.targets, workspace.clients, workspace.sources,
    ),
    {},
  );
  return (
    <form action={action} className="mt-5 grid gap-5">
      <fieldset className="grid gap-3 sm:grid-cols-2">
        <legend className="text-sm font-bold">Configuration path</legend>
        <label className="rounded-xl border border-sky-200 bg-white p-4 text-sm font-semibold">
          <input name="mode" value="create" type="radio" defaultChecked className="mr-2" />
          Create a new source
        </label>
        <label className="rounded-xl border border-sky-200 bg-white p-4 text-sm font-semibold">
          <input name="mode" value="update" type="radio" className="mr-2" />
          Reconfigure or rotate a source
        </label>
      </fieldset>
      <label className="grid gap-2 text-sm font-semibold">
        Existing source
        <select name="sourceIndex" defaultValue="" className="rounded-lg border border-slate-300 bg-white p-3 font-normal">
          <option value="">Select only when reconfiguring</option>
          {workspace.sources.map((source, index) => (
            <option key={source.controlKey} value={index}>
              {source.organizationName} / {source.label} / {source.verificationKeyFingerprint}
            </option>
          ))}
        </select>
      </label>
      <label className="grid gap-2 text-sm font-semibold">
        Managed Client and routing owner
        <select name="targetIndex" defaultValue="" required className="rounded-lg border border-slate-300 bg-white p-3 font-normal">
          <option value="" disabled>Select an eligible Sales routing owner</option>
          {workspace.targets.map((target, index) => (
            <option key={target.key} value={index}>
              {target.organizationName} / {target.routingOwnerName}
            </option>
          ))}
        </select>
      </label>
      <label className="grid gap-2 text-sm font-semibold">
        Optional Atlas Client record
        <select name="clientIndex" defaultValue="" className="rounded-lg border border-slate-300 bg-white p-3 font-normal">
          <option value="">Route at Organization level</option>
          {workspace.clients.map((client, index) => (
            <option key={client.key} value={index}>
              {client.organizationName} / {client.clientName}
            </option>
          ))}
        </select>
      </label>
      <div className="grid gap-4 md:grid-cols-2">
        <TextField name="sourceLabel" label="Source label" maxLength={80} />
        <TextField name="externalSystemReference" label="External system identity" maxLength={120} />
        <TextField name="externalSiteReference" label="Sites Studio Site reference" maxLength={160} />
        <TextField name="externalFormReference" label="Optional form reference" maxLength={120} required={false} />
      </div>
      <label className="grid gap-2 text-sm font-semibold">
        Accepted schema version
        <input name="acceptedSchemaVersion" value={TRUSTED_WEBSITE_SCHEMA_VERSION} readOnly className="rounded-lg border border-slate-300 bg-slate-100 p-3 font-mono text-sm font-normal" />
      </label>
      <label className="grid gap-2 text-sm font-semibold">
        Ed25519 public verification key
        <textarea name="verificationPublicKey" rows={3} required spellCheck={false} autoComplete="off" className="rounded-lg border border-slate-300 bg-white p-3 font-mono text-sm font-normal" />
        <span className="text-xs font-normal text-slate-600">
          Canonical Base64 for the raw 32-byte public key only. Never enter a private signing key.
        </span>
      </label>
      <div className="grid gap-4 md:grid-cols-2 lg:grid-cols-4">
        <label className="grid gap-2 text-sm font-semibold">
          Source state
          <select name="status" defaultValue="active" className="rounded-lg border border-slate-300 bg-white p-3 font-normal">
            <option value="active">Active</option>
            <option value="inactive">Inactive</option>
          </select>
        </label>
        <NumberField name="replayWindowSeconds" label="Replay window (seconds)" value={300} min={60} max={900} />
        <NumberField name="maxBodyBytes" label="Maximum body bytes" value={16384} min={1024} max={32768} />
        <NumberField name="followUpDays" label="Follow-up days" value={1} min={0} max={30} />
      </div>
      {state.message ? (
        <p role="status" className={`rounded-lg p-3 text-sm ${state.success ? "bg-emerald-50 text-emerald-900" : "bg-red-50 text-red-800"}`}>
          {state.message}
        </p>
      ) : null}
      {state.sourceKey ? (
        <div className="rounded-xl border-2 border-amber-400 bg-amber-50 p-4">
          <p className="font-bold text-amber-950">One-time Sites Studio source key</p>
          <code className="mt-2 block [overflow-wrap:anywhere] rounded-lg bg-white p-3 text-xs text-slate-900">{state.sourceKey}</code>
          <p className="mt-2 text-xs text-amber-900">This public source identifier will not be shown again. It is not a private signing key.</p>
        </div>
      ) : null}
      <button disabled={pending} className="w-fit rounded-lg bg-sky-800 px-4 py-2.5 font-bold text-white disabled:opacity-60">
        {pending ? "Configuring…" : "Configure trusted source"}
      </button>
    </form>
  );
}

function TextField({ name, label, maxLength, required = true }: {
  name: string; label: string; maxLength: number; required?: boolean;
}) {
  return <label className="grid gap-2 text-sm font-semibold">{label}<input name={name} maxLength={maxLength} required={required} className="rounded-lg border border-slate-300 bg-white p-3 font-normal" /></label>;
}

function NumberField({ name, label, value, min, max }: {
  name: string; label: string; value: number; min: number; max: number;
}) {
  return <label className="grid gap-2 text-sm font-semibold">{label}<input name={name} type="number" defaultValue={value} min={min} max={max} required className="rounded-lg border border-slate-300 bg-white p-3 font-normal" /></label>;
}
