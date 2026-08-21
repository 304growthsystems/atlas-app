import Link from "next/link";

import {
  ClientServiceControls,
  CreateClientServiceControl,
  CreateContactControl,
  CreateLocationControl,
} from "@/components/clients/administration-controls";
import {
  CreateServiceObligationControl,
  ServiceObligationControls,
} from "@/components/clients/service-obligation-controls";
import { MaterializeServiceOccurrencesControl } from "@/components/clients/service-occurrence-controls";
import { StatusBadge } from "@/components/clients/read-workspace";
import type { Client360Summary } from "@/lib/client-360";
import type { ClientServiceOwnerOption, ClientServiceRow } from "@/lib/client-services";
import type { ServiceCatalogRow } from "@/lib/service-definitions";
import type { ServiceObligationRow } from "@/lib/service-obligations";

type OperationalSummary = Extract<
  Client360Summary,
  { projection: "operational"; serviceDeliveryEnabled: true }
>;

export type GuidedOnboardingService = {
  service: ClientServiceRow;
  obligations: ServiceObligationRow[];
};

type StageProps = {
  number: number;
  title: string;
  description: string;
  complete: boolean;
  children: React.ReactNode;
};

function Stage({ number, title, description, complete, children }: StageProps) {
  return (
    <section aria-labelledby={`onboarding-stage-${number}`} className="overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-sm">
      <div className="flex flex-col gap-3 border-b border-slate-200 bg-slate-50 p-5 sm:flex-row sm:items-start sm:justify-between">
        <div className="flex min-w-0 gap-3">
          <span className="flex size-8 shrink-0 items-center justify-center rounded-full bg-slate-950 text-sm font-black text-white">{number}</span>
          <div>
            <h2 id={`onboarding-stage-${number}`} className="text-lg font-bold">{title}</h2>
            <p className="mt-1 max-w-3xl text-sm text-slate-600">{description}</p>
          </div>
        </div>
        <span className={`w-fit rounded-full px-3 py-1 text-xs font-bold uppercase tracking-wide ${complete ? "bg-emerald-100 text-emerald-900" : "bg-amber-100 text-amber-900"}`}>
          {complete ? "Ready" : "Needs setup"}
        </span>
      </div>
      <div className="space-y-4 p-5">{children}</div>
    </section>
  );
}

export function GuidedServiceOnboarding({
  clientId,
  summary,
  serviceDefinitions,
  services,
  ownerOptions,
  canManageOccurrences,
}: {
  clientId: string;
  summary: OperationalSummary;
  serviceDefinitions: ServiceCatalogRow[];
  services: GuidedOnboardingService[];
  ownerOptions: ClientServiceOwnerOption[];
  canManageOccurrences: boolean;
}) {
  const relationshipReady = summary.hasPrimaryContact && summary.hasPrimaryLocation;
  const serviceSelected = summary.currentServiceCount > 0;
  const serviceActive = summary.activeServiceCount > 0;
  const obligationActive = summary.activeObligationCount > 0;
  const firstWorkVisible = summary.openOccurrenceCount > 0;
  const completed = [
    relationshipReady,
    serviceSelected,
    serviceActive,
    obligationActive,
    firstWorkVisible,
  ].filter(Boolean).length;

  const activeObligations = services.flatMap(({ service, obligations }) => (
    service.status === "active"
      ? obligations.filter((obligation) => obligation.status === "active")
      : []
  ));

  return (
    <div className="space-y-5">
      <section aria-labelledby="guided-onboarding-heading" className="overflow-hidden rounded-2xl bg-slate-950 text-white shadow-sm">
        <div className="p-6 sm:p-7">
          <p className="text-xs font-bold uppercase tracking-[0.18em] text-amber-300">Guided setup</p>
          <h2 id="guided-onboarding-heading" className="mt-2 text-3xl font-black tracking-tight">Build the active Service relationship</h2>
          <p className="mt-2 max-w-3xl text-sm leading-6 text-slate-300">
            Each stage is calculated from current Client, Service, Obligation, and materialized Occurrence records. Nothing here is a manually maintained checklist.
          </p>
          <p className="mt-5 text-sm font-bold">{completed} of 5 stages ready</p>
        </div>
      </section>

      <Stage
        number={1}
        title="Record relationship context"
        description="Establish a primary Contact and primary Location for day-to-day delivery context."
        complete={relationshipReady}
      >
        {relationshipReady ? (
          <p className="text-sm font-semibold text-emerald-900">Primary Contact and Location are recorded.</p>
        ) : (
          <div className="grid gap-3 lg:grid-cols-2">
            {!summary.hasPrimaryContact ? <CreateContactControl clientId={clientId} /> : null}
            {!summary.hasPrimaryLocation ? <CreateLocationControl clientId={clientId} /> : null}
          </div>
        )}
      </Stage>

      <Stage
        number={2}
        title="Select the Services to deliver"
        description="Assign an active catalog Service to this Client. The assignment starts as Draft."
        complete={serviceSelected}
      >
        <CreateClientServiceControl clientId={clientId} definitions={serviceDefinitions} />
        {!serviceSelected && serviceDefinitions.length === 0 ? (
          <p className="text-sm text-amber-900">
            An Owner, Administrator, or Sales Manager must first <Link className="font-bold underline" href="/services">activate a Service in the catalog</Link>.
          </p>
        ) : null}
        {services.length > 0 ? (
          <ul className="grid gap-2 sm:grid-cols-2">
            {services.map(({ service }) => (
              <li key={service.clientServiceId} className="rounded-xl border border-slate-200 p-4">
                <p className="font-bold">{service.serviceName}</p>
                <div className="mt-2"><StatusBadge value={service.status} /></div>
              </li>
            ))}
          </ul>
        ) : null}
      </Stage>

      <Stage
        number={3}
        title="Assign ownership and activate"
        description="A responsible active Owner or Administrator must be assigned before a Draft Client Service can activate."
        complete={serviceActive}
      >
        {services.length > 0 ? services.map(({ service }) => (
          <div key={service.clientServiceId} className="space-y-3 rounded-xl border border-slate-200 p-4">
            <div className="flex flex-wrap items-start justify-between gap-3">
              <div>
                <h3 className="font-bold">{service.serviceName}</h3>
                <p className="mt-1 text-sm text-slate-600">
                  Owner: {service.primaryOwnerDisplayName ?? (service.hasPrimaryOwner ? "Recorded owner" : "Unassigned")}
                </p>
              </div>
              <StatusBadge value={service.status} warning={service.primaryOwnerInactive} />
            </div>
            {service.status === "draft" ? (
              <ClientServiceControls service={service} ownerOptions={ownerOptions} activationOnly />
            ) : null}
          </div>
        )) : (
          <p className="text-sm text-slate-600">Select a Service in stage 2 before assigning delivery ownership.</p>
        )}
      </Stage>

      <Stage
        number={4}
        title="Define delivery cadence"
        description="Create and activate at least one one-time or recurring Obligation under an active Client Service."
        complete={obligationActive}
      >
        {services.length > 0 ? services.map(({ service, obligations }) => (
          <div key={service.clientServiceId} className="space-y-4 rounded-xl border border-slate-200 p-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <h3 className="font-bold">{service.serviceName}</h3>
              <StatusBadge value={service.status} />
            </div>
            {service.status === "active" ? (
              <CreateServiceObligationControl clientServiceId={service.clientServiceId} />
            ) : (
              <p className="text-sm text-slate-600">Activate this Client Service before defining delivery cadence.</p>
            )}
            {obligations.map((obligation) => (
              <div key={obligation.serviceObligationId} className="space-y-3 rounded-xl bg-slate-50 p-4">
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div>
                    <p className="font-bold">{obligation.title}</p>
                    <p className="mt-1 text-sm text-slate-600">{obligation.scheduleType.replaceAll("_", " ")} from {obligation.anchorOn}</p>
                  </div>
                  <StatusBadge value={obligation.status} />
                </div>
                {obligation.status === "draft" ? (
                  <ServiceObligationControls obligation={obligation} activationOnly />
                ) : null}
              </div>
            ))}
          </div>
        )) : (
          <p className="text-sm text-slate-600">Select and activate a Client Service before defining an Obligation.</p>
        )}
      </Stage>

      <Stage
        number={5}
        title="Surface the first real work"
        description="Materialize eligible dates explicitly. Atlas shows Command Center work only from real Occurrence evidence."
        complete={firstWorkVisible}
      >
        {firstWorkVisible ? (
          <div className="space-y-3">
            <p className="text-sm font-semibold text-emerald-900">
              {summary.openOccurrenceCount.toLocaleString("en-US")} materialized open Occurrence{summary.openOccurrenceCount === 1 ? " is" : "s are"} tracked for this Client.
            </p>
            <div className="flex flex-wrap gap-3">
              <Link className="rounded-lg bg-red-700 px-4 py-2 text-sm font-bold text-white" href="/dashboard">Open Command Center</Link>
              <Link className="rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-bold" href={`/clients/${clientId}`}>Return to Client 360</Link>
            </div>
          </div>
        ) : activeObligations.length > 0 ? (
          <div className="grid gap-3">
            {activeObligations.map((obligation) => (
              <div key={obligation.serviceObligationId} className="flex flex-col gap-3 rounded-xl border border-slate-200 p-4 sm:flex-row sm:items-center sm:justify-between">
                <div>
                  <p className="font-bold">{obligation.title}</p>
                  <p className="mt-1 text-sm text-slate-600">No materialized open Occurrence is currently shown for this Obligation.</p>
                </div>
                {canManageOccurrences ? (
                  <MaterializeServiceOccurrencesControl serviceObligationId={obligation.serviceObligationId} />
                ) : (
                  <p className="text-sm font-semibold text-amber-900">An Owner or Administrator must materialize eligible dates.</p>
                )}
              </div>
            ))}
          </div>
        ) : (
          <p className="text-sm text-slate-600">Activate an Obligation in stage 4 before materializing delivery work.</p>
        )}
      </Stage>
    </div>
  );
}
