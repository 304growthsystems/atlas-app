import type { Task, TaskAssignableMember, TaskScope } from "@/lib/task-read-model";

import { TaskActions } from "@/components/tasks/task-actions";
import { TaskHistory } from "@/components/tasks/task-history";
import { formatUtcDateTime } from "@/lib/task-client-utils";
import type { TaskRelationType } from "@/lib/task-relation-options";

export interface TaskListProps {
  scope: Exclude<TaskScope, "all">;
  tasks: Task[];
  assignableMembers: TaskAssignableMember[];
  relationTypes?: TaskRelationType[];
}

function statusLabel(status: Task["status"]): string {
  if (status === "in_progress") return "in progress";
  return status;
}

function terminalLabel(task: Task): string {
  if (task.status === "completed" && task.completedAt) {
    return `Completed ${formatUtcDateTime(task.completedAt)} UTC`;
  }
  if (task.status === "canceled" && task.canceledAt) {
    return `Canceled ${formatUtcDateTime(task.canceledAt)} UTC`;
  }
  return "";
}

function emptyState(scope: Exclude<TaskScope, "all">): string {
  if (scope === "completed") return "No completed tasks are currently visible to you.";
  if (scope === "canceled") return "No canceled tasks are currently visible to you.";
  return "No active tasks are currently visible to you.";
}

export function TaskList({
  scope,
  tasks,
  assignableMembers,
  relationTypes = [],
}: TaskListProps) {
  if (tasks.length === 0) {
    return (
      <section className="mt-5 rounded-2xl border border-slate-200 bg-white p-6 shadow-sm">
        <p className="text-sm text-slate-600">{emptyState(scope)}</p>
      </section>
    );
  }

  return (
    <ul className="mt-5 space-y-4">
      {tasks.map((task) => (
        <li key={task.taskId} className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
          <div className="flex flex-wrap items-start justify-between gap-3">
            <div>
              <h3 className="text-lg font-bold text-slate-900">{task.title}</h3>
              {task.description ? (
                <p className="mt-2 text-sm text-slate-600">{task.description}</p>
              ) : null}
            </div>
            <div className="flex gap-2">
              <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-semibold text-slate-700">
                {statusLabel(task.status)}
              </span>
              <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-semibold text-slate-700">
                {task.priority}
              </span>
              {task.isOverdue ? (
                <span className="rounded-full bg-rose-100 px-3 py-1 text-xs font-semibold text-rose-800">
                  overdue
                </span>
              ) : null}
            </div>
          </div>

          <dl className="mt-4 grid gap-2 text-sm sm:grid-cols-2">
            <div>
              <dt className="font-semibold text-slate-700">Assignee</dt>
              <dd className="text-slate-600">{task.assigneeDisplayName ?? "Unassigned"}</dd>
            </div>
            <div>
              <dt className="font-semibold text-slate-700">Related</dt>
              <dd className="text-slate-600">
                {task.relatedEntityType && task.relatedDisplayLabel
                  ? `${task.relatedEntityType}: ${task.relatedDisplayLabel}`
                  : "No related entity"}
              </dd>
            </div>
            <div>
              <dt className="font-semibold text-slate-700">Due</dt>
              <dd className="text-slate-600">
                {task.dueAt ? `${formatUtcDateTime(task.dueAt)} UTC` : "No due date"}
              </dd>
            </div>
            <div>
              <dt className="font-semibold text-slate-700">Updated</dt>
              <dd className="text-slate-600">{formatUtcDateTime(task.updatedAt)} UTC</dd>
            </div>
          </dl>

          {(task.status === "completed" || task.status === "canceled") ? (
            <p className="mt-4 text-sm font-semibold text-slate-700">{terminalLabel(task)}</p>
          ) : (
            <TaskActions
              task={task}
              assignableMembers={assignableMembers}
              relationTypes={relationTypes}
            />
          )}
          <TaskHistory taskId={task.taskId} />
        </li>
      ))}
    </ul>
  );
}
