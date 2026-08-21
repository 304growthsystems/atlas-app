import { ApplicationHeader } from "@/components/application-shell/application-header";
import { requireDirectMailAccess } from "@/components/application-shell/direct-mail-boundary";
import { PageContainer } from "@/components/application-shell/page-container";
import { CreateProductionPackageForm } from "@/components/campaigns/create-production-package-form";
import { ConfirmSaleForm } from "@/components/campaigns/confirm-sale-form";
import { CampaignCancellationControl, CancellationControl, StatusControl } from "@/components/campaigns/management-controls";
import { ReleaseCampaignToReadyForPrintForm } from "@/components/campaigns/release-campaign-to-ready-for-print-form";
import { ReserveForm } from "@/components/campaigns/reserve-form";
import { SubmitCampaignToPrinterForm } from "@/components/campaigns/submit-campaign-to-printer-form";
import { RecordCampaignFulfillmentForm } from "@/components/campaigns/record-campaign-fulfillment-form";
import { CompleteCampaignCloseoutForm } from "@/components/campaigns/complete-campaign-closeout-form";
import {
  CampaignProductionCloseoutQueryError,
  CampaignProductionPackageQueryError,
  loadCampaignProductionCloseout,
  loadCampaignProductionPackage,
  loadCampaignProductionReadiness,
} from "@/lib/query";
import { canCancelCampaign, canConfirmReservedPlacement, canManageFirstSlice, canReserveCampaignSlot, permittedCampaignTransitions } from "@/lib/security";
import { formatCurrency } from "@/lib/money";
import type { CampaignProductionPackageViewModel } from "@/lib/view-models/campaign-production-package";
import type { CampaignProductionCloseoutViewModel } from "@/lib/view-models/campaign-production-closeout";
import { loadCampaignDetailPageData, type CampaignPlacementRecord } from "./data";

const PRODUCTION_PACKAGE_ROLES = new Set(["owner", "administrator", "designer"]);
const PRODUCTION_READINESS_ROLES = new Set([
  "owner", "administrator", "finance", "sales_manager", "designer",
]);
const PACKAGE_LOADABLE_STATUSES = new Set([
  "ready_for_print",
  "sent_to_printer",
  "mailed_or_published",
  "completed",
]);
const PRE_READY_FOR_PRINT_STATUSES = new Set([
  "draft",
  "selling",
  "artwork_collection",
  "proofing",
]);
const CLOSEOUT_ROLES = new Set(["owner", "administrator", "designer", "finance"]);

function formatStatus(status: string): string {
  return status.replaceAll("_", " ");
}

function formatByteString(totalBytes: string): string {
  return `${totalBytes.replace(/\B(?=(\d{3})+(?!\d))/gu, ",")} bytes`;
}

export default async function CampaignDetail({
  params,
  searchParams,
}: {
  params: Promise<{ campaignId: string }>;
  searchParams?: Promise<{ renewal?: string | string[] }>;
}) {
  await requireDirectMailAccess();
  const { campaignId } = await params;
  const query = searchParams ? await searchParams : {};
  const focusedOpportunityKey = typeof query.renewal === "string"
    && /^cc1_[0-9a-f]{64}$/u.test(query.renewal)
    ? query.renewal
    : null;
  const {
    campaign, slots, advertisers, placements, reservationOpportunities,
    membershipRole,
  } =
    await loadCampaignDetailPageData(campaignId);
  const readiness = PRODUCTION_READINESS_ROLES.has(membershipRole)
    ? await loadCampaignProductionReadiness(campaignId)
    : null;

  const canManage = canManageFirstSlice(membershipRole);
  const canReserve = canReserveCampaignSlot(membershipRole);
  const canConfirmSale = canConfirmReservedPlacement(membershipRole);
  const canManageProductionPackage = PRODUCTION_PACKAGE_ROLES.has(membershipRole);
  const canSubmitCampaignToPrinter = canManageProductionPackage;
  const canReleaseCampaignToProduction = canManageProductionPackage;
  const canManageCloseout = ["owner", "administrator"].includes(membershipRole);

  const shouldLoadProductionPackage =
    canManageProductionPackage && PACKAGE_LOADABLE_STATUSES.has(campaign.status);

  let productionPackage: CampaignProductionPackageViewModel | null = null;
  let productionPackageLoadFailed = false;
  if (shouldLoadProductionPackage) {
    try {
      productionPackage = await loadCampaignProductionPackage(campaignId);
    } catch (error) {
      if (!(error instanceof CampaignProductionPackageQueryError)) {
        throw error;
      }
      productionPackageLoadFailed = true;
    }
  }

  let productionCloseout: CampaignProductionCloseoutViewModel | null = null;
  let productionCloseoutLoadFailed = false;
  if (CLOSEOUT_ROLES.has(membershipRole)
    && ["sent_to_printer", "mailed_or_published", "completed"].includes(campaign.status)) {
    try {
      productionCloseout = await loadCampaignProductionCloseout(campaignId);
    } catch (error) {
      if (!(error instanceof CampaignProductionCloseoutQueryError)) throw error;
      productionCloseoutLoadFailed = true;
    }
  }

  const bySlot = new Map(placements.map((placement) => [placement.campaign_slot_id, placement]));
  const available = slots.filter((slot) => slot.status === "available").length;
  const reserved = slots.filter((slot) => slot.status === "reserved").length;
  const confirmed = slots.filter((slot) => slot.status === "sold").length;
  const canSeePlacementPrices = membershipRole !== "designer";
  const reservedRevenue = placements.reduce(
    (total, placement) => total + (placement.sale_price_cents ?? 0),
    0,
  );
  const hasCampaignFinancials = campaign.standard_slot_price_cents !== null
    && campaign.estimated_printing_cost_cents !== null
    && campaign.estimated_postage_cost_cents !== null;
  const grossRevenue = hasCampaignFinancials
    ? campaign.standard_slot_price_cents! * campaign.configured_slot_count
    : null;
  const remaining = hasCampaignFinancials
    ? campaign.standard_slot_price_cents! * available
    : null;
  const margin = hasCampaignFinancials
    ? grossRevenue! - campaign.estimated_printing_cost_cents! - campaign.estimated_postage_cost_cents!
    : null;

  const metrics: Array<readonly [string, string]> = [
    ["Status", formatStatus(campaign.status)],
    ["Product type", campaign.product_type],
    ["Publication", campaign.publication_date],
    ["Mailing quantity", String(campaign.mailing_quantity)],
    ["Slots", String(campaign.configured_slot_count)],
    ["Available", String(available)],
    ["Reserved", String(reserved)],
    ["Confirmed", String(confirmed)],
    ["Category exclusivity", campaign.category_exclusivity_enabled ? "Enabled" : "Disabled"],
  ];
  if (hasCampaignFinancials) {
    metrics.push(
      ["Standard slot price", formatCurrency(campaign.standard_slot_price_cents!, campaign.currency)],
      ["Printing cost", formatCurrency(campaign.estimated_printing_cost_cents!, campaign.currency)],
      ["Postage cost", formatCurrency(campaign.estimated_postage_cost_cents!, campaign.currency)],
      ["Estimated gross revenue", formatCurrency(grossRevenue!, campaign.currency)],
      ["Reserved revenue", formatCurrency(reservedRevenue, campaign.currency)],
      ["Remaining inventory value", formatCurrency(remaining!, campaign.currency)],
      ["Gross margin estimate", formatCurrency(margin!, campaign.currency)],
    );
  }

  const productionStateConsistent = readiness !== null
    && readiness.campaignStatus === campaign.status
    && (!productionPackage || productionPackage.campaignStatus === campaign.status);
  const canShowReleaseForm = productionStateConsistent
    && campaign.status === "proofing"
    && readiness.overallReady
    && readiness.blocker.code === null
    && !readiness.released.present
    && canReleaseCampaignToProduction;

  function indicator(ready: boolean, readyLabel = "Ready", notReadyLabel = "Not ready") {
    return (
      <span className={`rounded-full px-2 py-1 text-xs font-bold ${ready ? "bg-emerald-100 text-emerald-800" : "bg-amber-100 text-amber-800"}`}>
        {ready ? readyLabel : notReadyLabel}
      </span>
    );
  }

  function placementSummary(placement: CampaignPlacementRecord) {
    const advertiser = Array.isArray(placement.advertisers)
      ? placement.advertisers[0]
      : placement.advertisers;
    const opportunity = Array.isArray(placement.opportunities)
      ? placement.opportunities[0]
      : placement.opportunities;

    return {
      advertiserName: advertiser?.name ?? "Unknown advertiser",
      opportunityStage: opportunity?.stage?.replaceAll("_", " ") ?? "Unknown",
    };
  }

  const manifest = productionPackage?.package.manifest ?? null;
  const packagePresent = productionPackage?.package.present ?? false;
  const packageIntegrityVerified =
    productionPackage?.package.integrityVerified === true;

  const productionStage = campaign.status === "proofing"
    ? readiness?.overallReady ? "Ready for production verification" : "Prerequisites in progress"
    : campaign.status === "ready_for_print"
      ? packagePresent ? "Production package ready" : "Released for production"
      : campaign.status === "sent_to_printer"
        ? "Submitted to printer"
        : ["mailed_or_published", "completed"].includes(campaign.status)
          ? "Printer handoff complete"
          : "Not yet in production";

  return (
    <>
      <ApplicationHeader
        title={campaign.name}
        eyebrow={campaign.territory}
        actions={canManage && ["draft", "selling"].includes(campaign.status)
          ? [{ label: "Edit campaign", variant: "primary", href: `/campaigns/${campaignId}/edit` }]
          : []}
      />
      <PageContainer>
        <section className="grid gap-4 rounded-2xl border bg-white p-5 sm:grid-cols-3 xl:grid-cols-4">
          {metrics.map(([label, value]) => (
            <div key={label}>
              <p className="text-xs text-slate-500">{label}</p>
              <p className="font-bold capitalize">{value}</p>
            </div>
          ))}
        </section>

        <section className="rounded-2xl border bg-white p-5">
          <h2 className="text-xl font-bold">Deadlines</h2>
          <div className="mt-3 grid gap-3 sm:grid-cols-5">
            {[
              ["Sales", campaign.sales_deadline],
              ["Artwork", campaign.artwork_deadline],
              ["Proof", campaign.proof_deadline],
              ["Print", campaign.print_deadline],
              ["Publication", campaign.publication_date],
            ].map(([label, value]) => (
              <div key={label}>
                <p className="text-xs text-slate-500">{label}</p>
                <p className="font-semibold">{value}</p>
              </div>
            ))}
          </div>
        </section>

        {readiness && <section id="production-readiness" className="scroll-mt-24 rounded-2xl border bg-white p-5">
          <div className="flex items-center justify-between gap-3">
            <h2 className="text-xl font-bold">Production Readiness</h2>
            {indicator(readiness.overallReady, "Ready for production", "Not ready for production")}
          </div>
          <div className="mt-4 rounded-xl border border-slate-200 bg-slate-50 p-4">
            <p className="text-xs font-bold uppercase tracking-wide text-slate-500">Current production stage</p>
            <p className="mt-1 text-lg font-bold text-slate-950">{productionStage}</p>
            <p className="mt-1 text-sm text-slate-600">
              Print deadline {campaign.print_deadline}; publication or mail date {campaign.publication_date}.
            </p>
          </div>
          {!productionStateConsistent && (
            <p className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">
              Production state changed while this page was loading. Refresh before taking the next action.
            </p>
          )}
          <div className="mt-4 grid gap-4 md:grid-cols-2">
            <article className="rounded-xl border border-slate-200 p-4">
              <div className="flex items-center justify-between gap-3">
                <h3 className="font-bold">Campaign composition</h3>
                {indicator(readiness.composition.ready)}
              </div>
              <dl className="mt-3 space-y-2 text-sm text-slate-700">
                <div className="flex justify-between gap-3">
                  <dt>Configured slot count</dt>
                  <dd>{readiness.counts.configuredSlots ?? "Not available"}</dd>
                </div>
                <div className="flex justify-between gap-3">
                  <dt>Actual slot count</dt>
                  <dd>{readiness.counts.actualSlots ?? "Not available"}</dd>
                </div>
                <div className="flex justify-between gap-3">
                  <dt>Eligible finalized Placements</dt>
                  <dd>{readiness.counts.eligiblePlacements ?? "Not available"}</dd>
                </div>
              </dl>
            </article>
            <article className="rounded-xl border border-slate-200 p-4">
              <div className="flex items-center justify-between gap-3">
                <h3 className="font-bold">Artwork</h3>
                {indicator(readiness.artwork.ready)}
              </div>
              <dl className="mt-3 space-y-2 text-sm text-slate-700">
                <div className="flex justify-between gap-3">
                  <dt>Artwork-ready Placements</dt>
                  <dd>{readiness.counts.artworkReadyPlacements ?? "Not available"}</dd>
                </div>
                <div className="flex justify-between gap-3">
                  <dt>Eligible finalized Placements</dt>
                  <dd>{readiness.counts.eligiblePlacements ?? "Not available"}</dd>
                </div>
              </dl>
            </article>
            <article className="rounded-xl border border-slate-200 p-4">
              <div className="flex items-center justify-between gap-3">
                <h3 className="font-bold">Financial requirements</h3>
                {indicator(readiness.financial.ready)}
              </div>
              <dl className="mt-3 space-y-2 text-sm text-slate-700">
                {readiness.counts.financiallyReadyPlacements !== null && (
                  <div className="flex justify-between gap-3">
                    <dt>Financially ready Placements</dt>
                    <dd>{readiness.counts.financiallyReadyPlacements}</dd>
                  </div>
                )}
                <div className="flex justify-between gap-3">
                  <dt>Financial readiness</dt>
                  <dd>{readiness.financial.ready ? "Ready" : "Not ready"}</dd>
                </div>
              </dl>
            </article>
            <article className="rounded-xl border border-slate-200 p-4">
              <div className="flex items-center justify-between gap-3">
                <h3 className="font-bold">Overall readiness</h3>
                {indicator(readiness.overallReady, "Ready for production", "Not ready for production")}
              </div>
              {readiness.blocker.label && (
                <div className="mt-3 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">
                  <p className="font-semibold">{readiness.blocker.label}</p>
                  <p className="mt-1">{readiness.blocker.explanation}</p>
                </div>
              )}
              {readiness.released.present && (
                <p className="mt-3 text-sm text-slate-700">
                  Production released: {readiness.released.releasedAtDisplay ?? "Recorded"}
                </p>
              )}
            </article>
          </div>
          {canShowReleaseForm && (
            <div id="production-release" className="scroll-mt-24 mt-4">
              <ReleaseCampaignToReadyForPrintForm campaignId={campaignId} campaignName={campaign.name} />
            </div>
          )}
        </section>}

        {canManageProductionPackage && (
          <section id="production-package" className="scroll-mt-24 rounded-2xl border bg-white p-5">
            <div className="flex items-center justify-between gap-3">
              <h2 className="text-xl font-bold">Production Package</h2>
              <p className="text-sm capitalize text-slate-600">{formatStatus(campaign.status)}</p>
            </div>

            {productionPackageLoadFailed && (
              <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">
                Production package state could not be verified safely. Refresh before taking any production action.
              </p>
            )}

            {!productionPackageLoadFailed && !productionStateConsistent && shouldLoadProductionPackage && (
              <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">
                Production package state changed while this page was loading. Refresh before continuing.
              </p>
            )}

            {!productionPackageLoadFailed && PRE_READY_FOR_PRINT_STATUSES.has(campaign.status) && (
              <p className="mt-3 text-sm text-slate-700">
                Production package will be available when this campaign reaches ready for print.
              </p>
            )}

            {campaign.status === "canceled" && (
              <p className="mt-3 text-sm text-slate-700">
                Production package downloads are unavailable for canceled campaigns.
              </p>
            )}

            {!productionPackageLoadFailed
              && productionStateConsistent
              && !PRE_READY_FOR_PRINT_STATUSES.has(campaign.status)
              && campaign.status !== "canceled"
              && campaign.status === "ready_for_print"
              && !packagePresent
              && (
                <>
                  <p className="mt-3 text-sm text-slate-700">Production package not created</p>
                  <div className="mt-4">
                    <CreateProductionPackageForm
                      campaignId={campaignId}
                      canCreate={canManageProductionPackage}
                    />
                  </div>
                </>
              )}

            {!productionPackageLoadFailed
              && productionStateConsistent
              && !PRE_READY_FOR_PRINT_STATUSES.has(campaign.status)
              && campaign.status !== "canceled"
              && packagePresent
              && productionPackage?.package
              && manifest
              && (
                <div className="mt-4 grid gap-4">
                  <article className="rounded-xl border border-slate-200 p-4">
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <h3 className="font-bold">Package summary</h3>
                      {indicator(packageIntegrityVerified, "Integrity verified", "Integrity blocked")}
                    </div>
                    <dl className="mt-2 space-y-2 text-sm text-slate-700">
                      <div className="flex justify-between gap-3">
                        <dt>Created</dt>
                        <dd>{productionPackage.package.createdAtDisplay ?? "Recorded"}</dd>
                      </div>
                      <div className="flex justify-between gap-3">
                        <dt>Asset count</dt>
                        <dd>{productionPackage.package.assetCount ?? "Not available"}</dd>
                      </div>
                      <div className="flex justify-between gap-3">
                        <dt>Total size</dt>
                        <dd>
                          {productionPackage.package.totalAssetBytes
                            ? formatByteString(productionPackage.package.totalAssetBytes)
                            : "Not available"}
                        </dd>
                      </div>
                      {productionPackage.package.manifestVersion && (
                        <div className="flex justify-between gap-3">
                          <dt>Manifest version</dt>
                          <dd>{productionPackage.package.manifestVersion}</dd>
                        </div>
                      )}
                    </dl>
                    {!packageIntegrityVerified && (
                      <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">
                        The package no longer matches its authoritative Artwork or Storage evidence. Downloads and printer submission are blocked.
                      </p>
                    )}
                  </article>

                  <article className="rounded-xl border border-slate-200 p-4">
                    <h3 className="font-bold">Manufacturing specifications</h3>
                    <dl className="mt-2 grid gap-2 text-sm text-slate-700 sm:grid-cols-2">
                      <div><dt className="text-slate-500">Finished size</dt><dd className="font-semibold">{manifest.production.finished_width} x {manifest.production.finished_height} {manifest.production.dimension_unit}</dd></div>
                      <div><dt className="text-slate-500">Bleed / safe margin</dt><dd className="font-semibold">{manifest.production.bleed} / {manifest.production.safe_margin} {manifest.production.dimension_unit}</dd></div>
                      <div><dt className="text-slate-500">Color and resolution</dt><dd className="font-semibold">{manifest.production.color_mode}, {manifest.production.minimum_resolution_dpi} DPI</dd></div>
                      <div><dt className="text-slate-500">Stock and finish</dt><dd className="font-semibold">{manifest.production.stock_substrate}; {manifest.production.finish_coating}</dd></div>
                      <div><dt className="text-slate-500">Printed sides</dt><dd className="font-semibold">{manifest.production.printed_sides}</dd></div>
                      <div><dt className="text-slate-500">Quantity tolerance</dt><dd className="font-semibold">{manifest.production.quantity_tolerance_percent ? `${manifest.production.quantity_tolerance_percent}%` : "Not specified"}</dd></div>
                    </dl>
                    {manifest.production.notes && <p className="mt-3 text-sm text-slate-700"><strong>Printer notes:</strong> {manifest.production.notes}</p>}
                  </article>

                  {packageIntegrityVerified && <article className="rounded-xl border border-slate-200 p-4">
                    <h3 className="font-bold">Downloads</h3>
                    <p className="mt-2 text-sm">
                      <a
                        className="font-semibold text-slate-900 underline"
                        href={`/campaigns/${campaignId}/production-package/manifest`}
                      >
                        Download production manifest
                      </a>
                    </p>

                    <div className="mt-4 grid gap-3">
                      {manifest.slots.map((slot) => (
                        <article key={slot.sequence} className="rounded-lg border border-slate-200 p-3">
                          <h4 className="font-semibold">
                            Slot {slot.sequence}: {slot.label}
                          </h4>
                          <p className="text-sm text-slate-600">
                            Section: {slot.section} | Advertiser: {slot.advertiser_name}
                          </p>
                          <ul className="mt-2 space-y-2 text-sm">
                            {slot.artwork.map((asset) => (
                              <li key={asset.sequence} className="flex flex-wrap items-center gap-2">
                                <span className="font-medium">{asset.role}</span>
                                <span className="text-slate-500">{asset.media_type}</span>
                                <span className="text-slate-500">{formatByteString(String(asset.bytes))}</span>
                                <a
                                  className="text-slate-900 underline"
                                  href={`/campaigns/${campaignId}/production-package/assets/${slot.sequence}/${asset.sequence}`}
                                >
                                  Download asset {slot.sequence}.{asset.sequence}
                                </a>
                              </li>
                            ))}
                          </ul>
                        </article>
                      ))}
                    </div>
                  </article>}

                  {campaign.status === "ready_for_print"
                    && packageIntegrityVerified
                    && canSubmitCampaignToPrinter
                    && !productionPackage.submission.present && (
                    <div id="printer-submission" className="scroll-mt-24">
                      <SubmitCampaignToPrinterForm
                        campaignId={campaignId}
                        canSubmit={canSubmitCampaignToPrinter}
                      />
                    </div>
                  )}

                  {productionPackage.submission.present && (
                    <article id="printer-submission" className="scroll-mt-24 rounded-xl border border-emerald-200 bg-emerald-50 p-4 text-emerald-950">
                      <h3 className="font-bold">Printer submission recorded</h3>
                      <dl className="mt-2 grid gap-2 text-sm sm:grid-cols-2">
                        <div><dt>Printer</dt><dd className="font-semibold">{productionPackage.submission.printerName}</dd></div>
                        <div><dt>Method</dt><dd className="font-semibold capitalize">{productionPackage.submission.method?.replaceAll("_", " ")}</dd></div>
                        <div><dt>Submitted</dt><dd className="font-semibold">{productionPackage.submission.submittedAtDisplay}</dd></div>
                        <div><dt>Submitted by</dt><dd className="font-semibold">{productionPackage.submission.submittedByDisplayName}</dd></div>
                        {productionPackage.submission.externalReference && <div className="sm:col-span-2"><dt>External reference</dt><dd className="font-semibold">{productionPackage.submission.externalReference}</dd></div>}
                      </dl>
                    </article>
                  )}

                  {["mailed_or_published", "completed"].includes(campaign.status) && (
                    <p className="text-sm font-semibold text-slate-800 capitalize">
                      Campaign is {formatStatus(campaign.status)}
                    </p>
                  )}
                </div>
              )}
          </section>
        )}

        {CLOSEOUT_ROLES.has(membershipRole)
          && ["sent_to_printer", "mailed_or_published", "completed"].includes(campaign.status) && (
          <section id="production-closeout" className="scroll-mt-24 rounded-2xl border bg-white p-5">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <p className="text-xs font-bold uppercase tracking-[0.18em] text-slate-500">Fulfillment evidence</p>
                <h2 className="mt-1 text-xl font-bold">Production Closeout</h2>
              </div>
              <span className="rounded-full bg-slate-100 px-3 py-1 text-sm font-semibold capitalize text-slate-700">
                {formatStatus(campaign.status)}
              </span>
            </div>

            {productionCloseoutLoadFailed && (
              <p className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">
                Closeout evidence could not be verified safely. Refresh before taking action.
              </p>
            )}

            {productionCloseout && !productionCloseout.packageIntegrityVerified && (
              <div className="mt-4 rounded-xl border border-rose-200 bg-rose-50 p-4 text-rose-950">
                <p className="font-bold">Production evidence needs investigation</p>
                <p className="mt-1 text-sm">
                  The submitted package no longer matches its authoritative evidence. Mailing and completion are blocked; do not rebuild or replace submitted history. An Owner or Administrator may cancel the Campaign with a reason while the evidence is investigated.
                </p>
              </div>
            )}

            {productionCloseout?.fulfillment.present && (
              <article className="mt-4 rounded-xl border border-emerald-200 bg-emerald-50 p-4 text-emerald-950">
                <h3 className="font-bold capitalize">{productionCloseout.fulfillment.kind} evidence recorded</h3>
                <dl className="mt-2 grid gap-2 text-sm sm:grid-cols-2">
                  <div><dt>Occurred</dt><dd className="font-semibold">{productionCloseout.fulfillment.occurredAtDisplay}</dd></div>
                  <div><dt>Recorded by</dt><dd className="font-semibold">{productionCloseout.fulfillment.recordedByDisplayName}</dd></div>
                  <div><dt>Confirmation source</dt><dd className="font-semibold">{productionCloseout.fulfillment.confirmationSource}</dd></div>
                  <div><dt>Evidence reference</dt><dd className="font-semibold">{productionCloseout.fulfillment.evidenceReference}</dd></div>
                  <div><dt>Actual quantity</dt><dd className="font-semibold">{productionCloseout.fulfillment.actualQuantity ?? "Not recorded"}</dd></div>
                  {productionCloseout.fulfillment.discrepancyNote && <div className="sm:col-span-2"><dt>Schedule or quantity note</dt><dd className="font-semibold">{productionCloseout.fulfillment.discrepancyNote}</dd></div>}
                </dl>
              </article>
            )}

            {productionCloseout?.completion.present && (
              <article className="mt-4 rounded-xl border border-sky-200 bg-sky-50 p-4 text-sky-950">
                <h3 className="font-bold">Campaign closeout complete</h3>
                <p className="mt-1 text-sm">
                  Completed {productionCloseout.completion.completedAtDisplay} by {productionCloseout.completion.completedByDisplayName}. All fulfilled Confirmed Placements were closed atomically.
                </p>
              </article>
            )}

            {productionCloseout && productionCloseout.packageIntegrityVerified
              && campaign.status === "sent_to_printer" && canManageCloseout && (
              <div className="mt-4">
                <RecordCampaignFulfillmentForm
                  campaignId={campaignId}
                  plannedPublicationDate={campaign.publication_date}
                  plannedQuantity={campaign.mailing_quantity}
                />
              </div>
            )}

            {productionCloseout && productionCloseout.packageIntegrityVerified
              && campaign.status === "mailed_or_published" && canManageCloseout && (
              <div className="mt-4">
                <CompleteCampaignCloseoutForm
                  campaignId={campaignId}
                  confirmedPlacementCount={productionCloseout.placementCounts.confirmed}
                />
                <p className="mt-3 text-sm text-slate-600">
                  Open invoices may remain collectible after completion. Review unresolved work in <a className="font-semibold underline" href="/tasks">Tasks</a> and balances in <a className="font-semibold underline" href="/payments">Payments</a>.
                </p>
              </div>
            )}
          </section>
        )}

        <div id="campaign-lifecycle" className="scroll-mt-24 flex flex-wrap gap-3">
          <StatusControl
            kind="campaign"
            id={campaignId}
            currentStatus={campaign.status}
            next={permittedCampaignTransitions(membershipRole, campaign.status)}
          />
          {canCancelCampaign(membershipRole, campaign.status) && (
            <CampaignCancellationControl campaignId={campaignId} currentStatus={campaign.status} />
          )}
        </div>

        <section>
          <h2 className="mb-3 text-xl font-bold">Campaign slots</h2>
          <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
            {slots.map((slot) => {
              const placement = bySlot.get(slot.id);
              const summary = placement ? placementSummary(placement) : null;

              return (
                <article key={slot.id} className="rounded-2xl border bg-white p-5">
                  <div className="flex justify-between">
                    <div>
                      <h3 className="font-bold">{slot.identifier}</h3>
                      <p className="text-sm text-slate-500">{slot.side_or_section}</p>
                    </div>
                    <span className="rounded-full bg-slate-100 px-2 py-1 text-xs font-bold capitalize">
                      {slot.status}
                    </span>
                  </div>
                  {placement
                    ? (
                      <div className="mt-4 text-sm">
                        <p>Advertiser: <strong>{summary?.advertiserName}</strong></p>
                        <p>Placement: <strong className="capitalize">{placement.status}</strong></p>
                        <p>
                          Artwork: <strong className="capitalize">{formatStatus(placement.artwork_status)}</strong>
                        </p>
                        <p>Opportunity: <strong className="capitalize">{summary?.opportunityStage}</strong></p>
                        {canSeePlacementPrices && placement.sale_price_cents !== null && <p>Sale price: <strong>{formatCurrency(placement.sale_price_cents, campaign.currency)}</strong></p>}
                        {placement.status === "confirmed"
                          && slot.status === "sold"
                          && summary?.opportunityStage === "won" && (
                          <div className="mt-4 rounded-xl border border-emerald-200 bg-emerald-50 p-4 text-emerald-950">
                            <p className="font-bold">Sale confirmed.</p>
                            <p>{summary.advertiserName} owns {slot.identifier}.</p>
                            <p className="mt-1">Placement Confirmed · Slot Sold · Opportunity Won</p>
                            <p className="mt-2">Next: <a href="/artwork" className="font-semibold underline">obtain or complete artwork</a>.</p>
                          </div>
                        )}
                        {placement.status === "reserved"
                          && canConfirmSale
                          && placement.confirmation_state === "eligible" && (
                          <ConfirmSaleForm
                            placementId={placement.id}
                            advertiserName={summary?.advertiserName ?? "Advertiser"}
                            slotIdentifier={slot.identifier}
                          />
                        )}
                        {placement.status === "reserved"
                          && canConfirmSale
                          && placement.confirmation_state === "payment_required" && (
                          <p className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-3 text-amber-950">
                            Confirm Sale becomes available after the full payment requirement is satisfied.
                            {['owner', 'administrator'].includes(membershipRole)
                              ? <> <a href="/payments" className="font-semibold underline">Manage payment</a>.</>
                              : " Ask an Owner, Administrator, or Finance user to complete payment."}
                          </p>
                        )}
                        {placement.status === "reserved"
                          && canConfirmSale
                          && placement.confirmation_state === "financial_review" && (
                          <p className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-3 text-amber-950">
                            Confirm Sale is unavailable while the payment evidence is under review.
                          </p>
                        )}
                        {placement.status === "reserved"
                          && canConfirmSale
                          && placement.confirmation_state === "state_changed" && (
                          <p className="mt-4 rounded-lg border border-slate-200 bg-slate-50 p-3 text-slate-700">
                            This reservation is not currently eligible for sale confirmation. Refresh after resolving its campaign, slot, or opportunity status.
                          </p>
                        )}
                        {canManage && !["mailed_or_published", "completed"].includes(campaign.status) && (
                          <CancellationControl placementId={placement.id} campaignId={campaignId} />
                        )}
                      </div>
                    )
                    : canReserve && campaign.status === "selling" && advertisers.length && slot.standard_price_cents !== null
                    ? (
                      <ReserveForm
                        campaignId={campaignId}
                        slotId={slot.id}
                        price={slot.standard_price_cents}
                        advertisers={advertisers}
                        opportunities={reservationOpportunities}
                        focusedOpportunityKey={focusedOpportunityKey}
                      />
                    )
                    : <p className="mt-4 text-sm text-slate-500">No active reservation.</p>}
                </article>
              );
            })}
          </div>
        </section>
      </PageContainer>
    </>
  );
}
