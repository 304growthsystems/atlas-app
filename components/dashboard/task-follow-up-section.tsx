import Link from "next/link";

import type { TaskAssignableMember } from "@/lib/task-read-model";
import type { TaskOperationalFollowUp } from "@/lib/task-operational-follow-up";

import { TaskFollowUpCard } from "./task-follow-up-card";

function partitionTaskFollowUp(rows: TaskOperationalFollowUp[]) {
  const overdue: TaskOperationalFollowUp[] = [];
  const inactive: TaskOperationalFollowUp[] = [];
  const urgent: TaskOperationalFollowUp[] = [];

  for (const row of rows) {
    if (row.isOverdue) {
      overdue.push(row);
      continue;
    }
    if (row.assigneeInactive) {
      inactive.push(row);
      continue;
    }
    if (row.priority === "urgent") {
      urgent.push(row);
    }
  }

  return { overdue, inactive, urgent };
}

function FollowUpGroup({
  title,
  rows,
  assignableMembers,
}: {
  title: string;
  rows: TaskOperationalFollowUp[];
  assignableMembers: TaskAssignableMember[];
}) {
  return (
    <section className="space-y-3">
      <h3 className="text-lg font-bold text-slate-900">{title}</h3>
      <ul className="space-y-3">
        {rows.map((row) => (
          <li key={row.taskId}>
            <TaskFollowUpCard row={row} assignableMembers={assignableMembers} />
          </li>
        ))}
      </ul>
    </section>
  );
}

export function TaskFollowUpSection({
  rows,
  assignableMembers,
  isTruncated,
}: {
  rows: TaskOperationalFollowUp[];
  assignableMembers: TaskAssignableMember[];
  isTruncated: boolean;
}) {
  const grouped = partitionTaskFollowUp(rows);
  const countLabel = isTruncated ? "100+" : String(rows.length);

  return (
    <section className="mt-5 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
      <div className="flex items-start justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold">Task Follow-Up</h2>
          <p className="mt-1 text-sm text-slate-600">
            Durable Tasks that now require elevated follow-up.
          </p>
        </div>
        <span className="rounded-full bg-slate-100 px-3 py-1 text-sm font-semibold text-slate-700">
          {countLabel}
        </span>
      </div>

      <div className="mt-4 flex flex-wrap gap-2">
        <Link
          href="/tasks"
          className="rounded-lg border border-slate-300 px-3 py-1.5 text-sm font-semibold text-slate-900 hover:bg-slate-50"
        >
          Open Tasks
        </Link>
      </div>

      {isTruncated ? (
        <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-sm text-amber-900">
          Showing the first 100 Task follow-up items. Additional Tasks may require follow-up.
        </p>
      ) : null}

      {rows.length === 0 ? (
        <p className="mt-4 text-sm text-slate-600">
          No Task follow-up items are visible for your role right now.
        </p>
      ) : (
        <div className="mt-4 space-y-5">
          {grouped.overdue.length > 0 ? (
            <FollowUpGroup
              title="Overdue Tasks"
              rows={grouped.overdue}
              assignableMembers={assignableMembers}
            />
          ) : null}

          {grouped.inactive.length > 0 ? (
            <FollowUpGroup
              title="Inactive Assignment"
              rows={grouped.inactive}
              assignableMembers={assignableMembers}
            />
          ) : null}

          {grouped.urgent.length > 0 ? (
            <FollowUpGroup
              title="Urgent Tasks"
              rows={grouped.urgent}
              assignableMembers={assignableMembers}
            />
          ) : null}
        </div>
      )}
    </section>
  );
}
