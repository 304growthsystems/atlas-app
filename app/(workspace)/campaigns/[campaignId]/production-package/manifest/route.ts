import { canonicalJson, productionManifestDigest } from "@/lib/production-package";
import {
  ProductionPackageDownloadError,
  isCanonicalCampaignUuid,
  isRedirectSignal,
  loadVerifiedProductionPackageManifest,
  productionManifestDownloadProjection,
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

function manifestFailure(error: unknown): Response {
  if (error instanceof ProductionPackageDownloadError && error.code === "AUTH_REQUIRED") {
    return failure(401, "Authentication required.");
  }
  if (
    isRedirectSignal(error)
    || error instanceof ProductionPackageDownloadError && [
      "CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID",
      "CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED",
    ].includes(error.code)
  ) return failure(403, "You are not authorized to access this production package.");
  if (error instanceof ProductionPackageDownloadError && [
    "CAMPAIGN_NOT_FOUND",
    "CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED",
    "CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE",
  ].includes(error.code)) return failure(404, "Production package is not available.");
  return failure(409, "Production package integrity could not be verified.");
}

export async function GET(
  _request: Request,
  { params }: { params: Promise<{ campaignId: string }> },
): Promise<Response> {
  try {
    const { campaignId } = await params;
    if (!isCanonicalCampaignUuid(campaignId)) {
      return failure(404, "Production package is not available.");
    }
    await requireProductionPackageRequestAuthentication();
    const verified = await loadVerifiedProductionPackageManifest(campaignId);
    if (productionManifestDigest(verified.manifest) !== verified.manifestSha256) {
      return failure(409, "Production package integrity could not be verified.");
    }
    const download = canonicalJson(
      productionManifestDownloadProjection(verified.manifest),
    );
    const bytes = new TextEncoder().encode(download);
    return new Response(bytes, {
      status: 200,
      headers: {
        "Content-Type": "application/json; charset=utf-8",
        "Content-Disposition": "attachment; filename=\"manifest.json\"",
        "Content-Length": String(bytes.byteLength),
        ...NO_STORE_HEADERS,
      },
    });
  } catch (error) {
    return manifestFailure(error);
  }
}
