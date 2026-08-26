import Link from "next/link";

import type {
  ClientHomeEvaluation, ClientHomeEvaluationState, ClientHomeItem, ClientHomeSection,
} from "@/lib/client-home";

const SECTION_COPY: Record<ClientHomeSection, { title: string; description: string }> = {
  needs_attention: {
    title: "Needs your attention",
    description: "Client Requests waiting for your response.",
  },
  provider_work: {
    title: "What 304 is working on",
    description: "Upcoming Service work and responses ready for provider review.",
  },
  new_business: {
    title: "New business",
    description: "A bounded view of Leads and General Opportunities managed for your Organization.",
  },
  new_services: {
    title: "New Services",
    description: "Accepted Won-sale progress from setup through first delivery work.",
  },
  recently_completed: {
    title: "Recently completed",
    description: "Accepted completion evidence from the last seven Client-local days.",
  },
  latest_report: {
    title: "Latest Service report",
    description: "Your newest immutable finalized report snapshot.",
  },
};

const SOURCE_COPY: Array<{
  label: string;
  state: keyof Pick<ClientHomeEvaluation, "salesState" | "onboardingState" | "requestState" | "deliveryState" | "reportState">;
}> = [
  { label: "New business", state: "salesState" },
  { label: "New Services", state: "onboardingState" },
  { label: "Requests", state: "requestState" },
  { label: "Service delivery", state: "deliveryState" },
  { label: "Reports", state: "reportState" },
];

const STATE_COPY: Record<ClientHomeEvaluationState, string> = {
  complete: "Available",
  incomplete: "Partial",
  non_applicable: "Not included",
  truncated: "Limited",
  unavailable: "Unavailable",
};

const ACTION_COPY: Partial<Record<ClientHomeItem["reason"], string>> = {
  client_request_waiting: "Respond to Request",
  response_under_review: "Open Request history",
  request_completed: "View Request history",
  finalized_service_report: "Open finalized report",
};

function destinationHref(item: ClientHomeItem): string | null {
  if (!item.destination) return null;
  return item.destination.kind === "client_request"
    ? `/client-requests/${item.destination.key}`
    : `/client-service-reports?report=${item.destination.key}`;
}

function formatDate(value: string, timezone: string | null): string {
  return new Intl.DateTimeFormat("en-US", {
    timeZone: timezone ?? "UTC", dateStyle: "medium",
  }).format(new Date(`${value}T12:00:00.000Z`));
}

export function ClientHome({ items, evaluation }: {
  items: ClientHomeItem[];
  evaluation: ClientHomeEvaluation;
}) {
  return (
    <div className="space-y-8">
      <section aria-labelledby="client-home-evidence-status" className="rounded-2xl border border-slate-200 bg-slate-50 p-5">
        <h2 id="client-home-evidence-status" className="text-sm font-bold text-slate-950">
          Evidence status
        </h2>
        <dl className="mt-3 grid gap-3 sm:grid-cols-2 lg:grid-cols-5">
          {SOURCE_COPY.map((source) => (
            <div key={source.state} className="rounded-xl bg-white px-3 py-2 shadow-sm">
              <dt className="text-xs font-semibold text-slate-600">{source.label}</dt>
              <dd className="mt-1 text-sm font-bold text-slate-950">
                {STATE_COPY[evaluation[source.state]]}
              </dd>
            </div>
          ))}
        </dl>
      </section>

      {(["needs_attention", "provider_work", "new_business", "new_services",
        "recently_completed", "latest_report"] as const)
        .map((section) => {
          const sectionItems = items.filter((item) => item.section === section);
          const copy = SECTION_COPY[section];
          return (
            <section key={section} aria-labelledby={`client-home-${section}`} className="space-y-3">
              <div>
                <h2 id={`client-home-${section}`} className="text-xl font-bold text-slate-950">
                  {copy.title}
                </h2>
                <p className="mt-1 text-sm text-slate-600">{copy.description}</p>
                {section === "latest_report" && sectionItems.length > 0 ? (
                  <Link className="mt-2 inline-flex text-sm font-bold text-cyan-800 underline decoration-cyan-300 underline-offset-4" href="/client-service-reports">
                    View report history
                  </Link>
                ) : null}
              </div>
              {sectionItems.length ? (
                <div className="grid gap-4 lg:grid-cols-2">
                  {sectionItems.map((item, index) => (
                    <article key={`${section}-${index}`} className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
                      <div className="flex flex-col gap-2 sm:flex-row sm:items-start sm:justify-between">
                        <div className="min-w-0">
                          <p className="text-xs font-bold uppercase tracking-wide text-cyan-800">
                            {item.clientName}{item.serviceName ? ` · ${item.serviceName}` : ""}
                          </p>
                          <h3 className="mt-2 text-base font-bold text-slate-950">{item.headline}</h3>
                        </div>
                        {item.relevantOn ? (
                          <time className="shrink-0 text-sm font-semibold text-slate-600" dateTime={item.relevantOn}>
                            {formatDate(item.relevantOn, evaluation.organizationTimezone)}
                          </time>
                        ) : null}
                      </div>
                      <p className="mt-3 text-sm leading-6 text-slate-600">{item.detail}</p>
                      {destinationHref(item) ? (
                        <Link
                          className="mt-4 inline-flex rounded-lg bg-slate-950 px-4 py-2 text-sm font-bold text-white"
                          href={destinationHref(item) as string}
                        >
                          {ACTION_COPY[item.reason]}
                        </Link>
                      ) : null}
                      {item.operatorSummary ? (
                        <div className="mt-4 border-t border-slate-100 pt-4">
                          <p className="text-xs font-bold uppercase tracking-wide text-slate-500">Summary</p>
                          <p className="mt-1 whitespace-pre-wrap text-sm leading-6 text-slate-800">{item.operatorSummary}</p>
                          <p className="mt-4 text-xs font-bold uppercase tracking-wide text-slate-500">Priorities</p>
                          <p className="mt-1 whitespace-pre-wrap text-sm leading-6 text-slate-800">{item.operatorPriorities}</p>
                        </div>
                      ) : null}
                    </article>
                  ))}
                </div>
              ) : evaluation.evaluationComplete ? (
                <p className="rounded-xl border border-slate-200 bg-white p-5 text-sm text-slate-600 shadow-sm">
                  No items are currently shown in this section.
                </p>
              ) : null}
            </section>
          );
        })}

      {evaluation.evaluationComplete ? (
        <p className="rounded-xl border border-emerald-200 bg-emerald-50 p-4 text-sm text-emerald-950">
          This bounded Client Home view is complete as of this page load.
        </p>
      ) : (
        <p className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-950">
          {evaluation.isTruncated
            ? `This view shows ${items.length} of ${evaluation.evaluatedSourceCount} supported items. No all-clear conclusion is shown.`
            : "Some source evidence is partial or unavailable. No all-clear conclusion is shown."}
        </p>
      )}
    </div>
  );
}
