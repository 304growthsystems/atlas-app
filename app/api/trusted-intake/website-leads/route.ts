import { handleTrustedWebsiteLeadIntake } from "@/lib/trusted-website-lead-intake";
import { trustedWebsiteLeadIntakeDependencies } from "@/lib/supabase/trusted-intake-admin";

export const runtime = "nodejs";

export async function POST(request: Request): Promise<Response> {
  return handleTrustedWebsiteLeadIntake(request, trustedWebsiteLeadIntakeDependencies);
}
