import Link from "next/link";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ClientRequestWorkspace } from "@/components/clients/client-request-workspace";
import { loadClientRequestWorkspace } from "@/lib/client-requests";

const REQUEST_KEY = /^msp1_[0-9a-f]{64}$/;

export default async function ClientRequestPage({ params }: {
  params: Promise<{ requestKey: string }>;
}) {
  const { requestKey } = await params;
  if (!REQUEST_KEY.test(requestKey)) notFound();

  let request: Awaited<ReturnType<typeof loadClientRequestWorkspace>> = null;
  try {
    request = await loadClientRequestWorkspace(requestKey);
  } catch {
    notFound();
  }
  if (!request) notFound();

  return (
    <>
      <ApplicationHeader eyebrow="Client collaboration" title="Client Request" />
      <PageContainer>
        <nav aria-label="Breadcrumb" className="mb-5 flex min-w-0 flex-wrap items-center gap-2 text-sm text-slate-600">
          <Link href="/dashboard" className="font-semibold text-red-700 hover:underline">Workspace</Link>
          <span aria-hidden="true">/</span>
          <span aria-current="page" className="break-words font-semibold text-slate-950 [overflow-wrap:anywhere]">Client Request</span>
        </nav>
        <ClientRequestWorkspace request={request} />
      </PageContainer>
    </>
  );
}
