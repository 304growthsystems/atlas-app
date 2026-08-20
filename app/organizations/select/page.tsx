import { redirect } from "next/navigation";

import { setActiveOrganization } from "@/app/actions";
import { ActionForm } from "@/components/forms/action-form";
import { loadOrganizationChoices } from "@/lib/membership-context";
import { isInternalRole } from "@/lib/security";
import { createClient } from "@/lib/supabase/server";

export default async function SelectOrganization() {
  const supabase = await createClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect("/login");
  const choices = await loadOrganizationChoices(supabase);
  const internalChoices = choices.filter((choice) => isInternalRole(choice.role));
  if (!internalChoices.length) {
    redirect(choices.length > 0 ? "/login?error=workspace_access" : "/onboarding");
  }
  return (
    <main className="grid min-h-screen place-items-center bg-slate-100 p-6">
      <section className="w-full max-w-lg rounded-2xl bg-white p-7 shadow">
        <h1 className="text-2xl font-black">Select an organization</h1>
        <p className="mt-2 text-slate-600">Choose the workspace to use. Atlas will remember this selection.</p>
        <ActionForm action={setActiveOrganization} submitLabel="Continue" className="mt-6 space-y-4">
          <label className="grid gap-2 text-sm font-semibold">Organization
            <select name="organizationKey" required defaultValue="" className="rounded-lg border p-3 font-normal">
              <option value="" disabled>Select an organization</option>
              {internalChoices.map((choice) => (
                <option key={choice.organizationKey} value={choice.organizationKey}>
                  {choice.organizationName}
                </option>
              ))}
            </select>
          </label>
        </ActionForm>
      </section>
    </main>
  );
}
