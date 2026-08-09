"use client";

import { useId, useRef, useState } from "react";
import { useRouter } from "next/navigation";

import {
  assignTask,
  cancelTask,
  completeTask,
  returnTaskToOpen,
  startTask,
  updateTaskDetails,
  updateTaskDueAt,
  updateTaskPriority,
} from "@/app/task-actions";
import type { Task, TaskAssignableMember, TaskPriority } from "@/lib/task-read-model";

import {
  formatUtcDateTime,
  isoUtcToLocalDateTimeValue,
  localDateTimeValueToIsoUtc,
  validateTaskActionResult,
} from "@/lib/task-client-utils";

export interface TaskActionsProps {
  task: Task;
  assignableMembers: TaskAssignableMember[];
}

type Attempt = {
  fingerprint: string;
  operationId: string;
};

const PRIORITIES: TaskPriority[] = ["normal", "high", "urgent"];

function isPriority(value: string): value is TaskPriority {
  return PRIORITIES.includes(value as TaskPriority);
}

export function TaskActions({ task, assignableMembers }: TaskActionsProps) {
  const router = useRouter();
  const baseId = useId();

  const locksRef = useRef<Record<string, boolean>>({});
  const attemptsRef = useRef<Record<string, Attempt | null>>({});

  const [assigneeMembershipId, setAssigneeMembershipId] = useState("");
  const [dueAtLocal, setDueAtLocal] = useState(isoUtcToLocalDateTimeValue(task.dueAt));
  const [priority, setPriority] = useState<TaskPriority>(task.priority);
  const [title, setTitle] = useState(task.title);
  const [description, setDescription] = useState(task.description ?? "");
  const [message, setMessage] = useState("");
  const [pendingKey, setPendingKey] = useState<string | null>(null);

  const canEditActive = task.status === "open" || task.status === "in_progress";
  const assignableSet = new Set(assignableMembers.map((member) => member.membershipId));

  async function runMutation(
    key: string,
    fingerprint: string,
    invoke: (operationId: string) => Promise<unknown>,
  ) {
    const existingAttempt = attemptsRef.current[key];
    if (existingAttempt && existingAttempt.fingerprint !== fingerprint) {
      locksRef.current[key] = false;
    }

    if (locksRef.current[key]) return;

    const operationId = existingAttempt?.fingerprint === fingerprint
      ? existingAttempt.operationId
      : crypto.randomUUID();

    attemptsRef.current[key] = { fingerprint, operationId };
    locksRef.current[key] = true;
    setPendingKey(key);

    let terminal = false;

    try {
      const raw = await invoke(operationId);
      const result = validateTaskActionResult(raw);
      terminal = result.ok;

      setMessage(result.message);

      if (result.ok && result.refreshRecommended) {
        try {
          router.refresh();
        } catch {
          // Keep terminal success if refresh fails.
        }
      }
    } catch {
      setMessage("The task action result could not be verified.");
    } finally {
      setPendingKey(null);
      if (!terminal) {
        locksRef.current[key] = false;
      }
    }
  }

  const anyPending = pendingKey !== null;

  if (!canEditActive) {
    return null;
  }

  return (
    <section className="mt-4 space-y-4 rounded-lg border border-slate-200 bg-slate-50 p-4">
      <h4 id={`${baseId}-heading`} className="text-sm font-bold uppercase tracking-wide text-slate-700">
        Task Controls
      </h4>

      <div className="flex flex-wrap gap-2">
        {task.capabilities.canStart ? (
          <button
            type="button"
            disabled={anyPending}
            onClick={() => {
              void runMutation(
                "start",
                JSON.stringify({ taskId: task.taskId, action: "start" }),
                (operationId) => startTask({ taskId: task.taskId, operationId }),
              );
            }}
            className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm font-semibold disabled:opacity-60"
          >
            Start
          </button>
        ) : null}

        {task.capabilities.canReturnToOpen ? (
          <button
            type="button"
            disabled={anyPending}
            onClick={() => {
              void runMutation(
                "return",
                JSON.stringify({ taskId: task.taskId, action: "return_to_open" }),
                (operationId) => returnTaskToOpen({ taskId: task.taskId, operationId }),
              );
            }}
            className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm font-semibold disabled:opacity-60"
          >
            Return to Open
          </button>
        ) : null}

        {task.capabilities.canComplete ? (
          <button
            type="button"
            disabled={anyPending}
            onClick={() => {
              void runMutation(
                "complete",
                JSON.stringify({ taskId: task.taskId, action: "complete" }),
                (operationId) => completeTask({ taskId: task.taskId, operationId }),
              );
            }}
            className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm font-semibold disabled:opacity-60"
          >
            Complete
          </button>
        ) : null}

        {task.capabilities.canCancel ? (
          <button
            type="button"
            disabled={anyPending}
            onClick={() => {
              void runMutation(
                "cancel",
                JSON.stringify({ taskId: task.taskId, action: "cancel" }),
                (operationId) => cancelTask({ taskId: task.taskId, operationId }),
              );
            }}
            className="rounded-lg border border-rose-300 bg-rose-50 px-3 py-1.5 text-sm font-semibold text-rose-900 disabled:opacity-60"
          >
            Cancel
          </button>
        ) : null}
      </div>

      {task.capabilities.canReassign ? (
        <div className="space-y-2">
          <p className="text-sm font-semibold text-slate-700">Assignment</p>
          <div className="flex flex-wrap items-center gap-2">
            <select
              aria-label="Assignment"
              value={assigneeMembershipId}
              onChange={(event) => setAssigneeMembershipId(event.target.value)}
              disabled={anyPending || assignableMembers.length === 0}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
            >
              <option value="">Unassigned</option>
              {assignableMembers.map((member) => (
                <option key={member.membershipId} value={member.membershipId}>
                  {member.displayName} ({member.role})
                </option>
              ))}
            </select>
            <button
              type="button"
              disabled={anyPending || (assigneeMembershipId !== "" && !assignableSet.has(assigneeMembershipId))}
              onClick={() => {
                if (assigneeMembershipId !== "" && !assignableSet.has(assigneeMembershipId)) {
                  setMessage("The selected assignee is not available.");
                  return;
                }

                const nextAssignee = assigneeMembershipId === "" ? null : assigneeMembershipId;
                void runMutation(
                  "assign",
                  JSON.stringify({ taskId: task.taskId, assigneeMembershipId: nextAssignee }),
                  (operationId) => assignTask({
                    taskId: task.taskId,
                    operationId,
                    assigneeMembershipId: nextAssignee,
                  }),
                );
              }}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-semibold disabled:opacity-60"
            >
              Update assignment
            </button>
          </div>
        </div>
      ) : null}

      {task.capabilities.canChangeDueAt ? (
        <div className="space-y-2">
          <p className="text-sm font-semibold text-slate-700">Due date/time</p>
          <div className="flex flex-wrap items-center gap-2">
            <input
              type="datetime-local"
              aria-label="Due date/time"
              value={dueAtLocal}
              onChange={(event) => setDueAtLocal(event.target.value)}
              disabled={anyPending}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
            />
            <button
              type="button"
              disabled={anyPending}
              onClick={() => {
                const dueAt = dueAtLocal.trim().length === 0
                  ? null
                  : localDateTimeValueToIsoUtc(dueAtLocal.trim());
                if (dueAtLocal.trim().length > 0 && dueAt === null) {
                  setMessage("The task due date is invalid.");
                  return;
                }
                void runMutation(
                  "due",
                  JSON.stringify({ taskId: task.taskId, dueAt }),
                  (operationId) => updateTaskDueAt({
                    taskId: task.taskId,
                    operationId,
                    dueAt,
                  }),
                );
              }}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-semibold disabled:opacity-60"
            >
              Save due date
            </button>
            <button
              type="button"
              disabled={anyPending || dueAtLocal.trim().length === 0}
              onClick={() => {
                setDueAtLocal("");
                void runMutation(
                  "due",
                  JSON.stringify({ taskId: task.taskId, dueAt: null }),
                  (operationId) => updateTaskDueAt({
                    taskId: task.taskId,
                    operationId,
                    dueAt: null,
                  }),
                );
              }}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-semibold disabled:opacity-60"
            >
              Clear due date
            </button>
          </div>
        </div>
      ) : null}

      {task.capabilities.canChangePriority ? (
        <div className="space-y-2">
          <p className="text-sm font-semibold text-slate-700">Priority</p>
          <div className="flex flex-wrap items-center gap-2">
            <select
              aria-label="Priority"
              value={priority}
              onChange={(event) => {
                if (isPriority(event.target.value)) setPriority(event.target.value);
              }}
              disabled={anyPending}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
            >
              {PRIORITIES.map((option) => (
                <option key={option} value={option}>{option}</option>
              ))}
            </select>
            <button
              type="button"
              disabled={anyPending}
              onClick={() => {
                if (!isPriority(priority)) {
                  setMessage("The task priority is invalid.");
                  return;
                }
                void runMutation(
                  "priority",
                  JSON.stringify({ taskId: task.taskId, priority }),
                  (operationId) => updateTaskPriority({ taskId: task.taskId, operationId, priority }),
                );
              }}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-semibold disabled:opacity-60"
            >
              Save priority
            </button>
          </div>
        </div>
      ) : null}

      {task.capabilities.canEditDetails ? (
        <div className="space-y-2">
          <p className="text-sm font-semibold text-slate-700">Details</p>
          <div className="grid gap-2">
            <input
              value={title}
              onChange={(event) => setTitle(event.target.value)}
              disabled={anyPending}
              maxLength={200}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
              aria-label="Task title"
            />
            <textarea
              value={description}
              onChange={(event) => setDescription(event.target.value)}
              disabled={anyPending}
              rows={2}
              maxLength={4000}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
              aria-label="Task description"
            />
            <button
              type="button"
              disabled={anyPending}
              onClick={() => {
                const normalizedTitle = title.trim();
                const normalizedDescription = description.trim();
                const initialTitle = task.title;
                const initialDescription = task.description ?? "";

                if (normalizedTitle.length < 1 || normalizedTitle.length > 200) {
                  setMessage("The task details are invalid.");
                  return;
                }

                const updateTitle = normalizedTitle !== initialTitle;
                const updateDescription = normalizedDescription !== initialDescription;

                if (!updateTitle && !updateDescription) {
                  setMessage("No task changes were detected.");
                  return;
                }

                void runMutation(
                  "details",
                  JSON.stringify({
                    taskId: task.taskId,
                    title: updateTitle ? normalizedTitle : null,
                    description: updateDescription
                      ? (normalizedDescription.length === 0 ? null : normalizedDescription)
                      : null,
                    updateTitle,
                    updateDescription,
                  }),
                  (operationId) => updateTaskDetails({
                    taskId: task.taskId,
                    operationId,
                    updateTitle,
                    title: updateTitle ? normalizedTitle : null,
                    updateDescription,
                    description: updateDescription
                      ? (normalizedDescription.length === 0 ? null : normalizedDescription)
                      : null,
                  }),
                );
              }}
              className="w-fit rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-semibold disabled:opacity-60"
            >
              Save details
            </button>
          </div>
        </div>
      ) : null}

      <p id={`${baseId}-status`} role="status" aria-live="polite" className="text-sm text-slate-700">
        {pendingKey ? "Updating task..." : message}
      </p>

      <p className="text-xs text-slate-500">
        Times are shown in UTC when provided ({task.dueAt ? formatUtcDateTime(task.dueAt) : "No due date"}).
      </p>
    </section>
  );
}
