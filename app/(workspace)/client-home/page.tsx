import type { Metadata } from "next";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ClientHome } from "@/components/clients/client-home";
import { getCurrentContext } from "@/lib/auth";
import { clientHomeEvaluation, loadClientHome } from "@/lib/client-home";
import { loadCurrentManagedServiceContext } from "@/lib/managed-service";
import { ApplicationQueryError } from "@/lib/query";

export const metadata: Metadata = { title: "Client Home" };

export default async function ClientHomePage() {
  const context = await getCurrentContext();
  if (!["owner", "administrator"].includes(context.membership.role)) notFound();
  const managedContext = await loadCurrentManagedServiceContext(context.supabase);
  if (managedContext) notFound();

  let items;
  try {
    items = await loadClientHome(40);
  } catch (error) {
    if (error instanceof ApplicationQueryError) notFound();
    throw error;
  }
  return (
    <>
      <ApplicationHeader
        eyebrow="Client Home"
        title={`Welcome to ${context.membership.organizations.name}`}
      />
      <PageContainer>
        <p className="max-w-3xl text-sm leading-6 text-slate-600">
          A plain-language view of what needs attention, what is moving, and what was completed.
        </p>
        <ClientHome items={items} evaluation={clientHomeEvaluation(items)} />
      </PageContainer>
    </>
  );
}
