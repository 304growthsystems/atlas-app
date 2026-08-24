import type { Metadata } from "next";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ManagedLeadDetailView } from "@/components/pipeline/managed-lead-detail";
import {
  loadManagedLeadDetail,
  type ManagedLeadDetailSnapshot,
} from "@/lib/managed-lead-detail";

export const metadata: Metadata = { title: "Managed lead detail" };

const LEAD_KEY = /^msp1_[0-9a-f]{64}$/u;

export default async function ManagedLeadDetailPage({ params }: {
  params: Promise<{ leadKey: string }>;
}) {
  const { leadKey } = await params;
  if (!LEAD_KEY.test(leadKey)) notFound();

  let snapshot: ManagedLeadDetailSnapshot | null = null;
  try {
    snapshot = await loadManagedLeadDetail(leadKey, 50);
  } catch {
    notFound();
  }
  if (!snapshot) notFound();

  return (
    <>
      <ApplicationHeader
        eyebrow={snapshot.lead.viewer === "provider" ? "Managed sales" : "Client lead activity"}
        title="Lead Detail and Contact History"
      />
      <PageContainer>
        <ManagedLeadDetailView snapshot={snapshot} />
      </PageContainer>
    </>
  );
}
