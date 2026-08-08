import {
  ProductionPackageDownloadError,
  isCanonicalCampaignUuid,
  isRedirectSignal,
  loadVerifiedProductionPackageAsset,
  parseCanonicalPackageSequence,
  requireProductionPackageRequestAuthentication,
} from "@/lib/production-package-download";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const NO_STORE_HEADERS = {
  "Cache-Control": "private, no-store, max-age=0",
  "X-Content-Type-Options": "nosniff",
};

function failure(status: number, message: string): Response {
  return new Response(message, {
    status,
    headers: { "Content-Type": "text/plain; charset=utf-8", ...NO_STORE_HEADERS },
  });
}

function assetFailure(error: unknown): Response {
  if (error instanceof ProductionPackageDownloadError) {
    if (error.code === "AUTH_REQUIRED") return failure(401, "Authentication required.");
    if ([
      "CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID",
      "CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED",
    ].includes(error.code)) {
      return failure(403, "You are not authorized to access this production package.");
    }
    if ([
      "CAMPAIGN_NOT_FOUND",
      "CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED",
      "CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE",
      "CAMPAIGN_PRODUCTION_PACKAGE_ASSET_NOT_FOUND",
    ].includes(error.code)) return failure(404, "Production package asset is not available.");
  }
  if (isRedirectSignal(error)) {
    return failure(403, "You are not authorized to access this production package.");
  }
  return failure(409, "Production package integrity could not be verified.");
}

export async function GET(
  _request: Request,
  { params }: {
    params: Promise<{
      campaignId: string;
      slotSequence: string;
      assetSequence: string;
    }>;
  },
): Promise<Response> {
  try {
    const { campaignId, slotSequence: slotText, assetSequence: assetText } = await params;
    const slotSequence = parseCanonicalPackageSequence(slotText, 500);
    const assetSequence = parseCanonicalPackageSequence(assetText, 50);
    if (!isCanonicalCampaignUuid(campaignId) || slotSequence === null || assetSequence === null) {
      return failure(404, "Production package asset is not available.");
    }
    await requireProductionPackageRequestAuthentication();
    const asset = await loadVerifiedProductionPackageAsset(
      campaignId,
      slotSequence,
      assetSequence,
    );
    const filename = asset.packagePath.split("/").at(-1);
    if (!filename) {
      return failure(409, "Production package integrity could not be verified.");
    }
    return new Response(asset.body, {
      status: 200,
      headers: {
        "Content-Type": asset.mediaType,
        "Content-Length": asset.byteSize,
        "Content-Disposition": `attachment; filename="${filename}"`,
        ...NO_STORE_HEADERS,
      },
    });
  } catch (error) {
    return assetFailure(error);
  }
}
