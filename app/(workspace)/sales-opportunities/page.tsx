import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { GeneralSalesOpportunityWorkspace } from "@/components/pipeline/general-sales-opportunity-workspace";
import { loadGeneralSalesOpportunityClients, loadGeneralSalesOpportunityOwners, loadGeneralSalesOpportunities, loadGeneralSalesOpportunityServices } from "@/lib/general-sales-opportunities";

export default async function SalesOpportunitiesPage() {
  let data;
  try {
    data = await Promise.all([
      loadGeneralSalesOpportunities(), loadGeneralSalesOpportunityOwners(),
      loadGeneralSalesOpportunityClients(), loadGeneralSalesOpportunityServices(),
    ]);
  } catch { notFound(); }
  const [snapshot, owners, clients, services] = data;
  return <><ApplicationHeader eyebrow="Sales operations" title="General Opportunities" /><PageContainer><header className="mb-7 overflow-hidden rounded-3xl bg-[radial-gradient(circle_at_top_right,_#34d399,_transparent_35%),linear-gradient(135deg,#052e16,#0f172a)] p-6 text-white shadow-xl sm:p-8"><p className="text-xs font-black uppercase tracking-[0.2em] text-emerald-200">Lead to decision</p><h1 className="mt-2 max-w-3xl text-4xl font-black tracking-tight">Every open deal has an owner, a deadline, and a next move.</h1><p className="mt-3 max-w-2xl text-sm leading-6 text-emerald-50">General Sales stays independent from private Direct Mail production. Won and Lost history remains terminal and traceable.</p></header><GeneralSalesOpportunityWorkspace snapshot={snapshot} owners={owners} clients={clients} services={services} /></PageContainer></>;
}
