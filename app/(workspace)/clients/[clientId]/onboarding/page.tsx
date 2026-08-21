import type { Metadata } from "next";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { Breadcrumbs } from "@/components/clients/read-workspace";
import { GuidedServiceOnboarding } from "@/components/clients/guided-service-onboarding";
import { getCurrentContext } from "@/lib/auth";
import { loadClient } from "@/lib/client-access";
import { loadClient360Summary } from "@/lib/client-360";
import { loadClientServices, loadClientServiceOwnerOptions } from "@/lib/client-services";
import { loadWorkspaceModuleAccess } from "@/lib/module-entitlements";
import { ApplicationQueryError } from "@/lib/query";
import { canManageFirstSlice } from "@/lib/security";
import { loadServiceCatalog } from "@/lib/service-definitions";
import { loadServiceObligations } from "@/lib/service-obligations";
import { isCanonicalUuid } from "@/lib/validation";

export const metadata: Metadata = { title: "Client Service onboarding" };

export default async function ClientServiceOnboardingPage({ params }: {
  params: Promise<{ clientId: string }>;
}) {
  const [{ clientId }, { membership }, moduleAccess] = await Promise.all([
    params,
    getCurrentContext(),
    loadWorkspaceModuleAccess(),
  ]);
  if (!moduleAccess.clientOperations
    || !isCanonicalUuid(clientId)
    || !canManageFirstSlice(membership.role)) notFound();

  let client;
  let summary;
  let services;
  let serviceDefinitions;
  try {
    [client, summary, services, serviceDefinitions] = await Promise.all([
      loadClient(clientId),
      loadClient360Summary(clientId),
      loadClientServices(clientId, "current"),
      loadServiceCatalog("active"),
    ]);
  } catch (error) {
    if (error instanceof ApplicationQueryError) notFound();
    throw error;
  }
  if (!client || !summary || summary.projection !== "operational"
    || !summary.serviceDeliveryEnabled) notFound();

  let ownerOptions = [];
  let obligationsByService;
  try {
    [ownerOptions, obligationsByService] = await Promise.all([
      ["owner", "administrator"].includes(membership.role)
        ? loadClientServiceOwnerOptions()
        : Promise.resolve([]),
      Promise.all(services.map((service) => (
        loadServiceObligations(service.clientServiceId, "current")
      ))),
    ]);
  } catch (error) {
    if (error instanceof ApplicationQueryError) notFound();
    throw error;
  }

  return (
    <>
      <ApplicationHeader
        title={`${client.name} onboarding`}
        eyebrow="Client Service onboarding"
        actions={[{
          label: "Return to Client 360",
          variant: "secondary",
          href: `/clients/${clientId}`,
        }]}
      />
      <PageContainer>
        <Breadcrumbs items={[
          { label: "Clients", href: "/clients" },
          { label: client.name, href: `/clients/${clientId}` },
          { label: "Service onboarding" },
        ]} />
        <GuidedServiceOnboarding
          clientId={clientId}
          summary={summary}
          serviceDefinitions={serviceDefinitions}
          services={services.map((service, index) => ({
            service,
            obligations: obligationsByService[index] ?? [],
          }))}
          ownerOptions={ownerOptions}
          canManageOccurrences={["owner", "administrator"].includes(membership.role)}
        />
      </PageContainer>
    </>
  );
}
