import Link from "next/link";

import type { ServiceOperationalAttention } from "@/lib/service-operational-attention";
import { getServiceOperationalAttentionRoute } from "@/lib/service-operational-attention-route";

type Group = {
  title: "Configuration" | "Overdue" | "Due Today";
  rows: ServiceOperationalAttention[];
};

function partitionRows(rows: ServiceOperationalAttention[]): Group[] {
  const configuration: ServiceOperationalAttention[] = [];
  const overdue: ServiceOperationalAttention[] = [];
  const dueToday: ServiceOperationalAttention[] = [];

  for (const row of rows) {
    if (row.conditionCode === "service_operational_timezone_invalid") {
      configuration.push(row);
    } else if (row.conditionCode === "service_occurrence_overdue") {
      overdue.push(row);
    } else {
      dueToday.push(row);
    }
  }

  return [
    { title: "Configuration", rows: configuration },
    { title: "Overdue", rows: overdue },
    { title: "Due Today", rows: dueToday },
  ];
}

function formatSchedule(row: ServiceOperationalAttention): string | null {
  if (row.conditionCode === "service_operational_timezone_invalid") return null;
  if (row.conditionCode === "service_occurrence_due_today") {
    return `Due today · ${row.scheduledOn}`;
  }
  const daysOverdue = Math.abs(row.daysRelative ?? 0);
  return `${daysOverdue} day${daysOverdue === 1 ? "" : "s"} overdue · ${row.scheduledOn}`;
}

function formatStatus(status: "open" | "in_progress"): string {
  return status === "in_progress" ? "In progress" : "Open";
}

function AttentionCard({ row }: { row: ServiceOperationalAttention }) {
  const route = getServiceOperationalAttentionRoute(row);
  const schedule = formatSchedule(row);

  return (
    <li className="min-w-0 rounded-xl border border-slate-200 p-4">
      <article className="min-w-0">
        <div className="flex min-w-0 flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
          <div className="min-w-0">
            <p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-500">
              {row.severity === "critical" ? "Critical service configuration" : "Service delivery"}
            </p>
            <h4 className="mt-1 break-words font-bold text-slate-900 [overflow-wrap:anywhere]">
              {row.display.title}
            </h4>
            <p className="mt-1 break-words text-sm text-slate-600 [overflow-wrap:anywhere]">
              {row.display.detail}
            </p>
            {row.display.contextLabel ? (
              <p className="mt-1 break-words text-sm font-semibold text-slate-700 [overflow-wrap:anywhere]">
                Client: {row.display.contextLabel}
              </p>
            ) : null}
            {schedule ? (
              <p className="mt-2 text-xs font-semibold text-slate-700">{schedule}</p>
            ) : null}
            <p className="mt-2 text-sm font-semibold text-slate-800">
              Next action: {row.actionCode === "service_configuration_review"
                ? "Correct the service attention configuration"
                : "Review the service obligation"}
            </p>
            {!row.canAct ? (
              <p className="mt-1 text-sm font-semibold text-rose-700">
                Blocked here: your role cannot perform this action.
              </p>
            ) : null}
          </div>

          {route ? (
            <Link
              href={route.href}
              aria-label={`${route.label}: ${row.display.title}`}
              className="shrink-0 self-start rounded-lg border border-slate-300 px-3 py-1.5 text-sm font-semibold text-slate-900 hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-slate-900"
            >
              {route.label}
            </Link>
          ) : row.canAct ? (
            <p className="shrink-0 text-sm font-semibold text-slate-600">
              Blocked here: no in-app destination is available.
            </p>
          ) : null}
        </div>

        {row.activeTaskHandoff ? (
          <div className="mt-3 min-w-0 rounded-lg border border-slate-200 bg-slate-50 p-3">
            <div className="flex flex-wrap items-center gap-2">
              <p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-500">
                Active Task handoff
              </p>
              <span className="rounded-full bg-white px-2 py-0.5 text-xs font-semibold text-slate-700 ring-1 ring-slate-200">
                {formatStatus(row.activeTaskHandoff.status)}
              </span>
            </div>
            <p className="mt-2 break-words text-sm font-semibold text-slate-900 [overflow-wrap:anywhere]">
              {row.activeTaskHandoff.title}
            </p>
            <p className="mt-1 break-words text-xs text-slate-600 [overflow-wrap:anywhere]">
              Assignee: {row.activeTaskHandoff.assigneeDisplayName ?? "Unassigned"}
            </p>
          </div>
        ) : row.conditionCode !== "service_operational_timezone_invalid" ? (
          <p className="mt-3 text-xs font-semibold text-slate-600">No active Task handoff</p>
        ) : null}
      </article>
    </li>
  );
}

export function ServiceOperationalAttentionSection({
  rows,
  isTruncated,
}: {
  rows: ServiceOperationalAttention[];
  isTruncated: boolean;
}) {
  const countLabel = isTruncated ? "100+" : String(rows.length);
  const groups = partitionRows(rows);

  return (
    <section className="mt-5 min-w-0 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
      <div className="flex min-w-0 items-start justify-between gap-3">
        <div className="min-w-0">
          <h2 className="break-words text-xl font-bold">Service Operational Attention</h2>
          <p className="mt-1 text-sm text-slate-600">
            Client Service work that currently needs operational attention.
          </p>
        </div>
        <span className="shrink-0 rounded-full bg-slate-100 px-3 py-1 text-sm font-semibold text-slate-700">
          {countLabel}
        </span>
      </div>

      {isTruncated ? (
        <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-sm text-amber-900">
          Showing the first 100 Service attention items. Additional Service Occurrences may require review.
        </p>
      ) : null}

      {rows.length === 0 ? (
        <p className="mt-4 text-sm text-slate-600">No service attention items are visible for your role right now.</p>
      ) : (
        <div className="mt-5 min-w-0 space-y-5">
          {groups.map((group) => group.rows.length > 0 ? (
            <section key={group.title} className="min-w-0">
              <h3 className="text-lg font-bold text-slate-900">{group.title}</h3>
              <ul className="mt-3 min-w-0 space-y-3">
                {group.rows.map((row) => (
                  <AttentionCard key={row.attentionKey} row={row} />
                ))}
              </ul>
            </section>
          ) : null)}
        </div>
      )}
    </section>
  );
}
