import { OrganizationOnboardingForm } from "@/components/organizations/organization-onboarding-form";
import { loadOrganizationChoices } from "@/lib/membership-context";
import { createClient } from "@/lib/supabase/server";
import { redirect } from "next/navigation";
export default async function Onboarding() {
  const supabase = await createClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect("/login");
  const memberships = await loadOrganizationChoices(supabase);
  if (memberships.length) redirect("/organizations/select");

  return (
    <main className="grid min-h-screen place-items-center bg-[radial-gradient(circle_at_top_left,_#fee2e2,_#f8fafc_48%,_#e2e8f0)] p-6">
      <section className="w-full max-w-lg rounded-2xl border border-white/80 bg-white/95 p-7 shadow-xl shadow-slate-900/10">
        <p className="text-xs font-bold uppercase tracking-[0.16em] text-red-700">First-run setup</p>
        <h1 className="mt-2 text-3xl font-black tracking-tight text-slate-950">Create your organization</h1>
        <p className="mt-3 leading-7 text-slate-600">
          This becomes your selected Atlas workspace and you become its Owner. Choose the timezone your operators use for deadlines and urgency.
        </p>
        <OrganizationOnboardingForm />
      </section>
    </main>
  );
}
