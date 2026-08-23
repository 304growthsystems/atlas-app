"use client";

import { useRef, useState, useSyncExternalStore } from "react";
import { useRouter } from "next/navigation";

import {
  cancelClientRequestAction,
  recordClientRequestResponseAction,
  resolveClientRequestAction,
} from "@/app/client-request-actions";

export type ClientRequestKind =
  | "information"
  | "asset"
  | "document"
  | "approval"
  | "confirmation";
export type ClientRequestState = "requested" | "received" | "resolved" | "canceled";
export type ClientRequestResponseOutcome =
  | "approved"
  | "changes_requested"
  | "declined"
  | "acknowledged"
  | "provided"
  | "incomplete"
  | "not_available";

export type ClientRequestWorkspaceModel = {
  requestKey: string;
  requestState: ClientRequestState;
  requestKind: ClientRequestKind;
  title: string;
  instructions: string | null;
  responseOutcome: ClientRequestResponseOutcome | null;
  responseNote: string | null;
  sensitivity: "standard" | "restricted";
  channel: "email" | "phone" | "meeting" | "other";
  dueOn: string | null;
  requestedAt: string;
  updatedAt: string;
  requestVersion: number;
  detailRedacted: boolean;
  canRecordResponse: boolean;
  canResolve: boolean;
  canCancel: boolean;
};

type Attempt = { fingerprint: string; operationId: string };
type Command = "record_response" | "resolve_request" | "cancel_request";

const OUTCOMES: Record<ClientRequestKind, Array<{
  value: ClientRequestResponseOutcome;
  label: string;
}>> = {
  approval: [
    { value: "approved", label: "Approved" },
    { value: "changes_requested", label: "Changes requested" },
    { value: "declined", label: "Declined" },
    { value: "acknowledged", label: "Acknowledged" },
  ],
  confirmation: [
    { value: "approved", label: "Approved" },
    { value: "changes_requested", label: "Changes requested" },
    { value: "declined", label: "Declined" },
    { value: "acknowledged", label: "Acknowledged" },
  ],
  information: [
    { value: "provided", label: "Provided" },
    { value: "incomplete", label: "Incomplete" },
    { value: "not_available", label: "Not available" },
  ],
  asset: [
    { value: "provided", label: "Provided" },
    { value: "incomplete", label: "Incomplete" },
    { value: "not_available", label: "Not available" },
  ],
  document: [
    { value: "provided", label: "Provided" },
    { value: "incomplete", label: "Incomplete" },
    { value: "not_available", label: "Not available" },
  ],
};

const ERROR_MESSAGES: Record<string, string> = {
  NOT_AUTHORIZED: "This Client Request is no longer available to you.",
  CLIENT_REQUEST_INVALID_INPUT: "Review the response and try again.",
  CLIENT_REQUEST_INVALID_TRANSITION: "That action is no longer available for this Client Request.",
  CLIENT_REQUEST_STALE_VERSION: "This Client Request changed after it loaded. Refresh before acting.",
  CLIENT_REQUEST_OPERATION_CONFLICT: "This attempt conflicts with an earlier request. Review the response and try again.",
};

const buttonClass = "rounded-lg px-4 py-2.5 text-sm font-bold disabled:cursor-not-allowed disabled:opacity-50";
const fieldClass = "w-full rounded-lg border border-slate-300 bg-white px-3 py-2.5 text-sm text-slate-950 disabled:bg-slate-100 disabled:text-slate-600";

function label(value: string): string {
  return value.replaceAll("_", " ");
}

function formatDate(value: string | null): string {
  if (!value) return "No due date";
  return new Intl.DateTimeFormat("en-US", {
    year: "numeric",
    month: "short",
    day: "numeric",
    timeZone: "UTC",
  }).format(new Date(`${value}T00:00:00.000Z`));
}

function formatDateTime(value: string): string {
  return new Intl.DateTimeFormat("en-US", {
    year: "numeric",
    month: "short",
    day: "numeric",
    hour: "numeric",
    minute: "2-digit",
  }).format(new Date(value));
}

function exactEnumerable(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  if (!value || typeof value !== "object") return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return Object.keys(descriptors).length === keys.length
    && keys.every((key) => descriptors[key]?.enumerable === true
      && !("get" in descriptors[key] || "set" in descriptors[key]));
}

function actionResult(value: unknown, requestKey: string, command: Command,
  expectedVersion: number): {
  ok: boolean;
  replayed: boolean;
  message: string;
} {
  if (exactEnumerable(value, ["ok", "request"])
    && value.ok === true
    && exactEnumerable(value.request, ["requestKey", "state", "version", "replayed"])
    && value.request.requestKey === requestKey
    && typeof value.request.state === "string"
    && ["requested", "received", "resolved", "canceled"].includes(value.request.state)
    && typeof value.request.version === "number"
    && Number.isSafeInteger(value.request.version)
    && value.request.version >= 1
    && typeof value.request.replayed === "boolean"
    && value.request.version === expectedVersion + 1
    && value.request.state === (command === "record_response" ? "received"
      : command === "resolve_request" ? "resolved" : "canceled")) {
    const replayed = value.request.replayed;
    return {
      ok: true,
      replayed,
      message: replayed
        ? "The earlier Client Request action was safely replayed."
        : "Client Request updated.",
    };
  }
  if (!exactEnumerable(value, ["ok", "code"])
    || value.ok !== false
    || typeof value.code !== "string") {
    return {
      ok: false,
      replayed: false,
      message: "The Client Request result could not be verified. Try again.",
    };
  }
  const code = value.code;
  return {
    ok: false,
    replayed: false,
    message: ERROR_MESSAGES[code]
      ?? "The Client Request action could not be completed. Try again.",
  };
}

function Detail({ term, children }: { term: string; children: React.ReactNode }) {
  return (
    <div className="min-w-0">
      <dt className="text-xs font-bold uppercase tracking-[0.14em] text-slate-500">{term}</dt>
      <dd className="mt-1 break-words text-sm font-semibold text-slate-900 [overflow-wrap:anywhere]">{children}</dd>
    </div>
  );
}

export function ClientRequestWorkspace({ request }: {
  request: ClientRequestWorkspaceModel;
}) {
  const router = useRouter();
  const hydrated = useSyncExternalStore(() => () => {}, () => true, () => false);
  const lock = useRef(false);
  const terminal = useRef(false);
  const attempts = useRef<Record<Command, Attempt | null>>({
    record_response: null,
    resolve_request: null,
    cancel_request: null,
  });
  const [pending, setPending] = useState(false);
  const [terminalLocked, setTerminalLocked] = useState(false);
  const [message, setMessage] = useState("");
  const [success, setSuccess] = useState(false);

  async function run(command: Command, outcome: ClientRequestResponseOutcome | null, note: string | null) {
    if (lock.current || terminal.current) return;
    const fingerprint = JSON.stringify({ command, outcome, note, version: request.requestVersion });
    const previous = attempts.current[command];
    const operationId = previous?.fingerprint === fingerprint
      ? previous.operationId
      : crypto.randomUUID();
    attempts.current[command] = { fingerprint, operationId };
    lock.current = true;
    setPending(true);
    setSuccess(false);
    setMessage("Saving...");

    try {
      const base = {
        operationId,
        requestKey: request.requestKey,
        expectedVersion: request.requestVersion,
      };
      const raw = command === "record_response"
        ? await recordClientRequestResponseAction({
            ...base,
            responseOutcome: outcome,
            responseNote: note,
          })
        : command === "resolve_request"
          ? await resolveClientRequestAction(base)
          : await cancelClientRequestAction(base);
      const result = actionResult(raw, request.requestKey, command, request.requestVersion);
      setMessage(result.message);
      setSuccess(result.ok);
      if (result.ok) {
        terminal.current = true;
        setTerminalLocked(true);
        attempts.current[command] = null;
        try {
          router.refresh();
        } catch {
          // A verified command remains terminal even when refresh is unavailable.
        }
      }
    } catch {
      setMessage("The Client Request result could not be verified. Try again.");
    } finally {
      setPending(false);
      if (!terminal.current) lock.current = false;
    }
  }

  const terminalState = request.requestState === "resolved" || request.requestState === "canceled";
  const controlsAvailable = !terminalState
    && (request.canRecordResponse || request.canResolve || request.canCancel);

  return (
    <article className="overflow-hidden rounded-3xl border border-slate-200 bg-white shadow-sm">
      <header className="bg-slate-950 px-5 py-6 text-white sm:px-7">
        <div className="flex flex-wrap items-center gap-2 text-xs font-bold uppercase tracking-[0.16em] text-cyan-200">
          <span>{label(request.requestKind)}</span>
          <span aria-hidden="true">/</span>
          <span>{label(request.requestState)}</span>
          {request.sensitivity === "restricted" ? <span className="rounded-full bg-amber-300 px-2 py-1 text-slate-950">Restricted</span> : null}
        </div>
        <h2 className="mt-3 break-words text-2xl font-black sm:text-3xl [overflow-wrap:anywhere]">{request.title}</h2>
        <p className="mt-2 text-sm text-slate-300">Client response and delivery review</p>
      </header>

      <div className="space-y-6 p-5 sm:p-7">
        <dl className="grid gap-4 rounded-2xl bg-slate-50 p-4 sm:grid-cols-2 lg:grid-cols-4">
          <Detail term="State"><span className="capitalize">{label(request.requestState)}</span></Detail>
          <Detail term="Channel"><span className="capitalize">{label(request.channel)}</span></Detail>
          <Detail term="Due">{formatDate(request.dueOn)}</Detail>
          <Detail term="Requested">{formatDateTime(request.requestedAt)}</Detail>
        </dl>

        {request.detailRedacted ? (
          <section aria-labelledby="request-details-heading" className="rounded-2xl border border-amber-200 bg-amber-50 p-5">
            <h3 id="request-details-heading" className="font-black text-amber-950">Request details are restricted</h3>
            <p className="mt-2 text-sm text-amber-900">Your current authority allows workflow awareness without the restricted instructions or response detail.</p>
          </section>
        ) : (
          <section aria-labelledby="request-details-heading">
            <h3 id="request-details-heading" className="text-lg font-black text-slate-950">Request details</h3>
            <p className="mt-2 whitespace-pre-wrap break-words text-sm leading-6 text-slate-700 [overflow-wrap:anywhere]">
              {request.instructions ?? "No additional instructions were recorded."}
            </p>
          </section>
        )}

        {request.requestState !== "requested" ? (
          <section aria-labelledby="response-heading" className="rounded-2xl border border-cyan-200 bg-cyan-50 p-5">
            <h3 id="response-heading" className="text-lg font-black text-slate-950">Client response</h3>
            {request.detailRedacted ? (
              <p className="mt-2 text-sm text-slate-700">Response detail is restricted.</p>
            ) : (
              <dl className="mt-3 grid gap-4 sm:grid-cols-2">
                <Detail term="Outcome"><span className="capitalize">{request.responseOutcome ? label(request.responseOutcome) : "Not recorded"}</span></Detail>
                <Detail term="Response note">{request.responseNote ?? "No response note was recorded."}</Detail>
              </dl>
            )}
          </section>
        ) : null}

        {controlsAvailable ? (
          <section aria-labelledby="request-actions-heading" className="border-t border-slate-200 pt-6">
            <h3 id="request-actions-heading" className="text-lg font-black text-slate-950">Available actions</h3>
            <p className="mt-1 text-sm text-slate-600">Actions revalidate current authority and request version before changing authoritative evidence.</p>

            {request.canRecordResponse ? (
              <form className="mt-4 grid gap-4 rounded-2xl border border-slate-200 bg-slate-50 p-4 sm:p-5" onSubmit={(event) => {
                event.preventDefault();
                const data = new FormData(event.currentTarget);
                const responseOutcome = String(data.get("responseOutcome") ?? "") as ClientRequestResponseOutcome;
                const rawNote = String(data.get("responseNote") ?? "").normalize("NFKC").trim();
                void run("record_response", responseOutcome, rawNote || null);
              }}>
                <div>
                  <h4 className="font-black text-slate-950">Record Client response</h4>
                  <p className="mt-1 text-sm text-slate-600">Choose the outcome communicated by the Client. This moves the request to human review.</p>
                </div>
                <label className="grid gap-1.5 text-sm font-bold">Response outcome
                  <select className={fieldClass} name="responseOutcome" required disabled={!hydrated || pending || terminalLocked} defaultValue="">
                    <option value="" disabled>Select an outcome</option>
                    {OUTCOMES[request.requestKind].map((outcome) => (
                      <option key={outcome.value} value={outcome.value}>{outcome.label}</option>
                    ))}
                  </select>
                </label>
                <label className="grid gap-1.5 text-sm font-bold">Response note (optional)
                  <textarea className={fieldClass} name="responseNote" rows={4} disabled={!hydrated || pending || terminalLocked} />
                </label>
                <button className={`${buttonClass} justify-self-start bg-red-700 text-white`} disabled={!hydrated || pending || terminalLocked}>
                  {pending ? "Saving..." : "Record response"}
                </button>
              </form>
            ) : null}

            {request.canResolve || request.canCancel ? (
              <div className="mt-4 flex flex-col gap-3 rounded-2xl border border-slate-200 bg-slate-50 p-4 sm:flex-row sm:items-center sm:p-5">
                <div className="min-w-0 flex-1">
                  <h4 className="font-black text-slate-950">Provider review</h4>
                  <p className="mt-1 text-sm text-slate-600">Resolve after reviewing the response, or cancel when the request is no longer needed.</p>
                </div>
                <div className="flex flex-wrap gap-2">
                  {request.canResolve ? (
                    <button type="button" className={`${buttonClass} bg-red-700 text-white`} disabled={!hydrated || pending || terminalLocked} onClick={() => {
                      void run("resolve_request", null, null);
                    }}>{pending ? "Saving..." : "Resolve request"}</button>
                  ) : null}
                  {request.canCancel ? (
                    <button type="button" className={`${buttonClass} border border-red-300 bg-white text-red-800`} disabled={!hydrated || pending || terminalLocked} onClick={() => {
                      void run("cancel_request", null, null);
                    }}>{pending ? "Saving..." : "Cancel request"}</button>
                  ) : null}
                </div>
              </div>
            ) : null}
          </section>
        ) : (
          <p className="rounded-2xl border border-slate-200 bg-slate-50 p-4 text-sm text-slate-700">
            {terminalState
              ? "This Client Request is complete. Its recorded evidence is read-only."
              : "No action is available with your current authority."}
          </p>
        )}

        {message ? (
          <p role={success ? "status" : "alert"} aria-live="polite" className={`rounded-xl p-3 text-sm font-semibold ${success ? "bg-emerald-50 text-emerald-900" : "bg-amber-50 text-amber-950"}`}>
            {message}
          </p>
        ) : null}
      </div>
    </article>
  );
}
