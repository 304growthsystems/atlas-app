import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { GeneralSalesOpportunityDetailWorkspace } from "@/components/pipeline/general-sales-opportunity-detail";
import { WonSaleServiceOnboarding } from "@/components/pipeline/won-sale-service-onboarding";
import {
  loadGeneralSalesOpportunityDetail,
  loadGeneralSalesOpportunityClients,
  loadGeneralSalesOpportunityOwners,
  loadGeneralSalesOpportunityServices,
  loadGeneralSalesWonClientReview,
} from "@/lib/general-sales-opportunities";
import { isManagedSalesOpportunityPortfolioItemKey } from "@/lib/managed-sales-opportunity-portfolio";
import {
  loadWonSaleHandoffOption,
  loadWonSaleExistingServiceLinkOption,
  loadWonSaleOnboardingStatus,
  type WonSaleHandoffOption,
  type WonSaleExistingServiceLinkOption,
} from "@/lib/won-sale-service-onboarding";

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
  let onboarding = null;
  let handoffOptions: Record<string, WonSaleHandoffOption | null> = {};
  let existingServiceLinkOptions: Record<string, WonSaleExistingServiceLinkOption | null> = {};
  if (detail.stage === "won") {
    try {
      onboarding = await loadWonSaleOnboardingStatus(opportunityKey);
      const pendingServices = onboarding.services.filter(
        (service) => service.isConfirmedSold && !service.handoffCompleted,
      );
      handoffOptions = Object.fromEntries(await Promise.all(pendingServices.map(
        async (service) => {
          try {
            return [service.serviceKey, await loadWonSaleHandoffOption(
              opportunityKey,
              service.serviceKey,
            )] as const;
          } catch {
            return [service.serviceKey, null] as const;
          }
        },
      )));
      const existingServiceServices = pendingServices.filter(
        (service) => handoffOptions[service.serviceKey]?.blockerCode === "service_already_current",
      );
      existingServiceLinkOptions = Object.fromEntries(await Promise.all(
        existingServiceServices.map(async (service) => {
          try {
            return [service.serviceKey, await loadWonSaleExistingServiceLinkOption(
              opportunityKey,
              service.serviceKey,
            )] as const;
          } catch {
            return [service.serviceKey, null] as const;
          }
        }),
      ));
    } catch {
      notFound();
    }
  }
  return <><ApplicationHeader eyebrow="Sales operations" title="Focused Opportunity" /><PageContainer><div className="space-y-6"><GeneralSalesOpportunityDetailWorkspace detail={detail} clients={clients} owners={owners} services={services} wonClientReview={wonClientReview} />{onboarding ? <WonSaleServiceOnboarding status={onboarding} handoffOptions={handoffOptions} existingServiceLinkOptions={existingServiceLinkOptions} /> : null}</div></PageContainer></>;
}
