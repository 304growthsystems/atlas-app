import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import {
  ClientSummaryControls,
  ContactControls,
  CreateClientServiceControl,
  CreateContactControl,
  CreateLocationControl,
  LocationControls,
} from "@/components/clients/administration-controls";
import { Client360SummaryPanel } from "@/components/clients/client-360-summary";
import { ClientActivityTimeline } from "@/components/clients/client-activity-timeline";
import { ClientSalesOpportunities } from "@/components/clients/client-sales-opportunities";
import { ClientSalesServiceLineage } from "@/components/clients/client-sales-service-lineage";
import { CreateClientRequestForm } from "@/components/clients/create-client-request-form";
import {
  Breadcrumbs,
  EmptyState,
  ScopeNavigation,
  StatusBadge,
  formatDate,
} from "@/components/clients/read-workspace";
import {
  orderContactsForPresentation,
  orderLocationsForPresentation,
} from "@/components/clients/presentation-order";
import { getCurrentContext } from "@/lib/auth";
import { loadClient, loadClientAccountOwnerOptions } from "@/lib/client-access";
import { loadClient360Summary } from "@/lib/client-360";
import {
  clientActivityEvaluation,
  loadClientActivityTimeline,
  type ClientActivityWindow,
} from "@/lib/client-activity";
import { loadClientRequests360 } from "@/lib/client-requests";
import { loadGeneralSalesClientOpportunities } from "@/lib/general-sales-opportunities";
import { loadClientSalesServiceLineage } from "@/lib/client-sales-service-lineage";
import {
  loadClientServices,
  type ClientServiceScope,
} from "@/lib/client-services";
import {
  loadClientContacts,
  loadClientLocations,
  type ClientContactPurpose,
  type ClientLocationPurpose,
} from "@/lib/client-resources";
import { loadWorkspaceModuleAccess } from "@/lib/module-entitlements";
import { loadCurrentManagedServiceContext } from "@/lib/managed-service";
import { ApplicationQueryError } from "@/lib/query";
import { canAccessClientWorkspace, canManageFirstSlice } from "@/lib/security";
import { loadServiceCatalog } from "@/lib/service-definitions";
import { isCanonicalUuid } from "@/lib/validation";

export const metadata: Metadata = { title: "Client details" };

const CONTACT_PURPOSE_LABELS: Record<ClientContactPurpose, string> = {
  primary: "Primary Contact",
  billing: "Billing",
  service: "Service",
  advertising: "Advertising",
};
const LOCATION_PURPOSE_LABELS: Record<ClientLocationPurpose, string> = {
  primary: "Primary Location",
  billing: "Billing",
  mailing: "Mailing",
  service: "Service",
};

function resolveServiceScope(value: string | string[] | undefined): ClientServiceScope {
  return value === "ended" ? "ended" : "current";
}

function resolveActivityWindow(value: string | string[] | undefined): ClientActivityWindow {
  return value === "90" ? 90 : 30;
}

function clientDetailHref(
  clientId: string,
  serviceScope: ClientServiceScope,
  activityWindow: ClientActivityWindow,
): string {
  const query = new URLSearchParams();
  if (serviceScope === "ended") query.set("services", "ended");
  if (activityWindow === 90) query.set("activity", "90");
  const suffix = query.toString();
  return `/clients/${clientId}${suffix ? `?${suffix}` : ""}`;
}

export default async function ClientDetailPage({ params, searchParams }: {
  params: Promise<{ clientId: string }>;
  searchParams: Promise<{
    services?: string | string[];
    activity?: string | string[];
  }>;
}) {
  const [{ clientId }, query, context, moduleAccess] = await Promise.all([
    params,
    searchParams,
    getCurrentContext(),
    loadWorkspaceModuleAccess(),
  ]);
  const { membership } = context;
  if (!isCanonicalUuid(clientId)
    || !canAccessClientWorkspace(membership.role)) notFound();
  const serviceScope = resolveServiceScope(query.services);
  const activityWindow = resolveActivityWindow(query.activity);
  const canManageResources = canManageFirstSlice(membership.role);
  const serviceDeliveryEnabled = moduleAccess.clientOperations;
  const managedContext = await loadCurrentManagedServiceContext(context.supabase);
  const clientRequestsEnabled = managedContext
    ? managedContext.scopes.includes("client_requests")
    : membership.role === "owner" || membership.role === "administrator";
  const clientActivityEnabled = managedContext
    ? managedContext.scopes.includes("client_core")
    : membership.role === "owner" || membership.role === "administrator";
  const salesEvidenceEnabled = managedContext
    ? managedContext.scopes.includes("sales")
      && ["administrator", "sales_manager", "salesperson"].includes(
        managedContext.effectiveRole,
      )
    : membership.role === "owner" || membership.role === "administrator";
  const salesServiceLineageEnabled = salesEvidenceEnabled
    && serviceDeliveryEnabled
    && (!managedContext || managedContext.scopes.includes("service_delivery"));
  const reportingEnabled = serviceDeliveryEnabled && (managedContext
    ? ["reporting", "client_core", "service_delivery", "client_requests"]
      .every((scope) => managedContext.scopes.includes(scope as never))
      && ["owner", "administrator", "sales_manager", "salesperson"]
        .includes(membership.role)
    : membership.role === "owner" || membership.role === "administrator");

  let result;
  try {
    result = await Promise.all([
      loadClient(clientId),
      loadClient360Summary(clientId),
      loadClientContacts(clientId),
      loadClientLocations(clientId),
      clientRequestsEnabled ? loadClientRequests360(clientId) : Promise.resolve([]),
      serviceDeliveryEnabled
        ? loadClientServices(clientId, serviceScope)
        : Promise.resolve([]),
      canManageResources ? loadClientAccountOwnerOptions() : Promise.resolve([]),
      serviceDeliveryEnabled && canManageResources
        ? loadServiceCatalog("active")
        : Promise.resolve([]),
      clientActivityEnabled
        ? loadClientActivityTimeline(clientId, activityWindow, 50)
        : Promise.resolve([]),
      salesEvidenceEnabled
        ? loadGeneralSalesClientOpportunities(clientId)
        : Promise.resolve(null),
      salesServiceLineageEnabled
        ? loadClientSalesServiceLineage(clientId).catch((error: unknown) => {
          if (error instanceof ApplicationQueryError) return null;
          throw error;
        })
        : Promise.resolve(null),
    ]);
  } catch (error) {
    if (error instanceof ApplicationQueryError) notFound();
    throw error;
  }
  const [
    client,
    client360,
    contacts,
    locations,
    clientRequests,
    services,
    ownerOptions,
    serviceDefinitions,
    clientActivity,
    salesOpportunities,
    salesServiceLineage,
  ] = result;
  if (!client || !client360
    || client360.serviceDeliveryEnabled !== serviceDeliveryEnabled) notFound();
  const presentedContacts = orderContactsForPresentation(contacts);
  const presentedLocations = orderLocationsForPresentation(locations);
  const activityEvaluation = clientActivityEvaluation(clientActivity);

  return (
    <>
      <ApplicationHeader
        title={client.name}
        eyebrow="Client 360"
        actions={[
          ...(reportingEnabled ? [{
            label: "Service Reports",
            variant: "secondary" as const,
            href: "/client-service-reports",
          }] : []),
          ...(serviceDeliveryEnabled && canManageResources
            && client360.projection === "operational" ? [{
            label: "Guide Service onboarding",
            variant: "primary" as const,
            href: `/clients/${clientId}/onboarding`,
          }] : []),
        ]}
      />
      <PageContainer>
        <Breadcrumbs items={[
          { label: "Clients", href: "/clients" },
          { label: client.name },
        ]} />

        <Client360SummaryPanel summary={client360} />

        {salesOpportunities ? <ClientSalesOpportunities snapshot={salesOpportunities} /> : null}

        {salesServiceLineage ? <ClientSalesServiceLineage snapshot={salesServiceLineage} /> : null}

        {clientActivityEnabled ? (
          <ClientActivityTimeline
            items={clientActivity}
            evaluation={activityEvaluation}
            thirtyDayHref={clientDetailHref(clientId, serviceScope, 30)}
            ninetyDayHref={clientDetailHref(clientId, serviceScope, 90)}
          />
        ) : null}

        <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
          <h2 className="text-lg font-bold">Relationship</h2>
          <dl className="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            <Detail label="Account owner" value={
              client.primaryAccountOwnerDisplayName
                ?? (client.hasAccountOwner ? "Recorded owner" : "Unassigned")
            } />
            <Detail label="Client status" value={<StatusBadge value={client.status} />} />
            {client.isAdvertiser ? (
              <Detail
                label="Advertiser status"
                value={client.advertiserStatus
                  ? <StatusBadge value={client.advertiserStatus} />
                  : "Not recorded"}
              />
            ) : null}
          </dl>
          <ClientSummaryControls
            client={client}
            ownerOptions={client.canAssignOwner ? ownerOptions : []}
            canRestore={["owner", "administrator"].includes(membership.role)}
          />
        </section>

        <section aria-labelledby="contacts-heading" className="space-y-3">
          <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
            <h2 id="contacts-heading" className="text-xl font-bold">Contacts</h2>
            {canManageResources && client.status === "active" ? <CreateContactControl clientId={clientId} /> : null}
          </div>
          {presentedContacts.length > 0 ? (
            <div className="grid gap-3 lg:grid-cols-2">
              {presentedContacts.map((contact) => (
                <article key={contact.contactId} className="min-w-0 rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
                  <h3 className="break-words font-bold [overflow-wrap:anywhere]">{contact.name}</h3>
                  <div className="mt-2 flex flex-wrap gap-2">
                    {contact.purposes.map((purpose) => (
                      <span key={purpose} className="rounded-full bg-slate-100 px-2 py-1 text-xs font-bold text-slate-700">
                        {CONTACT_PURPOSE_LABELS[purpose]}
                      </span>
                    ))}
                  </div>
                  <dl className="mt-4 grid gap-3 sm:grid-cols-2">
                    <Detail label="Email" value={contact.email
                      ? <a className="break-words text-red-700 hover:underline [overflow-wrap:anywhere]" href={`mailto:${contact.email}`}>{contact.email}</a>
                      : "Not recorded"} />
                    <Detail label="Phone" value={<span className="break-words [overflow-wrap:anywhere]">{contact.phone ?? "Not recorded"}</span>} />
                  </dl>
                  <ContactControls clientId={clientId} contact={contact} />
                </article>
              ))}
            </div>
          ) : <EmptyState>No contacts are currently recorded.</EmptyState>}
        </section>

        <section aria-labelledby="locations-heading" className="space-y-3">
          <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
            <h2 id="locations-heading" className="text-xl font-bold">Locations</h2>
            {canManageResources && client.status === "active" ? <CreateLocationControl clientId={clientId} /> : null}
          </div>
          {presentedLocations.length > 0 ? (
            <div className="grid gap-3 lg:grid-cols-2">
              {presentedLocations.map((location) => (
                <article key={location.locationId} className="min-w-0 rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
                  <h3 className="break-words font-bold [overflow-wrap:anywhere]">{location.addressLine1}</h3>
                  <p className="mt-1 break-words text-sm text-slate-700 [overflow-wrap:anywhere]">
                    {location.addressLine2 ? <>{location.addressLine2}<br /></> : null}
                    {location.city}, {location.state} {location.postalCode}
                  </p>
                  <div className="mt-3 flex flex-wrap gap-2">
                    {location.purposes.map((purpose) => (
                      <span key={purpose} className="rounded-full bg-slate-100 px-2 py-1 text-xs font-bold text-slate-700">
                        {LOCATION_PURPOSE_LABELS[purpose]}
                      </span>
                    ))}
                  </div>
                  <LocationControls clientId={clientId} location={location} />
                </article>
              ))}
            </div>
          ) : <EmptyState>No locations are currently recorded.</EmptyState>}
        </section>

        {clientRequestsEnabled ? <section aria-labelledby="client-requests-heading" className="space-y-4">
          <div>
            <h2 id="client-requests-heading" className="text-xl font-bold">Client Requests</h2>
            <p className="mt-1 text-sm text-slate-600">Trace information, document, confirmation, and approval requests without treating email or phone activity as Atlas-delivered messaging.</p>
          </div>
          {managedContext && canManageResources && client.status === "active" ? (
            <CreateClientRequestForm
              clientId={clientId}
              owners={ownerOptions.map((owner) => ({ id: owner.membershipId, label: owner.displayName }))}
              contacts={presentedContacts.map((contact) => ({ id: contact.contactId, label: contact.name }))}
            />
          ) : null}
          {clientRequests.length > 0 ? (
            <div className="grid gap-3 lg:grid-cols-2">
              {clientRequests.map((request) => (
                <Link key={request.requestKey} href={`/client-requests/${request.requestKey}`} className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm transition hover:border-cyan-500">
                  <div className="flex flex-wrap items-center gap-2">
                    <StatusBadge value={request.state} />
                    <span className="rounded-full bg-slate-100 px-2 py-1 text-xs font-bold capitalize text-slate-700">{request.kind}</span>
                    {request.detailRedacted ? <span className="rounded-full bg-amber-100 px-2 py-1 text-xs font-bold text-amber-900">Restricted</span> : null}
                  </div>
                  <h3 className="mt-3 break-words font-bold text-slate-950 [overflow-wrap:anywhere]">{request.title}</h3>
                  <p className="mt-2 text-sm text-slate-600">Due: {formatDate(request.dueOn)}</p>
                </Link>
              ))}
            </div>
          ) : <EmptyState>No Client Requests are visible for this Client.</EmptyState>}
          {clientRequests[0]?.isTruncated || clientRequests[0]?.evaluationComplete === false ? (
            <p className="rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">Request history is incomplete in this bounded view.</p>
          ) : null}
        </section> : null}

        {serviceDeliveryEnabled ? (
          <section aria-labelledby="services-heading" className="space-y-4">
          <div className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
            <div>
              <h2 id="services-heading" className="text-xl font-bold">Services</h2>
              <p className="mt-1 text-sm text-slate-600">Client Services visible in the selected lifecycle view.</p>
            </div>
            <ScopeNavigation
              label="Client Service status"
              selected={serviceScope}
              options={[
                {
                  value: "current",
                  label: "Current",
                  href: clientDetailHref(clientId, "current", activityWindow),
                },
                {
                  value: "ended",
                  label: "Ended",
                  href: clientDetailHref(clientId, "ended", activityWindow),
                },
              ]}
            />
          </div>
          {canManageResources && client.status === "active"
            ? <CreateClientServiceControl clientId={clientId} definitions={serviceDefinitions} />
            : null}
          {services.length > 0 ? (
            <div className="grid gap-3">
              {services.map((service) => (
                <Link
                  key={service.clientServiceId}
                  href={`/clients/${clientId}/services/${service.clientServiceId}`}
                  aria-label={`Open ${service.serviceName}`}
                  className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm transition hover:border-red-400"
                >
                  <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                    <div>
                      <h3 className="break-words font-bold text-slate-950 [overflow-wrap:anywhere]">{service.serviceName}</h3>
                      <p className="mt-1 text-sm text-slate-600">
                        Owner: {service.primaryOwnerDisplayName
                          ?? (service.hasPrimaryOwner ? "Recorded owner" : "Unassigned")}
                      </p>
                      {service.primaryOwnerInactive ? (
                        <p className="mt-2 text-sm font-semibold text-amber-800">Primary owner is inactive.</p>
                      ) : null}
                    </div>
                    <StatusBadge value={service.status} warning={service.primaryOwnerInactive} />
                  </div>
                  <dl className="mt-4 grid gap-3 text-sm sm:grid-cols-2">
                    <Detail label="Started" value={formatDate(service.startedOn)} />
                    {service.endedOn
                      ? <Detail label="Ended" value={formatDate(service.endedOn)} />
                      : null}
                  </dl>
                </Link>
              ))}
            </div>
          ) : <EmptyState>No Client Services are visible in this view.</EmptyState>}
          </section>
        ) : null}
      </PageContainer>
    </>
  );
}

function Detail({ label, value }: {
  label: string;
  value: React.ReactNode;
}) {
  return (
    <div>
      <dt className="text-xs font-semibold uppercase tracking-wide text-slate-500">{label}</dt>
      <dd className="mt-1 text-sm font-semibold text-slate-900">{value}</dd>
    </div>
  );
}
