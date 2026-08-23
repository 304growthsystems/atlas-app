"use client";

import Link from "next/link";
import { useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  activateServiceDefinitionAction,
  createServiceDefinitionAction,
  retireServiceDefinitionAction,
  updateServiceDefinitionAction,
  type ServiceDefinitionActionResult,
} from "@/app/service-definition-actions";
import { StatusBadge } from "@/components/clients/read-workspace";
import type { ServiceCatalogRow } from "@/lib/service-definitions";

type Attempt = { fingerprint: string; operationId: string };

const inputClass = "min-w-0 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-950 disabled:bg-slate-100 disabled:text-slate-600";
const primaryButton = "rounded-lg bg-red-700 px-3 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:opacity-50";
const dangerButton = "rounded-lg border border-red-300 bg-white px-3 py-2 text-sm font-bold text-red-800 disabled:cursor-not-allowed disabled:opacity-50";

const ERROR_MESSAGES: Record<string, string> = {
  NOT_AUTHORIZED: "You are not authorized to manage this Service.",
  SERVICE_DEFINITION_NOT_FOUND: "This Service is no longer available.",
  SERVICE_DEFINITION_INVALID_INPUT: "Review the Service details and try again.",
  SERVICE_DEFINITION_CODE_CONFLICT: "That Service key is already in use.",
  SERVICE_DEFINITION_OPERATION_CONFLICT: "This request conflicts with an earlier attempt. Review the details and try again.",
  SERVICE_DEFINITION_INVALID_STATE: "That action is no longer available for this Service.",
  SERVICE_DEFINITION_STALE: "This Service changed after the page loaded. Refresh and try again.",
  SERVICE_DEFINITION_NO_CHANGE: "No Service changes were detected.",
};

function resultMessage(result: ServiceDefinitionActionResult): string {
  if (result.ok) return result.serviceDefinition.replayed
    ? "The earlier Service request was safely replayed."
    : "Service saved.";
  return ERROR_MESSAGES[result.code]
    ?? "The Service request could not be completed. Please try again.";
}

function useServiceCommand() {
  const router = useRouter();
  const lock = useRef(false);
  const attempt = useRef<Attempt | null>(null);
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState("");
  const [success, setSuccess] = useState(false);

  async function run(
    fingerprint: string,
    invoke: (operationId: string) => Promise<ServiceDefinitionActionResult>,
    onSuccess?: () => void,
  ) {
    if (lock.current) return;
    lock.current = true;
    setPending(true);
    setSuccess(false);
    setMessage("Saving...");
    if (!attempt.current || attempt.current.fingerprint !== fingerprint) {
      attempt.current = { fingerprint, operationId: crypto.randomUUID() };
    }
    try {
      const result = await invoke(attempt.current.operationId);
      setSuccess(result.ok);
      setMessage(resultMessage(result));
      if (result.ok) {
        attempt.current = null;
        onSuccess?.();
        router.refresh();
      }
    } catch {
      setMessage("The Service request could not be completed. Please try again.");
    } finally {
      lock.current = false;
      setPending(false);
    }
  }

  return { pending, message, success, run };
}

function ResultMessage({ message, success }: { message: string; success: boolean }) {
  return message ? (
    <p role="status" aria-live="polite" className={success ? "text-sm text-emerald-800" : "text-sm text-slate-700"}>
      {message}
    </p>
  ) : null;
}

export function CreateServiceControl() {
  const command = useServiceCommand();
  return (
    <details className="rounded-xl border border-slate-200 bg-slate-50 p-4">
      <summary className="cursor-pointer font-bold text-red-700">Add a Service</summary>
      <p className="mt-2 text-sm text-slate-600">
        New Services begin as drafts so their description can be reviewed before assignment.
      </p>
      <form className="mt-4 grid gap-4 sm:grid-cols-2" onSubmit={(event) => {
        event.preventDefault();
        const formElement = event.currentTarget;
        const form = new FormData(formElement);
        const code = String(form.get("code") ?? "");
        const name = String(form.get("name") ?? "").trim();
        const description = String(form.get("description") ?? "").trim() || null;
        const fingerprint = JSON.stringify({ code, name, description });
        void command.run(fingerprint, (operationId) => createServiceDefinitionAction({
          operationId, code, name, description,
        }), () => formElement.reset());
      }}>
        <label className="grid gap-1 text-sm font-semibold">Service name
          <input className={inputClass} name="name" required disabled={command.pending} />
        </label>
        <label className="grid gap-1 text-sm font-semibold">Service key
          <input className={inputClass} name="code" maxLength={64} pattern="[a-z][a-z0-9_]*" required disabled={command.pending} aria-describedby="service-key-help" />
          <span id="service-key-help" className="text-xs font-normal text-slate-500">Lowercase letters, numbers, and underscores. This key cannot be changed later.</span>
        </label>
        <label className="grid gap-1 text-sm font-semibold sm:col-span-2">Description
          <textarea className={inputClass} name="description" rows={3} disabled={command.pending} />
        </label>
        <div className="flex flex-wrap items-center gap-3 sm:col-span-2">
          <button className={primaryButton} disabled={command.pending}>Create draft Service</button>
          <ResultMessage message={command.message} success={command.success} />
        </div>
      </form>
    </details>
  );
}

function ServiceCard({ definition, canAssignClients }: {
  definition: ServiceCatalogRow;
  canAssignClients: boolean;
}) {
  const command = useServiceCommand();

  return (
    <article className="min-w-0 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div className="min-w-0">
          <h2 className="break-words text-lg font-bold text-slate-950 [overflow-wrap:anywhere]">{definition.name}</h2>
        </div>
        <StatusBadge value={definition.status} warning={definition.status === "draft"} />
      </div>
      <p className="mt-4 break-words text-sm leading-6 text-slate-700 [overflow-wrap:anywhere]">
        {definition.description ?? "No Service description has been recorded."}
      </p>
      <div className="mt-4 rounded-xl bg-slate-50 p-3 text-sm text-slate-600">
        {definition.status === "active"
          ? "Ready for new Client assignments. Delivery schedules are configured on each Client Service."
          : definition.status === "draft"
            ? "Not yet available for Client assignment."
            : "Closed to new assignments. Existing Client history remains intact."}
        {definition.status === "active" && canAssignClients ? (
          <span> <Link className="font-bold text-red-700 hover:underline" href="/clients">Assign from Clients</Link></span>
        ) : null}
      </div>

      {definition.canActivate || definition.canRetire ? (
        <Link
          className="mt-4 inline-flex rounded-lg border border-cyan-200 bg-cyan-50 px-3 py-2 text-sm font-bold text-cyan-900 hover:border-cyan-300 hover:bg-cyan-100"
          href={`/services/${definition.serviceCode}/playbooks`}
        >
          Delivery Playbook
        </Link>
      ) : null}

      {definition.canEdit ? (
        <details className="mt-4 rounded-xl border border-slate-200 p-4">
          <summary className="cursor-pointer text-sm font-bold text-red-700">Edit Service details</summary>
          <form className="mt-3 grid gap-3" onSubmit={(event) => {
            event.preventDefault();
            const form = new FormData(event.currentTarget);
            const name = String(form.get("name") ?? "").trim();
            const description = String(form.get("description") ?? "").trim() || null;
            void command.run(JSON.stringify({ name, description }), (operationId) => updateServiceDefinitionAction({
              operationId,
              serviceCode: definition.serviceCode,
              expectedUpdatedAt: definition.updatedAt,
              name,
              description,
            }));
          }}>
            <label className="grid gap-1 text-sm font-semibold">Service name
              <input className={inputClass} name="name" defaultValue={definition.name} required disabled={command.pending} />
            </label>
            <label className="grid gap-1 text-sm font-semibold">Description
              <textarea className={inputClass} name="description" defaultValue={definition.description ?? ""} rows={3} disabled={command.pending} />
            </label>
            <button className={primaryButton} disabled={command.pending}>Save Service details</button>
          </form>
        </details>
      ) : null}

      {definition.canActivate || definition.canRetire ? (
        <div className="mt-4 flex flex-wrap items-center gap-3">
          {definition.canActivate ? (
            <button type="button" className={primaryButton} disabled={command.pending} onClick={() => void command.run(
              "activate",
              (operationId) => activateServiceDefinitionAction({
                operationId,
                serviceCode: definition.serviceCode,
                expectedUpdatedAt: definition.updatedAt,
              }),
            )}>Activate Service</button>
          ) : null}
          {definition.canRetire ? (
            <details className="rounded-lg border border-red-200 bg-red-50 px-3 py-2">
              <summary className="cursor-pointer text-sm font-bold text-red-800">Retire Service</summary>
              <p className="mt-2 max-w-md text-sm text-red-900">
                Retirement is permanent and blocks new Client assignments. Existing Client Service history remains available.
              </p>
              <button type="button" className={`${dangerButton} mt-3`} disabled={command.pending} onClick={() => void command.run(
                "retire",
                (operationId) => retireServiceDefinitionAction({
                  operationId,
                  serviceCode: definition.serviceCode,
                  expectedUpdatedAt: definition.updatedAt,
                }),
              )}>Confirm retirement</button>
            </details>
          ) : null}
          <ResultMessage message={command.message} success={command.success} />
        </div>
      ) : command.message ? (
        <div className="mt-4"><ResultMessage message={command.message} success={command.success} /></div>
      ) : null}
    </article>
  );
}

export function ServiceCatalog({ definitions, canCreate, canAssignClients }: {
  definitions: ServiceCatalogRow[];
  canCreate: boolean;
  canAssignClients: boolean;
}) {
  return (
    <>
      {canCreate ? <CreateServiceControl /> : null}
      {definitions.length ? (
        <div className="grid gap-4 xl:grid-cols-2">
          {definitions.map((definition) => (
            <ServiceCard key={definition.serviceCode} definition={definition} canAssignClients={canAssignClients} />
          ))}
        </div>
      ) : (
        <p className="rounded-xl border border-dashed border-slate-300 bg-slate-50 p-5 text-sm text-slate-600">
          {canCreate
            ? "No Services have been added yet. Create the first draft Service to begin."
            : "No Services are visible for your role in this view."}
        </p>
      )}
    </>
  );
}
