import type { ClientHomeEvaluation, ClientHomeItem, ClientHomeSection } from "@/lib/client-home";

const SECTION_COPY: Record<ClientHomeSection, { title: string; description: string }> = {
  needs_attention: {
    title: "Needs your attention",
    description: "Client Requests waiting for your response.",
  },
  provider_work: {
    title: "What 304 is working on",
    description: "Upcoming Service work and responses ready for provider review.",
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
      {(["needs_attention", "provider_work", "recently_completed", "latest_report"] as const)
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
            : "Client-local timing is not confirmed, so time-based sections may be incomplete. No all-clear conclusion is shown."}
        </p>
      )}
    </div>
  );
}
