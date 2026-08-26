import Link from "next/link";

import type {
  ManagedSalesFirstUse,
  ManagedSalesFirstUseStep,
} from "@/lib/managed-sales-first-use";

const STEP_COPY: Record<ManagedSalesFirstUseStep, {
  title: string;
  detail: string;
  action: string | null;
}> = {
  assign_sales_owner: {
    title: "An eligible Sales owner is required",
    detail: "Ask an Atlas administrator to restore an active Sales-scoped operator assignment.",
    action: null,
  },
  add_first_lead: {
    title: "Add the first Lead",
    detail: "Start manually while trusted website intake is provisioned separately.",
    action: "Add a Lead",
  },
  record_first_contact: {
    title: "Record the first contact",
    detail: "Open the Lead and preserve what happened, the resulting stage, and the next follow-up.",
    action: "Open Lead",
  },
  add_qualifiable_lead: {
    title: "Add another Lead to qualify",
    detail: "Earlier Lead work is closed. Add a real Lead when one is available.",
    action: "Add a Lead",
  },
  qualify_first_lead: {
    title: "Qualify the first Lead",
    detail: "Record a real contact outcome that supports moving the Lead to Qualified.",
    action: "Open Lead",
  },
  add_convertible_lead: {
    title: "Add another Lead to convert",
    detail: "Earlier qualified work is closed. Add and qualify a real Lead before conversion.",
    action: "Add a Lead",
  },
  convert_first_lead: {
    title: "Convert the first qualified Lead",
    detail: "Create one General Opportunity with an eligible owner and a specific next action.",
    action: "Open Lead",
  },
  add_linkable_lead: {
    title: "Build another linkable Opportunity",
    detail: "The earlier converted Opportunity cannot produce a Client link. Start from a real Lead.",
    action: "Add a Lead",
  },
  advance_first_opportunity: {
    title: "Advance the first Opportunity",
    detail: "Work the Opportunity to a real Won decision, then explicitly link the correct Client.",
    action: "Open Opportunity",
  },
  record_first_onboarding_decision: {
    title: "Record the first onboarding decision",
    detail: "Choose no onboarding or confirm the exact sold Services. Suggestions never decide for you.",
    action: "Open Opportunity",
  },
  complete_first_service_handoff: {
    title: "Complete the first Service handoff",
    detail: "Use an active Playbook and eligible Client owner to start the confirmed Service safely.",
    action: "Open Opportunity",
  },
  complete: {
    title: "Managed Sales is in motion",
    detail: "The first evidence-backed Sales path is complete. Continue from the live queues below.",
    action: null,
  },
};

function destination(readiness: ManagedSalesFirstUse): string | null {
  if (readiness.focusKind === "lead_intake") return "#new-managed-lead";
  if (readiness.focusKind === "lead" && readiness.focusKey) {
    return `/managed-leads/${readiness.focusKey}`;
  }
  if (readiness.focusKind === "opportunity" && readiness.focusKey) {
    return `/sales-opportunities/${readiness.focusKey}`;
  }
  return null;
}

function ReadinessBadge({ ready, children }: { ready: boolean; children: string }) {
  return (
    <div className={`rounded-2xl border p-4 ${
      ready ? "border-emerald-200 bg-emerald-50" : "border-amber-200 bg-amber-50"
    }`}>
      <p className={`text-xs font-black uppercase tracking-[0.14em] ${
        ready ? "text-emerald-800" : "text-amber-900"
      }`}>{ready ? "Ready" : "Needs setup"}</p>
      <p className="mt-1 text-sm font-bold text-slate-900">{children}</p>
    </div>
  );
}

export function ManagedSalesFirstUsePanel({
  readiness,
}: {
  readiness: ManagedSalesFirstUse;
}) {
  const milestones = [
    ["Lead received", readiness.leadReceivedState],
    ["First contact recorded", readiness.contactRecordedState],
    ["Lead qualified", readiness.qualificationState],
    ["Opportunity created from Lead", readiness.opportunityConversionState],
    ["Client linked to Won Opportunity", readiness.clientLinkageState],
    ["Onboarding decision recorded", readiness.onboardingDecisionState],
    ["First Service handoff", readiness.serviceHandoffState],
  ] as const;
  const completed = milestones.filter(([, state]) =>
    state === "complete" || state === "not_applicable").length;
  const step = STEP_COPY[readiness.currentStep];
  const href = destination(readiness);
  const deliveryBlocker = readiness.serviceDeliveryScopeState === "required"
    && (readiness.currentStep === "record_first_onboarding_decision"
      || readiness.currentStep === "complete_first_service_handoff");

  return (
    <section className="mb-6 overflow-hidden rounded-3xl border border-cyan-900/15 bg-[linear-gradient(135deg,#ecfeff_0%,#ffffff_52%,#fef3c7_100%)] p-5 shadow-sm sm:p-7" aria-labelledby="sales-launch-title">
      <div className="flex flex-col gap-4 lg:flex-row lg:items-end lg:justify-between">
        <div>
          <p className="text-xs font-black uppercase tracking-[0.18em] text-cyan-800">Managed Sales launch path</p>
          <h2 id="sales-launch-title" className="mt-2 text-2xl font-black tracking-tight text-slate-950">
            Start with the next true step
          </h2>
          <p className="mt-2 max-w-3xl text-sm leading-6 text-slate-700">
            Readiness comes from your current assignment and accepted Sales evidence. This guide never creates sample Leads or bypasses normal workflow.
          </p>
        </div>
        <div className="w-fit rounded-2xl bg-slate-950 px-4 py-3 text-white">
          <p className="text-xs font-bold uppercase tracking-wide text-cyan-200">First path progress</p>
          <p className="mt-1 text-2xl font-black">{completed} of 7</p>
        </div>
      </div>

      <div className="mt-5 grid gap-3 sm:grid-cols-2 xl:grid-cols-5">
        <ReadinessBadge ready={readiness.salesScopeState === "active"}>Sales scope active</ReadinessBadge>
        <ReadinessBadge ready={readiness.eligibleOwnerState === "ready"}>Eligible owner available</ReadinessBadge>
        <ReadinessBadge ready={readiness.manualIntakeState === "ready"}>Manual Lead intake ready</ReadinessBadge>
        <ReadinessBadge ready={readiness.trustedIntakeState === "configured"}>
          {readiness.trustedIntakeState === "configured"
            ? "Trusted website intake configured"
            : "Website intake awaits platform provisioning"}
        </ReadinessBadge>
        <ReadinessBadge ready={readiness.serviceDeliveryScopeState === "active"}>
          {readiness.serviceDeliveryScopeState === "active"
            ? "Service Delivery scope active"
            : "Service Delivery scope required later"}
        </ReadinessBadge>
      </div>

      <ol className="mt-5 grid gap-2 sm:grid-cols-2 xl:grid-cols-4">
        {milestones.map(([label, milestone]) => {
          const done = milestone === "complete" || milestone === "not_applicable";
          return (
            <li key={label} className="flex items-center gap-3 rounded-xl border border-slate-200 bg-white/80 p-3">
              <span aria-hidden className={`grid size-7 shrink-0 place-items-center rounded-full text-sm font-black ${
                done ? "bg-emerald-700 text-white" : "bg-slate-200 text-slate-700"
              }`}>{done ? "OK" : "-"}</span>
              <div>
                <p className="text-sm font-bold text-slate-900">{label}</p>
                <p className="text-xs text-slate-600">
                  {milestone === "not_applicable" ? "Not needed for the accepted outcome"
                    : milestone === "locked" ? "Available after an onboarding decision"
                      : milestone === "complete" ? "Complete" : "Not yet complete"}
                </p>
              </div>
            </li>
          );
        })}
      </ol>

      <div className={`mt-5 rounded-2xl border p-5 ${
        deliveryBlocker ? "border-amber-300 bg-amber-50" : "border-cyan-200 bg-white"
      }`}>
        <p className="text-xs font-black uppercase tracking-[0.14em] text-slate-600">Next guided step</p>
        <h3 className="mt-1 text-xl font-black text-slate-950">{step.title}</h3>
        <p className="mt-2 text-sm text-slate-700">{step.detail}</p>
        {deliveryBlocker ? (
          <p className="mt-3 text-sm font-bold text-amber-950">
            Your current assignment needs Service Delivery scope before this action can be completed.
          </p>
        ) : null}
        {href && step.action ? (
          <Link href={href} className="mt-4 inline-flex rounded-lg bg-cyan-900 px-4 py-2.5 text-sm font-bold text-white hover:bg-cyan-800">
            {step.action}
          </Link>
        ) : null}
      </div>
    </section>
  );
}
