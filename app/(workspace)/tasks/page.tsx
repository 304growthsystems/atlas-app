import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { CreateTaskForm } from "@/components/tasks/create-task-form";
import { TaskList } from "@/components/tasks/task-list";
import {
  loadTaskAssignableMembersForCreation,
  loadTasks,
  type TaskScope,
} from "@/lib/task-read-model";
import { getCurrentContext } from "@/lib/auth";
import { loadCurrentManagedServiceContext } from "@/lib/managed-service";
import { taskRelationTypesForRole } from "@/lib/task-relation-options";

export const metadata: Metadata = { title: "Tasks" };

const ALLOWED_SCOPES: Array<Exclude<TaskScope, "all">> = [
  "active",
  "completed",
  "canceled",
];

function resolveScope(value: string | undefined): Exclude<TaskScope, "all"> {
  if (value && ALLOWED_SCOPES.includes(value as Exclude<TaskScope, "all">)) {
    return value as Exclude<TaskScope, "all">;
  }
  return "active";
}

function queueLabel(role: string): string {
  if (role === "owner" || role === "administrator") {
    return "Organization Work Queue";
  }
  if (role === "salesperson") {
    return "My Work";
  }
  if (role === "finance") {
    return "Finance and Assigned Work";
  }
  if (role === "designer") {
    return "Artwork and Production Work";
  }
  return "Authorized Work Queue";
}

export default async function TasksPage({
  searchParams,
}: {
  searchParams: Promise<{ scope?: string }>;
}) {
  const { scope: rawScope } = await searchParams;
  const scope = resolveScope(rawScope);
  const context = await getCurrentContext();
  if (await loadCurrentManagedServiceContext(context.supabase)) notFound();
  const [tasks, assignableMembers] = await Promise.all([
    loadTasks(scope),
    loadTaskAssignableMembersForCreation(),
  ]);

  const queueHeading = queueLabel(context.membership.role);
  const relationTypes = taskRelationTypesForRole(context.membership.role);

  return (
    <>
      <ApplicationHeader title="Tasks" />
      <PageContainer>
        <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
          <h1 className="text-2xl font-black tracking-tight">Tasks</h1>
          <p className="mt-2 text-sm text-slate-600">{queueHeading}</p>
          <nav className="mt-4 flex flex-wrap gap-2" aria-label="Task scope">
            {ALLOWED_SCOPES.map((value) => {
              const selected = scope === value;
              return (
                <Link
                  key={value}
                  href={value === "active" ? "/tasks" : `/tasks?scope=${value}`}
                  aria-current={selected ? "page" : undefined}
                  className={[
                    "rounded-lg border px-3 py-1.5 text-sm font-semibold",
                    selected
                      ? "border-slate-900 bg-slate-900 text-white"
                      : "border-slate-300 bg-white text-slate-900 hover:bg-slate-50",
                  ].join(" ")}
                >
                  {value === "active" ? "Active Tasks" : value === "completed" ? "Completed" : "Canceled"}
                </Link>
              );
            })}
          </nav>
        </section>

        {scope === "active" ? (
          <CreateTaskForm
            assignableMembers={assignableMembers}
            relationTypes={relationTypes}
          />
        ) : null}

        <TaskList
          scope={scope}
          tasks={tasks}
          assignableMembers={assignableMembers}
          relationTypes={relationTypes}
        />
      </PageContainer>
    </>
  );
}
