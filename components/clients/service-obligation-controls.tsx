"use client";

import { useEffect, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  activateServiceObligationAction,
  createServiceObligationAction,
  retireServiceObligationAction,
  updateServiceObligationAction,
  type ServiceObligationActionResult,
} from "@/app/service-obligation-actions";
import type {
  ServiceObligationRow,
  ServiceObligationScheduleType,
} from "@/lib/service-obligations";

type Attempt = { fingerprint: string; operationId: string };

const inputClass = "w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-950 disabled:bg-slate-100 disabled:text-slate-600";
const primaryButton = "rounded-lg bg-red-700 px-3 py-2 text-sm font-bold text-white disabled:cursor-not-allowed disabled:opacity-50";
const dangerButton = "rounded-lg border border-red-300 bg-white px-3 py-2 text-sm font-bold text-red-800 disabled:cursor-not-allowed disabled:opacity-50";

const ERROR_MESSAGES: Record<string, string> = {
  NOT_AUTHORIZED: "You are not authorized to manage this Obligation.",
  SERVICE_OBLIGATION_NOT_FOUND: "This Obligation is no longer available.",
  SERVICE_OBLIGATION_INVALID_INPUT: "Review the Obligation information and try again.",
  SERVICE_OBLIGATION_CODE_CONFLICT: "That Obligation code is already in use for this Client Service.",
  SERVICE_OBLIGATION_OPERATION_CONFLICT: "This request conflicts with an earlier attempt. Review it and try again.",
  SERVICE_OBLIGATION_PARENT_INVALID_STATE: "The parent Client and Client Service lifecycle does not permit this action.",
  SERVICE_OBLIGATION_INVALID_STATE: "That Obligation lifecycle action is no longer available.",
  SERVICE_OBLIGATION_SCHEDULE_IMMUTABLE: "An active Obligation schedule cannot be changed. Retire it and create a replacement.",
  SERVICE_OBLIGATION_NO_CHANGE: "No Obligation changes were detected.",
  ORGANIZATION_TIMEZONE_INVALID: "The organization timezone must be corrected before this action.",
};

function actionState(result: unknown): { ok: boolean; message: string } {
  if (result && typeof result === "object" && "ok" in result) {
    if (result.ok === true) return { ok: true, message: "Saved successfully." };
    if (result.ok === false && "code" in result && typeof result.code === "string") {
      return {
        ok: false,
        message: ERROR_MESSAGES[result.code]
          ?? "The Obligation request could not be completed. Please try again.",
      };
    }
  }
  return {
    ok: false,
    message: "The Obligation result could not be verified. Please try again.",
  };
}

function useObligationCommand() {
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
    invoke: (operationId: string) => Promise<ServiceObligationActionResult>,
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
      const state = actionState(await invoke(attempt.current.operationId));
      setSuccess(state.ok);
      setMessage(state.message);
      if (state.ok) {
        attempt.current = null;
        router.refresh();
      }
    } catch {
      setMessage("The Obligation request could not be completed. Please try again.");
    } finally {
      lock.current = false;
      setPending(false);
    }
  }

  return { pending, message, success, run };
}

function ResultMessage({ message, success }: { message: string; success: boolean }) {
  return message ? (
    <p role={success ? "status" : "alert"} aria-live="polite" className={`text-sm ${success ? "text-emerald-800" : "text-slate-700"}`}>
      {message}
    </p>
  ) : null;
}

const SCHEDULES: { value: ServiceObligationScheduleType; label: string }[] = [
  { value: "one_time", label: "One time" },
  { value: "weekly", label: "Weekly" },
  { value: "monthly", label: "Monthly" },
];

function ObligationFields({ obligation, pending }: {
  obligation?: ServiceObligationRow;
  pending: boolean;
}) {
  const draft = !obligation || obligation.status === "draft";
  return (
    <div className="grid gap-4 sm:grid-cols-2">
      {!obligation ? (
        <label className="grid gap-1 text-sm font-semibold">Stable code
          <input className={inputClass} name="code" required maxLength={64} pattern="[a-z][a-z0-9_]{0,63}" disabled={pending} aria-describedby="obligation-code-help" />
          <span id="obligation-code-help" className="text-xs font-normal text-slate-600">Lowercase letters, numbers, and underscores; starts with a letter.</span>
        </label>
      ) : null}
      <label className="grid gap-1 text-sm font-semibold">Title
        <input className={inputClass} name="title" required maxLength={160} defaultValue={obligation?.title} disabled={pending} />
      </label>
      <label className="grid gap-1 text-sm font-semibold sm:col-span-2">Description (optional)
        <textarea className={inputClass} name="description" rows={3} maxLength={1000} defaultValue={obligation?.description ?? ""} disabled={pending} />
      </label>
      <label className="grid gap-1 text-sm font-semibold">Schedule
        <select className={inputClass} name="scheduleType" defaultValue={obligation?.scheduleType ?? "one_time"} disabled={pending || !draft}>
          {SCHEDULES.map((schedule) => <option key={schedule.value} value={schedule.value}>{schedule.label}</option>)}
        </select>
      </label>
      <label className="grid gap-1 text-sm font-semibold">Anchor business date
        <input className={inputClass} name="anchorOn" type="date" required defaultValue={obligation?.anchorOn} disabled={pending || !draft} />
      </label>
      {!draft ? <p className="text-xs text-slate-600 sm:col-span-2">The schedule and anchor are immutable after activation.</p> : null}
    </div>
  );
}

function formPayload(form: HTMLFormElement, obligation?: ServiceObligationRow) {
  const data = new FormData(form);
  return {
    title: String(data.get("title") ?? "").trim(),
    description: String(data.get("description") ?? "").trim() || null,
    scheduleType: (obligation?.status === "active"
      ? obligation.scheduleType
      : String(data.get("scheduleType") ?? "")) as ServiceObligationScheduleType,
    anchorOn: obligation?.status === "active"
      ? obligation.anchorOn
      : String(data.get("anchorOn") ?? ""),
  };
}

export function CreateServiceObligationControl({ clientServiceId }: {
  clientServiceId: string;
}) {
  const command = useObligationCommand();
  return (
    <details className="rounded-xl border border-slate-200 bg-slate-50 p-4">
      <summary className="cursor-pointer font-bold text-red-700">New Obligation</summary>
      <form className="mt-4 grid gap-4" onSubmit={(event) => {
        event.preventDefault();
        const data = new FormData(event.currentTarget);
        const payload = {
          clientServiceId,
          code: String(data.get("code") ?? "").trim(),
          ...formPayload(event.currentTarget),
        };
        void command.run(JSON.stringify(payload), (operationId) => (
          createServiceObligationAction({ operationId, ...payload })
        ));
      }} noValidate>
        <ObligationFields pending={command.pending} />
        <div className="flex flex-wrap items-center gap-3">
          <button className={primaryButton} disabled={command.pending}>Create Draft Obligation</button>
          <ResultMessage message={command.message} success={command.success} />
        </div>
      </form>
    </details>
  );
}

export function ServiceObligationControls({ obligation, activationOnly = false }: {
  obligation: ServiceObligationRow;
  activationOnly?: boolean;
}) {
  const edit = useObligationCommand();
  const lifecycle = useObligationCommand();
  if (!obligation.canEdit && !obligation.canActivate
    && (!obligation.canRetire || activationOnly)) return null;
  return (
    <section aria-labelledby="obligation-administration-heading" className="space-y-4 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
      <h2 id="obligation-administration-heading" className="text-lg font-bold">Obligation administration</h2>
      {obligation.canEdit ? (
        <details className="rounded-xl border border-slate-200 bg-slate-50 p-4">
          <summary className="cursor-pointer font-bold">Edit Obligation</summary>
          <form className="mt-4 grid gap-4" onSubmit={(event) => {
            event.preventDefault();
            const payload = {
              serviceObligationId: obligation.serviceObligationId,
              ...formPayload(event.currentTarget, obligation),
            };
            void edit.run(JSON.stringify(payload), (operationId) => (
              updateServiceObligationAction({ operationId, ...payload })
            ));
          }} noValidate>
            <ObligationFields obligation={obligation} pending={edit.pending} />
            <div className="flex flex-wrap items-center gap-3">
              <button className={primaryButton} disabled={edit.pending}>Save Obligation</button>
              <ResultMessage message={edit.message} success={edit.success} />
            </div>
          </form>
        </details>
      ) : null}
      {obligation.canActivate || (obligation.canRetire && !activationOnly) ? (
        <div>
          <h3 className="text-sm font-semibold">Lifecycle</h3>
          <p className="mt-1 text-sm text-slate-600">Retiring an Obligation is permanent.</p>
          <div className="mt-2 flex flex-wrap gap-2">
            {obligation.canActivate ? (
              <button className={primaryButton} disabled={lifecycle.pending} onClick={() => {
                void lifecycle.run("activate", (operationId) => activateServiceObligationAction({
                  operationId,
                  serviceObligationId: obligation.serviceObligationId,
                }));
              }}>Activate Obligation</button>
            ) : null}
            {obligation.canRetire && !activationOnly ? (
              <button className={dangerButton} disabled={lifecycle.pending} onClick={() => {
                void lifecycle.run("retire", (operationId) => retireServiceObligationAction({
                  operationId,
                  serviceObligationId: obligation.serviceObligationId,
                }));
              }}>Retire Obligation</button>
            ) : null}
          </div>
          <div className="mt-3"><ResultMessage message={lifecycle.message} success={lifecycle.success} /></div>
        </div>
      ) : null}
    </section>
  );
}
