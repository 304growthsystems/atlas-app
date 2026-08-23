import Link from "next/link";

import { ScopeNavigation } from "@/components/clients/read-workspace";
import type {
  ClientActivityActorCategory,
  ClientActivityEvaluation,
  ClientActivityItem,
} from "@/lib/client-activity";

const ACTOR_LABELS: Record<ClientActivityActorCategory, string> = {
  client: "Client team",
  provider: "304 team",
  atlas: "Atlas",
};

function formatActivityTime(value: string, timeZone: string): string {
  return new Intl.DateTimeFormat("en-US", {
    timeZone,
    dateStyle: "medium",
    timeStyle: "short",
  }).format(new Date(value));
}

export function ClientActivityTimeline({
  items,
  evaluation,
  thirtyDayHref,
  ninetyDayHref,
}: {
  items: ClientActivityItem[];
  evaluation: ClientActivityEvaluation;
  thirtyDayHref: string;
  ninetyDayHref: string;
}) {
  const hasTimezone = evaluation.organizationTimezone !== null;
  const incomplete = !evaluation.evaluationComplete;

  return (
    <section aria-labelledby="client-activity-heading" className="space-y-4">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <h2 id="client-activity-heading" className="text-xl font-bold">
            Recent Client Activity
          </h2>
          <p className="mt-1 text-sm text-slate-600">
            Accepted Client, contact, location, Service, and Client Request evidence.
          </p>
        </div>
        <ScopeNavigation
          label="Activity window"
          selected={String(evaluation.windowDays)}
          options={[
            { value: "30", label: "30 days", href: thirtyDayHref },
            { value: "90", label: "90 days", href: ninetyDayHref },
          ]}
        />
      </div>

      {hasTimezone ? (
        <p className="text-xs font-semibold uppercase tracking-wide text-slate-500">
          Times shown in {evaluation.organizationTimezone}
        </p>
      ) : null}

      {items.length > 0 && hasTimezone ? (
        <ol className="divide-y divide-slate-200 rounded-2xl border border-slate-200 bg-white px-5 shadow-sm">
          {items.map((item) => (
            <li key={item.activityKey} className="py-4">
              <div className="flex flex-col gap-2 sm:flex-row sm:items-start sm:justify-between">
                <div className="min-w-0">
                  <p className="font-bold text-slate-950">{item.summary}</p>
                  <p className="mt-1 break-words text-sm text-slate-600 [overflow-wrap:anywhere]">
                    {item.contextLabel}
                  </p>
                </div>
                <time className="shrink-0 text-sm font-semibold text-slate-600" dateTime={item.occurredAt}>
                  {formatActivityTime(item.occurredAt, evaluation.organizationTimezone!)}
                </time>
              </div>
              <div className="mt-3 flex flex-wrap items-center gap-3 text-xs font-bold uppercase tracking-wide text-slate-500">
                <span>{ACTOR_LABELS[item.actorCategory]}</span>
                {item.destination?.kind === "client_request" ? (
                  <Link className="text-cyan-800 underline decoration-cyan-300 underline-offset-4" href={`/client-requests/${item.destination.key}`}>
                    Open Client Request
                  </Link>
                ) : null}
              </div>
            </li>
          ))}
        </ol>
      ) : null}

      {items.length === 0 && evaluation.evaluationComplete ? (
        <p className="rounded-xl border border-slate-200 bg-white p-5 text-sm text-slate-600 shadow-sm">
          No supported Client activity was recorded in this {evaluation.windowDays}-day window.
        </p>
      ) : null}

      {incomplete ? (
        <p className="rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">
          {evaluation.isTruncated
            ? `This bounded view shows the newest ${items.length} of ${evaluation.evaluatedActivityCount} supported activity records.`
            : "Activity timing is unavailable until the Client organization timezone is confirmed. No no-activity conclusion is shown."}
        </p>
      ) : null}
    </section>
  );
}
