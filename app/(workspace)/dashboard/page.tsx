import Link from "next/link";

import { FirstUseReadinessPanel } from "@/components/dashboard/first-use-readiness";
import { ClientRequestAttentionSection } from "@/components/dashboard/client-request-attention-section";
import { ServiceOperationalAttentionSection } from "@/components/dashboard/service-operational-attention-section";
import { SalesOpportunityAttentionSection } from "@/components/dashboard/sales-opportunity-attention-section";
import { WonSaleOnboardingAttentionSection } from "@/components/dashboard/won-sale-onboarding-attention-section";
import { TaskFollowUpSection } from "@/components/dashboard/task-follow-up-section";
import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { CreateTaskFromAttention } from "@/components/tasks/create-task-from-attention";
import { getCurrentContext } from "@/lib/auth";
import { loadCommandCenterEvaluation } from "@/lib/command-center-evaluation";
import {
	clientRequestAttentionEvaluation,
	loadClientRequestAttention,
} from "@/lib/client-requests";
import { loadFirstUseReadiness } from "@/lib/first-use-readiness";
import { loadGeneralSalesOpportunities } from "@/lib/general-sales-opportunities";
import { loadWorkspaceModuleAccess } from "@/lib/module-entitlements";
import { loadCurrentManagedServiceContext } from "@/lib/managed-service";
import {
	getOperationalAttentionRoute,
} from "@/lib/operational-attention-route";
import {
	loadOperationalAttention,
	type OperationalAttention,
} from "@/lib/operational-attention";
import {
	loadOperationalSummary,
	type OperationalSummary,
} from "@/lib/operational-summary";
import { ApplicationQueryError, requireQueryData } from "@/lib/query";
import { canManageFirstSlice } from "@/lib/security";
import { loadServiceOperationalAttention } from "@/lib/service-operational-attention";
import { loadTaskOperationalFollowUp } from "@/lib/task-operational-follow-up";
import { loadTaskAssignableMembersForCreation } from "@/lib/task-read-model";
import { hasUnsafeDisplayIdentifier } from "@/lib/validation";
import { loadWonSaleOnboardingPortfolio } from "@/lib/won-sale-onboarding-portfolio";

const ATTENTION_LIMIT = 100;
const SERVICE_ATTENTION_LIMIT = 100;
const TASK_FOLLOW_UP_LIMIT = 100;
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const UNSAFE_CAMPAIGN_NAME = /[<>\u0000-\u001f\u007f-\u009f]|(?:https?:\/\/|www\.)|(?:sqlstate|organization_id|membership_id|storage_object|receipt_id|allocation_id|waiver_id)/iu;

type CampaignNameRow = {
	id: string;
	name: string;
};

function isCampaignNameCandidate(value: unknown): value is CampaignNameRow {
	if (!value || typeof value !== "object") return false;
	const row = value as Record<string, unknown>;
	return typeof row.id === "string"
		&& UUID_PATTERN.test(row.id)
		&& typeof row.name === "string";
}

function isSafeCampaignName(value: string): boolean {
	return [...value].length >= 1
		&& [...value].length <= 160
		&& value.trim() === value
		&& !/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu.test(value)
		&& !UNSAFE_CAMPAIGN_NAME.test(value)
		&& !hasUnsafeDisplayIdentifier(value);
}

function isOverdue(row: OperationalAttention): boolean {
	return row.conditionCode.endsWith("_overdue");
}

function formatDueLabel(row: OperationalAttention): string | null {
	if (isOverdue(row)) {
		const days = Math.abs(row.deadline.daysUntilDue ?? 0);
		if (days === 0) return "Overdue today";
		return `${days} day${days === 1 ? "" : "s"} overdue`;
	}
	if (row.deadline.daysUntilDue === 0) return "Due today";

	if (row.deadline.dueAt) {
		return `Due ${new Date(row.deadline.dueAt).toLocaleString("en-US", {
			dateStyle: "medium",
			timeStyle: "short",
			timeZone: "UTC",
		})} UTC`;
	}

	if (row.deadline.dueOn) {
		return `Due ${row.deadline.dueOn}`;
	}

	return null;
}

function formatUrgencyLabel(row: OperationalAttention): string {
	return formatDueLabel(row)
		?? (row.severity === "critical" ? "Critical" : "Action required");
}

function formatNextAction(row: OperationalAttention): string {
	if (row.conditionCode === "organization_timezone_invalid") {
		return "Correct the organization timezone configuration";
	}
	if (row.conditionCode === "organization_timezone_unconfirmed") {
		return "Confirm the organization timezone";
	}
	switch (row.actionCode) {
		case "campaign_fill_inventory": return "Finalize campaign inventory";
		case "placement_confirm": return "Confirm the placement";
		case "artwork_request": return "Request artwork";
		case "artwork_version_record": return "Record the artwork version";
		case "artwork_review": return "Review the current artwork";
		case "artwork_release_for_print": return "Release approved artwork for print";
		case "financial_requirement_create": return "Create the payment requirement";
		case "financial_receipt_clear": return "Clear the payment receipt";
		case "financial_receipt_allocate": return "Allocate the payment receipt";
		case "financial_resolve": return "Resolve the payment blocker";
		case "campaign_production_review": return "Review production blockers";
		case "campaign_release": return "Release the campaign";
		case "production_package_create": return "Prepare the production package";
		case "printer_submit": return "Record the printer handoff";
		case "campaign_record_mailing": return "Record mailing or publication";
		case "campaign_complete_closeout": return "Complete campaign closeout";
		case "renewal_opportunity_create": return "Start renewal follow-up";
		case "system_investigate": return "Investigate the workflow conflict";
	}
}

function formatCount(value: OperationalSummary): string {
	if (value.countNumber !== null) {
		return value.countNumber.toLocaleString("en-US");
	}
	return value.count.replace(/\B(?=(\d{3})+(?!\d))/gu, ",");
}

async function loadCampaignNamesByAttention(
	supabase: Awaited<ReturnType<typeof getCurrentContext>>["supabase"],
	organizationId: string,
	attention: OperationalAttention[],
): Promise<Map<string, string>> {
	const campaignIds = [...new Set(
		attention
			.map((row) => row.subject.campaignId)
			.filter((id): id is string => typeof id === "string" && UUID_PATTERN.test(id)),
	)];

	if (campaignIds.length === 0) return new Map();

	const result = await supabase
		.from("campaigns")
		.select("id,name")
		.eq("organization_id", organizationId)
		.in("id", campaignIds);

	const data = requireQueryData<unknown>("dashboard campaign names", result);
	if (!Array.isArray(data) || data.length > campaignIds.length) {
		throw new ApplicationQueryError("dashboard campaign names");
	}

	const names = new Map<string, string>();
	for (const candidate of data) {
		if (!isCampaignNameCandidate(candidate) || names.has(candidate.id)) {
			throw new ApplicationQueryError("dashboard campaign names");
		}
		if (!isSafeCampaignName(candidate.name)) continue;
		names.set(candidate.id, candidate.name);
	}

	return names;
}

function partitionAttention(rows: OperationalAttention[]) {
	const criticalOrOverdue: OperationalAttention[] = [];
	const actionRequired: OperationalAttention[] = [];
	const upcoming: OperationalAttention[] = [];

	for (const row of rows) {
		if (row.urgencyWindow === "upcoming") {
			upcoming.push(row);
			continue;
		}
		const overdue = isOverdue(row);
		if (row.severity === "critical" || overdue) {
			criticalOrOverdue.push(row);
			continue;
		}
		if (row.severity === "action_required") {
			actionRequired.push(row);
		}
	}

	return { criticalOrOverdue, actionRequired, upcoming };
}

export default async function Dashboard() {
	const { supabase, organizationId, membership } = await getCurrentContext();
	const moduleAccess = await loadWorkspaceModuleAccess();
	const managedContext = await loadCurrentManagedServiceContext(supabase);
	const clientRequestsVisible = Boolean(managedContext)
		|| membership.role === "owner" || membership.role === "administrator";
	const clientRequestAttentionPromise = clientRequestsVisible
		? loadClientRequestAttention(100)
			.then((rows) => ({ rows, available: true }))
			.catch(() => ({ rows: [], available: false }))
		: Promise.resolve({ rows: [], available: true });
	const salesVisible = managedContext
		? managedContext.scopes.includes("sales")
		: ["owner", "administrator", "sales_manager", "salesperson"].includes(membership.role);
	const salesOpportunityPromise = salesVisible
		? loadGeneralSalesOpportunities()
			.then((snapshot) => ({ snapshot, available: true }))
			.catch(() => ({
				snapshot: { opportunities: [], evaluatedOpportunityCount: 0, isTruncated: false, evaluationComplete: false },
				available: false,
			}))
		: Promise.resolve({
			snapshot: { opportunities: [], evaluatedOpportunityCount: 0, isTruncated: false, evaluationComplete: true },
			available: true,
		});
	const wonSaleOnboardingPromise = salesVisible
		? loadWonSaleOnboardingPortfolio()
			.then((portfolio) => ({ portfolio, available: true }))
			.catch(() => ({
				portfolio: { items: [], evaluatedCount: 0, isTruncated: false, evaluationComplete: false, resultsComplete: false },
				available: false,
			}))
		: Promise.resolve({
			portfolio: { items: [], evaluatedCount: 0, isTruncated: false, evaluationComplete: true, resultsComplete: true },
			available: true,
		});

	const [
		attention,
		serviceAttention,
		clientRequestAttentionResult,
		summary,
		taskFollowUp,
		assignableMembers,
		evaluation,
		firstUseReadiness,
		salesOpportunityResult,
		wonSaleOnboardingResult,
	] = await Promise.all([
		moduleAccess.directMail
			? loadOperationalAttention(ATTENTION_LIMIT)
			: Promise.resolve([]),
		moduleAccess.clientOperations
			? loadServiceOperationalAttention(SERVICE_ATTENTION_LIMIT)
			: Promise.resolve([]),
		clientRequestAttentionPromise,
		moduleAccess.directMail ? loadOperationalSummary() : Promise.resolve([]),
		managedContext ? Promise.resolve([]) : loadTaskOperationalFollowUp(TASK_FOLLOW_UP_LIMIT),
		managedContext ? Promise.resolve([]) : loadTaskAssignableMembersForCreation(),
		moduleAccess.clientOperations && moduleAccess.directMail
			? loadCommandCenterEvaluation(ATTENTION_LIMIT)
			: Promise.resolve({
				evaluatedAt: "1970-01-01T00:00:00.000Z",
				workflowCount: 0,
				serviceCount: 0,
				taskCount: 0,
				complete: false,
				noVisibleAttention: false,
			}),
		moduleAccess.clientOperations && !managedContext
			? loadFirstUseReadiness()
			: Promise.resolve(null),
		salesOpportunityPromise,
		wonSaleOnboardingPromise,
	]);
	const clientRequestAttention = clientRequestAttentionResult.rows;

	const namesByCampaignId = await loadCampaignNamesByAttention(
		supabase,
		organizationId,
		attention,
	);

	const actions = moduleAccess.directMail && canManageFirstSlice(membership.role)
		? [
			{ label: "Add advertiser", variant: "secondary" as const, href: "/advertisers/new" },
			{ label: "New campaign", variant: "primary" as const, href: "/campaigns/new" },
		]
		: [];

	const { criticalOrOverdue, actionRequired, upcoming } = partitionAttention(attention);
	const domainCorrelationKeys = new Set([
		...attention.map((row) => row.correlationKey),
		...serviceAttention.map((row) => row.correlationKey),
		...clientRequestAttention.map((row) => row.itemKey),
	]);
	const independentTaskFollowUp = taskFollowUp.filter(
		(row) => !domainCorrelationKeys.has(row.correlationKey),
	);
	const isTruncated = attention.length === ATTENTION_LIMIT;
	const isServiceAttentionTruncated =
		serviceAttention.length === SERVICE_ATTENTION_LIMIT;
	const isTaskFollowUpTruncated = taskFollowUp.length === TASK_FOLLOW_UP_LIMIT;
	const requestEvaluation = clientRequestAttentionEvaluation(clientRequestAttention);
	const isClientRequestTruncated = requestEvaluation.isTruncated;
	const isClientRequestEvaluationComplete = (!clientRequestsVisible
		|| (clientRequestAttentionResult.available && requestEvaluation.evaluationComplete))
		&& !isClientRequestTruncated;
	const attentionCountLabel = isTruncated ? "100+" : String(attention.length);
	const serviceAttentionCountLabel = isServiceAttentionTruncated
		? "100+"
		: String(serviceAttention.length);
	const taskFollowUpCountLabel = isTaskFollowUpTruncated
		? `${independentTaskFollowUp.length}+`
		: String(independentTaskFollowUp.length);
	const wonSaleOnboardingKeys = new Set(
		wonSaleOnboardingResult.portfolio.items.map((row) => row.opportunityKey),
	);
	const salesOpportunitySnapshot = {
		...salesOpportunityResult.snapshot,
		opportunities: salesOpportunityResult.snapshot.opportunities.filter(
			(row) => row.stage !== "won" && row.stage !== "lost"
				&& !wonSaleOnboardingKeys.has(row.opportunityKey),
		),
	};
	const correlationKeys = new Set([
		...domainCorrelationKeys,
		...taskFollowUp.map((row) => row.correlationKey),
		...salesOpportunitySnapshot.opportunities.map((row) => row.opportunityKey),
		...wonSaleOnboardingKeys,
	]);
	const totalAttention = correlationKeys.size;
	const salesOpportunityCount = salesOpportunitySnapshot.opportunities.length;
	const immediateSalesOpportunityCount = salesOpportunitySnapshot.opportunities.filter(
		(row) => row.urgency === "overdue" || row.urgency === "due_today",
	).length;
	const hasTruncatedQueue = isTruncated || isServiceAttentionTruncated || isTaskFollowUpTruncated
		|| isClientRequestTruncated || salesOpportunitySnapshot.isTruncated
		|| wonSaleOnboardingResult.portfolio.isTruncated;
	const totalAttentionLabel = hasTruncatedQueue
		? `${totalAttention}+`
		: String(totalAttention);
	const immediateAttentionCount = attention.filter((row) => row.urgencyWindow === "immediate").length
		+ serviceAttention.length
		+ clientRequestAttention.length
		+ independentTaskFollowUp.length
		+ immediateSalesOpportunityCount
		+ wonSaleOnboardingResult.portfolio.items.length;
	const noVisibleAttention = totalAttention === 0 && !hasTruncatedQueue
		&& evaluation.complete && evaluation.noVisibleAttention
		&& isClientRequestEvaluationComplete
		&& (!salesVisible || (salesOpportunityResult.available
			&& salesOpportunitySnapshot.evaluationComplete
			&& salesOpportunityCount === 0
			&& wonSaleOnboardingResult.available
			&& wonSaleOnboardingResult.portfolio.resultsComplete
			&& wonSaleOnboardingResult.portfolio.items.length === 0));
	const onboardingOperationalDetails = moduleAccess.clientOperations
		&& (membership.role === "owner" || membership.role === "administrator")
		&& (!managedContext || managedContext.scopes.includes("service_delivery"));
	const queueColumnClass = managedContext
		? "sm:grid-cols-1"
		: moduleAccess.directMail && moduleAccess.clientOperations
		? "sm:grid-cols-3"
		: moduleAccess.directMail || moduleAccess.clientOperations
			? "sm:grid-cols-2"
			: "sm:grid-cols-1";

	return (
		<>
			<ApplicationHeader title="Operations Command Center" actions={actions} />
			<PageContainer>
				<section className="overflow-hidden rounded-2xl border border-slate-900 bg-slate-950 text-white shadow-sm">
					<div className="grid gap-6 p-5 sm:p-6 lg:grid-cols-[1fr_auto] lg:items-end">
						<div>
							<p className="text-xs font-bold uppercase tracking-[0.18em] text-amber-300">Today&apos;s operator brief</p>
							<h1 className="mt-2 text-3xl font-black tracking-tight">Needs Attention</h1>
							<p className="mt-2 max-w-2xl text-sm text-slate-300">
								{moduleAccess.clientOperations && moduleAccess.directMail
									? "Authoritative workflow exceptions, service obligations, and Tasks that need intervention now."
									: moduleAccess.clientOperations
									? managedContext
										? "Authoritative Service Delivery work within this operator assignment."
										: "Authoritative service obligations and Tasks that need intervention now."
										: moduleAccess.directMail
											? "Authoritative workflow exceptions and Tasks that need intervention now."
											: "Authoritative Tasks that need intervention now."}
							</p>
						</div>
						<div className="flex gap-6 lg:text-right">
							<div>
								<p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-400">Attention signals</p>
								<p className="mt-1 text-3xl font-black tracking-tight">{totalAttentionLabel}</p>
							</div>
							<div>
								<p className="text-xs font-bold uppercase tracking-[0.12em] text-amber-300">Immediate</p>
								<p className="mt-1 text-3xl font-black tracking-tight">{immediateAttentionCount}{hasTruncatedQueue ? "+" : ""}</p>
							</div>
						</div>
					</div>
					<div className={`grid border-t border-slate-800 ${queueColumnClass}`}>
						{moduleAccess.directMail ? (
							<article className="border-b border-slate-800 p-4 sm:border-b-0 sm:border-r">
								<p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-400">Workflow Attention</p>
								<p className="mt-1 text-xl font-black tracking-tight">{attentionCountLabel}</p>
							</article>
						) : null}
						{moduleAccess.clientOperations ? (
							<article className="border-b border-slate-800 p-4 sm:border-b-0 sm:border-r">
								<p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-400">Service Operational Attention</p>
								<p className="mt-1 text-xl font-black tracking-tight">{serviceAttentionCountLabel}</p>
							</article>
						) : null}
						{managedContext ? null : (
							<article className="p-4">
								<p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-400">Task Follow-Up</p>
								<p className="mt-1 text-xl font-black tracking-tight">{taskFollowUpCountLabel}</p>
							</article>
						)}
					</div>
				</section>

				{firstUseReadiness
					? <FirstUseReadinessPanel readiness={firstUseReadiness} />
					: null}

				{noVisibleAttention ? (
					<section className="mt-5 rounded-2xl border border-emerald-200 bg-emerald-50 p-5">
						<h2 className="text-xl font-bold text-emerald-950">No current attention required</h2>
						<p className="mt-1 text-sm text-emerald-900">
							No authoritative workflow, Service, or Task attention is visible for your role in the complete Command Center window.
						</p>
					</section>
				) : null}

				{moduleAccess.directMail ? (
				<section className="mt-5 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
					<div className="flex items-center justify-between gap-3">
						<h2 className="text-xl font-bold">Workflow Attention</h2>
						<span className="rounded-full bg-slate-100 px-3 py-1 text-sm font-semibold text-slate-700">
							{attentionCountLabel}
						</span>
					</div>

					{isTruncated ? (
						<p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-sm text-amber-900">
							Showing the first 100 attention items. Additional work may require attention.
						</p>
					) : null}

					{attention.length === 0 ? (
						<p className="mt-4 text-sm text-slate-600">
							No workflow attention items are visible for your role right now.
						</p>
					) : null}

					{criticalOrOverdue.length > 0 ? (
						<AttentionSection
							title="Critical / Overdue"
							rows={criticalOrOverdue}
							namesByCampaignId={namesByCampaignId}
							assignableMembers={assignableMembers}
						/>
					) : null}

					{actionRequired.length > 0 ? (
						<AttentionSection
							title="Action Required"
							rows={actionRequired}
							namesByCampaignId={namesByCampaignId}
							assignableMembers={assignableMembers}
						/>
					) : null}

					{upcoming.length > 0 ? (
						<AttentionSection
							title="Upcoming (next 7 local days)"
							rows={upcoming}
							namesByCampaignId={namesByCampaignId}
							assignableMembers={assignableMembers}
						/>
					) : null}
				</section>
				) : null}

				{moduleAccess.clientOperations ? (
					<ServiceOperationalAttentionSection
						rows={serviceAttention}
						isTruncated={isServiceAttentionTruncated}
					/>
				) : null}

				{clientRequestsVisible
					? <ClientRequestAttentionSection
						rows={clientRequestAttention}
						available={clientRequestAttentionResult.available}
					/>
					: null}

				{salesVisible ? <WonSaleOnboardingAttentionSection
					portfolio={wonSaleOnboardingResult.portfolio}
					available={wonSaleOnboardingResult.available}
					operationalDetails={onboardingOperationalDetails}
				/> : null}

				{salesVisible ? <SalesOpportunityAttentionSection
					snapshot={salesOpportunitySnapshot}
					available={salesOpportunityResult.available}
				/> : null}

				{managedContext ? null : (
					<TaskFollowUpSection
						rows={independentTaskFollowUp}
						assignableMembers={assignableMembers}
						isTruncated={isTaskFollowUpTruncated}
					/>
				)}

				{summary.length > 0 ? (
					<section className="mt-5 rounded-2xl border border-slate-200 bg-slate-50 p-5">
						<h2 className="text-xl font-bold">Progress / Handled Evidence</h2>
						<p className="mt-1 text-sm text-slate-600">Positive workflow evidence, not a guarantee that work has no other attention.</p>
						<div className="mt-4 grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
							{summary.map((item) => (
								<article key={item.summaryCode} className="rounded-xl border border-slate-200 p-4">
									<p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-500">{item.kind}</p>
									<p className="mt-1 text-sm text-slate-700">{item.displayLabel}</p>
									<p className="mt-2 text-2xl font-black tracking-tight">{formatCount(item)}</p>
								</article>
							))}
						</div>
					</section>
				) : null}
			</PageContainer>
		</>
	);
}

function AttentionSection({
	title,
	rows,
	namesByCampaignId,
	assignableMembers,
}: {
	title: string;
	rows: OperationalAttention[];
	namesByCampaignId: Map<string, string>;
	assignableMembers: Array<{
		membershipId: string;
		displayName: string;
		role: "owner" | "administrator" | "sales_manager" | "salesperson" | "designer" | "finance";
	}>;
}) {
	return (
		<section className="mt-5">
			<h3 className="text-lg font-bold">{title}</h3>
			<ul className="mt-3 space-y-3">
				{rows.map((row) => {
					const route = getOperationalAttentionRoute(row);
					const urgencyLabel = formatUrgencyLabel(row);
					const campaignName = row.subject.campaignId
						? namesByCampaignId.get(row.subject.campaignId)
						: null;

					return (
						<li key={row.attentionKey} className="min-w-0 rounded-xl border border-slate-200 p-4">
							<div className="flex min-w-0 flex-col gap-4 sm:flex-row sm:items-start sm:justify-between">
								<div className="min-w-0">
									<div className="flex flex-wrap items-center gap-2">
										<p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-500">{row.kind}</p>
										<span className={`rounded-full px-2 py-0.5 text-xs font-bold ${isOverdue(row) || row.severity === "critical" ? "bg-rose-50 text-rose-700" : "bg-amber-50 text-amber-800"}`}>
											{urgencyLabel}
										</span>
									</div>
									<p className="mt-1 break-words font-bold text-slate-900 [overflow-wrap:anywhere]">{row.display.title}</p>
									{campaignName ? (
										<p className="mt-1 break-words text-sm font-semibold text-slate-700 [overflow-wrap:anywhere]">Campaign: {campaignName}</p>
									) : null}
									<p className="mt-1 break-words text-sm text-slate-600 [overflow-wrap:anywhere]">{row.display.detail}</p>
									{row.display.contextLabel ? (
										<p className="mt-1 break-words text-sm font-semibold text-slate-700 [overflow-wrap:anywhere]">
											Context: {row.display.contextLabel}
										</p>
									) : null}
									<p className="mt-2 text-sm font-semibold text-slate-800">Next action: {formatNextAction(row)}</p>
									{!row.canAct ? (
										<p className="mt-1 text-sm font-semibold text-rose-700">Blocked here: your role cannot perform this action.</p>
									) : null}
								</div>
								{route ? (
									<div className="flex shrink-0 flex-col items-end gap-2">
										<Link
											href={route.href}
											aria-label={`${route.label}: ${row.display.title}`}
											className="rounded-lg border border-slate-300 px-3 py-1.5 text-sm font-semibold text-slate-900 hover:bg-slate-50"
										>
											{route.label}
										</Link>
									</div>
								) : row.canAct ? (
									<p className="max-w-48 shrink-0 text-right text-sm font-semibold text-slate-600">
										Blocked here: no in-app destination is available.
									</p>
								) : null}
							</div>
							{row.activeTaskHandoff ? (
								<p className="mt-3 rounded-lg border border-slate-200 bg-slate-50 p-3 text-sm font-semibold text-slate-800">
									Active Task handoff: {row.activeTaskHandoff.title} ({row.activeTaskHandoff.status.replace("_", " ")})
								</p>
							) : row.urgencyWindow === "upcoming" ? (
								<p className="mt-3 text-xs font-semibold text-slate-600">
									Planning signal; Task handoff becomes available when intervention is current.
								</p>
							) : (
								<CreateTaskFromAttention
									attentionKey={row.attentionKey}
									initialTitle={row.display.title}
									assignableMembers={assignableMembers}
								/>
							)}
						</li>
					);
				})}
			</ul>
		</section>
	);
}
