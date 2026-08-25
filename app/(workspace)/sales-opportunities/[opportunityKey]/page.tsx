import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { GeneralSalesOpportunityDetailWorkspace } from "@/components/pipeline/general-sales-opportunity-detail";
import {
  loadGeneralSalesOpportunityDetail,
  loadGeneralSalesOpportunityOwners,
  loadGeneralSalesOpportunityServices,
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
      loadGeneralSalesOpportunityOwners(),
      loadGeneralSalesOpportunityServices(),
    ]);
  } catch {
    notFound();
  }
  const [detail, owners, services] = result;
  return <><ApplicationHeader eyebrow="Sales operations" title="Focused Opportunity" /><PageContainer><GeneralSalesOpportunityDetailWorkspace detail={detail} owners={owners} services={services} /></PageContainer></>;
}
