"use client";

import { useId, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import { createTaskFromServiceOccurrence } from "@/app/task-actions";
import { loadServiceOccurrenceTaskAssigneesAction } from "@/app/task-read-actions";
import type { ServiceOccurrenceTaskAssignee } from "@/lib/service-occurrence-task-assignees";
import type { TaskPriority } from "@/lib/task-read-model";
import {
  localDateTimeValueToIsoUtc,
  validateTaskActionResult,
} from "@/lib/task-client-utils";

type Attempt = { fingerprint: string; operationId: string };
type Lifecycle = "idle" | "submitting" | "failed" | "terminal";
const PRIORITIES: TaskPriority[] = ["normal", "high", "urgent"];

function isPriority(value: string): value is TaskPriority {
  return PRIORITIES.includes(value as TaskPriority);
}

export function CreateTaskFromServiceOccurrence({
  occurrenceId,
  initialTitle,
}: {
  occurrenceId: string;
  initialTitle: string;
}) {
  const router = useRouter();
  const baseId = useId();
  const lockRef = useRef(false);
  const terminalRef = useRef(false);
  const attemptRef = useRef<Attempt | null>(null);
  const [expanded, setExpanded] = useState(false);
  const [assignees, setAssignees] = useState<ServiceOccurrenceTaskAssignee[]>([]);
  const [assigneeLoad, setAssigneeLoad] = useState<"idle" | "loading" | "loaded" | "failed">("idle");
  const [title, setTitle] = useState(initialTitle);
  const [description, setDescription] = useState("");
  const [priority, setPriority] = useState<TaskPriority>("normal");
  const [assigneeMembershipId, setAssigneeMembershipId] = useState("");
  const [dueAtLocal, setDueAtLocal] = useState("");
  const [state, setState] = useState<{ lifecycle: Lifecycle; message: string }>({
    lifecycle: "idle",
    message: "",
  });

  const disabled = state.lifecycle === "submitting" || state.lifecycle === "terminal";
  const assigneeSet = new Set(assignees.map((assignee) => assignee.membershipId));

  async function toggleForm() {
    setExpanded((current) => !current);
    if (!expanded && (assigneeLoad === "idle" || assigneeLoad === "failed")) {
      setAssigneeLoad("loading");
      try {
        const result = await loadServiceOccurrenceTaskAssigneesAction({ occurrenceId });
        if (result.ok) {
          setAssignees(result.assignees);
          setAssigneeLoad("loaded");
        } else {
          setAssigneeLoad("failed");
        }
      } catch {
        setAssigneeLoad("failed");
      }
    }
  }

  async function onSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (lockRef.current || terminalRef.current) return;

    const normalizedTitle = title.trim();
    const normalizedDescription = description.trim();
    const parsedDueAt = dueAtLocal.trim() === ""
      ? null
      : localDateTimeValueToIsoUtc(dueAtLocal.trim());
    if (normalizedTitle.length < 1
      || normalizedTitle.length > 200
      || normalizedDescription.length > 4000
      || !isPriority(priority)
      || assigneeLoad !== "loaded"
      || (assigneeMembershipId !== "" && !assigneeSet.has(assigneeMembershipId))
      || (dueAtLocal.trim() !== "" && parsedDueAt === null)) {
      setState({ lifecycle: "failed", message: "Review the task details." });
      return;
    }

    lockRef.current = true;
    const payload = {
      occurrenceId,
      title: normalizedTitle,
      description: normalizedDescription === "" ? null : normalizedDescription,
      priority,
      assigneeMembershipId: assigneeMembershipId === "" ? null : assigneeMembershipId,
      dueAt: parsedDueAt,
    } as const;
    const fingerprint = JSON.stringify(payload);
    const previous = attemptRef.current;
    const operationId = previous?.fingerprint === fingerprint
      ? previous.operationId
      : crypto.randomUUID();
    attemptRef.current = { fingerprint, operationId };
    setState({ lifecycle: "submitting", message: "Creating task..." });

    let terminal = false;
    try {
      const result = validateTaskActionResult(
        await createTaskFromServiceOccurrence({ operationId, ...payload }),
      );
      terminal = result.ok;
      terminalRef.current = terminal;
      setState({
        lifecycle: terminal ? "terminal" : "failed",
        message: result.message,
      });
      if (result.ok && result.refreshRecommended) {
        try { router.refresh(); } catch { /* Preserve successful handoff. */ }
      }
    } catch {
      setState({
        lifecycle: "failed",
        message: "The task action result could not be verified.",
      });
    } finally {
      if (!terminal) lockRef.current = false;
    }
  }

  return (
    <div>
      <button
        type="button"
        onClick={() => { void toggleForm(); }}
        aria-expanded={expanded}
        aria-controls={`${baseId}-form`}
        className="rounded-lg border border-slate-300 px-3 py-1.5 text-sm font-semibold text-slate-900 hover:bg-slate-50"
      >
        {expanded ? "Hide Task Form" : "Create Task"}
      </button>
      {expanded ? (
        <form id={`${baseId}-form`} onSubmit={onSubmit} className="mt-3 grid min-w-0 w-full max-w-xl gap-2 rounded-lg border border-slate-200 bg-slate-50 p-3" noValidate>
          <label htmlFor={`${baseId}-title`} className="text-sm font-semibold text-slate-700">Title</label>
          <input id={`${baseId}-title`} value={title} onChange={(event) => setTitle(event.target.value)} disabled={disabled} maxLength={200} className="min-w-0 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm" />
          <label htmlFor={`${baseId}-description`} className="text-sm font-semibold text-slate-700">Description (optional)</label>
          <textarea id={`${baseId}-description`} value={description} onChange={(event) => setDescription(event.target.value)} disabled={disabled} rows={2} maxLength={4000} className="min-w-0 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm" />
          <div className="grid gap-2 sm:grid-cols-2">
            <label htmlFor={`${baseId}-priority`} className="text-sm font-semibold text-slate-700">Priority
              <select id={`${baseId}-priority`} value={priority} onChange={(event) => { if (isPriority(event.target.value)) setPriority(event.target.value); }} disabled={disabled} className="mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm">
                {PRIORITIES.map((value) => <option key={value} value={value}>{value}</option>)}
              </select>
            </label>
            <label htmlFor={`${baseId}-due`} className="text-sm font-semibold text-slate-700">Due date/time (optional)
              <input id={`${baseId}-due`} type="datetime-local" value={dueAtLocal} onChange={(event) => setDueAtLocal(event.target.value)} disabled={disabled} className="mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm" />
            </label>
          </div>
          <label htmlFor={`${baseId}-assignee`} className="text-sm font-semibold text-slate-700">Assignee (optional)</label>
          <select id={`${baseId}-assignee`} value={assigneeMembershipId} onChange={(event) => setAssigneeMembershipId(event.target.value)} disabled={disabled || assigneeLoad !== "loaded"} className="min-w-0 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm">
            <option value="">{assigneeLoad === "loading" ? "Loading assignees..." : "Unassigned"}</option>
            {assignees.map((assignee) => <option key={assignee.membershipId} value={assignee.membershipId}>{assignee.displayName} ({assignee.role})</option>)}
          </select>
          {assigneeLoad === "failed" ? <p role="alert" className="text-sm text-red-700">Task assignees could not be loaded.</p> : null}
          <div className="mt-1 flex flex-wrap items-center gap-2">
            <button type="submit" disabled={disabled || assigneeLoad !== "loaded"} className="rounded-lg bg-slate-900 px-3 py-1.5 text-sm font-semibold text-white disabled:opacity-60">{state.lifecycle === "submitting" ? "Creating..." : "Create occurrence task"}</button>
            <p role={state.lifecycle === "failed" ? "alert" : "status"} aria-live="polite" className="text-sm text-slate-700">{state.message}</p>
          </div>
        </form>
      ) : null}
    </div>
  );
}
