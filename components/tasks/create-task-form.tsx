"use client";

import { useId, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import { createTask } from "@/app/task-actions";
import type { TaskAssignableMember, TaskPriority } from "@/lib/task-read-model";

import {
  localDateTimeValueToIsoUtc,
  validateTaskActionResult,
} from "@/lib/task-client-utils";

export interface CreateTaskFormProps {
  assignableMembers: TaskAssignableMember[];
}

type Lifecycle = "idle" | "submitting" | "failed" | "terminal";

type State = {
  lifecycle: Lifecycle;
  message: string;
};

type Attempt = {
  fingerprint: string;
  operationId: string;
};

const PRIORITIES: TaskPriority[] = ["normal", "high", "urgent"];

function isPriority(value: string): value is TaskPriority {
  return PRIORITIES.includes(value as TaskPriority);
}

export function CreateTaskForm({ assignableMembers }: CreateTaskFormProps) {
  const router = useRouter();
  const baseId = useId();
  const submitLock = useRef(false);
  const terminalLock = useRef(false);
  const attemptRef = useRef<Attempt | null>(null);

  const [title, setTitle] = useState("");
  const [description, setDescription] = useState("");
  const [priority, setPriority] = useState<TaskPriority>("normal");
  const [assigneeMembershipId, setAssigneeMembershipId] = useState("");
  const [dueAtLocal, setDueAtLocal] = useState("");
  const [state, setState] = useState<State>({ lifecycle: "idle", message: "" });

  const disabled = state.lifecycle === "submitting" || state.lifecycle === "terminal";
  const canAssign = assignableMembers.length > 0;
  const assignableSet = new Set(assignableMembers.map((member) => member.membershipId));

  async function onSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();

    if (submitLock.current || terminalLock.current) return;

    const normalizedTitle = title.trim();
    const normalizedDescription = description.trim();
    const parsedDueAt = dueAtLocal.trim().length === 0
      ? null
      : localDateTimeValueToIsoUtc(dueAtLocal.trim());

    if (
      normalizedTitle.length < 1
      || normalizedTitle.length > 200
      || (normalizedDescription.length > 4000)
      || !isPriority(priority)
      || (assigneeMembershipId !== "" && !assignableSet.has(assigneeMembershipId))
      || (dueAtLocal.trim().length > 0 && parsedDueAt === null)
    ) {
      setState({
        lifecycle: "failed",
        message: "Review the task details.",
      });
      return;
    }

    submitLock.current = true;

    const canonicalPayload = {
      title: normalizedTitle,
      description: normalizedDescription.length === 0 ? null : normalizedDescription,
      priority,
      assigneeMembershipId: assigneeMembershipId === "" ? null : assigneeMembershipId,
      dueAt: parsedDueAt,
      relatedEntityType: null,
      relatedEntityId: null,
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
      const raw = await createTask({ operationId, ...canonicalPayload });
      const result = validateTaskActionResult(raw);
      terminal = result.ok;
      terminalLock.current = terminal;

      setState({
        lifecycle: terminal ? "terminal" : "failed",
        message: result.message,
      });

      if (result.ok) {
        setTitle("");
        setDescription("");
        setPriority("normal");
        setAssigneeMembershipId("");
        setDueAtLocal("");
      }

      if (result.ok && result.refreshRecommended) {
        try {
          router.refresh();
        } catch {
          // Preserve terminal success even if refresh fails.
        }
      }
    } catch {
      setState({
        lifecycle: "failed",
        message: "The task action result could not be verified.",
      });
    } finally {
      if (!terminal) {
        submitLock.current = false;
      }
    }
  }

  return (
    <form
      onSubmit={onSubmit}
      className="mt-5 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm"
      aria-labelledby={`${baseId}-heading`}
      noValidate
    >
      <h2 id={`${baseId}-heading`} className="text-xl font-bold">Create Task</h2>
      <div className="mt-4 grid gap-4 md:grid-cols-2">
        <label className="text-sm font-semibold text-slate-700 md:col-span-2">
          Title
          <input
            value={title}
            onChange={(event) => setTitle(event.target.value)}
            disabled={disabled}
            maxLength={200}
            required
            className="mt-1 w-full rounded-lg border border-slate-300 px-3 py-2"
          />
        </label>

        <label className="text-sm font-semibold text-slate-700 md:col-span-2">
          Description (optional)
          <textarea
            value={description}
            onChange={(event) => setDescription(event.target.value)}
            disabled={disabled}
            rows={3}
            maxLength={4000}
            className="mt-1 w-full rounded-lg border border-slate-300 px-3 py-2"
          />
        </label>

        <label className="text-sm font-semibold text-slate-700">
          Priority
          <select
            value={priority}
            onChange={(event) => {
              if (isPriority(event.target.value)) setPriority(event.target.value);
            }}
            disabled={disabled}
            className="mt-1 w-full rounded-lg border border-slate-300 px-3 py-2"
          >
            {PRIORITIES.map((value) => (
              <option key={value} value={value}>{value}</option>
            ))}
          </select>
        </label>

        <label className="text-sm font-semibold text-slate-700">
          Due date/time (optional)
          <input
            type="datetime-local"
            value={dueAtLocal}
            onChange={(event) => setDueAtLocal(event.target.value)}
            disabled={disabled}
            className="mt-1 w-full rounded-lg border border-slate-300 px-3 py-2"
          />
        </label>

        <label className="text-sm font-semibold text-slate-700 md:col-span-2">
          Assignee (optional)
          <select
            value={assigneeMembershipId}
            onChange={(event) => setAssigneeMembershipId(event.target.value)}
            disabled={disabled || !canAssign}
            className="mt-1 w-full rounded-lg border border-slate-300 px-3 py-2"
          >
            <option value="">Unassigned</option>
            {assignableMembers.map((member) => (
              <option key={member.membershipId} value={member.membershipId}>
                {member.displayName} ({member.role})
              </option>
            ))}
          </select>
        </label>
      </div>

      <div className="mt-4 flex items-center gap-3">
        <button
          type="submit"
          disabled={disabled}
          className="rounded-lg bg-slate-900 px-4 py-2 text-sm font-semibold text-white disabled:opacity-60"
        >
          {state.lifecycle === "submitting" ? "Creating..." : "Create task"}
        </button>
        <p
          role={state.lifecycle === "failed" ? "alert" : "status"}
          aria-live="polite"
          className="text-sm text-slate-700"
        >
          {state.message}
        </p>
      </div>
    </form>
  );
}
