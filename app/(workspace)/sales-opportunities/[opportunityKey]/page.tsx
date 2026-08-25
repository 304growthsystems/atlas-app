import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { GeneralSalesOpportunityDetailWorkspace } from "@/components/pipeline/general-sales-opportunity-detail";
import {
  loadGeneralSalesOpportunityDetail,
  loadGeneralSalesOpportunityClients,
  loadGeneralSalesOpportunityOwners,
  loadGeneralSalesOpportunityServices,
  loadGeneralSalesWonClientReview,
} from "@/lib/general-sales-opportunities";
import { isManagedSalesOpportunityPortfolioItemKey } from "@/lib/managed-sales-opportunity-portfolio";

export default async function GeneralSalesOpportunityDetailPage({
  params,
}: {
  params: Promise<{ opportunityKey: string }>;
}) {
  const { opportunityKey } = await params;
  if (!isManagedSalesOpportunityPortfolioItemKey(opportunityKey)) notFound();
  let result;
  try {
    result = await Promise.all([
      loadGeneralSalesOpportunityDetail(opportunityKey),
      loadGeneralSalesOpportunityClients(),
      loadGeneralSalesOpportunityOwners(),
      loadGeneralSalesOpportunityServices(),
      loadGeneralSalesWonClientReview(opportunityKey),
    ]);
  } catch {
    notFound();
  }
  const [detail, clients, owners, services, wonClientReview] = result;
  return <><ApplicationHeader eyebrow="Sales operations" title="Focused Opportunity" /><PageContainer><GeneralSalesOpportunityDetailWorkspace detail={detail} clients={clients} owners={owners} services={services} wonClientReview={wonClientReview} /></PageContainer></>;
}
