import type { Metadata } from "next";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import {
  Breadcrumbs,
  EmptyState,
  ScopeNavigation,
  StatusBadge,
  formatDate,
  formatDateTime,
} from "@/components/clients/read-workspace";
import { getCurrentContext } from "@/lib/auth";
import { loadClient } from "@/lib/client-access";
import { loadClientService } from "@/lib/client-services";
import { ApplicationQueryError } from "@/lib/query";
import { canViewClientServiceOperations } from "@/lib/security";
import {
  loadServiceObligationOccurrences,
  type ServiceOccurrenceScope,
} from "@/lib/service-obligation-occurrences";
import { loadServiceObligation } from "@/lib/service-obligations";
import { isCanonicalUuid } from "@/lib/validation";

export const metadata: Metadata = { title: "Service Obligation details" };

type OccurrenceView = Exclude<ServiceOccurrenceScope, "all">;

function resolveOccurrenceScope(
  value: string | string[] | undefined,
): OccurrenceView {
  return typeof value === "string"
    && ["open", "satisfied", "waived"].includes(value)
    ? value as OccurrenceView
    : "open";
}

const SCHEDULE_LABELS = {
  one_time: "One time",
  weekly: "Weekly",
  monthly: "Monthly",
} as const;

const EMPTY_COPY: Record<OccurrenceView, string> = {
  open: "No open occurrences are currently materialized.",
  satisfied: "No satisfied occurrences are recorded.",
  waived: "No waived occurrences are recorded.",
};

export default async function ServiceObligationDetailPage({ params, searchParams }: {
  params: Promise<{
    clientId: string;
    clientServiceId: string;
    obligationId: string;
  }>;
  searchParams: Promise<{ occurrences?: string | string[] }>;
}) {
  const [route, query, { membership }] = await Promise.all([
    params,
    searchParams,
    getCurrentContext(),
  ]);
  const { clientId, clientServiceId, obligationId } = route;
  if (!isCanonicalUuid(clientId)
    || !isCanonicalUuid(clientServiceId)
    || !isCanonicalUuid(obligationId)
    || !canViewClientServiceOperations(membership.role)) notFound();
  const occurrenceScope = resolveOccurrenceScope(query.occurrences);

  let result;
  try {
    result = await Promise.all([
      loadClient(clientId),
      loadClientService(clientId, clientServiceId),
      loadServiceObligation(clientServiceId, obligationId),
      loadServiceObligationOccurrences(obligationId, occurrenceScope),
    ]);
  } catch (error) {
    if (error instanceof ApplicationQueryError) notFound();
    throw error;
  }
  const [client, service, obligation, occurrences] = result;
  if (!client || !service || !obligation) notFound();

  return (
    <>
      <ApplicationHeader title={obligation.title} eyebrow="Service Obligation" />
      <PageContainer>
        <Breadcrumbs items={[
          { label: "Clients", href: "/clients" },
          { label: client.name, href: `/clients/${clientId}` },
          {
            label: service.serviceName,
            href: `/clients/${clientId}/services/${clientServiceId}`,
          },
          { label: obligation.title },
        ]} />

        <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
          <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
            <h2 className="text-lg font-bold">Obligation schedule</h2>
            <StatusBadge value={obligation.status} />
          </div>
          {obligation.description ? (
            <p className="mt-3 max-w-3xl text-sm leading-6 text-slate-700">{obligation.description}</p>
          ) : null}
          <dl className="mt-5 grid gap-4 sm:grid-cols-3">
            <Detail label="Schedule" value={SCHEDULE_LABELS[obligation.scheduleType]} />
            <Detail label="Anchor date" value={formatDate(obligation.anchorOn)} />
            <Detail label="Next due date" value={formatDate(obligation.nextDueOn)} />
          </dl>
        </section>

        <section aria-labelledby="occurrences-heading" className="space-y-4">
          <div className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
            <div>
              <h2 id="occurrences-heading" className="text-xl font-bold">Occurrences</h2>
              <p className="mt-1 text-sm text-slate-600">Materialized delivery dates in the selected status view.</p>
            </div>
            <ScopeNavigation
              label="Occurrence status"
              selected={occurrenceScope}
              options={[
                {
                  value: "open",
                  label: "Open",
                  href: `/clients/${clientId}/services/${clientServiceId}/obligations/${obligationId}`,
                },
                {
                  value: "satisfied",
                  label: "Satisfied",
                  href: `/clients/${clientId}/services/${clientServiceId}/obligations/${obligationId}?occurrences=satisfied`,
                },
                {
                  value: "waived",
                  label: "Waived",
                  href: `/clients/${clientId}/services/${clientServiceId}/obligations/${obligationId}?occurrences=waived`,
                },
              ]}
            />
          </div>

          {occurrences.length > 0 ? (
            <div className="overflow-x-auto rounded-2xl border border-slate-200 bg-white shadow-sm">
              <table className="min-w-full divide-y divide-slate-200 text-left text-sm">
                <thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-600">
                  <tr>
                    <th scope="col" className="px-5 py-3">Scheduled date</th>
                    <th scope="col" className="px-5 py-3">Status</th>
                    <th scope="col" className="px-5 py-3">Resolved</th>
                    <th scope="col" className="px-5 py-3">Resolution summary</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {occurrences.map((occurrence) => {
                    const resolvedAt = occurrence.satisfiedAt ?? occurrence.waivedAt;
                    return (
                      <tr key={occurrence.serviceObligationOccurrenceId}>
                        <th scope="row" className="whitespace-nowrap px-5 py-4 font-bold text-slate-950">
                          {formatDate(occurrence.scheduledOn)}
                        </th>
                        <td className="px-5 py-4">
                          <div className="flex flex-wrap gap-2">
                            <StatusBadge value={occurrence.status} />
                            {occurrence.isOverdue ? <StatusBadge value="Overdue" warning /> : null}
                          </div>
                        </td>
                        <td className="whitespace-nowrap px-5 py-4 text-slate-700">
                          {resolvedAt ? formatDateTime(resolvedAt) : "Not resolved"}
                        </td>
                        <td className="min-w-64 px-5 py-4 text-slate-700">
                          {occurrence.resolutionSummary ?? "Not recorded"}
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          ) : <EmptyState>{EMPTY_COPY[occurrenceScope]}</EmptyState>}
        </section>
      </PageContainer>
    </>
  );
}

function Detail({ label, value }: { label: string; value: React.ReactNode }) {
  return (
    <div>
      <dt className="text-xs font-semibold uppercase tracking-wide text-slate-500">{label}</dt>
      <dd className="mt-1 text-sm font-semibold text-slate-900">{value}</dd>
    </div>
  );
}
