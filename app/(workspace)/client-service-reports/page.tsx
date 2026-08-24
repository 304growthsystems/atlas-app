import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ClientServiceReportingWorkspace } from "@/components/clients/client-service-reporting-workspace";
import { getCurrentContext } from "@/lib/auth";
import { loadFinalizedReport, loadFinalizedReports, loadReportPreview, loadReportingOptions } from "@/lib/client-service-reports";
import { loadCurrentManagedServiceContext } from "@/lib/managed-service";

const REPORT_KEY = /^msp1_[0-9a-f]{64}$/u;

export default async function ClientServiceReportsPage({ searchParams }: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const context = await getCurrentContext();
  const managed = await loadCurrentManagedServiceContext(context.supabase);
  const providerMode = managed !== null;
  if (providerMode && !["reporting", "client_core", "service_delivery", "client_requests"]
    .every((scope) => managed.scopes.includes(scope as never))) notFound();
  if (!providerMode && !["owner", "administrator"].includes(context.membership.role)) notFound();
  const query = await searchParams;
  const service = typeof query.service === "string" ? query.service : "";
  const start = typeof query.start === "string" ? query.start : "";
  const end = typeof query.end === "string" ? query.end : "";
  if (query.report !== undefined && typeof query.report !== "string") notFound();
  const report = typeof query.report === "string" ? query.report : "";
  if (report && !REPORT_KEY.test(report)) notFound();
  if (report && (service || start || end)) notFound();
  let options;
  let reports;
  let preview;
  try {
    [options, reports] = await Promise.all([
      providerMode ? loadReportingOptions() : Promise.resolve([]),
      report
        ? loadFinalizedReport(report).then((focused) => focused ? [focused] : [])
        : loadFinalizedReports(),
    ]);
    preview = providerMode && service && start && end
      ? await loadReportPreview(service, start, end) : null;
  } catch { notFound(); }
  if (report && reports.length !== 1) notFound();
  return <><ApplicationHeader eyebrow={providerMode ? "Managed service reporting" : "Client reporting"} title="Client Service Reports" /><PageContainer><ClientServiceReportingWorkspace providerMode={providerMode} options={options} preview={preview} reports={reports} /></PageContainer></>;
}
