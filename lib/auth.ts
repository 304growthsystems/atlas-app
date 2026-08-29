import "server-only";
import { cache } from "react";
import { redirect } from "next/navigation";
import { isAuthSessionMissingError } from "@supabase/supabase-js";
import { createClient } from "@/lib/supabase/server";
import {
  loadCurrentMembershipContext,
  loadOrganizationChoices,
} from "@/lib/membership-context";
import { isInternalRole } from "@/lib/security";
import { requireQueryData } from "@/lib/query";
export const getCurrentContext = cache(async () => {
  const supabase = await createClient(); const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (isAuthSessionMissingError(authError)) redirect("/login");
  if (authError) { console.error("Current user lookup failed", { code: authError.code }); throw new Error("AUTH_CONTEXT_FAILED"); }
  if (!user) redirect("/login");
  const profile=requireQueryData("current profile",await supabase.from("profiles").select("active_organization_id, status").eq("id",user.id).maybeSingle()) as {active_organization_id:string|null;status:string}|null;
  if (!profile) redirect("/onboarding");
  if (profile.status!=="active") redirect("/login?error=workspace_access");
  if (!profile.active_organization_id) redirect("/organizations/select");
  const membership = await loadCurrentMembershipContext(supabase);
  if (!membership) {
    const memberships = await loadOrganizationChoices(supabase);
    const internal = memberships.filter((item) => isInternalRole(item.role));
    if (!internal.length) redirect(memberships.length > 0 ? "/login?error=workspace_access" : "/onboarding");
    redirect("/organizations/select");
  }
  return { supabase, user, membership, organizationId: membership.organization_id };
});
