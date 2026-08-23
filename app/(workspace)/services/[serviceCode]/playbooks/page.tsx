import type { Metadata } from "next";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ServiceDeliveryPlaybookWorkspace } from "@/components/services/service-delivery-playbook-workspace";
import { getCurrentContext } from "@/lib/auth";
import { loadWorkspaceModuleAccess } from "@/lib/module-entitlements";
import { ApplicationQueryError } from "@/lib/query";
import {
  loadPlaybookApplicationOptions,
  loadServiceDeliveryPlaybooks,
} from "@/lib/service-delivery-playbooks";

export const metadata: Metadata = { title: "Service Delivery Playbook" };

const SERVICE_CODE = /^[a-z][a-z0-9_]{0,63}$/;

export default async function ServiceDeliveryPlaybooksPage({
  params,
}: {
  params: Promise<{ serviceCode: string }>;
}) {
  const [{ serviceCode }, { membership }, moduleAccess] = await Promise.all([
    params,
    getCurrentContext(),
    loadWorkspaceModuleAccess(),
  ]);
  if (!SERVICE_CODE.test(serviceCode)
    || !moduleAccess.clientOperations
    || (membership.role !== "owner" && membership.role !== "administrator")) {
    notFound();
  }

  let versions: Awaited<ReturnType<typeof loadServiceDeliveryPlaybooks>>;
  let applicationOptions: Awaited<ReturnType<typeof loadPlaybookApplicationOptions>> | null;
  try {
    versions = await loadServiceDeliveryPlaybooks(serviceCode);
    const active = versions.find((version) => version.state === "active");
    applicationOptions = active
      ? await loadPlaybookApplicationOptions(serviceCode, active.playbookKey)
      : null;
    if (active && (applicationOptions?.version !== active.version
      || applicationOptions.revision !== active.revision)) {
      throw new ApplicationQueryError("service delivery playbook application options");
    }
  } catch (error) {
    if (error instanceof ApplicationQueryError) notFound();
    throw error;
  }

  return (
    <>
      <ApplicationHeader title="Service Delivery Playbook" />
      <PageContainer>
        <section className="overflow-hidden rounded-2xl border border-slate-200 bg-gradient-to-r from-slate-950 via-slate-900 to-cyan-950 p-6 text-white shadow-sm">
          <p className="text-xs font-bold uppercase tracking-[0.2em] text-cyan-300">Service standard / {serviceCode}</p>
          <h1 className="mt-2 text-2xl font-bold">Turn a Service promise into repeatable delivery</h1>
          <p className="mt-2 max-w-3xl text-sm leading-6 text-slate-300">
            Define obligations and Client Requests once, activate an immutable version, then launch new Client Services through one authoritative transaction.
          </p>
        </section>
        <ServiceDeliveryPlaybookWorkspace
          serviceCode={serviceCode}
          versions={versions}
          applicationOptions={applicationOptions}
        />
      </PageContainer>
    </>
  );
}
