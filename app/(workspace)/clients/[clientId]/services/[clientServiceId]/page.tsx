import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ClientServiceControls } from "@/components/clients/administration-controls";
import { CreateServiceObligationControl } from "@/components/clients/service-obligation-controls";
import {
  Breadcrumbs,
  EmptyState,
  ScopeNavigation,
  StatusBadge,
  formatDate,
} from "@/components/clients/read-workspace";
import { getCurrentContext } from "@/lib/auth";
import { loadClient } from "@/lib/client-access";
import {
  loadClientService,
  loadClientServiceOwnerOptions,
  type ClientServiceOwnerOption,
  type ClientServiceRow,
} from "@/lib/client-services";
import { ApplicationQueryError } from "@/lib/query";
import { canAccessClientWorkspace, canViewClientServiceOperations } from "@/lib/security";
import {
  loadServiceObligations,
  type ServiceObligationRow,
  type ServiceObligationScope,
} from "@/lib/service-obligations";
import { isCanonicalUuid } from "@/lib/validation";

export const metadata: Metadata = { title: "Client Service details" };

function resolveObligationScope(
  value: string | string[] | undefined,
): Exclude<ServiceObligationScope, "all"> {
  return value === "retired" ? "retired" : "current";
}

const SCHEDULE_LABELS = {
  one_time: "One time",
  weekly: "Weekly",
  monthly: "Monthly",
} as const;

export default async function ClientServiceDetailPage({ params, searchParams }: {
  params: Promise<{ clientId: string; clientServiceId: string }>;
  searchParams: Promise<{ obligations?: string | string[] }>;
}) {
  const [{ clientId, clientServiceId }, query, { membership }] = await Promise.all([
    params,
    searchParams,
    getCurrentContext(),
  ]);
  if (!isCanonicalUuid(clientId)
    || !isCanonicalUuid(clientServiceId)
    || !canAccessClientWorkspace(membership.role)) notFound();
  const obligationScope = resolveObligationScope(query.obligations);
  const showOperations = canViewClientServiceOperations(membership.role);
  const canAdministerService = ["owner", "administrator"].includes(membership.role);

  let client;
  let service: ClientServiceRow | null;
  let obligations: ServiceObligationRow[] | null = null;
  let ownerOptions: ClientServiceOwnerOption[] = [];
  try {
    if (showOperations) {
      [client, service, obligations] = await Promise.all([
        loadClient(clientId),
        loadClientService(clientId, clientServiceId),
        loadServiceObligations(clientServiceId, obligationScope),
      ]);
      if (canAdministerService && service?.canAssignOwner) {
        ownerOptions = await loadClientServiceOwnerOptions();
      }
    } else {
      [client, service] = await Promise.all([
        loadClient(clientId),
        loadClientService(clientId, clientServiceId),
      ]);
    }
  } catch (error) {
    if (error instanceof ApplicationQueryError) notFound();
    throw error;
  }
  if (!client || !service) notFound();

  return (
    <>
      <ApplicationHeader title={service.serviceName} eyebrow="Client Service" />
      <PageContainer>
        <Breadcrumbs items={[
          { label: "Clients", href: "/clients" },
          { label: client.name, href: `/clients/${clientId}` },
          { label: service.serviceName },
        ]} />

        <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
          <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
            <div>
              <h2 className="text-lg font-bold">Service relationship</h2>
              {service.primaryOwnerInactive ? (
                <p className="mt-2 rounded-lg bg-amber-50 px-3 py-2 text-sm font-semibold text-amber-900">
                  The primary service owner is inactive.
                </p>
              ) : null}
            </div>
            <StatusBadge value={service.status} warning={service.primaryOwnerInactive} />
          </div>
          <dl className="mt-5 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            <Detail label="Primary service owner" value={
              service.primaryOwnerDisplayName
                ?? (service.hasPrimaryOwner ? "Recorded owner" : "Unassigned")
            } />
            <Detail label="Started" value={formatDate(service.startedOn)} />
            {service.endedOn ? <Detail label="Ended" value={formatDate(service.endedOn)} /> : null}
          </dl>
          {service.status === "ended" ? (
            <p className="mt-4 text-sm font-semibold text-slate-700">
              Ended is terminal. This Client Service cannot be reopened.
            </p>
          ) : null}
        </section>

        <ClientServiceControls service={service} ownerOptions={ownerOptions} />

        {obligations ? (
          <section aria-labelledby="obligations-heading" className="space-y-4">
            <div className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
              <div>
                <h2 id="obligations-heading" className="text-xl font-bold">Obligations</h2>
                <p className="mt-1 text-sm text-slate-600">Scheduled delivery commitments for this Client Service.</p>
              </div>
              <ScopeNavigation
                label="Service Obligation status"
                selected={obligationScope}
                options={[
                  {
                    value: "current",
                    label: "Current",
                    href: `/clients/${clientId}/services/${clientServiceId}`,
                  },
                  {
                    value: "retired",
                    label: "Retired",
                    href: `/clients/${clientId}/services/${clientServiceId}?obligations=retired`,
                  },
                ]}
              />
            </div>
            {canAdministerService || membership.role === "sales_manager" ? (
              service.status === "ended" ? (
                <p className="rounded-xl border border-slate-200 bg-slate-50 p-4 text-sm text-slate-600">
                  Ended Client Services cannot accept new Obligations.
                </p>
              ) : <CreateServiceObligationControl clientServiceId={clientServiceId} />
            ) : null}
            {obligations.length > 0 ? (
              <div className="grid gap-3">
                {obligations.map((obligation) => (
                  <Link
                    key={obligation.serviceObligationId}
                    href={`/clients/${clientId}/services/${clientServiceId}/obligations/${obligation.serviceObligationId}`}
                    aria-label={`Open ${obligation.title}`}
                    className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm transition hover:border-red-400"
                  >
                    <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                      <h3 className="break-words font-bold text-slate-950 [overflow-wrap:anywhere]">{obligation.title}</h3>
                      <StatusBadge value={obligation.status} />
                    </div>
                    <dl className="mt-4 grid gap-3 sm:grid-cols-3">
                      <Detail label="Schedule" value={SCHEDULE_LABELS[obligation.scheduleType]} />
                      <Detail label="Anchor date" value={formatDate(obligation.anchorOn)} />
                      <Detail label="Next due date" value={formatDate(obligation.nextDueOn)} />
                    </dl>
                  </Link>
                ))}
              </div>
            ) : (
              <EmptyState>No Service Obligations are visible in this view.</EmptyState>
            )}
          </section>
        ) : null}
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
