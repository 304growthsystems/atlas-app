import Link from "next/link";

import { ServiceOperationalAttentionSection } from "@/components/dashboard/service-operational-attention-section";
import { TaskFollowUpSection } from "@/components/dashboard/task-follow-up-section";
import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { CreateTaskFromAttention } from "@/components/tasks/create-task-from-attention";
import { getCurrentContext } from "@/lib/auth";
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

const ATTENTION_LIMIT = 100;
const SERVICE_ATTENTION_LIMIT = 100;
const TASK_FOLLOW_UP_LIMIT = 100;
const AFFECTED_CAMPAIGN_LIMIT = 10;
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

type CampaignNameRow = {
	id: string;
	name: string;
};

type AffectedCampaign = {
	id: string;
	name: string;
	criticalOrOverdueCount: number;
	totalCount: number;
};

function isCampaignNameRow(value: unknown): value is CampaignNameRow {
	if (!value || typeof value !== "object") return false;
	const row = value as Record<string, unknown>;
	return typeof row.id === "string"
		&& UUID_PATTERN.test(row.id)
		&& typeof row.name === "string"
		&& row.name.length >= 1
		&& row.name.length <= 160
		&& row.name.trim() === row.name;
}

function isOverdue(row: OperationalAttention): boolean {
	return row.deadline.daysUntilDue !== null && row.deadline.daysUntilDue < 0;
}

function formatDueLabel(row: OperationalAttention): string | null {
	if (isOverdue(row)) return "Overdue";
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
		if (!isCampaignNameRow(candidate) || names.has(candidate.id)) {
			throw new ApplicationQueryError("dashboard campaign names");
		}
		names.set(candidate.id, candidate.name);
	}

	return names;
}

function groupAffectedCampaigns(
	attention: OperationalAttention[],
	namesById: Map<string, string>,
) {
	const grouped = new Map<string, AffectedCampaign>();

	for (const row of attention) {
		const campaignId = row.subject.campaignId;
		if (!campaignId || !UUID_PATTERN.test(campaignId)) continue;

		const campaignName = namesById.get(campaignId);
		if (!campaignName) continue;

		const item = grouped.get(campaignId) ?? {
			id: campaignId,
			name: campaignName,
			criticalOrOverdueCount: 0,
			totalCount: 0,
		};
		item.totalCount += 1;
		if (row.severity === "critical" || isOverdue(row)) {
			item.criticalOrOverdueCount += 1;
		}
		grouped.set(campaignId, item);
	}

	const sorted = [...grouped.values()].sort((left, right) => {
		if (right.criticalOrOverdueCount !== left.criticalOrOverdueCount) {
			return right.criticalOrOverdueCount - left.criticalOrOverdueCount;
		}
		if (right.totalCount !== left.totalCount) {
			return right.totalCount - left.totalCount;
		}
		const byName = left.name.localeCompare(right.name);
		if (byName !== 0) return byName;
		return left.id.localeCompare(right.id);
	});

	return {
		visible: sorted.slice(0, AFFECTED_CAMPAIGN_LIMIT),
		hiddenCount: Math.max(0, sorted.length - AFFECTED_CAMPAIGN_LIMIT),
	};
}

function partitionAttention(rows: OperationalAttention[]) {
	const criticalOrOverdue: OperationalAttention[] = [];
	const actionRequired: OperationalAttention[] = [];

	for (const row of rows) {
		const overdue = isOverdue(row);
		if (row.severity === "critical" || overdue) {
			criticalOrOverdue.push(row);
			continue;
		}
		if (row.severity === "action_required") {
			actionRequired.push(row);
		}
	}

	return { criticalOrOverdue, actionRequired };
}

export default async function Dashboard() {
	const { supabase, organizationId, membership } = await getCurrentContext();

	const [
		attention,
		serviceAttention,
		summary,
		taskFollowUp,
		assignableMembers,
	] = await Promise.all([
		loadOperationalAttention(ATTENTION_LIMIT),
		loadServiceOperationalAttention(SERVICE_ATTENTION_LIMIT),
		loadOperationalSummary(),
		loadTaskOperationalFollowUp(TASK_FOLLOW_UP_LIMIT),
		loadTaskAssignableMembersForCreation(),
	]);

	const namesByCampaignId = await loadCampaignNamesByAttention(
		supabase,
		organizationId,
		attention,
	);

	const actions = canManageFirstSlice(membership.role)
		? [
			{ label: "Add advertiser", variant: "secondary" as const, href: "/advertisers/new" },
			{ label: "New campaign", variant: "primary" as const, href: "/campaigns/new" },
		]
		: [];

	const { criticalOrOverdue, actionRequired } = partitionAttention(attention);
	const campaignsAffected = groupAffectedCampaigns(attention, namesByCampaignId);
	const isSalesperson = membership.role === "salesperson";
	const isTruncated = attention.length === ATTENTION_LIMIT;
	const isServiceAttentionTruncated =
		serviceAttention.length === SERVICE_ATTENTION_LIMIT;
	const isTaskFollowUpTruncated = taskFollowUp.length === TASK_FOLLOW_UP_LIMIT;
	const attentionCountLabel = isTruncated ? "100+" : String(attention.length);
	const serviceAttentionCountLabel = isServiceAttentionTruncated
		? "100+"
		: String(serviceAttention.length);
	const taskFollowUpCountLabel = isTaskFollowUpTruncated ? "100+" : String(taskFollowUp.length);

	return (
		<>
			<ApplicationHeader title="Operations Command Center" actions={actions} />
			<PageContainer>
				<section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
					<h1 className="text-2xl font-black tracking-tight">Operations Command Center</h1>
					<p className="mt-2 text-sm text-slate-600">
						What needs attention across your current work.
					</p>
					<div className="mt-4 grid gap-3 sm:grid-cols-3">
						<article className="rounded-xl border border-slate-200 bg-slate-50 p-4">
							<p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-500">Workflow Attention</p>
							<p className="mt-2 text-2xl font-black tracking-tight">{attentionCountLabel}</p>
						</article>
						<article className="rounded-xl border border-slate-200 bg-slate-50 p-4">
							<p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-500">Service Operational Attention</p>
							<p className="mt-2 text-2xl font-black tracking-tight">{serviceAttentionCountLabel}</p>
						</article>
						<article className="rounded-xl border border-slate-200 bg-slate-50 p-4">
							<p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-500">Task Follow-Up</p>
							<p className="mt-2 text-2xl font-black tracking-tight">{taskFollowUpCountLabel}</p>
						</article>
					</div>
				</section>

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
							No current items require your attention based on Atlas&apos;s authoritative workflow state.
						</p>
					) : null}

					{criticalOrOverdue.length > 0 ? (
						<AttentionSection
							title="Critical / Overdue"
							rows={criticalOrOverdue}
							assignableMembers={assignableMembers}
						/>
					) : null}

					{actionRequired.length > 0 ? (
						<AttentionSection
							title="Action Required"
							rows={actionRequired}
							assignableMembers={assignableMembers}
						/>
					) : null}
				</section>

				<ServiceOperationalAttentionSection
					rows={serviceAttention}
					isTruncated={isServiceAttentionTruncated}
				/>

				<TaskFollowUpSection
					rows={taskFollowUp}
					assignableMembers={assignableMembers}
					isTruncated={isTaskFollowUpTruncated}
				/>

				{!isSalesperson && campaignsAffected.visible.length > 0 ? (
					<section className="mt-5 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
						<h2 className="text-xl font-bold">Campaigns Affected</h2>
						<ul className="mt-4 divide-y divide-slate-100">
							{campaignsAffected.visible.map((campaign) => (
								<li key={campaign.id} className="flex items-center justify-between gap-3 py-3">
									<p className="font-semibold text-slate-900">{campaign.name}</p>
									<p className="text-sm text-slate-600">
										{campaign.criticalOrOverdueCount} critical/overdue · {campaign.totalCount} total
									</p>
								</li>
							))}
						</ul>
						{campaignsAffected.hiddenCount > 0 ? (
							<p className="mt-3 text-sm text-slate-600">
								{campaignsAffected.hiddenCount} additional Campaigns are also affected.
							</p>
						) : null}
					</section>
				) : null}

				{summary.length > 0 ? (
					<section className="mt-5 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
						<h2 className="text-xl font-bold">Operational Summary</h2>
						<p className="mt-1 text-sm text-slate-600">Current healthy evidence and handled workflow state.</p>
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
	assignableMembers,
}: {
	title: string;
	rows: OperationalAttention[];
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
					const dueLabel = formatDueLabel(row);

					return (
						<li key={row.attentionKey} className="rounded-xl border border-slate-200 p-4">
							<div className="flex items-start justify-between gap-4">
								<div>
									<p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-500">
										{row.kind}
									</p>
									<p className="mt-1 font-bold text-slate-900">{row.display.title}</p>
									<p className="mt-1 text-sm text-slate-600">{row.display.detail}</p>
									{dueLabel ? (
										<p className="mt-2 text-xs font-semibold text-slate-700">{dueLabel}</p>
									) : null}
								</div>
								{route ? (
									<div className="flex shrink-0 flex-col items-end gap-2">
										<Link
											href={route.href}
											className="rounded-lg border border-slate-300 px-3 py-1.5 text-sm font-semibold text-slate-900 hover:bg-slate-50"
										>
											{route.label}
										</Link>
									</div>
								) : null}
							</div>
							<CreateTaskFromAttention
								attentionKey={row.attentionKey}
								initialTitle={row.display.title}
								assignableMembers={assignableMembers}
							/>
						</li>
					);
				})}
			</ul>
		</section>
	);
}
