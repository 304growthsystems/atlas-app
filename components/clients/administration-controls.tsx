"use client";

import { useEffect, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  archiveClientAction,
  createClientAction,
  restoreClientAction,
  setClientAccountOwnerAction,
  updateClientIdentityAction,
  type ClientActionResult,
} from "@/app/client-actions";
import {
  addClientContactPurposeAction,
  addClientLocationPurposeAction,
  archiveClientContactAction,
  archiveClientLocationAction,
  createClientContactAction,
  createClientLocationAction,
  removeClientContactPurposeAction,
  removeClientLocationPurposeAction,
  setClientPrimaryContactAction,
  setClientPrimaryLocationAction,
  updateClientContactAction,
  updateClientLocationAction,
  type ClientContactActionResult,
  type ClientLocationActionResult,
} from "@/app/client-resource-actions";
import {
  activateClientServiceAction,
  createClientServiceFromCatalogAction,
  endClientServiceAction,
  pauseClientServiceAction,
  resumeClientServiceAction,
  setClientServiceOwnerAction,
  type ClientServiceActionResult,
  type CatalogClientServiceAssignmentActionResult,
} from "@/app/client-service-actions";
import type { ClientAccountOwnerOption, ClientRow } from "@/lib/client-access";
import type {
  ClientContactPurpose,
  ClientContactRow,
  ClientLocationPurpose,
  ClientLocationRow,
} from "@/lib/client-resources";
import type { ClientServiceOwnerOption, ClientServiceRow } from "@/lib/client-services";
import type { ServiceCatalogRow } from "@/lib/service-definitions";

type Result = ClientActionResult | ClientContactActionResult
  | ClientLocationActionResult | ClientServiceActionResult
  | CatalogClientServiceAssignmentActionResult;
type Attempt = { fingerprint: string; operationId: string };

const inputClass = "min-w-0 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-950 disabled:bg-slate-100 disabled:text-slate-600";
const primaryButton = "rounded-lg bg-red-700 px-3 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:opacity-50";
const secondaryButton = "rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-bold text-slate-800 disabled:cursor-not-allowed disabled:opacity-50";
const dangerButton = "rounded-lg border border-red-300 bg-white px-3 py-2 text-sm font-bold text-red-800 disabled:cursor-not-allowed disabled:opacity-50";
const detailsClass = "rounded-xl border border-slate-200 bg-slate-50 p-4";

const ERROR_MESSAGES: Record<string, string> = {
  NOT_AUTHORIZED: "You are not authorized to perform this action.",
  CLIENT_NOT_FOUND: "This Client is no longer available.",
  CLIENT_INVALID_INPUT: "Review the Client information and try again.",
  CLIENT_NAME_CONFLICT: "A Client with that name already exists.",
  CLIENT_ACCOUNT_OWNER_INVALID: "Select an eligible active account owner.",
  CLIENT_OPERATION_CONFLICT: "This request conflicts with an earlier attempt. Review the form and try again.",
  CLIENT_ACTIVE_SERVICE_BLOCK: "This Client cannot be archived while it has a service that has not ended.",
  CLIENT_NO_CHANGE: "No Client changes were detected.",
  CLIENT_CONTACT_INVALID_INPUT: "Review the Contact information and try again.",
  CLIENT_CONTACT_INVALID_EMAIL: "Enter a valid email address.",
  CLIENT_CONTACT_INVALID_PHONE: "Enter a valid phone number.",
  CLIENT_CONTACT_PURPOSE_INVALID: "Select a supported Contact purpose.",
  CLIENT_CONTACT_PRIMARY_COMMAND_REQUIRED: "Use Set primary to change the primary Contact.",
  CLIENT_CONTACT_CLIENT_NOT_ACTIVE: "Contacts cannot be changed for an archived Client.",
  CLIENT_CONTACT_NOT_FOUND: "This Contact is no longer available.",
  CLIENT_CONTACT_PRIMARY_CONFLICT: "The primary Contact changed. Refresh and try again.",
  CLIENT_CONTACT_PRIMARY_COMPATIBILITY_BLOCK: "This Contact cannot become primary because of linked advertiser records.",
  CLIENT_CONTACT_PRIMARY_ARCHIVE_BLOCK: "Choose another primary Contact before archiving this one.",
  CLIENT_CONTACT_OPERATION_CONFLICT: "This Contact request conflicts with an earlier attempt. Review it and try again.",
  CLIENT_CONTACT_NO_CHANGE: "No Contact changes were detected.",
  CLIENT_LOCATION_INVALID_INPUT: "Review the Location information and try again.",
  CLIENT_LOCATION_PURPOSE_INVALID: "Select a supported Location purpose.",
  CLIENT_LOCATION_PRIMARY_COMMAND_REQUIRED: "Use Set primary to change the primary Location.",
  CLIENT_LOCATION_CLIENT_NOT_ACTIVE: "Locations cannot be changed for an archived Client.",
  CLIENT_LOCATION_NOT_FOUND: "This Location is no longer available.",
  CLIENT_LOCATION_PRIMARY_CONFLICT: "The primary Location changed. Refresh and try again.",
  CLIENT_LOCATION_PRIMARY_COMPATIBILITY_BLOCK: "This Location cannot become primary because of linked advertiser records.",
  CLIENT_LOCATION_PRIMARY_ARCHIVE_BLOCK: "Choose another primary Location before archiving this one.",
  CLIENT_LOCATION_OPERATION_CONFLICT: "This Location request conflicts with an earlier attempt. Review it and try again.",
  CLIENT_LOCATION_NO_CHANGE: "No Location changes were detected.",
  CLIENT_SERVICE_NOT_FOUND: "This Client Service is no longer available.",
  CLIENT_SERVICE_INVALID_INPUT: "Review the Client Service information and try again.",
  CLIENT_SERVICE_ALREADY_CURRENT: "That Service is already current for this Client.",
  CLIENT_SERVICE_INVALID_STATE: "That lifecycle change is not available from the current status.",
  CLIENT_SERVICE_OWNER_INVALID: "Select an eligible active Service owner.",
  CLIENT_SERVICE_OWNER_REQUIRED: "Assign an active Service owner before activating or resuming this Service.",
  CLIENT_SERVICE_DEFINITION_INACTIVE: "This Service Definition is no longer active, so the Service cannot be activated or resumed.",
  CLIENT_SERVICE_CLIENT_INACTIVE: "Restore the Client before activating or resuming this Service.",
  CLIENT_SERVICE_NO_CHANGE: "No Client Service changes were detected.",
  CLIENT_SERVICE_OPERATION_CONFLICT: "This Service request conflicts with an earlier attempt. Review it and try again.",
  ORGANIZATION_TIMEZONE_INVALID: "The organization timezone must be corrected before this lifecycle change.",
};

function messageFor(result: unknown): string {
  if (!result || typeof result !== "object" || !("ok" in result)) {
    return "The request could not be completed. Please try again.";
  }
  if (result.ok === true) return "Saved successfully.";
  if (result.ok === false && "code" in result && typeof result.code === "string") {
    return ERROR_MESSAGES[result.code]
      ?? "The request could not be completed. Please try again.";
  }
  return "The request could not be completed. Please try again.";
}

function useOperationCommand() {
  const router = useRouter();
  const lock = useRef(false);
  const attempt = useRef<Attempt | null>(null);
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState("");
  const [success, setSuccess] = useState(false);

  useEffect(() => {
    if (!success || !message) return;
    const timeout = window.setTimeout(() => {
      setMessage("");
      setSuccess(false);
    }, 5000);
    return () => window.clearTimeout(timeout);
  }, [message, success]);

  async function run(
    fingerprint: string,
    invoke: (operationId: string) => Promise<Result>,
    onSuccess?: (result: Result) => void,
  ) {
    if (lock.current) return;
    lock.current = true;
    setPending(true);
    setSuccess(false);
    setMessage("Saving…");
    if (!attempt.current || attempt.current.fingerprint !== fingerprint) {
      attempt.current = { fingerprint, operationId: crypto.randomUUID() };
    }
    try {
      const result = await invoke(attempt.current.operationId);
      const ok = !!result && typeof result === "object" && result.ok === true;
      setSuccess(ok);
      setMessage(messageFor(result));
      if (ok) {
        attempt.current = null;
        onSuccess?.(result);
        router.refresh();
      }
    } catch {
      setMessage("The request could not be completed. Please try again.");
    } finally {
      lock.current = false;
      setPending(false);
    }
  }

  return { pending, message, success, run };
}

function ResultMessage({ message, success }: { message: string; success: boolean }) {
  return message ? (
    <p role="status" aria-live="polite" className={`break-words text-sm [overflow-wrap:anywhere] ${success ? "text-emerald-800" : "text-slate-700"}`}>
      {message}
    </p>
  ) : null;
}

function selectedIndexes(form: FormData, name: string): string[] {
  return form.getAll(name).map(String).sort();
}

export function CreateClientControl({ ownerOptions }: { ownerOptions: ClientAccountOwnerOption[] }) {
  const command = useOperationCommand();
  const router = useRouter();
  return (
    <details className={detailsClass}>
      <summary className="cursor-pointer font-bold text-red-700">New Client</summary>
      <form className="mt-4 grid gap-4 sm:grid-cols-2" onSubmit={(event) => {
        event.preventDefault();
        const form = new FormData(event.currentTarget);
        const name = String(form.get("name") ?? "").trim();
        const ownerIndex = String(form.get("owner") ?? "");
        const owner = ownerIndex === "" ? null : ownerOptions[Number(ownerIndex)]?.membershipId ?? null;
        void command.run(JSON.stringify({ name, owner }), (operationId) => createClientAction({
          operationId,
          name,
          primaryAccountOwnerMembershipId: owner,
        }), (result) => {
          if (result.ok && "client" in result) router.push(`/clients/${result.client.clientId}`);
        });
      }}>
        <label className="grid gap-1 text-sm font-semibold">Client name
          <input className={inputClass} name="name" maxLength={160} required disabled={command.pending} />
        </label>
        <label className="grid gap-1 text-sm font-semibold">Initial account owner
          <select className={inputClass} name="owner" defaultValue="" disabled={command.pending}>
            <option value="">Unassigned</option>
            {ownerOptions.map((option, index) => <option key={index} value={index}>{option.displayName}</option>)}
          </select>
        </label>
        <div className="flex flex-wrap items-center gap-3 sm:col-span-2">
          <button className={primaryButton} disabled={command.pending}>Create Client</button>
          <ResultMessage message={command.message} success={command.success} />
        </div>
      </form>
    </details>
  );
}

export function ClientSummaryControls({ client, ownerOptions, canRestore = false }: {
  client: ClientRow;
  ownerOptions: ClientAccountOwnerOption[];
  canRestore?: boolean;
}) {
  const identity = useOperationCommand();
  const owner = useOperationCommand();
  const lifecycle = useOperationCommand();
  return (
    <div className="mt-5 grid gap-3 lg:grid-cols-3">
      {client.canEdit ? <details className={detailsClass}>
        <summary className="cursor-pointer font-bold">Edit Client name</summary>
        <form className="mt-3 grid gap-3" onSubmit={(event) => {
          event.preventDefault();
          const name = String(new FormData(event.currentTarget).get("name") ?? "").trim();
          void identity.run(name, (operationId) => updateClientIdentityAction({ operationId, clientId: client.clientId, name }));
        }}>
          <label className="grid gap-1 text-sm font-semibold">Client name
            <input className={inputClass} name="name" defaultValue={client.name} maxLength={160} required disabled={identity.pending} />
          </label>
          <button className={primaryButton} disabled={identity.pending}>Save name</button>
          <ResultMessage message={identity.message} success={identity.success} />
        </form>
      </details> : null}
      {client.canAssignOwner ? <details className={detailsClass}>
        <summary className="cursor-pointer font-bold">Change account owner</summary>
        <form className="mt-3 grid gap-3" onSubmit={(event) => {
          event.preventDefault();
          const value = String(new FormData(event.currentTarget).get("owner") ?? "choose");
          if (value === "choose") return;
          const membershipId = value === "unassigned" ? null : ownerOptions[Number(value)]?.membershipId ?? null;
          void owner.run(value, (operationId) => setClientAccountOwnerAction({ operationId, clientId: client.clientId, primaryAccountOwnerMembershipId: membershipId }));
        }}>
          <label className="grid gap-1 text-sm font-semibold">Account owner
            <select className={inputClass} name="owner" defaultValue="choose" required disabled={owner.pending}>
              <option value="choose" disabled>Choose an action</option>
              <option value="unassigned">Unassign</option>
              {ownerOptions.map((option, index) => <option key={index} value={index}>{option.displayName}</option>)}
            </select>
          </label>
          <button className={primaryButton} disabled={owner.pending}>Update owner</button>
          <ResultMessage message={owner.message} success={owner.success} />
        </form>
      </details> : null}
      {client.canArchive || (client.status === "archived" && canRestore) ? <div className={detailsClass}>
        <h3 className="font-bold">Client lifecycle</h3>
        <p className="my-3 text-sm text-slate-600">{client.status === "active" ? "Archive this Client when its services have ended." : "Restore this Client to active status."}</p>
        <button className={client.status === "active" ? dangerButton : primaryButton} disabled={lifecycle.pending} onClick={() => {
          const action = client.status === "active" ? archiveClientAction : restoreClientAction;
          void lifecycle.run(client.status, (operationId) => action({ operationId, clientId: client.clientId }));
        }}>{client.status === "active" ? "Archive Client" : "Restore Client"}</button>
        <div className="mt-3"><ResultMessage message={lifecycle.message} success={lifecycle.success} /></div>
      </div> : null}
    </div>
  );
}

const CONTACT_PURPOSES: { value: ClientContactPurpose; label: string }[] = [
  { value: "primary", label: "Primary Contact" }, { value: "billing", label: "Billing" },
  { value: "service", label: "Service" }, { value: "advertising", label: "Advertising" },
];
const LOCATION_PURPOSES: { value: ClientLocationPurpose; label: string }[] = [
  { value: "primary", label: "Primary Location" }, { value: "billing", label: "Billing" },
  { value: "mailing", label: "Mailing" }, { value: "service", label: "Service" },
];

function PurposeChecks<T extends string>({ name, values, selected, disabled }: {
  name: string; values: { value: T; label: string }[]; selected?: T[]; disabled: boolean;
}) {
  return <fieldset disabled={disabled} className="sm:col-span-2"><legend className="text-sm font-semibold">Purposes</legend>
    <div className="mt-2 flex flex-wrap gap-3">{values.map((purpose) => <label key={purpose.value} className="flex items-center gap-2 text-sm">
      <input type="checkbox" name={name} value={purpose.value} defaultChecked={selected?.includes(purpose.value)} /> {purpose.label}
    </label>)}</div>
  </fieldset>;
}

export function CreateContactControl({ clientId }: { clientId: string }) {
  const command = useOperationCommand();
  return <details className={detailsClass}><summary className="cursor-pointer font-bold text-red-700">Add Contact</summary>
    <form className="mt-4 grid gap-3 sm:grid-cols-2" onSubmit={(event) => {
      event.preventDefault(); const form = new FormData(event.currentTarget);
      const payload = { name: String(form.get("name") ?? "").trim(), email: String(form.get("email") ?? "").trim() || null, phone: String(form.get("phone") ?? "").trim() || null, purposes: selectedIndexes(form, "purposes") as ClientContactPurpose[] };
      void command.run(JSON.stringify(payload), (operationId) => createClientContactAction({ operationId, clientId, ...payload }));
    }}>
      <label className="grid gap-1 text-sm font-semibold">Name<input className={inputClass} name="name" maxLength={160} required disabled={command.pending} /></label>
      <label className="grid gap-1 text-sm font-semibold">Email<input className={inputClass} name="email" type="email" maxLength={254} disabled={command.pending} /></label>
      <label className="grid gap-1 text-sm font-semibold">Phone<input className={inputClass} name="phone" type="tel" maxLength={40} disabled={command.pending} /></label>
      <PurposeChecks name="purposes" values={CONTACT_PURPOSES} disabled={command.pending} />
      <button className={primaryButton} disabled={command.pending}>Add Contact</button><ResultMessage message={command.message} success={command.success} />
    </form>
  </details>;
}

export function ContactControls({ clientId, contact }: { clientId: string; contact: ClientContactRow }) {
  const edit = useOperationCommand(); const purpose = useOperationCommand(); const archive = useOperationCommand();
  if (!contact.canEdit && !contact.canDelete) return null;
  return <div className="mt-4 space-y-3 border-t border-slate-100 pt-4">
    {contact.canEdit ? <details><summary className="cursor-pointer text-sm font-bold text-red-700">Edit Contact</summary>
      <form className="mt-3 grid gap-3 sm:grid-cols-2" onSubmit={(event) => {
        event.preventDefault(); const form = new FormData(event.currentTarget);
        const payload = { name: String(form.get("name") ?? "").trim(), email: String(form.get("email") ?? "").trim() || null, phone: String(form.get("phone") ?? "").trim() || null };
        void edit.run(JSON.stringify(payload), (operationId) => updateClientContactAction({ operationId, clientId, contactId: contact.contactId, ...payload }));
      }}>
        <label className="grid gap-1 text-sm font-semibold">Name<input className={inputClass} name="name" defaultValue={contact.name} maxLength={160} required disabled={edit.pending} /></label>
        <label className="grid gap-1 text-sm font-semibold">Email<input className={inputClass} name="email" type="email" defaultValue={contact.email ?? ""} maxLength={254} disabled={edit.pending} /></label>
        <label className="grid gap-1 text-sm font-semibold">Phone<input className={inputClass} name="phone" type="tel" defaultValue={contact.phone ?? ""} maxLength={40} disabled={edit.pending} /></label>
        <button className={primaryButton} disabled={edit.pending}>Save Contact</button><ResultMessage message={edit.message} success={edit.success} />
      </form>
    </details> : null}
    {contact.canEdit ? <div><p className="text-sm font-semibold">Contact purposes</p><div className="mt-2 flex flex-wrap gap-2">
      {CONTACT_PURPOSES.filter((item) => item.value !== "primary").map((item) => {
        const active = contact.purposes.includes(item.value); return <button key={item.value} className={secondaryButton} disabled={purpose.pending} onClick={() => {
          const action = active ? removeClientContactPurposeAction : addClientContactPurposeAction;
          void purpose.run(`${active ? "remove" : "add"}:${item.value}`, (operationId) => action({ operationId, clientId, contactId: contact.contactId, purpose: item.value }));
        }}>{active ? `Remove ${item.label}` : `Add ${item.label}`}</button>;
      })}
      {!contact.isPrimary ? <button className={secondaryButton} disabled={purpose.pending} onClick={() => void purpose.run("primary", (operationId) => setClientPrimaryContactAction({ operationId, clientId, contactId: contact.contactId }))}>Set primary Contact</button> : null}
    </div><div className="mt-2"><ResultMessage message={purpose.message} success={purpose.success} /></div></div> : null}
    {contact.canDelete ? <button className={dangerButton} disabled={archive.pending} onClick={() => void archive.run("archive", (operationId) => archiveClientContactAction({ operationId, clientId, contactId: contact.contactId }))}>Archive Contact</button> : null}
    <ResultMessage message={archive.message} success={archive.success} />
  </div>;
}

export function CreateLocationControl({ clientId }: { clientId: string }) {
  const command = useOperationCommand();
  return <details className={detailsClass}><summary className="cursor-pointer font-bold text-red-700">Add Location</summary>
    <form className="mt-4 grid gap-3 sm:grid-cols-2" onSubmit={(event) => {
      event.preventDefault(); const form = new FormData(event.currentTarget);
      const payload = { addressLine1: String(form.get("addressLine1") ?? "").trim(), addressLine2: String(form.get("addressLine2") ?? "").trim() || null, city: String(form.get("city") ?? "").trim(), state: String(form.get("state") ?? "").trim(), postalCode: String(form.get("postalCode") ?? "").trim(), purposes: selectedIndexes(form, "purposes") as ClientLocationPurpose[] };
      void command.run(JSON.stringify(payload), (operationId) => createClientLocationAction({ operationId, clientId, ...payload }));
    }}>
      <label className="grid gap-1 text-sm font-semibold">Address line 1<input className={inputClass} name="addressLine1" maxLength={200} required disabled={command.pending} /></label>
      <label className="grid gap-1 text-sm font-semibold">Address line 2<input className={inputClass} name="addressLine2" maxLength={200} disabled={command.pending} /></label>
      <label className="grid gap-1 text-sm font-semibold">City<input className={inputClass} name="city" maxLength={100} required disabled={command.pending} /></label>
      <label className="grid gap-1 text-sm font-semibold">State or region<input className={inputClass} name="state" maxLength={100} required disabled={command.pending} /></label>
      <label className="grid gap-1 text-sm font-semibold">Postal code<input className={inputClass} name="postalCode" maxLength={20} required disabled={command.pending} /></label>
      <PurposeChecks name="purposes" values={LOCATION_PURPOSES} disabled={command.pending} />
      <button className={primaryButton} disabled={command.pending}>Add Location</button><ResultMessage message={command.message} success={command.success} />
    </form>
  </details>;
}

export function LocationControls({ clientId, location }: { clientId: string; location: ClientLocationRow }) {
  const edit = useOperationCommand(); const purpose = useOperationCommand(); const archive = useOperationCommand();
  if (!location.canEdit && !location.canDelete) return null;
  return <div className="mt-4 space-y-3 border-t border-slate-100 pt-4">
    {location.canEdit ? <details><summary className="cursor-pointer text-sm font-bold text-red-700">Edit Location</summary>
      <form className="mt-3 grid gap-3 sm:grid-cols-2" onSubmit={(event) => {
        event.preventDefault(); const form = new FormData(event.currentTarget);
        const payload = { addressLine1: String(form.get("addressLine1") ?? "").trim(), addressLine2: String(form.get("addressLine2") ?? "").trim() || null, city: String(form.get("city") ?? "").trim(), state: String(form.get("state") ?? "").trim(), postalCode: String(form.get("postalCode") ?? "").trim() };
        void edit.run(JSON.stringify(payload), (operationId) => updateClientLocationAction({ operationId, clientId, locationId: location.locationId, ...payload }));
      }}>
        <label className="grid gap-1 text-sm font-semibold">Address line 1<input className={inputClass} name="addressLine1" defaultValue={location.addressLine1} maxLength={200} required disabled={edit.pending} /></label>
        <label className="grid gap-1 text-sm font-semibold">Address line 2<input className={inputClass} name="addressLine2" defaultValue={location.addressLine2 ?? ""} maxLength={200} disabled={edit.pending} /></label>
        <label className="grid gap-1 text-sm font-semibold">City<input className={inputClass} name="city" defaultValue={location.city} maxLength={100} required disabled={edit.pending} /></label>
        <label className="grid gap-1 text-sm font-semibold">State or region<input className={inputClass} name="state" defaultValue={location.state} maxLength={100} required disabled={edit.pending} /></label>
        <label className="grid gap-1 text-sm font-semibold">Postal code<input className={inputClass} name="postalCode" defaultValue={location.postalCode} maxLength={20} required disabled={edit.pending} /></label>
        <button className={primaryButton} disabled={edit.pending}>Save Location</button><ResultMessage message={edit.message} success={edit.success} />
      </form>
    </details> : null}
    {location.canEdit ? <div><p className="text-sm font-semibold">Location purposes</p><div className="mt-2 flex flex-wrap gap-2">
      {LOCATION_PURPOSES.filter((item) => item.value !== "primary").map((item) => { const active = location.purposes.includes(item.value); return <button key={item.value} className={secondaryButton} disabled={purpose.pending} onClick={() => {
        const action = active ? removeClientLocationPurposeAction : addClientLocationPurposeAction;
        void purpose.run(`${active ? "remove" : "add"}:${item.value}`, (operationId) => action({ operationId, clientId, locationId: location.locationId, purpose: item.value }));
      }}>{active ? `Remove ${item.label}` : `Add ${item.label}`}</button>; })}
      {!location.isPrimary ? <button className={secondaryButton} disabled={purpose.pending} onClick={() => void purpose.run("primary", (operationId) => setClientPrimaryLocationAction({ operationId, clientId, locationId: location.locationId }))}>Set primary Location</button> : null}
    </div><div className="mt-2"><ResultMessage message={purpose.message} success={purpose.success} /></div></div> : null}
    {location.canDelete ? <button className={dangerButton} disabled={archive.pending} onClick={() => void archive.run("archive", (operationId) => archiveClientLocationAction({ operationId, clientId, locationId: location.locationId }))}>Archive Location</button> : null}
    <ResultMessage message={archive.message} success={archive.success} />
  </div>;
}

export function CreateClientServiceControl({ clientId, definitions }: { clientId: string; definitions: ServiceCatalogRow[] }) {
  const command = useOperationCommand();
  return <details className={detailsClass}><summary className="cursor-pointer font-bold text-red-700">Add Service</summary>
    {definitions.length ? <form className="mt-4 flex flex-col gap-3 sm:flex-row sm:items-end" onSubmit={(event) => {
      event.preventDefault(); const index = Number(new FormData(event.currentTarget).get("definition")); const definition = definitions[index]; if (!definition) return;
      void command.run(definition.serviceCode, (operationId) => createClientServiceFromCatalogAction({ operationId, clientId, serviceCode: definition.serviceCode }));
    }}>
      <label className="grid min-w-0 flex-1 gap-1 text-sm font-semibold">Active Service Definition
        <select className={inputClass} name="definition" required disabled={command.pending}>{definitions.map((definition, index) => <option key={index} value={index}>{definition.name}</option>)}</select>
      </label>
      <button className={primaryButton} disabled={command.pending}>Add Draft Service</button><ResultMessage message={command.message} success={command.success} />
    </form> : <p className="mt-3 text-sm text-slate-600">No active Service Definitions are available.</p>}
  </details>;
}

export function ClientServiceControls({ service, ownerOptions, activationOnly = false }: {
  service: ClientServiceRow;
  ownerOptions: ClientServiceOwnerOption[];
  activationOnly?: boolean;
}) {
  const owner = useOperationCommand(); const lifecycle = useOperationCommand();
  const actions = [
    service.canEnd && service.status === "draft" ? { label: "Activate Service", action: activateClientServiceAction, style: primaryButton } : null,
    !activationOnly && service.canEnd && service.status === "active" ? { label: "Pause Service", action: pauseClientServiceAction, style: secondaryButton } : null,
    !activationOnly && service.canEnd && service.status === "paused" ? { label: "Resume Service", action: resumeClientServiceAction, style: primaryButton } : null,
    !activationOnly && service.canEnd ? { label: "End Service", action: endClientServiceAction, style: dangerButton } : null,
  ].filter(Boolean) as { label: string; action: typeof activateClientServiceAction; style: string }[];
  if (!service.canAssignOwner && actions.length === 0) return null;
  return <section aria-labelledby="service-administration-heading" className="space-y-4 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
    <h2 id="service-administration-heading" className="text-lg font-bold">Service administration</h2>
    {service.canAssignOwner ? <form className="flex flex-col gap-3 sm:flex-row sm:items-end" onSubmit={(event) => {
      event.preventDefault(); const value = String(new FormData(event.currentTarget).get("owner") ?? "choose"); if (value === "choose") return;
      const membershipId = value === "unassigned" ? null : ownerOptions[Number(value)]?.membershipId ?? null;
      void owner.run(value, (operationId) => setClientServiceOwnerAction({ operationId, clientServiceId: service.clientServiceId, primaryOwnerMembershipId: membershipId }));
    }}>
      <label className="grid min-w-0 flex-1 gap-1 text-sm font-semibold">Primary Service owner
        <select className={inputClass} name="owner" defaultValue="choose" required disabled={owner.pending}><option value="choose" disabled>Choose an action</option>{service.status === "draft" ? <option value="unassigned">Unassign draft Service</option> : null}{ownerOptions.map((option, index) => <option key={index} value={index}>{option.displayName}</option>)}</select>
      </label><button className={primaryButton} disabled={owner.pending}>Update Service owner</button><ResultMessage message={owner.message} success={owner.success} />
    </form> : null}
    {actions.length ? <div><p className="text-sm font-semibold">Lifecycle</p><p className="mt-1 text-sm text-slate-600">Pause is reversible. Ending a Service is permanent.</p><div className="mt-2 flex flex-wrap gap-2">{actions.map((item) => <button key={item.label} className={item.style} disabled={lifecycle.pending} onClick={() => void lifecycle.run(item.label, (operationId) => item.action({ operationId, clientServiceId: service.clientServiceId }))}>{item.label}</button>)}</div><div className="mt-3"><ResultMessage message={lifecycle.message} success={lifecycle.success} /></div></div> : null}
  </section>;
}
