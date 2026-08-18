"use client";

import { useRef, useState } from "react";
import { useRouter } from "next/navigation";

import { assignTask, completeTask } from "@/app/task-actions";
import type { TaskAssignableMember } from "@/lib/task-read-model";
import type { TaskOperationalFollowUp } from "@/lib/task-operational-follow-up";
import {
  formatUtcDateTime,
  validateTaskActionResult,
} from "@/lib/task-client-utils";

type Attempt = {
  fingerprint: string;
  operationId: string;
};

export function TaskFollowUpCard({
  row,
  assignableMembers,
}: {
  row: TaskOperationalFollowUp;
  assignableMembers: TaskAssignableMember[];
}) {
  const router = useRouter();
  const [selectedAssigneeMembershipId, setSelectedAssigneeMembershipId] = useState("");
  const [message, setMessage] = useState("");
  const [pendingKey, setPendingKey] = useState<string | null>(null);

  const locksRef = useRef<Record<string, boolean>>({});
  const attemptsRef = useRef<Record<string, Attempt | null>>({});
  const assignableSet = new Set(assignableMembers.map((member) => member.membershipId));

  const anyPending = pendingKey !== null;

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
          // Preserve terminal success if refresh fails.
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

  const dueLabel = row.dueAt
    ? `${row.isOverdue ? "Past due" : "Due"} ${formatUtcDateTime(row.dueAt)} UTC`
    : null;

  return (
    <article className="rounded-xl border border-slate-200 p-4">
      <div className="flex items-start justify-between gap-4">
        <div className="min-w-0 flex-1">
          <div className="flex flex-wrap items-center gap-2 text-xs font-semibold uppercase tracking-[0.12em] text-slate-500">
            <span>{row.status}</span>
            <span>priority: {row.priority}</span>
            {row.isOverdue ? <span className="rounded-full bg-rose-50 px-2 py-0.5 text-rose-700">Overdue</span> : null}
            {row.priority === "urgent" ? <span className="rounded-full bg-amber-50 px-2 py-0.5 text-amber-800">Urgent</span> : null}
            {row.assigneeInactive ? <span className="rounded-full bg-slate-100 px-2 py-0.5 text-slate-700">Inactive assignee</span> : null}
          </div>

          <h4 className="mt-2 text-lg font-bold text-slate-900">{row.title}</h4>

          {row.relatedDisplayLabel && row.relatedEntityType ? (
            <p className="mt-1 text-sm text-slate-600">
              Related: {row.relatedEntityType} · {row.relatedDisplayLabel}
            </p>
          ) : null}

          <p className="mt-1 text-sm text-slate-600">Status: {row.status}</p>
          <p className="mt-1 text-sm text-slate-600">Priority: {row.priority}</p>
          {dueLabel ? <p className="mt-1 text-sm font-semibold text-slate-700">{dueLabel}</p> : null}

          <p className="mt-2 text-sm font-semibold text-slate-800">
            Next action: {row.capabilities.canComplete && row.capabilities.canReassign
              ? "Complete or reassign this Task"
              : row.capabilities.canComplete
                ? "Complete this Task"
                : row.capabilities.canReassign
                  ? "Reassign this Task"
                  : "Coordinate with an authorized operator"}
          </p>
          {!row.capabilities.canComplete && !row.capabilities.canReassign ? (
            <p className="mt-1 text-sm font-semibold text-rose-700">
              Blocked here: your role cannot update this Task.
            </p>
          ) : null}

          {row.assigneeInactive ? (
            <p className="mt-2 text-sm text-rose-700">
              Assigned member is inactive and this task needs reassigned.
            </p>
          ) : (
            <p className="mt-2 text-sm text-slate-600">
              Assignee: {row.assigneeDisplayName ?? "Unassigned"}
            </p>
          )}

          <p className="mt-1 text-xs text-slate-500">Origin: {row.origin}</p>
        </div>

        <div className="shrink-0">
          {row.capabilities.canComplete ? (
            <button
              type="button"
              disabled={anyPending}
              onClick={() => {
                void runMutation(
                  "complete",
                  JSON.stringify({ taskId: row.taskId, action: "complete" }),
                  (operationId) => completeTask({ taskId: row.taskId, operationId }),
                );
              }}
              className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm font-semibold text-slate-900 disabled:opacity-60"
            >
              Complete
            </button>
          ) : null}
        </div>
      </div>

      {row.capabilities.canReassign && assignableMembers.length > 0 ? (
        <div className="mt-4 space-y-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
          <p className="text-sm font-semibold text-slate-700">Reassign</p>
          <div className="flex flex-wrap items-center gap-2">
            <select
              aria-label="Reassign"
              value={selectedAssigneeMembershipId}
              onChange={(event) => setSelectedAssigneeMembershipId(event.target.value)}
              disabled={anyPending}
              className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
            >
              <option value="">Choose an assignee</option>
              {assignableMembers.map((member) => (
                <option key={member.membershipId} value={member.membershipId}>
                  {member.displayName} ({member.role})
                </option>
              ))}
            </select>
            <button
              type="button"
              disabled={anyPending || selectedAssigneeMembershipId === "" || !assignableSet.has(selectedAssigneeMembershipId)}
              onClick={() => {
                if (!assignableSet.has(selectedAssigneeMembershipId)) {
                  setMessage("The selected assignee is not available.");
                  return;
                }

                const nextAssignee = selectedAssigneeMembershipId;
                void runMutation(
                  "assign",
                  JSON.stringify({ taskId: row.taskId, assigneeMembershipId: nextAssignee }),
                  (operationId) => assignTask({
                    taskId: row.taskId,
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
      ) : row.capabilities.canReassign ? (
        <p className="mt-4 text-sm font-semibold text-rose-700">
          Blocked here: no active assignee is available.
        </p>
      ) : null}

      {message ? (
        <p role="status" aria-live="polite" className="mt-3 text-sm text-slate-700">
          {message}
        </p>
      ) : null}
    </article>
  );
}
