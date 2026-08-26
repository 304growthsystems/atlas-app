import { notFound } from "next/navigation";

import { enterManagedPortfolioItem } from "@/app/managed-portfolio-actions";
import { enterManagedClientRequestPortfolioItem } from "@/app/client-request-actions";
import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ActionForm } from "@/components/forms/action-form";
import { ManagedLeadPortfolioSection } from "@/components/pipeline/managed-lead-portfolio-section";
import { ManagedSalesOpportunityPortfolioSection } from "@/components/pipeline/managed-sales-opportunity-portfolio-section";
import { WonSaleOnboardingPortfolioSection } from "@/components/pipeline/won-sale-onboarding-portfolio-section";
import { getCurrentContext } from "@/lib/auth";
import {
  loadManagedClientRequestPortfolio,
  managedClientRequestPortfolioEvaluation,
  type ManagedClientRequestPortfolioItem,
} from "@/lib/client-requests";
import {
  loadManagedClientPortfolio,
  type ManagedClientPortfolioItem,
  type PortfolioQueue,
} from "@/lib/managed-client-portfolio";
import {
  loadManagedLeadPortfolio,
} from "@/lib/managed-lead-portfolio";
import { loadManagedSalesOpportunityPortfolio } from "@/lib/managed-sales-opportunity-portfolio";
import { loadCurrentManagedServiceContext } from "@/lib/managed-service";
import { loadProviderWonSaleOnboardingPortfolio } from "@/lib/won-sale-onboarding-portfolio";

type SearchValue = string | string[] | undefined;

function one(value: SearchValue): string {
  return typeof value === "string" && [...value].length <= 240 ? value : "";
}

function distinct(items: ManagedClientPortfolioItem[], key: keyof ManagedClientPortfolioItem): string[] {
  return [...new Set(items.map((item) => String(item[key])))].sort((left, right) => left.localeCompare(right));
}

function queueTitle(queue: PortfolioQueue): string {
  if (queue === "human_action_required") return "Human Action Required";
  if (queue === "upcoming") return "Upcoming";
  return "Recently Completed";
}

function urgencyLabel(item: ManagedClientPortfolioItem): string {
  if (item.urgency === "overdue") return "Overdue";
  if (item.urgency === "due_today") return "Due today";
  if (item.urgency === "upcoming") return "Next 7 days";
  return "Completed recently";
}

export default async function ManagedPortfolioPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, SearchValue>>;
}) {
  const { supabase } = await getCurrentContext();
  if (await loadCurrentManagedServiceContext(supabase)) notFound();

  let portfolio: Awaited<ReturnType<typeof loadManagedClientPortfolio>>;
  let requestItems: ManagedClientRequestPortfolioItem[];
  let leadPortfolio: Awaited<ReturnType<typeof loadManagedLeadPortfolio>>;
  let opportunityPortfolio: Awaited<ReturnType<typeof loadManagedSalesOpportunityPortfolio>>;
  const onboardingPromise = loadProviderWonSaleOnboardingPortfolio(supabase)
    .catch((): Awaited<ReturnType<typeof loadProviderWonSaleOnboardingPortfolio>> => ({
      items: [],
      evaluatedRelationshipCount: 0,
      evaluatedOpportunityCount: 0,
      isApplicable: true,
      isTruncated: false,
      evaluationComplete: false,
      resultsComplete: false,
    }));
  try {
    [portfolio, requestItems, leadPortfolio, opportunityPortfolio] = await Promise.all([
      loadManagedClientPortfolio(supabase),
      loadManagedClientRequestPortfolio(),
      loadManagedLeadPortfolio(supabase),
      loadManagedSalesOpportunityPortfolio(supabase),
    ]);
  } catch {
    return <PortfolioUnavailable />;
  }
  const onboardingPortfolio = await onboardingPromise;

  const params = await searchParams;
  const selectedClient = one(params.client);
  const selectedOperator = one(params.operator);
  const selectedUrgency = one(params.urgency);
  const selectedResponsibility = one(params.responsibility);
  const selectedService = one(params.service);
  const selectedStatus = one(params.status);
  const selectedLeadStage = one(params.leadStage);
  const selectedLeadSource = one(params.leadSource);
  const selectedFollowUpStatus = one(params.followUpStatus);
  const selectedOpportunityOwner = one(params.opportunityOwner);
  const selectedOpportunityStage = one(params.opportunityStage);
  const selectedOpportunityService = one(params.opportunityService);
  const selectedOpportunityStatus = one(params.opportunityStatus);
  const filtered = portfolio.items.filter((item) =>
    (!selectedClient || item.managedClientName === selectedClient)
    && (!selectedOperator || item.assignedOperatorName === selectedOperator)
    && (!selectedUrgency || item.urgency === selectedUrgency)
    && (!selectedResponsibility || item.responsibility === selectedResponsibility)
    && (!selectedService || item.serviceName === selectedService)
    && (!selectedStatus || item.queue === selectedStatus)
    && !selectedLeadStage && !selectedLeadSource && !selectedFollowUpStatus);
  const filteredRequests = requestItems.filter((item) =>
    (!selectedClient || item.managedClientName === selectedClient)
    && (!selectedUrgency || item.urgency === selectedUrgency)
    && (!selectedResponsibility
      || selectedResponsibility === (item.queue === "waiting_on_client" ? "client" : "provider_operator"))
    && !selectedOperator && !selectedService
    && (!selectedStatus || item.queue === selectedStatus)
    && !selectedLeadStage && !selectedLeadSource && !selectedFollowUpStatus);
  const filteredLeads = leadPortfolio.items.filter((item) =>
    (!selectedClient || item.managedClientName === selectedClient)
    && (!selectedOperator || item.assignedOperatorName === selectedOperator)
    && (!selectedUrgency || item.urgency === selectedUrgency)
    && (!selectedResponsibility || item.responsibility === selectedResponsibility)
    && !selectedService
    && (!selectedStatus || item.queue === selectedStatus)
    && (!selectedLeadStage || item.stage === selectedLeadStage)
    && (!selectedLeadSource || item.sourceLabel === selectedLeadSource)
    && (!selectedFollowUpStatus || item.attention === selectedFollowUpStatus));
  const filteredOpportunities = opportunityPortfolio.items.filter((item) =>
    (!selectedClient || item.managedClientName === selectedClient)
    && (!selectedUrgency || item.urgency === selectedUrgency)
    && (!selectedOpportunityOwner || item.ownerName === selectedOpportunityOwner)
    && (!selectedOpportunityStage || item.stage === selectedOpportunityStage)
    && (!selectedOpportunityService || item.primaryServiceName === selectedOpportunityService)
    && (!selectedOpportunityStatus || selectedOpportunityStatus === "active")
    && !selectedOperator && !selectedResponsibility && !selectedService
    && !selectedLeadStage && !selectedLeadSource && !selectedFollowUpStatus);
  const filteredOnboarding = onboardingPortfolio.items.filter((item) =>
    (!selectedClient || item.clientName === selectedClient)
    && !selectedOperator && !selectedUrgency && !selectedResponsibility
    && !selectedService && !selectedStatus && !selectedLeadStage
    && !selectedLeadSource && !selectedFollowUpStatus
    && !selectedOpportunityOwner && !selectedOpportunityStage
    && !selectedOpportunityService && !selectedOpportunityStatus);

  const options = {
    clients: [...new Set([
      ...distinct(portfolio.items, "managedClientName"),
      ...requestItems.map((item) => item.managedClientName),
      ...leadPortfolio.items.map((item) => item.managedClientName),
      ...opportunityPortfolio.items.map((item) => item.managedClientName),
      ...onboardingPortfolio.items.map((item) => item.clientName),
    ])].sort((left, right) => left.localeCompare(right)),
    operators: [...new Set([
      ...distinct(portfolio.items, "assignedOperatorName"),
      ...leadPortfolio.items.map((item) => item.assignedOperatorName),
    ])].sort((left, right) => left.localeCompare(right)),
    urgencies: [...new Set([
      ...distinct(portfolio.items, "urgency"),
      ...requestItems.map((item) => item.urgency),
      ...leadPortfolio.items.map((item) => item.urgency),
      ...opportunityPortfolio.items.map((item) => item.urgency),
    ])],
    responsibilities: [...new Set([...distinct(portfolio.items, "responsibility"), "client"])],
    services: distinct(portfolio.items, "serviceName"),
    statuses: [...new Set([
      ...distinct(portfolio.items, "queue"),
      ...requestItems.map((item) => item.queue),
      ...leadPortfolio.items.map((item) => item.queue),
    ])],
    leadStages: [...new Set(leadPortfolio.items.map((item) => item.stage))],
    leadSources: [...new Set(leadPortfolio.items.map((item) => item.sourceLabel))]
      .sort((left, right) => left.localeCompare(right)),
    followUpStatuses: [...new Set(leadPortfolio.items.map((item) => item.attention))],
    opportunityOwners: [...new Set(opportunityPortfolio.items.map((item) => item.ownerName))]
      .sort((left, right) => left.localeCompare(right)),
    opportunityStages: [...new Set(opportunityPortfolio.items.map((item) => item.stage))],
    opportunityServices: [...new Set(opportunityPortfolio.items
      .flatMap((item) => item.primaryServiceName ? [item.primaryServiceName] : []))]
      .sort((left, right) => left.localeCompare(right)),
    opportunityStatuses: ["active"],
  };
  const requestMetadata = managedClientRequestPortfolioEvaluation(requestItems);
  const requestResultsComplete = requestMetadata.evaluationComplete
    && !requestMetadata.isTruncated;
  const resultsComplete = portfolio.resultsComplete
    && requestResultsComplete
    && leadPortfolio.resultsComplete
    && opportunityPortfolio.resultsComplete
    && onboardingPortfolio.resultsComplete;
  const visibleEvidenceCount = portfolio.items.length
    + requestItems.length
    + leadPortfolio.items.length
    + opportunityPortfolio.items.length
    + onboardingPortfolio.items.length;
  const anyTruncated = portfolio.isTruncated
    || requestMetadata.isTruncated
    || leadPortfolio.isTruncated
    || opportunityPortfolio.isTruncated
    || onboardingPortfolio.isTruncated;

  return (
    <>
      <ApplicationHeader eyebrow="Managed service operations" title="Managed Client Portfolio" />
      <PageContainer>
        <section className="overflow-hidden rounded-3xl border border-slate-900 bg-[radial-gradient(circle_at_top_right,_#164e63,_#0f172a_55%)] p-6 text-white shadow-sm">
          <p className="text-xs font-bold uppercase tracking-[0.18em] text-cyan-200">Provider workspace</p>
          <h2 className="mt-2 max-w-3xl text-3xl font-black tracking-tight">Every assigned Client, one operating view</h2>
          <p className="mt-2 max-w-3xl text-sm text-slate-200">
            Authoritative Service work, Client Requests, Managed Lead follow-up, and General Opportunity next actions across your exact active
            assignments. External dependencies, financial details, Direct Mail, and raw Tasks remain absent.
          </p>
          <div className="mt-5 grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
            <Metric label="Managed relationships evaluated" value={String(portfolio.evaluatedRelationshipCount)} />
            <Metric label="Service queues evaluated" value={String(portfolio.evaluatedServiceQueueCount)} />
            <Metric label="Lead attention" value={leadPortfolio.isApplicable ? `${leadPortfolio.evaluatedLeadCount} leads` : "Not applicable"} />
            <Metric label="Opportunity attention" value={opportunityPortfolio.isApplicable ? `${opportunityPortfolio.evaluatedOpportunityCount} opportunities` : "Not applicable"} />
            <Metric label="Won-Sale onboarding" value={onboardingPortfolio.evaluationComplete ? `${onboardingPortfolio.evaluatedOpportunityCount} opportunities` : "Unavailable"} />
            <Metric label="Visible evidence" value={anyTruncated ? `${visibleEvidenceCount}+` : String(visibleEvidenceCount)} />
          </div>
        </section>

        {!resultsComplete ? (
          <section className="mt-5 rounded-2xl border border-amber-300 bg-amber-50 p-5 text-amber-950">
            <h2 className="text-xl font-black">Portfolio results are incomplete</h2>
            <p className="mt-1 text-sm">
              At least one assigned Client queue could not be evaluated completely or the bounded result was truncated.
              Review individual Client workspaces before relying on an empty section.
            </p>
          </section>
        ) : visibleEvidenceCount === 0 && (
          portfolio.evaluatedRelationshipCount > 0 || leadPortfolio.isApplicable
        ) ? (
          <section className="mt-5 rounded-2xl border border-emerald-200 bg-emerald-50 p-5 text-emerald-950">
            <h2 className="text-xl font-black">No assigned managed Clients need attention</h2>
            <p className="mt-1 text-sm">Every authorized relationship and supported Service, Client Request, Managed Lead, and applicable Opportunity queue in this complete window was evaluated.</p>
          </section>
        ) : null}

        <PortfolioFilters options={options} selected={{
          client: selectedClient,
          operator: selectedOperator,
          urgency: selectedUrgency,
          responsibility: selectedResponsibility,
          service: selectedService,
          status: selectedStatus,
          leadStage: selectedLeadStage,
          leadSource: selectedLeadSource,
          followUpStatus: selectedFollowUpStatus,
          opportunityOwner: selectedOpportunityOwner,
          opportunityStage: selectedOpportunityStage,
          opportunityService: selectedOpportunityService,
          opportunityStatus: selectedOpportunityStatus,
        }} />

        <div className="mt-5 grid gap-5">
          <ClientRequestSection title="Waiting on Client" rows={filteredRequests.filter((item) => item.queue === "waiting_on_client")} filtered={filteredRequests.length !== requestItems.length} />
          <ClientRequestSection title="Human Review Required" rows={filteredRequests.filter((item) => item.queue === "human_review_required")} filtered={filteredRequests.length !== requestItems.length} />
          <ManagedLeadPortfolioSection
            portfolio={leadPortfolio}
            items={filteredLeads}
            filtered={filteredLeads.length !== leadPortfolio.items.length}
          />
          <ManagedSalesOpportunityPortfolioSection
            portfolio={opportunityPortfolio}
            items={filteredOpportunities}
            filtered={filteredOpportunities.length !== opportunityPortfolio.items.length}
          />
          <WonSaleOnboardingPortfolioSection
            portfolio={onboardingPortfolio}
            items={filteredOnboarding}
            filtered={filteredOnboarding.length !== onboardingPortfolio.items.length}
          />
          <UnsupportedQueue title="Waiting on External Party" detail="No authoritative external-dependency evidence is implemented in this portfolio yet." />
          {(["human_action_required", "upcoming", "recently_completed"] as const).map((queue) => (
            <PortfolioSection
              key={queue}
              title={queueTitle(queue)}
              rows={filtered.filter((item) => item.queue === queue)}
              filtered={filtered.length !== portfolio.items.length}
            />
          ))}
        </div>
      </PageContainer>
    </>
  );
}

function ClientRequestSection({ title, rows, filtered }: {
  title: string;
  rows: ManagedClientRequestPortfolioItem[];
  filtered: boolean;
}) {
  return (
    <section className="rounded-2xl border border-cyan-200 bg-white p-5 shadow-sm">
      <div className="flex items-center justify-between gap-3"><h2 className="text-xl font-black">{title}</h2><span className="rounded-full bg-cyan-50 px-3 py-1 text-sm font-bold text-cyan-950">{rows.length}</span></div>
      {rows.length === 0 ? <p className="mt-3 text-sm text-slate-600">{filtered ? "No Requests match the current filters." : "No authoritative Request evidence is present in this section."}</p> : (
        <ul className="mt-4 grid gap-3 lg:grid-cols-2">
          {rows.map((item) => (
            <li key={item.itemKey} className="rounded-2xl border border-slate-200 p-4">
              <div className="flex flex-wrap gap-2"><span className={`rounded-full px-2.5 py-1 text-xs font-bold ${item.urgency === "urgent" ? "bg-rose-100 text-rose-800" : "bg-cyan-50 text-cyan-900"}`}>{item.urgency === "urgent" ? "Overdue" : "Current"}</span><span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs font-bold text-slate-700">{item.queue === "waiting_on_client" ? "Client responsible" : "304 responsible"}</span></div>
              <p className="mt-3 text-xs font-bold uppercase tracking-[0.14em] text-slate-500">{item.managedClientName}</p>
              <h3 className="mt-1 break-words text-lg font-black [overflow-wrap:anywhere]">{item.title}</h3>
              <p className="mt-1 text-sm font-semibold text-slate-700">{item.clientName}</p>
              <p className="mt-2 text-sm text-slate-600">{item.reason}</p>
              <p className="mt-2 text-xs text-slate-600">Due: {item.dueOn ?? "No due date"}</p>
              <ActionForm action={enterManagedClientRequestPortfolioItem} submitLabel="Open Client Request" className="mt-4">
                <input type="hidden" name="itemKey" value={item.itemKey} />
              </ActionForm>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}

function PortfolioUnavailable() {
  return (
    <>
      <ApplicationHeader eyebrow="Managed service operations" title="Managed Client Portfolio" />
      <PageContainer>
        <section className="rounded-2xl border border-amber-300 bg-amber-50 p-6 text-amber-950">
          <h2 className="text-xl font-black">Portfolio results are unavailable</h2>
          <p className="mt-2 text-sm">No completeness claim can be made. Refresh or review assigned Client workspaces directly.</p>
        </section>
      </PageContainer>
    </>
  );
}

function Metric({ label, value }: { label: string; value: string }) {
  return <div className="rounded-2xl border border-white/15 bg-white/10 p-4"><p className="text-xs font-bold uppercase tracking-wide text-slate-300">{label}</p><p className="mt-1 text-2xl font-black">{value}</p></div>;
}

function UnsupportedQueue({ title, detail }: { title: string; detail: string }) {
  return <section className="rounded-2xl border border-dashed border-slate-300 bg-slate-50 p-5"><h2 className="text-lg font-black text-slate-800">{title}</h2><p className="mt-1 text-sm text-slate-600">{detail}</p></section>;
}

function PortfolioSection({ title, rows, filtered }: { title: string; rows: ManagedClientPortfolioItem[]; filtered: boolean }) {
  return (
    <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
      <div className="flex items-center justify-between gap-3"><h2 className="text-xl font-black">{title}</h2><span className="rounded-full bg-slate-100 px-3 py-1 text-sm font-bold">{rows.length}</span></div>
      {rows.length === 0 ? <p className="mt-3 text-sm text-slate-600">{filtered ? "No items match the current filters." : "No authoritative evidence is present in this section."}</p> : (
        <ul className="mt-4 grid gap-3 lg:grid-cols-2">
          {rows.map((item) => <PortfolioCard key={item.itemKey} item={item} />)}
        </ul>
      )}
    </section>
  );
}

function PortfolioCard({ item }: { item: ManagedClientPortfolioItem }) {
  return (
    <li className="rounded-2xl border border-slate-200 p-4">
      <div className="flex flex-wrap items-center gap-2">
        <span className={`rounded-full px-2.5 py-1 text-xs font-bold ${item.urgency === "overdue" ? "bg-rose-100 text-rose-800" : "bg-cyan-50 text-cyan-900"}`}>{urgencyLabel(item)}</span>
        <span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs font-bold text-slate-700">304 responsible</span>
      </div>
      <p className="mt-3 text-xs font-bold uppercase tracking-[0.14em] text-slate-500">{item.managedClientName}</p>
      <h3 className="mt-1 text-lg font-black text-slate-950">{item.workTitle}</h3>
      <p className="mt-1 text-sm font-semibold text-slate-700">{item.clientName} / {item.serviceName}</p>
      <p className="mt-2 text-sm text-slate-600">{item.reason}</p>
      <dl className="mt-3 grid gap-1 text-xs text-slate-600">
        <div><dt className="inline font-bold">Assigned 304 operator: </dt><dd className="inline">{item.assignedOperatorName}</dd></div>
        <div><dt className="inline font-bold">Organization-local date: </dt><dd className="inline">{item.scheduledOn}</dd></div>
      </dl>
      <ActionForm action={enterManagedPortfolioItem} submitLabel="Open exact work" className="mt-4">
        <input type="hidden" name="itemKey" value={item.itemKey} />
      </ActionForm>
    </li>
  );
}

function PortfolioFilters({ options, selected }: {
  options: Record<string, string[]>;
  selected: Record<string, string>;
}) {
  const fields = [
    ["client", "Managed Client", options.clients],
    ["operator", "Assigned operator", options.operators],
    ["urgency", "Urgency", options.urgencies],
    ["responsibility", "Responsibility", options.responsibilities],
    ["service", "Service", options.services],
    ["status", "Status", options.statuses],
    ["leadStage", "Lead stage", options.leadStages],
    ["leadSource", "Lead source", options.leadSources],
    ["followUpStatus", "Follow-up status", options.followUpStatuses],
    ["opportunityOwner", "Opportunity owner", options.opportunityOwners],
    ["opportunityStage", "Opportunity stage", options.opportunityStages],
    ["opportunityService", "Opportunity Service", options.opportunityServices],
    ["opportunityStatus", "Opportunity status", options.opportunityStatuses],
  ] as const;
  return (
    <form method="get" className="mt-5 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
      <h2 className="font-black">Filter authorized results</h2>
      <div className="mt-3 grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
        {fields.map(([name, label, values]) => (
          <label key={name} className="grid gap-1 text-sm font-bold">{label}<select name={name} defaultValue={selected[name]} className="rounded-lg border border-slate-300 bg-white p-2.5 font-normal"><option value="">All</option>{values.map((value) => <option key={value} value={value}>{value.replaceAll("_", " ")}</option>)}</select></label>
        ))}
      </div>
      <button type="submit" className="mt-4 rounded-lg bg-slate-950 px-4 py-2 text-sm font-bold text-white">Apply filters</button>
    </form>
  );
}
