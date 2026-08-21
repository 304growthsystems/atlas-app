import type { Metadata } from "next";
import Link from "next/link";
import { ApplicationHeader } from "@/components/application-shell/application-header";
import { requireDirectMailAccess } from "@/components/application-shell/direct-mail-boundary";
import { PageContainer } from "@/components/application-shell/page-container";
import { StartRenewalFollowUp } from "@/components/pipeline/start-renewal-follow-up";
import { loadRenewalPipeline } from "@/lib/renewal-pipeline";

export const metadata: Metadata = { title: "Sales Pipeline" };

type PipelinePageProps = {
  searchParams: Promise<{ focus?: string | string[] }>;
};

const opaqueCandidateKey = /^ccn1_[0-9a-f]{64}$/;

function formatDate(value: string): string {
  return new Intl.DateTimeFormat("en-US", {
    dateStyle: "medium",
    timeZone: "UTC",
  }).format(new Date(`${value}T00:00:00Z`));
}

function formatCompletedAt(value: string): string {
  return new Intl.DateTimeFormat("en-US", {
    dateStyle: "medium",
    timeZone: "UTC",
  }).format(new Date(value));
}

function stageLabel(value: string): string {
  return value.replaceAll("_", " ").replace(/\b\w/gu, (letter) => letter.toUpperCase());
}

export default async function PipelinePage({ searchParams }: PipelinePageProps) {
  await requireDirectMailAccess();
  const [{ focus }, pipeline] = await Promise.all([
    searchParams,
    loadRenewalPipeline(),
  ]);
  const focusKey = typeof focus === "string" && opaqueCandidateKey.test(focus)
    ? focus
    : null;
  const hasRenewalWork = pipeline.candidates.length > 0
    || pipeline.activeOpportunities.length > 0;

  return (
    <>
      <ApplicationHeader title="Sales Pipeline" />
      <PageContainer>
        <section className="overflow-hidden rounded-2xl border border-slate-900 bg-slate-950 text-white shadow-sm">
          <div className="grid gap-5 p-5 sm:p-6 lg:grid-cols-[1fr_auto] lg:items-end">
            <div>
              <p className="text-xs font-bold uppercase tracking-[0.18em] text-amber-300">
                Retention starts with a human decision
              </p>
              <h2 className="mt-2 text-3xl font-black tracking-tight">Renewal follow-up</h2>
              <p className="mt-2 max-w-2xl text-sm text-slate-300">
                Review completed Campaign history and deliberately start a new sales Opportunity. Historical production and payment records remain unchanged.
              </p>
            </div>
            <div className="flex gap-6">
              <div>
                <p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-400">Candidates</p>
                <p className="mt-1 text-3xl font-black">{pipeline.candidates.length}</p>
              </div>
              <div>
                <p className="text-xs font-bold uppercase tracking-[0.12em] text-amber-300">Active</p>
                <p className="mt-1 text-3xl font-black">{pipeline.activeOpportunities.length}</p>
              </div>
            </div>
          </div>
        </section>

        {!hasRenewalWork ? (
          <section className="rounded-2xl border border-emerald-200 bg-emerald-50 p-5">
            <h2 className="text-xl font-bold text-emerald-950">No renewal attention required</h2>
            <p className="mt-1 text-sm text-emerald-900">
              No completed sales are awaiting renewal follow-up for your current role and Organization.
            </p>
          </section>
        ) : null}

        <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
          <div className="flex flex-wrap items-end justify-between gap-3">
            <div>
              <p className="text-xs font-bold uppercase tracking-[0.15em] text-red-700">In progress</p>
              <h2 className="mt-1 text-xl font-black text-slate-950">Active renewal Opportunities</h2>
            </div>
            <span className="rounded-full bg-slate-100 px-3 py-1 text-sm font-bold text-slate-700">
              {pipeline.activeOpportunities.length}
            </span>
          </div>
          {pipeline.activeOpportunities.length === 0 ? (
            <p className="mt-4 text-sm text-slate-600">No renewal follow-up is active right now.</p>
          ) : (
            <ul className="mt-4 grid gap-4 lg:grid-cols-2">
              {pipeline.activeOpportunities.map((opportunity) => (
                <li key={opportunity.opportunityKey} className="rounded-xl border border-slate-200 bg-slate-50 p-4">
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <p className="font-black text-slate-950">{opportunity.advertiserName}</p>
                    <span className="rounded-full bg-amber-100 px-2.5 py-1 text-xs font-bold text-amber-900">
                      {stageLabel(opportunity.stage)}
                    </span>
                  </div>
                  <dl className="mt-3 grid gap-2 text-sm sm:grid-cols-2">
                    <div><dt className="font-bold text-slate-500">Prior Campaign</dt><dd className="text-slate-800">{opportunity.sourceCampaignName}</dd></div>
                    <div><dt className="font-bold text-slate-500">Assigned owner</dt><dd className="text-slate-800">{opportunity.assignedOwnerName}</dd></div>
                    <div><dt className="font-bold text-slate-500">Next follow-up</dt><dd className="text-slate-800">{formatDate(opportunity.nextFollowUpOn)}</dd></div>
                  </dl>
                  {opportunity.stage === "reserved" ? (
                    <Link
                      href={`/campaigns?destination=${opportunity.campaignKey}`}
                      className="mt-4 inline-flex rounded-lg border border-emerald-300 bg-emerald-50 px-3 py-2 text-sm font-bold text-emerald-950 hover:border-emerald-500"
                    >
                      Reservation started. Continue the existing sale workflow from the Campaign.
                    </Link>
                  ) : (
                    <Link
                      href={`/campaigns?renewal=${opportunity.opportunityKey}`}
                      className="mt-4 inline-flex rounded-lg bg-red-700 px-4 py-2 text-sm font-bold text-white"
                    >
                      Choose Campaign and reserve
                    </Link>
                  )}
                </li>
              ))}
            </ul>
          )}
        </section>

        <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
          <div className="flex flex-wrap items-end justify-between gap-3">
            <div>
              <p className="text-xs font-bold uppercase tracking-[0.15em] text-red-700">Historical signal</p>
              <h2 className="mt-1 text-xl font-black text-slate-950">Renewal candidates</h2>
              <p className="mt-1 text-sm text-slate-600">Candidates are derived from completed Campaigns and disappear after an active renewal Opportunity is created.</p>
            </div>
            <span className="rounded-full bg-slate-100 px-3 py-1 text-sm font-bold text-slate-700">
              {pipeline.candidates.length}
            </span>
          </div>
          {pipeline.candidates.length === 0 ? (
            <p className="mt-4 text-sm text-slate-600">No completed sales are awaiting renewal follow-up.</p>
          ) : (
            <ul className="mt-4 grid gap-4 xl:grid-cols-2">
              {pipeline.candidates.map((candidate) => {
                const focused = candidate.candidateKey === focusKey;
                return (
                  <li
                    key={candidate.candidateKey}
                    className={focused
                      ? "rounded-xl border-2 border-red-700 bg-red-50/40 p-4 shadow-sm"
                      : "rounded-xl border border-slate-200 p-4"}
                  >
                    {focused ? (
                      <p className="mb-2 text-xs font-black uppercase tracking-[0.12em] text-red-700">
                        Opened from Command Center
                      </p>
                    ) : null}
                    <div className="flex flex-wrap items-start justify-between gap-2">
                      <div>
                        <h3 className="font-black text-slate-950">{candidate.advertiserName}</h3>
                        <p className="mt-1 text-sm text-slate-600">Prior Campaign: {candidate.sourceCampaignName}</p>
                      </div>
                      <span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs font-bold text-slate-700">
                        {candidate.queueScope === "personal" ? "My queue" : "Organization queue"}
                      </span>
                    </div>
                    <dl className="mt-3 grid gap-2 text-sm sm:grid-cols-2">
                      <div><dt className="font-bold text-slate-500">Completed</dt><dd className="text-slate-800">{formatCompletedAt(candidate.completedAt)}</dd></div>
                      <div><dt className="font-bold text-slate-500">Suggested owner</dt><dd className="text-slate-800">{candidate.suggestedOwnerName}</dd></div>
                    </dl>
                    {candidate.hasOutstandingReceivable ? (
                      <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-sm text-amber-950">
                        A receivable remains open. Collections stay separate and continue in Payments; this signal does not expose financial amounts.
                      </p>
                    ) : null}
                    <StartRenewalFollowUp
                      candidateKey={candidate.candidateKey}
                      advertiserName={candidate.advertiserName}
                      sourceCampaignName={candidate.sourceCampaignName}
                    />
                  </li>
                );
              })}
            </ul>
          )}
        </section>
      </PageContainer>
    </>
  );
}
