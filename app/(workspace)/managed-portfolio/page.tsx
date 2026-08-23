import { notFound } from "next/navigation";

import { enterManagedPortfolioItem } from "@/app/managed-portfolio-actions";
import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ActionForm } from "@/components/forms/action-form";
import { getCurrentContext } from "@/lib/auth";
import {
  loadManagedClientPortfolio,
  type ManagedClientPortfolioItem,
  type PortfolioQueue,
} from "@/lib/managed-client-portfolio";
import { loadCurrentManagedServiceContext } from "@/lib/managed-service";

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
  try {
    portfolio = await loadManagedClientPortfolio(supabase);
  } catch {
    return <PortfolioUnavailable />;
  }

  const params = await searchParams;
  const selectedClient = one(params.client);
  const selectedOperator = one(params.operator);
  const selectedUrgency = one(params.urgency);
  const selectedResponsibility = one(params.responsibility);
  const selectedService = one(params.service);
  const selectedStatus = one(params.status);
  const filtered = portfolio.items.filter((item) =>
    (!selectedClient || item.managedClientName === selectedClient)
    && (!selectedOperator || item.assignedOperatorName === selectedOperator)
    && (!selectedUrgency || item.urgency === selectedUrgency)
    && (!selectedResponsibility || item.responsibility === selectedResponsibility)
    && (!selectedService || item.serviceName === selectedService)
    && (!selectedStatus || item.queue === selectedStatus));

  const options = {
    clients: distinct(portfolio.items, "managedClientName"),
    operators: distinct(portfolio.items, "assignedOperatorName"),
    urgencies: distinct(portfolio.items, "urgency"),
    responsibilities: distinct(portfolio.items, "responsibility"),
    services: distinct(portfolio.items, "serviceName"),
    statuses: distinct(portfolio.items, "queue"),
  };

  return (
    <>
      <ApplicationHeader eyebrow="Managed service operations" title="Managed Client Portfolio" />
      <PageContainer>
        <section className="overflow-hidden rounded-3xl border border-slate-900 bg-[radial-gradient(circle_at_top_right,_#164e63,_#0f172a_55%)] p-6 text-white shadow-sm">
          <p className="text-xs font-bold uppercase tracking-[0.18em] text-cyan-200">Provider workspace</p>
          <h2 className="mt-2 max-w-3xl text-3xl font-black tracking-tight">Every assigned Client, one operating view</h2>
          <p className="mt-2 max-w-3xl text-sm text-slate-200">
            Authoritative Service work only. Client Requests, external dependencies, financial details,
            Direct Mail, and raw Tasks remain absent until their own delegated contracts exist.
          </p>
          <div className="mt-5 grid gap-3 sm:grid-cols-3">
            <Metric label="Managed relationships evaluated" value={String(portfolio.evaluatedRelationshipCount)} />
            <Metric label="Service queues evaluated" value={String(portfolio.evaluatedServiceQueueCount)} />
            <Metric label="Visible evidence" value={portfolio.isTruncated ? `${portfolio.items.length}+` : String(portfolio.items.length)} />
          </div>
        </section>

        {!portfolio.resultsComplete ? (
          <section className="mt-5 rounded-2xl border border-amber-300 bg-amber-50 p-5 text-amber-950">
            <h2 className="text-xl font-black">Portfolio results are incomplete</h2>
            <p className="mt-1 text-sm">
              At least one assigned Client queue could not be evaluated completely or the bounded result was truncated.
              Review individual Client workspaces before relying on an empty section.
            </p>
          </section>
        ) : portfolio.items.length === 0 && portfolio.evaluatedRelationshipCount > 0 ? (
          <section className="mt-5 rounded-2xl border border-emerald-200 bg-emerald-50 p-5 text-emerald-950">
            <h2 className="text-xl font-black">No assigned managed Clients need Service attention</h2>
            <p className="mt-1 text-sm">Every authorized relationship and supported Service queue in this complete window was evaluated.</p>
          </section>
        ) : null}

        <PortfolioFilters options={options} selected={{
          client: selectedClient,
          operator: selectedOperator,
          urgency: selectedUrgency,
          responsibility: selectedResponsibility,
          service: selectedService,
          status: selectedStatus,
        }} />

        <div className="mt-5 grid gap-5">
          <UnsupportedQueue title="Waiting on Client" detail="No authoritative Client Request state is implemented in this portfolio yet." />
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
