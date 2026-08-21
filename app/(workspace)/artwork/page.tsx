import type { Metadata } from "next";
import Link from "next/link";
import { ApplicationHeader } from "@/components/application-shell/application-header";
import { requireDirectMailAccess } from "@/components/application-shell/direct-mail-boundary";
import { PageContainer } from "@/components/application-shell/page-container";
import { ArtworkAssetIntakeRecovery } from "@/components/artwork/artwork-asset-intake-recovery";
import { ArtworkAssetAccessControls } from "@/components/artwork/artwork-asset-access-controls";
import { ArtworkAssetUploadForm } from "@/components/artwork/artwork-asset-upload-form";
import { ArtworkIntakeConsumptionForm } from "@/components/artwork/artwork-intake-consumption-form";
import { ArtworkPrintReadyForm } from "@/components/artwork/artwork-print-ready-form";
import { ArtworkReviewForm } from "@/components/artwork/artwork-review-form";
import { RequestArtworkForm } from "@/components/artwork/request-artwork-form";
import { ModuleEmptyState } from "@/components/modules/module-empty-state";
import { getCurrentContext } from "@/lib/auth";
import {
  getArtworkAssetIntakeRecovery,
  getArtworkWorkspace,
} from "@/lib/query";
import type { ArtworkAssetIntakeRecoveryViewModel } from "@/lib/view-models/artwork-intake-recovery";
import type { ArtworkPlacementViewModel, ArtworkStatusGroupViewModel, ArtworkVersionViewModel } from "@/lib/view-models/artwork";
import { isCanonicalUuid } from "@/lib/validation";

export const metadata: Metadata = { title: "Artwork" };

export default async function ArtworkPage({
  searchParams = Promise.resolve({}),
}: {
  searchParams?: Promise<{ focus?: string | string[] }>;
} = {}) {
  await requireDirectMailAccess();
  const query = await searchParams;
  const { supabase, organizationId, membership } = await getCurrentContext();
  const workspace = await getArtworkWorkspace({ supabase, organizationId, membership });
  const requestedFocus = typeof query.focus === "string"
    && /^ccn1_[0-9a-f]{64}$/.test(query.focus) ? query.focus : null;
  let resolvedPlacement: string | null = null;
  if (requestedFocus) {
    const result = await (supabase as unknown as {
      rpc: (name: string, input: Record<string, unknown>) => Promise<{
        data: unknown;
        error: unknown;
      }>;
    }).rpc("resolve_command_center_artwork_navigation", {
      p_org_id: organizationId,
      p_navigation_key: requestedFocus,
    });
    if (!result.error && Array.isArray(result.data) && result.data.length === 1) {
      const row = result.data[0] as Record<string, unknown>;
      if (Object.keys(row).length === 1 && isCanonicalUuid(row.placement_id)) {
        resolvedPlacement = row.placement_id;
      }
    }
  }
  const focusedPlacement = resolvedPlacement
    && workspace.placements.some((placement) => placement.id === resolvedPlacement)
    ? resolvedPlacement
    : null;
  const intakeRecoveryByPlacement = await getArtworkAssetIntakeRecovery(
    supabase,
    organizationId,
    workspace.placements.map((placement) => placement.id),
  );

  return <><ApplicationHeader title="Artwork" /><PageContainer>{workspace.placements.length ? <div className="space-y-6">
    <section className="grid gap-3 sm:grid-cols-2 xl:grid-cols-6" aria-label="Artwork status summary">
      {workspace.groups.filter((group) => group.status !== "needs_attention").map((group) => <div key={group.status} className="rounded-2xl border border-slate-200 bg-white p-4 shadow-sm"><p className="text-xs font-bold uppercase tracking-[0.16em] text-slate-500">{group.label}</p><p className="mt-2 text-3xl font-black">{group.placements.length}</p></div>)}
    </section>
    {requestedFocus && !focusedPlacement ? (
      <p className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm font-semibold text-amber-900">
        The focused Artwork item is no longer available in this workspace.
      </p>
    ) : null}
    {workspace.groups.filter((group) => group.placements.length > 0).map((group) => <ArtworkGroup key={group.status} group={group} intakeRecoveryByPlacement={intakeRecoveryByPlacement} focusedPlacementId={focusedPlacement} />)}
  </div> : <ModuleEmptyState moduleName="Artwork packages" description="Coordinate logos, offers, contact details, proofs, revisions, and final approval before production." emptyMessage="No placements are ready for artwork tracking in this organization yet." />}</PageContainer></>;
}

function ArtworkGroup({
  group,
  intakeRecoveryByPlacement,
  focusedPlacementId,
}: {
  group: ArtworkStatusGroupViewModel;
  intakeRecoveryByPlacement: Map<string, ArtworkAssetIntakeRecoveryViewModel[]>;
  focusedPlacementId: string | null;
}) {
  const headingId = `artwork-${group.status}`;
  return <section aria-labelledby={headingId} className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
    <div className="flex flex-col gap-1 sm:flex-row sm:items-end sm:justify-between"><div><h2 id={headingId} className="text-xl font-bold">{group.label}</h2><p className="text-sm text-slate-500">{group.placements.length} placement{group.placements.length === 1 ? "" : "s"}</p></div></div>
    <div className="mt-4 grid gap-4">{group.placements.map((placement) => <ArtworkPlacementCard key={placement.id} placement={placement} intakeRecovery={intakeRecoveryByPlacement.get(placement.id) ?? []} focused={placement.id === focusedPlacementId} />)}</div>
  </section>;
}

function ArtworkPlacementCard({
  placement,
  intakeRecovery,
  focused,
}: {
  placement: ArtworkPlacementViewModel;
  intakeRecovery: ArtworkAssetIntakeRecoveryViewModel[];
  focused: boolean;
}) {
  const canRequestArtwork = canRenderRequestArtworkForm(placement);
  const canUploadArtworkAsset = canRenderArtworkAssetUploadForm(placement);
  const canReviewArtwork = canRenderArtworkReviewForm(placement);
  const canMarkArtworkPrintReady = canRenderArtworkPrintReadyForm(placement);
  const currentVersion = placement.package?.currentVersion ?? null;
  const uploadedIntakes = intakeRecovery.filter(
    (row) => row.status === "uploaded",
  );
  const canConsumeArtworkIntakes =
    canRenderArtworkIntakeConsumptionForm(placement, intakeRecovery);
  const workingConsumptionAction = canConsumeArtworkIntakes
    ? placement.artworkStatus === "requested"
      ? "Record received version"
      : "Submit revised version"
    : null;
  const disabledActions = placement.actions.filter(
    (action) =>
      action.label !== "Request artwork"
      && action.label !== workingConsumptionAction
      && (!canReviewArtwork
        || (action.label !== "Request revision" && action.label !== "Approve artwork"))
      && action.label !== "Mark print ready",
  );
  const intakeRowsOutsideConsumption = canConsumeArtworkIntakes
    ? intakeRecovery.filter((row) => row.status !== "uploaded")
    : intakeRecovery;

  return <article className={`rounded-xl border p-4 ${focused ? "border-amber-400 bg-amber-50/40 ring-2 ring-amber-200" : "border-slate-200"}`}>
    {focused ? <p className="mb-3 text-xs font-bold uppercase tracking-[0.14em] text-amber-800">Opened from Command Center</p> : null}
    <div className="flex flex-col gap-4 lg:flex-row lg:items-start lg:justify-between">
      <div className="min-w-0">
        <div className="flex flex-wrap items-center gap-2">
          <span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs font-bold text-slate-700" aria-label={`Artwork status: ${placement.artworkStatusLabel}`}>{placement.artworkStatusLabel}</span>
          {placement.isOverdue && <span className="rounded-full bg-red-100 px-2.5 py-1 text-xs font-bold text-red-800">Overdue</span>}
          {placement.isCanceled && <span className="rounded-full bg-slate-200 px-2.5 py-1 text-xs font-bold text-slate-700">Canceled</span>}
        </div>
        <h3 className="mt-3 text-lg font-bold"><Link href={`/campaigns/${placement.campaignId}`} className="text-slate-950 underline decoration-slate-300 underline-offset-4 hover:text-red-700">{placement.campaignName}</Link></h3>
        <p className="text-sm text-slate-500">{placement.campaignDetail}</p>
        <p className="mt-2 text-sm"><span className="font-semibold">Advertiser:</span> {placement.advertiserName} <span className="text-slate-500">({placement.advertiserDetail})</span></p>
      </div>
      <div className="grid gap-2 text-sm sm:grid-cols-2 lg:min-w-96">
        <SummaryItem label="Due" value={placement.dueAtLabel} />
        <SummaryItem label="Required assets" value={placement.requiredAssetCount === null ? "No request" : String(placement.requiredAssetCount)} />
        <SummaryItem label="Current version" value={placement.currentVersionNumber === null ? "None" : `Version ${placement.currentVersionNumber}`} />
        <SummaryItem label="Latest submission" value={placement.mostRecentSubmissionLabel} />
        <SummaryItem label="Assignment" value={placement.assignee} />
        <SummaryItem label="Slot" value={placement.slotLabel} />
      </div>
    </div>
    {placement.warnings.length > 0 && <ul className="mt-4 grid gap-2" aria-label="Operational warnings">{placement.warnings.map((warning) => <li key={warning} className="rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-sm text-amber-900">{warning}</li>)}</ul>}
    <div className="mt-4 flex flex-wrap items-center gap-3">
      {canRequestArtwork && <RequestArtworkForm placementId={placement.id} campaignName={placement.campaignName} advertiserName={placement.advertiserName} artworkStatus={placement.artworkStatusLabel} />}
      {canUploadArtworkAsset && placement.package && <ArtworkAssetUploadForm placementId={placement.id} campaignName={placement.campaignName} advertiserName={placement.advertiserName} artworkStatus={placement.artworkStatusLabel} requirementSummary={placement.package.requirementSummary} requiredAssetCount={placement.package.requiredAssetCount} />}
      {canReviewArtwork && currentVersion && <ArtworkReviewForm key={`${placement.id}:review:${currentVersion.id}`} placementId={placement.id} expectedVersionId={currentVersion.id} canRequestRevision={placement.canRequestCurrentArtworkRevision} canApprove={placement.canApproveCurrentArtwork} currentVersionLabel={`Version ${currentVersion.versionNumber}`} />}
      {canMarkArtworkPrintReady && currentVersion && <ArtworkPrintReadyForm key={`${placement.id}:print:${currentVersion.id}`} placementId={placement.id} expectedVersionId={currentVersion.id} canReleaseForPrint={placement.canReleaseCurrentArtworkForPrint} currentVersionLabel={`Version ${currentVersion.versionNumber}`} />}
      {disabledActions.length ? disabledActions.map((action) => <button key={action.label} type="button" disabled className="rounded-lg border border-slate-300 bg-slate-100 px-3 py-2 text-sm font-bold text-slate-600">Action available: {action.label}</button>) : !canRequestArtwork && !canConsumeArtworkIntakes && !canReviewArtwork && !canMarkArtworkPrintReady && <span className="rounded-lg bg-slate-50 px-3 py-2 text-sm font-semibold text-slate-500">No artwork action available</span>}
      <span className="text-xs text-slate-500">{canConsumeArtworkIntakes ? "Trusted intake version workflow available" : canUploadArtworkAsset ? "Version workflow remains read-only" : "Read-only workspace"}</span>
    </div>
    {!placement.isCanceled && placement.warnings.length === 0 && placement.artworkStatus === "revision_required" && <p className="mt-3 text-sm font-semibold text-slate-700">Revised artwork is required before review can continue.</p>}
    {!placement.isCanceled && placement.warnings.length === 0 && placement.artworkStatus === "print_ready" && <p className="mt-3 text-sm font-semibold text-slate-700">Artwork is print ready.</p>}
    {canConsumeArtworkIntakes && placement.package && (
      <ArtworkIntakeConsumptionForm
        key={`${placement.id}:${placement.artworkStatus}:${uploadedIntakes.map((row) => row.intakeId).join(",")}`}
        placementId={placement.id}
        campaignName={placement.campaignName}
        advertiserName={placement.advertiserName}
        currentArtworkStatus={placement.artworkStatus as "requested" | "revision_required"}
        requiredAssetCount={placement.package.requiredAssetCount}
        uploadedIntakes={uploadedIntakes.map((row) => ({
          intakeId: row.intakeId,
          originalFilename: row.originalFilename,
          assetRoleLabel: row.assetRoleLabel,
          mimeType: row.expectedMimeType,
          byteSizeLabel: row.expectedByteSizeLabel,
          uploadedAtLabel: row.uploadedAtLabel ?? "Not available",
        }))}
      />
    )}
    {intakeRowsOutsideConsumption.length > 0 && (
      <ArtworkAssetIntakeSection rows={intakeRowsOutsideConsumption} />
    )}
    <details className="mt-4 rounded-xl bg-slate-50 p-4">
      <summary className="cursor-pointer text-sm font-bold text-slate-900">Inspect package and version history</summary>
      <div className="mt-4 space-y-4">
        {placement.package ? <><section aria-label="Package information" className="grid gap-3 md:grid-cols-2"><SummaryItem label="Requirement summary" value={placement.package.requirementSummary} /><SummaryItem label="Required asset count" value={String(placement.package.requiredAssetCount)} /><SummaryItem label="Requested" value={placement.package.requestedAtLabel} /><SummaryItem label="Due" value={placement.package.dueAtLabel} /><SummaryItem label="Requested by" value={placement.package.requestedBy} /><SummaryItem label="Current status" value={placement.artworkStatusLabel} /></section><CurrentVersion placement={placement} /><VersionHistory versions={placement.package.versions} placementId={placement.id} canAccessAssets={placement.canAccessArtworkAssets} /></> : <p className="text-sm text-slate-500">No artwork package is available for this placement.</p>}
      </div>
    </details>
  </article>;
}

function ArtworkAssetIntakeSection({
  rows,
}: {
  rows: ArtworkAssetIntakeRecoveryViewModel[];
}) {
  const uploadedRows = rows.filter((row) => row.status === "uploaded");
  const reservedRows = rows.filter(
    (row) => row.status === "reserved" && row.reservationState !== null,
  );

  return (
    <section
      aria-label="Artwork asset intake"
      className="mt-4 rounded-xl border border-slate-200 bg-slate-50 p-4"
    >
      <h4 className="font-bold text-slate-950">Artwork asset intake</h4>
      {uploadedRows.length > 0 && (
        <div className="mt-3">
          <h5 className="text-sm font-bold text-slate-800">Uploaded assets</h5>
          <div className="mt-2 grid gap-2">
            {uploadedRows.map((row) => (
              <article
                key={row.intakeId}
                className="rounded-lg border border-slate-200 bg-white p-3"
              >
                <p className="font-bold text-slate-950">
                  {row.originalFilename}
                </p>
                <dl className="mt-2 grid gap-2 text-sm sm:grid-cols-2">
                  <SummaryItem label="Asset role" value={row.assetRoleLabel} />
                  <SummaryItem label="MIME type" value={row.expectedMimeType} />
                  <SummaryItem
                    label="File size"
                    value={row.expectedByteSizeLabel}
                  />
                  <SummaryItem
                    label="Uploaded"
                    value={row.uploadedAtLabel ?? "Not available"}
                  />
                </dl>
                <p className="mt-3 text-sm font-semibold text-slate-800">
                  Uploaded — awaiting version
                </p>
              </article>
            ))}
          </div>
        </div>
      )}
      {reservedRows.length > 0 && (
        <div className="mt-3">
          <h5 className="text-sm font-bold text-slate-800">
            Upload reservations
          </h5>
          <div className="mt-2 grid gap-2">
            {reservedRows.map((row) => (
              <ArtworkAssetIntakeRecovery
                key={row.intakeId}
                intakeId={row.intakeId}
                originalFilename={row.originalFilename}
                assetRoleLabel={row.assetRoleLabel}
                expectedMimeType={row.expectedMimeType}
                expectedByteSizeLabel={row.expectedByteSizeLabel}
                createdAtLabel={row.createdAtLabel}
                expiresAtLabel={row.expiresAtLabel}
                reservationState={row.reservationState!}
                canRetryFinalize={row.canRetryFinalize}
                canAbandon={row.canAbandon}
              />
            ))}
          </div>
        </div>
      )}
    </section>
  );
}

function CurrentVersion({ placement }: { placement: ArtworkPlacementViewModel }) {
  const version = placement.package?.currentVersion ?? null;

  return <section aria-label="Current version" className="rounded-xl border border-slate-200 bg-white p-4"><h4 className="font-bold">Current version</h4>{version ? <><div className="mt-3 grid gap-3 md:grid-cols-2"><SummaryItem label="Version" value={`Version ${version.versionNumber}`} /><SummaryItem label="Submission source" value={version.submissionSource} /><SummaryItem label="Submitted" value={version.submittedAtLabel} /><SummaryItem label="Submitted by" value={version.submitter} /><SummaryItem label="Notes" value={version.notes ?? "No notes"} /><SummaryItem label="Asset count" value={String(version.assets.length)} /></div><AssetSummary version={version} placementId={placement.id} canAccessAssets={placement.canAccessArtworkAssets} /></> : <p className="mt-2 text-sm text-slate-500">No current version is available.</p>}</section>;
}

function VersionHistory({ versions, placementId, canAccessAssets }: { versions: ArtworkVersionViewModel[]; placementId: string; canAccessAssets: boolean }) {
  return <section aria-label="Immutable version history" className="rounded-xl border border-slate-200 bg-white p-4"><h4 className="font-bold">Immutable version history</h4>{versions.length ? <div className="mt-3 grid gap-3">{versions.map((version) => <article key={version.id} className="rounded-lg bg-slate-50 p-3"><div className="flex flex-wrap items-center gap-2"><h5 className="font-bold">Version {version.versionNumber}</h5><span className="rounded-full bg-white px-2 py-1 text-xs font-bold text-slate-600">{version.isCurrent ? "Current" : "Historical"}</span></div><div className="mt-3 grid gap-3 md:grid-cols-2"><SummaryItem label="Submission source" value={version.submissionSource} /><SummaryItem label="Submitted" value={version.submittedAtLabel} /><SummaryItem label="Submitter" value={version.submitter} /><SummaryItem label="Notes" value={version.notes ?? "No notes"} /></div><AssetSummary version={version} placementId={placementId} canAccessAssets={canAccessAssets && !version.isCurrent} /></article>)}</div> : <p className="mt-2 text-sm text-slate-500">No immutable versions are visible for this package.</p>}</section>;
}

function AssetSummary({ version, placementId, canAccessAssets }: { version: ArtworkVersionViewModel; placementId: string; canAccessAssets: boolean }) {
  return <div className="mt-3"><p className="text-xs font-bold uppercase tracking-[0.16em] text-slate-500">Asset references</p>{version.assets.length ? <ul className="mt-2 grid gap-2">{version.assets.map((asset, index) => <li key={`${version.id}-${asset.id ?? index}`} className="rounded border border-slate-200 bg-white p-3 text-sm"><p><span className="font-semibold">{asset.assetRole}</span> · {asset.originalFilename}</p><p className="text-slate-500">{asset.mimeType} · {asset.byteSizeLabel}</p>{asset.metadata.length > 0 && <dl className="mt-2 grid gap-1 sm:grid-cols-2">{asset.metadata.map(([label, value]) => <div key={label}><dt className="text-xs text-slate-500">{label}</dt><dd className="font-semibold">{value}</dd></div>)}</dl>}{canAccessAssets && asset.accessEligible && asset.id && <ArtworkAssetAccessControls placementId={placementId} artworkAssetId={asset.id} filename={asset.originalFilename} mimeType={asset.mimeType} />}</li>)}</ul> : <p className="mt-2 text-sm text-slate-500">No visible asset references.</p>}</div>;
}

function SummaryItem({ label, value }: { label: string; value: string }) {
  return <div><p className="text-xs font-medium text-slate-500">{label}</p><p className="mt-1 font-semibold text-slate-900">{value}</p></div>;
}

export function canRenderRequestArtworkForm(placement: ArtworkPlacementViewModel): boolean {
  return placement.artworkStatus === "not_requested" && !placement.isCanceled && placement.package === null && placement.warnings.length === 0 && placement.actions.some((action) => action.available && action.label === "Request artwork");
}

export function canRenderArtworkAssetUploadForm(
  placement: ArtworkPlacementViewModel,
): boolean {
  if (
    placement.isCanceled
    || placement.package === null
    || placement.warnings.length > 0
  ) {
    return false;
  }

  const expectedAction =
    placement.artworkStatus === "requested"
      ? "Record received version"
      : placement.artworkStatus === "revision_required"
        ? "Submit revised version"
        : null;

  return expectedAction !== null
    && placement.actions.some(
      (action) => action.available && action.label === expectedAction,
    );
}

export function canRenderArtworkIntakeConsumptionForm(
  placement: ArtworkPlacementViewModel,
  intakeRecovery: ArtworkAssetIntakeRecoveryViewModel[],
): boolean {
  return canRenderArtworkAssetUploadForm(placement)
    && intakeRecovery.some((row) => row.status === "uploaded");
}

export function canRenderArtworkReviewForm(
  placement: ArtworkPlacementViewModel,
): boolean {
  return placement.artworkStatus === "received"
    && !placement.isCanceled
    && placement.warnings.length === 0
    && placement.package !== null
    && placement.package.currentVersion !== null
    && placement.package.currentVersion.isCurrent
    && (
      placement.canRequestCurrentArtworkRevision
      || placement.canApproveCurrentArtwork
    );
}

export function canRenderArtworkPrintReadyForm(
  placement: ArtworkPlacementViewModel,
): boolean {
  return placement.artworkStatus === "approved"
    && !placement.isCanceled
    && placement.warnings.length === 0
    && placement.package !== null
    && placement.package.currentVersion !== null
    && placement.package.currentVersion.isCurrent
    && placement.canReleaseCurrentArtworkForPrint;
}
