import Link from "next/link";

import type {
  ManagedLeadAttempt,
  ManagedLeadDetailSnapshot,
} from "@/lib/managed-lead-detail";

function label(value: string): string {
  return value.replaceAll("_", " ");
}
function formatDate(value: string | null): string {
  if (!value) return "No further follow-up";
  return new Intl.DateTimeFormat("en-US", {
    dateStyle: "medium",
    timeZone: "UTC",
  }).format(new Date(`${value}T12:00:00.000Z`));
}

function formatTimestamp(value: string, timezone: string): string {
  return new Intl.DateTimeFormat("en-US", {
    dateStyle: "medium",
    timeStyle: "short",
    timeZone: timezone,
  }).format(new Date(value));
}

function Fact({ label: term, children }: {
  label: string;
  children: React.ReactNode;
}) {
  return (
    <div className="min-w-0">
      <dt className="text-xs font-bold uppercase tracking-[0.14em] text-slate-500">{term}</dt>
      <dd className="mt-1 break-words text-sm font-semibold text-slate-900 [overflow-wrap:anywhere]">
        {children}
      </dd>
    </div>
  );
}

function AttemptCard({ attempt, providerView, timezone }: {
  attempt: ManagedLeadAttempt;
  providerView: boolean;
  timezone: string;
}) {
  return (
    <li className="relative pl-9">
      <span className="absolute left-0 top-1.5 h-4 w-4 rounded-full border-4 border-white bg-cyan-600 shadow ring-1 ring-cyan-700" />
      <article className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
        <div className="flex flex-col gap-2 sm:flex-row sm:items-start sm:justify-between">
          <div>
            <p className="text-xs font-bold uppercase tracking-[0.14em] text-cyan-800">
              {label(attempt.channel)} / {label(attempt.outcome)}
            </p>
            <h3 className="mt-1 text-lg font-black capitalize text-slate-950">
              {label(attempt.resultingStage)}
            </h3>
          </div>
          <time className="shrink-0 text-sm font-semibold text-slate-600" dateTime={attempt.attemptedAt}>
            {formatTimestamp(attempt.attemptedAt, timezone)}
          </time>
        </div>
        <p className="mt-3 text-sm leading-6 text-slate-700">
          {providerView
            ? attempt.summary
            : "304 recorded this contact attempt. Internal working notes are not shared."}
        </p>
        <dl className="mt-4 grid gap-3 border-t border-slate-100 pt-4 sm:grid-cols-2">
          <Fact label="Recorded by">{attempt.recordedByName}</Fact>
          <Fact label="Next follow-up">{formatDate(attempt.nextFollowUpOn)}</Fact>
        </dl>
      </article>
    </li>
  );
}

export function ManagedLeadDetailView({ snapshot }: {
  snapshot: ManagedLeadDetailSnapshot;
}) {
  const { lead } = snapshot;
  const providerView = lead.viewer === "provider";
  const backHref = providerView ? "/managed-leads" : "/client-home";
  const backLabel = providerView ? "Managed Leads" : "Client Home";

  return (
    <div className="space-y-6">
      <nav aria-label="Breadcrumb" className="flex flex-wrap items-center gap-2 text-sm text-slate-600">
        <Link className="font-bold text-red-700 hover:underline" href={backHref}>{backLabel}</Link>
          <span aria-hidden="true">/</span>
          <span aria-current="page" className="font-semibold text-slate-950">Lead detail</span>
          {lead.stage === "converted" ? (
            <Link className="ml-auto rounded-lg bg-emerald-800 px-3 py-2 font-bold text-white" href="/sales-opportunities">
              Open Sales Opportunities
            </Link>
          ) : null}
      </nav>

      <article className="overflow-hidden rounded-3xl border border-slate-200 bg-white shadow-sm">
        <header className="bg-[radial-gradient(circle_at_top_right,_#0e7490,_transparent_42%),linear-gradient(135deg,#020617,#172554)] px-5 py-7 text-white sm:px-8">
          <p className="text-xs font-bold uppercase tracking-[0.2em] text-cyan-200">
            {providerView ? "Managed sales record" : "Lead activity shared with your team"}
          </p>
          <h1 className="mt-2 break-words text-3xl font-black tracking-tight sm:text-4xl [overflow-wrap:anywhere]">
            {lead.businessName}
          </h1>
          <div className="mt-4 flex flex-wrap gap-2 text-xs font-bold uppercase tracking-wide">
            <span className="rounded-full bg-white/10 px-3 py-1 capitalize">{label(lead.stage)}</span>
            <span className="rounded-full bg-cyan-300 px-3 py-1 text-slate-950">
              Next: {formatDate(lead.nextFollowUpOn)}
            </span>
          </div>
        </header>

        <div className="space-y-6 p-5 sm:p-8">
          <dl className="grid gap-5 rounded-2xl bg-slate-50 p-5 sm:grid-cols-2 lg:grid-cols-3">
            <Fact label="Contact">{lead.contactName}</Fact>
            <Fact label="Email">{lead.contactEmail ?? "Not recorded"}</Fact>
            <Fact label="Phone">{lead.contactPhone ?? "Not recorded"}</Fact>
            <Fact label="Source">{lead.sourceLabel}</Fact>
            <Fact label={providerView ? "Assigned operator" : "Managed by"}>
              {lead.assignedOperatorName}
            </Fact>
            <Fact label="Current stage"><span className="capitalize">{label(lead.stage)}</span></Fact>
          </dl>

          {providerView && lead.contextNote ? (
            <section aria-labelledby="lead-context-heading" className="rounded-2xl border border-cyan-200 bg-cyan-50 p-5">
              <h2 id="lead-context-heading" className="font-black text-slate-950">Provider context</h2>
              <p className="mt-2 whitespace-pre-wrap break-words text-sm leading-6 text-slate-700 [overflow-wrap:anywhere]">
                {lead.contextNote}
              </p>
            </section>
          ) : !providerView ? (
            <p className="rounded-2xl border border-slate-200 bg-slate-50 p-4 text-sm text-slate-700">
              Internal provider notes and individual operator attribution are not included in this Client view.
            </p>
          ) : null}

          <dl className="grid gap-4 border-t border-slate-200 pt-5 sm:grid-cols-2">
            <Fact label="Lead created">
              {lead.organizationTimezone
                ? formatTimestamp(lead.createdAt, lead.organizationTimezone)
                : "Client-local time unavailable"}
            </Fact>
            <Fact label="Last updated">
              {lead.organizationTimezone
                ? formatTimestamp(lead.updatedAt, lead.organizationTimezone)
                : "Client-local time unavailable"}
            </Fact>
          </dl>
        </div>
      </article>

      <section aria-labelledby="attempt-timeline-heading" className="space-y-4">
        <div className="flex flex-col gap-2 sm:flex-row sm:items-end sm:justify-between">
          <div>
            <p className="text-xs font-bold uppercase tracking-[0.16em] text-cyan-800">Immutable evidence</p>
            <h2 id="attempt-timeline-heading" className="mt-1 text-2xl font-black text-slate-950">
              Contact attempt timeline
            </h2>
            <p className="mt-1 text-sm text-slate-600">
              Newest accepted contact evidence first, shown in the Client Organization timezone.
            </p>
          </div>
          <span className="w-fit rounded-full bg-slate-950 px-3 py-1 text-sm font-bold text-white">
            {snapshot.isTruncated ? `${snapshot.attempts.length}+` : snapshot.attempts.length}
          </span>
        </div>

        {lead.organizationTimezone && snapshot.attempts.length > 0 ? (
          <ol className="relative grid gap-4 before:absolute before:bottom-5 before:left-[0.45rem] before:top-5 before:w-px before:bg-cyan-200">
            {snapshot.attempts.map((attempt) => (
              <AttemptCard
                key={attempt.attemptKey}
                attempt={attempt}
                providerView={providerView}
                timezone={lead.organizationTimezone!}
              />
            ))}
          </ol>
        ) : null}

        {snapshot.attempts.length === 0 && snapshot.evaluationComplete ? (
          <p className="rounded-2xl border border-slate-200 bg-white p-5 text-sm text-slate-700 shadow-sm">
            No contact attempts have been recorded for this lead.
          </p>
        ) : null}

        {!snapshot.evaluationComplete ? (
          <p className="rounded-2xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-950">
            {snapshot.isTruncated
              ? `This bounded timeline shows the newest ${snapshot.attempts.length} of ${snapshot.evaluatedAttemptCount} contact attempts.`
              : "Client-local timing is unavailable, so the attempt timeline cannot be presented as complete."}
          </p>
        ) : null}
      </section>
    </div>
  );
}
