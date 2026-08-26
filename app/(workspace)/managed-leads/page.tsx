import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ManagedSalesFirstUsePanel } from "@/components/pipeline/managed-sales-first-use";
import { ManagedLeadWorkspace } from "@/components/pipeline/managed-lead-workspace";
import {
  loadGeneralSalesOpportunityOwners,
  loadGeneralSalesOpportunityServices,
  type GeneralSalesOpportunityOwner,
  type GeneralSalesOpportunityServiceOption,
} from "@/lib/general-sales-opportunities";
import {
  loadManagedLeadAssignees,
  loadManagedLeads,
  type ManagedLeadAssignee,
  type ManagedLeadSnapshot,
} from "@/lib/managed-leads";
import { loadManagedSalesFirstUse } from "@/lib/managed-sales-first-use";

export default async function ManagedLeadsPage() {
  let snapshot: ManagedLeadSnapshot;
  let assignees: ManagedLeadAssignee[];
  let conversionOwners: GeneralSalesOpportunityOwner[];
  let conversionServices: GeneralSalesOpportunityServiceOption[];
  let firstUse: Awaited<ReturnType<typeof loadManagedSalesFirstUse>>;
  try {
    [snapshot, assignees, conversionOwners, conversionServices, firstUse] = await Promise.all([
      loadManagedLeads(),
      loadManagedLeadAssignees(),
      loadGeneralSalesOpportunityOwners(),
      loadGeneralSalesOpportunityServices(),
      loadManagedSalesFirstUse(),
    ]);
  } catch {
    notFound();
  }

  return (
    <>
      <ApplicationHeader eyebrow="Managed sales" title="Lead Intake and Follow-Up" />
      <PageContainer>
        <header className="mb-6 overflow-hidden rounded-3xl bg-[radial-gradient(circle_at_top_right,_#155e75,_transparent_45%),linear-gradient(135deg,#020617,#172554)] p-6 text-white shadow-xl sm:p-8">
          <p className="text-xs font-bold uppercase tracking-[0.2em] text-cyan-200">Selected managed Client</p>
          <h1 className="mt-2 max-w-3xl text-3xl font-black tracking-tight sm:text-4xl">Every lead has an owner and a next step.</h1>
          <p className="mt-3 max-w-2xl text-sm leading-6 text-slate-200">Capture safe contact context, preserve outreach evidence, and keep follow-up dates visible without mixing generic leads into Direct Mail Opportunities.</p>
        </header>
        <ManagedSalesFirstUsePanel readiness={firstUse} />
        <ManagedLeadWorkspace snapshot={snapshot} assignees={assignees} conversionOwners={conversionOwners} conversionServices={conversionServices} />
      </PageContainer>
    </>
  );
}
