"use client";

import { useId, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import { createTaskFromAttention } from "@/app/task-actions";
import type { TaskAssignableMember, TaskPriority } from "@/lib/task-read-model";

import {
  localDateTimeValueToIsoUtc,
  validateTaskActionResult,
} from "@/lib/task-client-utils";

export interface CreateTaskFromAttentionProps {
  attentionKey: string;
  initialTitle: string;
  assignableMembers: TaskAssignableMember[];
}

type Attempt = {
  fingerprint: string;
  operationId: string;
};

type Lifecycle = "idle" | "submitting" | "failed" | "terminal";

const PRIORITIES: TaskPriority[] = ["normal", "high", "urgent"];

function isPriority(value: string): value is TaskPriority {
  return PRIORITIES.includes(value as TaskPriority);
}

export function CreateTaskFromAttention({
  attentionKey,
  initialTitle,
  assignableMembers,
}: CreateTaskFromAttentionProps) {
  const router = useRouter();
  const baseId = useId();

  const [expanded, setExpanded] = useState(false);
  const [title, setTitle] = useState(initialTitle);
  const [description, setDescription] = useState("");
  const [priority, setPriority] = useState<TaskPriority>("normal");
  const [assigneeMembershipId, setAssigneeMembershipId] = useState("");
  const [dueAtLocal, setDueAtLocal] = useState("");
  const [state, setState] = useState<{ lifecycle: Lifecycle; message: string }>({
    lifecycle: "idle",
    message: "",
  });

  const lockRef = useRef(false);
  const terminalRef = useRef(false);
  const attemptRef = useRef<Attempt | null>(null);

  const disabled = state.lifecycle === "submitting" || state.lifecycle === "terminal";
  const assignableSet = new Set(assignableMembers.map((member) => member.membershipId));

  async function onSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();

    if (lockRef.current || terminalRef.current) return;

    const normalizedTitle = title.trim();
    const normalizedDescription = description.trim();
    const parsedDueAt = dueAtLocal.trim().length === 0
      ? null
      : localDateTimeValueToIsoUtc(dueAtLocal.trim());

    if (
      normalizedTitle.length < 1
      || normalizedTitle.length > 200
      || normalizedDescription.length > 4000
      || !isPriority(priority)
      || (assigneeMembershipId !== "" && !assignableSet.has(assigneeMembershipId))
      || (dueAtLocal.trim().length > 0 && parsedDueAt === null)
    ) {
      setState({ lifecycle: "failed", message: "Review the task details." });
      return;
    }

    lockRef.current = true;

    const canonicalPayload = {
      attentionKey,
      title: normalizedTitle,
      description: normalizedDescription.length === 0 ? null : normalizedDescription,
      priority,
      assigneeMembershipId: assigneeMembershipId === "" ? null : assigneeMembershipId,
      dueAt: parsedDueAt,
    } as const;

    const fingerprint = JSON.stringify(canonicalPayload);
    const previous = attemptRef.current;
    const operationId = previous?.fingerprint === fingerprint
      ? previous.operationId
      : crypto.randomUUID();

    attemptRef.current = { fingerprint, operationId };

    setState({ lifecycle: "submitting", message: "Creating task..." });

    let terminal = false;

    try {
      const raw = await createTaskFromAttention({ operationId, ...canonicalPayload });
      const result = validateTaskActionResult(raw);
      terminal = result.ok;
      terminalRef.current = terminal;
      setState({
        lifecycle: terminal ? "terminal" : "failed",
        message: result.message,
      });

      if (result.ok && result.refreshRecommended) {
        try {
          router.refresh();
        } catch {
          // Preserve terminal success if refresh fails.
        }
      }
    } catch {
      setState({
        lifecycle: "failed",
        message: "The task action result could not be verified.",
      });
    } finally {
      if (!terminal) {
        lockRef.current = false;
      }
    }
  }

  return (
    <div className="mt-3">
      <button
        type="button"
        onClick={() => setExpanded((current) => !current)}
        className="rounded-lg border border-slate-300 px-3 py-1.5 text-sm font-semibold text-slate-900 hover:bg-slate-50"
      >
        {expanded ? "Hide Task Form" : "Create Task"}
      </button>

      {expanded ? (
        <form onSubmit={onSubmit} className="mt-3 grid gap-2 rounded-lg border border-slate-200 bg-slate-50 p-3" noValidate>
          <label className="text-sm font-semibold text-slate-700" htmlFor={`${baseId}-title`}>
            Title
          </label>
          <input
            id={`${baseId}-title`}
            value={title}
            onChange={(event) => setTitle(event.target.value)}
            disabled={disabled}
            maxLength={200}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
          />

          <label className="text-sm font-semibold text-slate-700" htmlFor={`${baseId}-description`}>
            Description (optional)
          </label>
          <textarea
            id={`${baseId}-description`}
            value={description}
            onChange={(event) => setDescription(event.target.value)}
            disabled={disabled}
            rows={2}
            maxLength={4000}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
          />

          <div className="grid gap-2 sm:grid-cols-2">
            <div>
              <label className="text-sm font-semibold text-slate-700" htmlFor={`${baseId}-priority`}>
                Priority
              </label>
              <select
                id={`${baseId}-priority`}
                value={priority}
                onChange={(event) => {
                  if (isPriority(event.target.value)) setPriority(event.target.value);
                }}
                disabled={disabled}
                className="mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
              >
                {PRIORITIES.map((value) => (
                  <option key={value} value={value}>{value}</option>
                ))}
              </select>
            </div>

            <div>
              <label className="text-sm font-semibold text-slate-700" htmlFor={`${baseId}-due`}>
                Due date/time (optional)
              </label>
              <input
                id={`${baseId}-due`}
                type="datetime-local"
                value={dueAtLocal}
                onChange={(event) => setDueAtLocal(event.target.value)}
                disabled={disabled}
                className="mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
              />
            </div>
          </div>

          <label className="text-sm font-semibold text-slate-700" htmlFor={`${baseId}-assignee`}>
            Assignee (optional)
          </label>
          <select
            id={`${baseId}-assignee`}
            value={assigneeMembershipId}
            onChange={(event) => setAssigneeMembershipId(event.target.value)}
            disabled={disabled || assignableMembers.length === 0}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
          >
            <option value="">Unassigned</option>
            {assignableMembers.map((member) => (
              <option key={member.membershipId} value={member.membershipId}>
                {member.displayName} ({member.role})
              </option>
            ))}
          </select>

          <div className="mt-1 flex flex-wrap items-center gap-2">
            <button
              type="submit"
              disabled={disabled}
              className="rounded-lg bg-slate-900 px-3 py-1.5 text-sm font-semibold text-white disabled:opacity-60"
            >
              {state.lifecycle === "submitting" ? "Creating..." : "Create attention task"}
            </button>
            <p role={state.lifecycle === "failed" ? "alert" : "status"} aria-live="polite" className="text-sm text-slate-700">
              {state.message}
            </p>
          </div>
        </form>
      ) : null}
    </div>
  );
}
