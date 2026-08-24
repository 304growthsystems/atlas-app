import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import { hasExactOwnDataKeys, isCanonicalIsoTimestamp } from "@/lib/validation";

export type ReportPriority = "overdue" | "attention" | "exception" | "healthy" | "no_evidence";
export type ReportingOption = {
  clientServiceKey: string; clientName: string; serviceCode: string;
  serviceName: string; serviceStatus: string; currentReportRevision: number;
};
export type ReportPreview = {
  clientServiceKey: string; currentReportRevision: number; clientName: string;
  serviceCode: string; serviceName: string; serviceStatus: string;
  organizationTimezone: string | null; localToday: string | null;
  priority: ReportPriority | "incomplete"; derivedSummary: string;
  expectedCount: number; satisfiedCount: number; waivedCount: number;
  openCount: number; overdueCount: number; standardRequestCount: number | null;
  evaluatedSourceCount: number; isTruncated: boolean; evaluationComplete: boolean;
};
export type FinalizedReport = {
  reportKey: string; snapshotKey: string; supersedesSnapshotKey: string | null;
  clientServiceKey: string; revision: number; isCurrent: boolean;
  windowStart: string; windowEnd: string; organizationTimezone: string;
  clientName: string; serviceCode: string; serviceName: string; serviceStatus: string;
  priority: ReportPriority; derivedSummary: string; operatorSummary: string;
  operatorPriorities: string; expectedCount: number; satisfiedCount: number;
  waivedCount: number; openCount: number; overdueCount: number;
  standardRequestCount: number | null; finalizedAt: string;
  evaluatedReportCount: number; isTruncated: boolean; evaluationComplete: boolean;
};
export type FinalizeReportResult = {
  reportKey: string; snapshotKey: string; revision: number; replayed: boolean;
};
export class ClientServiceReportCommandError extends Error {
  constructor(readonly code: "NOT_AUTHORIZED" | "INCOMPLETE" | "STALE" | "CONFLICT" | "FAILED") {
    super(code);
    this.name = "ClientServiceReportCommandError";
  }
}

const KEY = /^msp1_[0-9a-f]{64}$/;
const DATE = /^\d{4}-\d{2}-\d{2}$/;
const PRIORITIES = new Set(["overdue", "attention", "exception", "healthy", "no_evidence"]);
const UNSAFE = /[<>\p{Cc}\p{Cf}]/u;
const INTERNAL = /(?:[0-9a-f]{8}-[0-9a-f-]{27,}|msp1_[0-9a-f]{64}|organization_id|membership_id|operation_id|storage\/)/iu;
type Rpc = { rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }> };

function fail(label: string): never { throw new ApplicationQueryError(label); }
function exact(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  if (!hasExactOwnDataKeys(value, keys)) return false;
  const descriptors = Object.getOwnPropertyDescriptors(value);
  return keys.every((key) => descriptors[key]?.enumerable === true
    && !("get" in descriptors[key] || "set" in descriptors[key]));
}
function text(value: unknown, max = 1_000): value is string {
  return typeof value === "string" && value === value.normalize("NFKC").trim()
    && [...value].length > 0 && [...value].length <= max
    && !UNSAFE.test(value) && !INTERNAL.test(value);
}
function count(value: unknown): value is number {
  return Number.isSafeInteger(value) && (value as number) >= 0;
}
function optionalCount(value: unknown): value is number | null {
  return value === null || count(value);
}
function rows(result: { data: unknown; error: unknown }, max: number, label: string): unknown[] {
  if (result.error || !Array.isArray(result.data) || result.data.length > max) fail(label);
  return result.data;
}

const OPTION_KEYS = ["client_service_key", "client_name", "service_code", "service_name", "service_status", "current_report_revision", "evaluated_service_count", "is_truncated"] as const;
export async function loadReportingOptions(): Promise<ReportingOption[]> {
  const { supabase, organizationId } = await getCurrentContext();
  return rows(await (supabase as unknown as Rpc).rpc("get_client_service_reporting_options", { p_org_id: organizationId, p_limit: 100 }), 100, "Reporting options").map((raw) => {
    if (!exact(raw, OPTION_KEYS) || typeof raw.client_service_key !== "string" || !KEY.test(raw.client_service_key)
      || !text(raw.client_name, 160) || !text(raw.service_code, 64) || !text(raw.service_name, 160)
      || !text(raw.service_status, 40) || !count(raw.current_report_revision)
      || !count(raw.evaluated_service_count) || raw.is_truncated !== false) fail("Reporting options");
    return { clientServiceKey: raw.client_service_key, clientName: raw.client_name, serviceCode: raw.service_code,
      serviceName: raw.service_name, serviceStatus: raw.service_status, currentReportRevision: raw.current_report_revision };
  });
}

const PREVIEW_KEYS = ["client_service_key", "current_report_revision", "client_name", "service_code", "service_name", "service_status", "organization_timezone", "local_today", "playbook_version", "playbook_applied_on", "request_lineage_available", "expected_occurrence_count", "materialized_occurrence_count", "missing_occurrence_count", "unexpected_occurrence_count", "satisfied_occurrence_count", "waived_occurrence_count", "open_occurrence_count", "overdue_occurrence_count", "on_time_satisfied_count", "standard_request_count", "requested_request_count", "received_request_count", "resolved_request_count", "canceled_request_count", "priority_code", "summary_text", "evaluated_source_count", "is_truncated", "evaluation_complete"] as const;
export async function loadReportPreview(key: string, start: string, end: string): Promise<ReportPreview> {
  if (!KEY.test(key) || !DATE.test(start) || !DATE.test(end)) fail("Report preview");
  const { supabase, organizationId } = await getCurrentContext();
  const result = rows(await (supabase as unknown as Rpc).rpc("preview_client_service_report", { p_org_id: organizationId, p_client_service_key: key, p_window_start: start, p_window_end: end, p_source_limit: 500 }), 1, "Report preview");
  const raw = result[0];
  if (!exact(raw, PREVIEW_KEYS) || raw.client_service_key !== key || !count(raw.current_report_revision)
    || !text(raw.client_name, 160) || !text(raw.service_code, 64) || !text(raw.service_name, 160)
    || !text(raw.service_status, 40) || !(raw.organization_timezone === null || text(raw.organization_timezone, 100))
    || !(raw.local_today === null || typeof raw.local_today === "string" && DATE.test(raw.local_today))
    || !["overdue", "attention", "exception", "healthy", "no_evidence", "incomplete"].includes(String(raw.priority_code))
    || !text(raw.summary_text, 500) || !count(raw.expected_occurrence_count) || !count(raw.satisfied_occurrence_count)
    || !count(raw.waived_occurrence_count) || !count(raw.open_occurrence_count) || !count(raw.overdue_occurrence_count)
    || !(raw.standard_request_count === null || count(raw.standard_request_count)) || !count(raw.evaluated_source_count)
    || typeof raw.is_truncated !== "boolean" || typeof raw.evaluation_complete !== "boolean") fail("Report preview");
  return { clientServiceKey: key, currentReportRevision: raw.current_report_revision, clientName: raw.client_name,
    serviceCode: raw.service_code, serviceName: raw.service_name, serviceStatus: raw.service_status,
    organizationTimezone: raw.organization_timezone, localToday: raw.local_today,
    priority: raw.priority_code as ReportPreview["priority"], derivedSummary: raw.summary_text,
    expectedCount: raw.expected_occurrence_count, satisfiedCount: raw.satisfied_occurrence_count,
    waivedCount: raw.waived_occurrence_count, openCount: raw.open_occurrence_count,
    overdueCount: raw.overdue_occurrence_count,
    standardRequestCount: raw.standard_request_count as number | null,
    evaluatedSourceCount: raw.evaluated_source_count, isTruncated: raw.is_truncated,
    evaluationComplete: raw.evaluation_complete };
}

const FINAL_KEYS = ["report_key", "report_snapshot_key", "supersedes_snapshot_key", "client_service_key", "report_revision", "is_current", "window_start", "window_end", "organization_timezone", "client_name", "service_code", "service_name", "service_status", "playbook_version", "playbook_applied_on", "request_lineage_available", "expected_occurrence_count", "satisfied_occurrence_count", "waived_occurrence_count", "open_occurrence_count", "overdue_occurrence_count", "on_time_satisfied_count", "standard_request_count", "requested_request_count", "received_request_count", "resolved_request_count", "canceled_request_count", "priority_code", "summary_text", "operator_summary_text", "operator_priorities_text", "finalized_at", "evaluated_report_count", "is_truncated", "evaluation_complete"] as const;

function parseFinalizedReport(raw: unknown): FinalizedReport {
  const requestCounts = exact(raw, FINAL_KEYS) ? [
    raw.standard_request_count, raw.requested_request_count,
    raw.received_request_count, raw.resolved_request_count,
    raw.canceled_request_count,
  ] : [];
  if (!exact(raw, FINAL_KEYS) || typeof raw.report_key !== "string" || !KEY.test(raw.report_key)
    || typeof raw.report_snapshot_key !== "string" || !KEY.test(raw.report_snapshot_key)
    || !(raw.supersedes_snapshot_key === null || typeof raw.supersedes_snapshot_key === "string" && KEY.test(raw.supersedes_snapshot_key))
    || typeof raw.client_service_key !== "string" || !KEY.test(raw.client_service_key) || !count(raw.report_revision)
    || typeof raw.is_current !== "boolean" || typeof raw.window_start !== "string" || !DATE.test(raw.window_start)
    || typeof raw.window_end !== "string" || !DATE.test(raw.window_end) || !text(raw.organization_timezone, 100)
    || !text(raw.client_name, 160) || !text(raw.service_code, 64) || !text(raw.service_name, 160)
    || !text(raw.service_status, 40) || !PRIORITIES.has(String(raw.priority_code)) || !text(raw.summary_text, 500)
    || !(raw.playbook_version === null || Number.isSafeInteger(raw.playbook_version)
      && (raw.playbook_version as number) > 0)
    || !(raw.playbook_applied_on === null || typeof raw.playbook_applied_on === "string"
      && DATE.test(raw.playbook_applied_on))
    || (raw.playbook_version === null) !== (raw.playbook_applied_on === null)
    || typeof raw.request_lineage_available !== "boolean"
    || !text(raw.operator_summary_text) || !text(raw.operator_priorities_text) || !count(raw.expected_occurrence_count)
    || !count(raw.satisfied_occurrence_count) || !count(raw.waived_occurrence_count) || !count(raw.open_occurrence_count)
    || !count(raw.overdue_occurrence_count) || !count(raw.on_time_satisfied_count)
    || !requestCounts.every(optionalCount)
    || (raw.request_lineage_available
      ? requestCounts.some((value) => value === null)
      : requestCounts.some((value) => value !== null))
    || !isCanonicalIsoTimestamp(raw.finalized_at) || !count(raw.evaluated_report_count)
    || typeof raw.is_truncated !== "boolean" || raw.evaluation_complete !== !raw.is_truncated) fail("Finalized reports");
  return { reportKey: raw.report_key, snapshotKey: raw.report_snapshot_key, supersedesSnapshotKey: raw.supersedes_snapshot_key,
    clientServiceKey: raw.client_service_key, revision: raw.report_revision, isCurrent: raw.is_current,
    windowStart: raw.window_start, windowEnd: raw.window_end, organizationTimezone: raw.organization_timezone,
    clientName: raw.client_name, serviceCode: raw.service_code, serviceName: raw.service_name, serviceStatus: raw.service_status,
    priority: raw.priority_code as ReportPriority, derivedSummary: raw.summary_text, operatorSummary: raw.operator_summary_text,
    operatorPriorities: raw.operator_priorities_text, expectedCount: raw.expected_occurrence_count,
    satisfiedCount: raw.satisfied_occurrence_count, waivedCount: raw.waived_occurrence_count, openCount: raw.open_occurrence_count,
    overdueCount: raw.overdue_occurrence_count,
    standardRequestCount: raw.standard_request_count as number | null,
    finalizedAt: raw.finalized_at, evaluatedReportCount: raw.evaluated_report_count,
    isTruncated: raw.is_truncated, evaluationComplete: raw.evaluation_complete };
}

export async function loadFinalizedReports(): Promise<FinalizedReport[]> {
  const { supabase, organizationId } = await getCurrentContext();
  const data = rows(await (supabase as unknown as Rpc).rpc("get_finalized_client_service_reports", { p_org_id: organizationId, p_limit: 50 }), 50, "Finalized reports");
  if (data.length === 1 && exact(data[0], FINAL_KEYS) && data[0].report_key === null) return [];
  return data.map(parseFinalizedReport);
}

export async function loadFinalizedReport(snapshotKey: string): Promise<FinalizedReport | null> {
  if (!KEY.test(snapshotKey)) fail("Finalized report");
  const { supabase, organizationId } = await getCurrentContext();
  const data = rows(await (supabase as unknown as Rpc).rpc(
    "get_finalized_client_service_report_focus",
    { p_org_id: organizationId, p_snapshot_key: snapshotKey },
  ), 1, "Finalized report");
  if (data.length === 0) return null;
  const report = parseFinalizedReport(data[0]);
  if (report.snapshotKey !== snapshotKey || report.evaluatedReportCount !== 1
    || report.isTruncated || !report.evaluationComplete) fail("Finalized report");
  return report;
}

export async function executeFinalizeReport(input: { clientServiceKey: string; windowStart: string; windowEnd: string;
  operatorSummary: string; operatorPriorities: string; expectedRevision: number; operationId: string }): Promise<FinalizeReportResult> {
  const { supabase, organizationId } = await getCurrentContext();
  const rpcResult = await (supabase as unknown as Rpc).rpc("finalize_client_service_report", {
    p_org_id: organizationId, p_client_service_key: input.clientServiceKey, p_window_start: input.windowStart,
    p_window_end: input.windowEnd, p_source_limit: 500, p_operator_summary_text: input.operatorSummary,
    p_operator_priorities_text: input.operatorPriorities, p_expected_revision: input.expectedRevision,
    p_operation_id: input.operationId,
  });
  if (rpcResult.error) {
    const token = typeof rpcResult.error === "object" && rpcResult.error !== null && "message" in rpcResult.error
      ? String(rpcResult.error.message) : "";
    if (token.includes("NOT_AUTHORIZED")) throw new ClientServiceReportCommandError("NOT_AUTHORIZED");
    if (token.includes("INCOMPLETE")) throw new ClientServiceReportCommandError("INCOMPLETE");
    if (token.includes("STALE")) throw new ClientServiceReportCommandError("STALE");
    if (token.includes("CONFLICT")) throw new ClientServiceReportCommandError("CONFLICT");
    throw new ClientServiceReportCommandError("FAILED");
  }
  const result = rows(rpcResult, 1, "Finalize report");
  const raw = result[0];
  const keys = ["report_key", "report_snapshot_key", "report_revision", "priority_code", "summary_text", "operator_summary_text", "operator_priorities_text", "expected_occurrence_count", "satisfied_occurrence_count", "waived_occurrence_count", "open_occurrence_count", "standard_request_count", "evaluation_complete", "replayed"];
  if (!exact(raw, keys) || typeof raw.report_key !== "string" || !KEY.test(raw.report_key)
    || typeof raw.report_snapshot_key !== "string" || !KEY.test(raw.report_snapshot_key)
    || !count(raw.report_revision) || raw.report_revision !== input.expectedRevision + 1
    || raw.operator_summary_text !== input.operatorSummary || raw.operator_priorities_text !== input.operatorPriorities
    || raw.evaluation_complete !== true || typeof raw.replayed !== "boolean") fail("Finalize report");
  return { reportKey: raw.report_key, snapshotKey: raw.report_snapshot_key,
    revision: raw.report_revision, replayed: raw.replayed };
}
