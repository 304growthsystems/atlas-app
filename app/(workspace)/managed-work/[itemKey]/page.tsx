import { randomUUID } from "node:crypto";

import Link from "next/link";
import { notFound } from "next/navigation";

import { resolveManagedPortfolioOccurrence } from "@/app/managed-portfolio-actions";
import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ActionForm } from "@/components/forms/action-form";
import { getCurrentContext } from "@/lib/auth";
import {
  isManagedPortfolioItemKey,
  loadManagedClientPortfolioFocus,
} from "@/lib/managed-client-portfolio";
import { loadCurrentManagedServiceContext } from "@/lib/managed-service";

export default async function ManagedWorkPage({ params }: { params: Promise<{ itemKey: string }> }) {
  const { itemKey } = await params;
  if (!isManagedPortfolioItemKey(itemKey)) notFound();
  const { supabase } = await getCurrentContext();
  const managedContext = await loadCurrentManagedServiceContext(supabase);
  if (!managedContext) notFound();

  let focus: Awaited<ReturnType<typeof loadManagedClientPortfolioFocus>> = null;
  try {
    focus = await loadManagedClientPortfolioFocus(supabase, itemKey);
  } catch {
    focus = null;
  }

  return (
    <>
      <ApplicationHeader eyebrow="Managed client workspace" title="Focused Service Work" />
      <PageContainer>
        {!focus ? (
          <section className="rounded-2xl border border-amber-300 bg-amber-50 p-6 text-amber-950">
            <h2 className="text-xl font-black">This managed work item is unavailable</h2>
            <p className="mt-2 text-sm">Its authority or current evidence could not be revalidated. No Client details are available from this reference.</p>
            <Link href="/dashboard" className="mt-4 inline-flex rounded-lg bg-slate-950 px-4 py-2 text-sm font-bold text-white">Open managed Dashboard</Link>
          </section>
        ) : (
          <article className="overflow-hidden rounded-3xl border border-slate-200 bg-white shadow-sm">
            <header className="bg-slate-950 p-6 text-white">
              <p className="text-xs font-bold uppercase tracking-[0.18em] text-cyan-200">{managedContext.clientName} / {focus.queue.replaceAll("_", " ")}</p>
              <h2 className="mt-2 text-3xl font-black">{focus.workTitle}</h2>
              <p className="mt-2 text-sm text-slate-300">{focus.clientName} / {focus.serviceName}</p>
            </header>
            <div className="p-6">
              <p className="text-sm text-slate-700">{focus.reason}</p>
              <dl className="mt-4 grid gap-2 text-sm sm:grid-cols-2">
                <div><dt className="font-bold">Assigned 304 operator</dt><dd>{focus.assignedOperatorName}</dd></div>
                <div><dt className="font-bold">Organization-local date</dt><dd>{focus.scheduledOn}</dd></div>
                <div><dt className="font-bold">Responsibility</dt><dd>304 Growth Systems</dd></div>
                <div><dt className="font-bold">Urgency</dt><dd className="capitalize">{focus.urgency.replaceAll("_", " ")}</dd></div>
              </dl>

              {!focus.isCurrent ? (
                <p className="mt-5 rounded-xl border border-amber-300 bg-amber-50 p-4 text-sm font-semibold text-amber-950">This evidence changed after Portfolio entry. Refresh the provider Portfolio before acting.</p>
              ) : focus.queue === "human_action_required" && focus.canResolve ? (
                <section className="mt-6 border-t border-slate-200 pt-5">
                  <h3 className="text-lg font-black">Record the authoritative outcome</h3>
                  <p className="mt-1 text-sm text-slate-600">Completion and waiver remain distinct immutable outcomes. A nonblank review note is required.</p>
                  <div className="mt-4 grid gap-4 lg:grid-cols-2">
                    <ResolutionForm itemKey={itemKey} resolution="satisfy" label="Complete Service work" />
                    <ResolutionForm itemKey={itemKey} resolution="waive" label="Waive Service work" />
                  </div>
                </section>
              ) : (
                <p className="mt-5 rounded-xl border border-slate-200 bg-slate-50 p-4 text-sm text-slate-700">This is authoritative context only; no valid resolution action is available for this item.</p>
              )}
            </div>
          </article>
        )}
      </PageContainer>
    </>
  );
}

function ResolutionForm({ itemKey, resolution, label }: { itemKey: string; resolution: "satisfy" | "waive"; label: string }) {
  return (
    <ActionForm action={resolveManagedPortfolioOccurrence.bind(null, itemKey, randomUUID(), resolution)} submitLabel={label} className="rounded-xl border border-slate-200 bg-slate-50 p-4">
      <label className="grid gap-2 text-sm font-bold">Resolution note<textarea name="summary" required maxLength={1000} rows={4} className="rounded-lg border border-slate-300 bg-white p-3 font-normal" /></label>
    </ActionForm>
  );
}
