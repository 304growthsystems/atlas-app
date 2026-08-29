import {
  evaluateHostedPreviewReadiness,
  projectHostedPreviewHealth,
} from "@/lib/hosted-preview-readiness";

export const dynamic = "force-dynamic";
export const runtime = "nodejs";

const HEADERS = {
  "Cache-Control": "no-store, max-age=0",
  "Content-Type": "application/json; charset=utf-8",
};

export async function GET(): Promise<Response> {
  const readiness = await evaluateHostedPreviewReadiness();
  return Response.json(projectHostedPreviewHealth(readiness), {
    status: readiness.state === "blocked" ? 503 : 200,
    headers: HEADERS,
  });
}
