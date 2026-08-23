"use client";

import Link from "next/link";
import { useRef, useState, useSyncExternalStore } from "react";
import { useRouter } from "next/navigation";

import {
  activateServiceDeliveryPlaybookVersionAction,
  applyServiceDeliveryPlaybookAction,
  createServiceDeliveryPlaybookDraftAction,
  replaceServiceDeliveryPlaybookDraftAction,
} from "@/app/service-delivery-playbook-actions";
import { StatusBadge } from "@/components/clients/read-workspace";
import type {
  PlaybookApplicationOptions,
  PlaybookObligationTemplate,
  PlaybookRequestTemplate,
  PlaybookRole,
  ServiceDeliveryPlaybookVersion,
} from "@/lib/service-delivery-playbooks";

type Attempt = { fingerprint: string; operationId: string };
type ActionResult = { ok: boolean; code?: string };

const fieldClass = "min-w-0 w-full rounded-lg border border-slate-300 bg-white px-3 py-2.5 text-sm text-slate-950 disabled:bg-slate-100 disabled:text-slate-500";
const primaryButton = "rounded-lg bg-cyan-800 px-4 py-2.5 text-sm font-bold text-white disabled:cursor-not-allowed disabled:opacity-50";
const secondaryButton = "rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-bold text-slate-800 disabled:cursor-not-allowed disabled:opacity-50";

const ERROR_MESSAGES: Record<string, string> = {
  NOT_AUTHORIZED: "You are not authorized to manage this delivery Playbook.",
  SERVICE_PLAYBOOK_INVALID_INPUT: "Review the Playbook details and try again.",
  SERVICE_PLAYBOOK_INVALID_TEMPLATES: "Each template needs a unique key, valid details, and one shared responsible role.",
  SERVICE_PLAYBOOK_SERVICE_INACTIVE: "Activate the Service before creating or activating its delivery Playbook.",
  SERVICE_PLAYBOOK_DRAFT_EXISTS: "A draft already exists. Refresh to continue editing it.",
  SERVICE_PLAYBOOK_OPERATION_CONFLICT: "This request conflicts with an earlier attempt. Review the details and try again.",
  SERVICE_PLAYBOOK_STALE_VERSION: "This Playbook changed after the page loaded. Refresh before trying again.",
  SERVICE_PLAYBOOK_VERSION_IMMUTABLE: "Active and retired versions are immutable. Create a new draft to make changes.",
  SERVICE_PLAYBOOK_INVALID_STATE: "That Playbook action is no longer available. Refresh and review its current state.",
  SERVICE_PLAYBOOK_TEMPLATES_REQUIRED: "Add and save at least one delivery obligation before activation.",
  SERVICE_PLAYBOOK_FIRST_DUE_INVALID: "Choose a first delivery date within the allowed planning window.",
  SERVICE_PLAYBOOK_ALREADY_APPLIED: "That Client already has this Service or delivery Playbook.",
};

function useCommand() {
  const router = useRouter();
  const hydrated = useSyncExternalStore(() => () => {}, () => true, () => false);
  const locked = useRef(false);
  const attempt = useRef<Attempt | null>(null);
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState("");
  const [success, setSuccess] = useState(false);

  async function run<T extends ActionResult>(
    fingerprint: string,
    invoke: (operationId: string) => Promise<T>,
    successMessage: (result: T) => string,
  ) {
    if (locked.current) return;
    locked.current = true;
    setPending(true);
    setSuccess(false);
    setMessage("Saving...");
    if (!attempt.current || attempt.current.fingerprint !== fingerprint) {
      attempt.current = { fingerprint, operationId: crypto.randomUUID() };
    }
    try {
      const result = await invoke(attempt.current.operationId);
      setSuccess(result.ok);
      if (result.ok) {
        attempt.current = null;
        setMessage(successMessage(result));
        router.refresh();
      } else {
        setMessage(ERROR_MESSAGES[result.code ?? ""]
          ?? "The Playbook request could not be completed. Please try again.");
      }
    } catch {
      setMessage("The Playbook request could not be completed. Please try again.");
    } finally {
      locked.current = false;
      setPending(false);
    }
  }

  return { hydrated, pending, message, success, run };
}

function ResultMessage({ message, success }: { message: string; success: boolean }) {
  return message ? (
    <p role="status" aria-live="polite" className={success ? "text-sm font-semibold text-emerald-800" : "text-sm font-semibold text-slate-700"}>
      {message}
    </p>
  ) : null;
}

function canonical(value: string): string {
  return value.normalize("NFKC").trim();
}

function CreateDraft({ serviceCode }: { serviceCode: string }) {
  const command = useCommand();
  return (
    <section className="rounded-2xl border border-cyan-200 bg-gradient-to-br from-cyan-50 to-white p-5 shadow-sm">
      <p className="text-xs font-bold uppercase tracking-[0.18em] text-cyan-800">Start the delivery system</p>
      <h2 className="mt-2 text-xl font-bold text-slate-950">Create a versioned Playbook</h2>
      <p className="mt-2 max-w-3xl text-sm leading-6 text-slate-600">
        A draft keeps operating details reviewable before they become the repeatable delivery standard for new Client Services.
      </p>
      <form className="mt-5 grid gap-4 lg:grid-cols-2" onSubmit={(event) => {
        event.preventDefault();
        const form = new FormData(event.currentTarget);
        const input = {
          serviceCode,
          name: canonical(String(form.get("name") ?? "")),
          description: canonical(String(form.get("description") ?? "")) || null,
        };
        void command.run(JSON.stringify(input), (operationId) => (
          createServiceDeliveryPlaybookDraftAction({ ...input, operationId })
        ), (result) => result.ok && result.playbook.replayed
          ? "The earlier draft creation was safely replayed."
          : "Draft Playbook created.");
      }}>
        <label className="grid gap-1 text-sm font-bold">Playbook name
          <input name="name" required maxLength={160} className={fieldClass} disabled={!command.hydrated || command.pending} />
        </label>
        <label className="grid gap-1 text-sm font-bold lg:col-span-2">Purpose and operating context
          <textarea name="description" rows={3} maxLength={2_000} className={fieldClass} disabled={!command.hydrated || command.pending} />
        </label>
        <div className="flex flex-wrap items-center gap-3 lg:col-span-2">
          <button className={primaryButton} disabled={!command.hydrated || command.pending}>Create draft Playbook</button>
          <ResultMessage message={command.message} success={command.success} />
        </div>
      </form>
    </section>
  );
}

type EditableObligation = PlaybookObligationTemplate & { localKey: string };
type EditableRequest = PlaybookRequestTemplate & { localKey: string };

function DraftEditor({ version }: { version: ServiceDeliveryPlaybookVersion }) {
  const command = useCommand();
  const nextKey = useRef(100);
  const initialRole = version.obligationTemplates[0]?.responsibleRole
    ?? version.requestTemplates[0]?.responsibleRole ?? "owner";
  const seededObligations: PlaybookObligationTemplate[] = version.obligationTemplates.length
    ? version.obligationTemplates
    : [{
      familyCode: "first_delivery",
      title: "First delivery checkpoint",
      instructions: null,
      scheduleType: "one_time",
      firstDueOffsetDays: 0,
      completionEvidenceRequired: true,
      responsibleRole: initialRole,
      displayOrder: 1,
    }];
  const [name, setName] = useState(version.name);
  const [description, setDescription] = useState(version.description ?? "");
  const [role, setRole] = useState<PlaybookRole>(initialRole);
  const [obligations, setObligations] = useState<EditableObligation[]>(() => (
    seededObligations.map((item, index) => ({ ...item, localKey: `obligation-${index}` }))
  ));
  const [requests, setRequests] = useState<EditableRequest[]>(() => (
    version.requestTemplates.map((item, index) => ({ ...item, localKey: `request-${index}` }))
  ));

  function updateObligation(index: number, patch: Partial<EditableObligation>) {
    setObligations((current) => current.map((item, itemIndex) => itemIndex === index ? { ...item, ...patch } : item));
  }

  function updateRequest(index: number, patch: Partial<EditableRequest>) {
    setRequests((current) => current.map((item, itemIndex) => itemIndex === index ? { ...item, ...patch } : item));
  }

  function actionInput() {
    return {
      serviceCode: version.serviceCode,
      playbookKey: version.playbookKey,
      expectedRevision: version.revision,
      name: canonical(name),
      description: canonical(description) || null,
      obligationTemplates: obligations.map((item, index) => ({
        familyCode: item.familyCode,
        title: canonical(item.title),
        instructions: canonical(item.instructions ?? "") || null,
        scheduleType: item.scheduleType,
        firstDueOffsetDays: item.firstDueOffsetDays,
        completionEvidenceRequired: true as const,
        responsibleRole: role,
        displayOrder: index + 1,
      })),
      requestTemplates: requests.map((item, index) => ({
        familyCode: item.familyCode,
        kind: item.kind,
        title: canonical(item.title),
        instructions: canonical(item.instructions),
        channel: item.channel,
        sensitivity: item.sensitivity,
        firstDueOffsetDays: item.firstDueOffsetDays,
        responsibleRole: role,
        displayOrder: index + 1,
      })),
    };
  }

  const disabled = !command.hydrated || command.pending;
  return (
    <section className="rounded-2xl border border-amber-200 bg-amber-50/40 p-5 shadow-sm">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <p className="text-xs font-bold uppercase tracking-[0.18em] text-amber-800">Working draft</p>
          <h2 className="mt-2 text-xl font-bold">Version {version.version}</h2>
          <p className="mt-1 text-sm text-slate-600">Revision {version.revision}. Saving replaces this draft configuration atomically.</p>
        </div>
        <StatusBadge value="draft" warning />
      </div>

      <form className="mt-5 space-y-6" onSubmit={(event) => {
        event.preventDefault();
        const input = actionInput();
        void command.run(JSON.stringify(input), (operationId) => (
          replaceServiceDeliveryPlaybookDraftAction({ ...input, operationId })
        ), (result) => result.ok && result.playbook.replayed
          ? "The earlier draft save was safely replayed."
          : "Draft Playbook saved.");
      }}>
        <div className="grid gap-4 lg:grid-cols-2">
          <label className="grid gap-1 text-sm font-bold">Playbook name
            <input value={name} onChange={(event) => setName(event.target.value)} required maxLength={160} className={fieldClass} disabled={disabled} />
          </label>
          <label className="grid gap-1 text-sm font-bold">Responsible role for every generated item
            <select value={role} onChange={(event) => setRole(event.target.value as PlaybookRole)} className={fieldClass} disabled={disabled}>
              <option value="owner">Owner</option>
              <option value="administrator">Administrator</option>
            </select>
          </label>
          <label className="grid gap-1 text-sm font-bold lg:col-span-2">Purpose and operating context
            <textarea value={description} onChange={(event) => setDescription(event.target.value)} rows={3} maxLength={2_000} className={fieldClass} disabled={disabled} />
          </label>
        </div>

        <div className="space-y-3">
          <div className="flex flex-wrap items-end justify-between gap-3">
            <div>
              <h3 className="text-lg font-bold">Delivery obligations</h3>
              <p className="text-sm text-slate-600">At least one is required. Completion always requires a nonblank evidence summary.</p>
            </div>
            <button type="button" className={secondaryButton} disabled={disabled || obligations.length >= 50} onClick={() => {
              const key = `obligation-new-${nextKey.current++}`;
              setObligations((current) => [...current, {
                localKey: key, familyCode: "", title: "", instructions: null,
                scheduleType: "one_time", firstDueOffsetDays: 0,
                completionEvidenceRequired: true, responsibleRole: role,
                displayOrder: current.length + 1,
              }]);
            }}>Add obligation</button>
          </div>
          {obligations.map((item, index) => (
            <fieldset key={item.localKey} className="grid gap-3 rounded-xl border border-slate-200 bg-white p-4 lg:grid-cols-4">
              <legend className="px-1 text-sm font-bold text-slate-700">Obligation {index + 1}</legend>
              <label className="grid gap-1 text-sm font-semibold">Template key
                <input aria-label={`Obligation ${index + 1} template key`} value={item.familyCode} onChange={(event) => updateObligation(index, { familyCode: event.target.value })} pattern="[a-z][a-z0-9_]*" maxLength={40} required className={fieldClass} disabled={disabled} />
              </label>
              <label className="grid gap-1 text-sm font-semibold lg:col-span-2">Operator-facing title
                <input aria-label={`Obligation ${index + 1} title`} value={item.title} onChange={(event) => updateObligation(index, { title: event.target.value })} maxLength={160} required className={fieldClass} disabled={disabled} />
              </label>
              <label className="grid gap-1 text-sm font-semibold">Cadence
                <select aria-label={`Obligation ${index + 1} cadence`} value={item.scheduleType} onChange={(event) => updateObligation(index, { scheduleType: event.target.value as EditableObligation["scheduleType"] })} className={fieldClass} disabled={disabled}>
                  <option value="one_time">One time</option><option value="weekly">Weekly</option><option value="monthly">Monthly</option>
                </select>
              </label>
              <label className="grid gap-1 text-sm font-semibold lg:col-span-3">Delivery instructions (optional)
                <textarea aria-label={`Obligation ${index + 1} instructions`} value={item.instructions ?? ""} onChange={(event) => updateObligation(index, { instructions: event.target.value })} rows={2} maxLength={1_000} className={fieldClass} disabled={disabled} />
              </label>
              <label className="grid gap-1 text-sm font-semibold">Days after first delivery date
                <input aria-label={`Obligation ${index + 1} due offset`} type="number" min={0} max={3_650} value={item.firstDueOffsetDays} onChange={(event) => updateObligation(index, { firstDueOffsetDays: Number(event.target.value) })} required className={fieldClass} disabled={disabled} />
              </label>
              <div className="flex items-end justify-between gap-3 lg:col-span-4">
                <p className="text-xs font-semibold text-emerald-800">Evidence summary required</p>
                <button type="button" className={secondaryButton} disabled={disabled || obligations.length === 1} onClick={() => setObligations((current) => current.filter((_, itemIndex) => itemIndex !== index))}>Remove obligation</button>
              </div>
            </fieldset>
          ))}
        </div>

        <div className="space-y-3">
          <div className="flex flex-wrap items-end justify-between gap-3">
            <div>
              <h3 className="text-lg font-bold">Client Requests</h3>
              <p className="text-sm text-slate-600">Optional one-time Requests are recorded in Atlas; no message is sent automatically.</p>
            </div>
            <button type="button" className={secondaryButton} disabled={disabled || requests.length >= 25} onClick={() => {
              const key = `request-new-${nextKey.current++}`;
              setRequests((current) => [...current, {
                localKey: key, familyCode: "", kind: "information", title: "",
                instructions: "", channel: "email", sensitivity: "standard",
                firstDueOffsetDays: 0, responsibleRole: role, displayOrder: current.length + 1,
              }]);
            }}>Add Client Request</button>
          </div>
          {requests.length === 0 ? <p className="rounded-xl border border-dashed border-slate-300 bg-white p-4 text-sm text-slate-600">No Client Requests will be generated by this version.</p> : null}
          {requests.map((item, index) => (
            <fieldset key={item.localKey} className="grid gap-3 rounded-xl border border-slate-200 bg-white p-4 lg:grid-cols-4">
              <legend className="px-1 text-sm font-bold text-slate-700">Client Request {index + 1}</legend>
              <label className="grid gap-1 text-sm font-semibold">Template key
                <input aria-label={`Request ${index + 1} template key`} value={item.familyCode} onChange={(event) => updateRequest(index, { familyCode: event.target.value })} pattern="[a-z][a-z0-9_]*" maxLength={40} required className={fieldClass} disabled={disabled} />
              </label>
              <label className="grid gap-1 text-sm font-semibold lg:col-span-2">Client-facing title
                <input aria-label={`Request ${index + 1} title`} value={item.title} onChange={(event) => updateRequest(index, { title: event.target.value })} maxLength={200} required className={fieldClass} disabled={disabled} />
              </label>
              <label className="grid gap-1 text-sm font-semibold">Kind
                <select aria-label={`Request ${index + 1} kind`} value={item.kind} onChange={(event) => updateRequest(index, { kind: event.target.value as EditableRequest["kind"] })} className={fieldClass} disabled={disabled}>
                  <option value="information">Information</option><option value="asset">Asset</option><option value="document">Document</option><option value="approval">Approval</option><option value="confirmation">Confirmation</option>
                </select>
              </label>
              <label className="grid gap-1 text-sm font-semibold lg:col-span-4">Safe instructions
                <textarea aria-label={`Request ${index + 1} instructions`} value={item.instructions} onChange={(event) => updateRequest(index, { instructions: event.target.value })} rows={3} maxLength={4_000} required className={fieldClass} disabled={disabled} />
              </label>
              <label className="grid gap-1 text-sm font-semibold">Channel
                <select aria-label={`Request ${index + 1} channel`} value={item.channel} onChange={(event) => updateRequest(index, { channel: event.target.value as EditableRequest["channel"] })} className={fieldClass} disabled={disabled}>
                  <option value="email">Email</option><option value="phone">Phone</option><option value="meeting">Meeting</option><option value="other">Other</option>
                </select>
              </label>
              <label className="grid gap-1 text-sm font-semibold">Sensitivity
                <select aria-label={`Request ${index + 1} sensitivity`} value={item.sensitivity} onChange={(event) => updateRequest(index, { sensitivity: event.target.value as EditableRequest["sensitivity"] })} className={fieldClass} disabled={disabled}>
                  <option value="standard">Standard</option><option value="restricted">Restricted</option>
                </select>
              </label>
              <label className="grid gap-1 text-sm font-semibold">Days after first delivery date
                <input aria-label={`Request ${index + 1} due offset`} type="number" min={0} max={3_650} value={item.firstDueOffsetDays} onChange={(event) => updateRequest(index, { firstDueOffsetDays: Number(event.target.value) })} required className={fieldClass} disabled={disabled} />
              </label>
              <div className="flex items-end justify-end">
                <button type="button" className={secondaryButton} disabled={disabled} onClick={() => setRequests((current) => current.filter((_, itemIndex) => itemIndex !== index))}>Remove Request</button>
              </div>
            </fieldset>
          ))}
        </div>

        <div className="flex flex-wrap items-center gap-3 border-t border-amber-200 pt-5">
          <button className={primaryButton} disabled={disabled}>Save draft configuration</button>
          <ResultMessage message={command.message} success={command.success} />
        </div>
      </form>
      <ActivateVersion version={version} disabledByEditor={command.pending} />
    </section>
  );
}

function ActivateVersion({ version, disabledByEditor }: {
  version: ServiceDeliveryPlaybookVersion;
  disabledByEditor: boolean;
}) {
  const command = useCommand();
  const disabled = !command.hydrated || command.pending || disabledByEditor;
  return (
    <details className="mt-5 rounded-xl border border-emerald-200 bg-emerald-50 p-4">
      <summary className="cursor-pointer text-sm font-bold text-emerald-900">Review and activate version {version.version}</summary>
      <p className="mt-2 max-w-3xl text-sm leading-6 text-emerald-950">
        Activation makes this version immutable and retires the previous active version. It does not rewrite existing Client Services.
      </p>
      <div className="mt-3 flex flex-wrap items-center gap-3">
        <button type="button" className={primaryButton} disabled={disabled} onClick={() => {
          const input = {
            serviceCode: version.serviceCode,
            playbookKey: version.playbookKey,
            expectedRevision: version.revision,
          };
          void command.run(JSON.stringify(input), (operationId) => (
            activateServiceDeliveryPlaybookVersionAction({ ...input, operationId })
          ), (result) => result.ok && result.playbook.replayed
            ? "The earlier activation was safely replayed."
            : "Playbook version activated.");
        }}>Activate this version</button>
        <ResultMessage message={command.message} success={command.success} />
      </div>
    </details>
  );
}

function ApplyVersion({ version, options }: {
  version: ServiceDeliveryPlaybookVersion;
  options: PlaybookApplicationOptions;
}) {
  const command = useCommand();
  const role = version.obligationTemplates[0]?.responsibleRole
    ?? version.requestTemplates[0]?.responsibleRole;
  const owners = options.owners.filter((owner) => owner.role === role);
  const disabled = !command.hydrated || command.pending;
  return (
    <section className="rounded-2xl border border-cyan-200 bg-slate-950 p-5 text-white shadow-sm">
      <p className="text-xs font-bold uppercase tracking-[0.18em] text-cyan-300">Apply the standard</p>
      <h2 className="mt-2 text-xl font-bold">Launch a Client Service from version {version.version}</h2>
      <p className="mt-2 max-w-3xl text-sm leading-6 text-slate-300">
        One authoritative transaction creates and activates the Client Service, assigns its owner, and creates every obligation and Client Request in this version.
      </p>
      {options.clients.length === 0 ? (
        <p className="mt-4 rounded-xl border border-slate-700 bg-slate-900 p-4 text-sm text-slate-300">No active Clients are currently eligible for this Service.</p>
      ) : owners.length === 0 ? (
        <p className="mt-4 rounded-xl border border-amber-500/50 bg-amber-950/40 p-4 text-sm text-amber-100">An active {role === "administrator" ? "Administrator" : "Owner"} is required before this version can be applied.</p>
      ) : (
        <form className="mt-5 grid gap-4 lg:grid-cols-3" onSubmit={(event) => {
          event.preventDefault();
          const form = new FormData(event.currentTarget);
          const client = options.clients[Number(form.get("client"))];
          const owner = owners[Number(form.get("owner"))];
          const firstDueOn = String(form.get("firstDueOn") ?? "");
          if (!client || !owner) return;
          const input = {
            serviceCode: version.serviceCode,
            playbookKey: version.playbookKey,
            expectedRevision: version.revision,
            clientKey: client.clientKey,
            primaryOwnerKey: owner.ownerKey,
            firstDueOn,
          };
          void command.run(JSON.stringify(input), (operationId) => (
            applyServiceDeliveryPlaybookAction({ ...input, operationId })
          ), (result) => {
            if (!result.ok) return "";
            return result.application.replayed
              ? "The earlier Playbook application was safely replayed."
              : `Client Service launched with ${result.application.obligationCount} obligations and ${result.application.requestCount} Client Requests.`;
          });
        }}>
          <label className="grid gap-1 text-sm font-bold">Client
            <select name="client" defaultValue="0" className={fieldClass} disabled={disabled}>
              {options.clients.map((client, index) => <option key={client.clientKey} value={index}>{client.name}</option>)}
            </select>
          </label>
          <label className="grid gap-1 text-sm font-bold">Primary owner
            <select name="owner" defaultValue="0" className={fieldClass} disabled={disabled}>
              {owners.map((owner, index) => <option key={owner.ownerKey} value={index}>{owner.displayName} ({owner.role === "owner" ? "Owner" : "Administrator"})</option>)}
            </select>
          </label>
          <label className="grid gap-1 text-sm font-bold">First delivery date
            <input name="firstDueOn" type="date" required className={fieldClass} disabled={disabled} />
          </label>
          <div className="flex flex-wrap items-center gap-3 lg:col-span-3">
            <button className="rounded-lg bg-cyan-300 px-4 py-2.5 text-sm font-bold text-slate-950 disabled:opacity-50" disabled={disabled}>Apply Playbook and launch Service</button>
            <ResultMessage message={command.message} success={command.success} />
          </div>
        </form>
      )}
    </section>
  );
}

function VersionHistory({ versions }: { versions: ServiceDeliveryPlaybookVersion[] }) {
  const immutable = versions.filter((version) => version.state !== "draft");
  if (immutable.length === 0) return null;
  return (
    <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
      <h2 className="text-lg font-bold">Immutable version history</h2>
      <div className="mt-4 grid gap-3 lg:grid-cols-2">
        {immutable.map((version) => (
          <article key={version.playbookKey} className="rounded-xl border border-slate-200 bg-slate-50 p-4">
            <div className="flex items-start justify-between gap-3">
              <div><h3 className="font-bold">Version {version.version}: {version.name}</h3><p className="mt-1 text-xs text-slate-500">Revision {version.revision}</p></div>
              <StatusBadge value={version.state} warning={version.state === "retired"} />
            </div>
            <p className="mt-3 text-sm leading-6 text-slate-600">{version.description ?? "No operating context recorded."}</p>
            <p className="mt-3 text-sm font-semibold text-slate-700">{version.obligationTemplates.length} obligations / {version.requestTemplates.length} Client Requests</p>
          </article>
        ))}
      </div>
    </section>
  );
}

export function ServiceDeliveryPlaybookWorkspace({ serviceCode, versions, applicationOptions }: {
  serviceCode: string;
  versions: ServiceDeliveryPlaybookVersion[];
  applicationOptions: PlaybookApplicationOptions | null;
}) {
  const draft = versions.find((version) => version.state === "draft");
  const active = versions.find((version) => version.state === "active");
  return (
    <div className="space-y-5">
      <nav aria-label="Breadcrumb" className="text-sm font-semibold text-slate-600">
        <Link href="/services" className="hover:text-cyan-800 hover:underline">Service Catalog</Link>
        <span aria-hidden="true"> / </span><span>Delivery Playbook</span>
      </nav>
      {draft ? <DraftEditor version={draft} /> : <CreateDraft serviceCode={serviceCode} />}
      {active && applicationOptions ? <ApplyVersion version={active} options={applicationOptions} /> : null}
      <VersionHistory versions={versions} />
    </div>
  );
}
