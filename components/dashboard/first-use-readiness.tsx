import Link from "next/link";

import type { FirstUseReadiness } from "@/lib/first-use-readiness";

type SetupStep = {
  complete: boolean;
  title: string;
  why: string;
  destination: string;
  action: string;
  blocker?: string;
};

function DetailedReadiness({ readiness }: {
  readiness: Extract<FirstUseReadiness, { projection: "detailed" }>;
}) {
  if (readiness.setupState === "operational") {
    return (
      <section className="mt-5 rounded-2xl border border-sky-200 bg-sky-50 p-5">
        <p className="text-xs font-bold uppercase tracking-[0.14em] text-sky-700">Workspace setup</p>
        <h2 className="mt-1 text-xl font-bold text-sky-950">Pilot foundation configured</h2>
        <p className="mt-1 max-w-3xl text-sm text-sky-900">
          Atlas found a confirmed timezone and an active Service, Client, Client Service, and Service Obligation. This is factual setup evidence, not a guarantee that every workflow is complete.
        </p>
      </section>
    );
  }

  const steps: SetupStep[] = [
    {
      complete: readiness.timezoneState === "confirmed",
      title: readiness.timezoneState === "invalid"
        ? "Correct and confirm the Organization timezone"
        : "Confirm the Organization timezone",
      why: "Local due dates and urgency depend on one explicitly confirmed IANA timezone.",
      destination: "/organizations/settings#timezone",
      action: "Manage timezone",
      blocker: readiness.timezoneState === "invalid"
        ? "The current timezone is not a valid IANA timezone."
        : undefined,
    },
    {
      complete: readiness.hasActiveService,
      title: "Create or activate the first Service",
      why: "A Service defines what this Organization can provide before it is assigned to a Client.",
      destination: "/services",
      action: "Open Services",
    },
    {
      complete: readiness.hasActiveClient,
      title: "Create the first Client",
      why: "Client work needs an active business identity before Services can be assigned.",
      destination: "/clients",
      action: "Open Clients",
    },
    {
      complete: readiness.hasActiveClientService,
      title: "Assign and activate a Service for a Client",
      why: "An active Client Service establishes who receives the Service and who owns delivery.",
      destination: "/clients",
      action: "Open Clients",
      blocker: !readiness.hasActiveService || !readiness.hasActiveClient
        ? "Complete the active Service and Client steps first."
        : undefined,
    },
    {
      complete: readiness.hasActiveObligation,
      title: "Establish the first actionable Service Obligation",
      why: "An Obligation defines the one-time or recurring delivery schedule that Atlas can surface operationally.",
      destination: "/clients",
      action: "Open Clients",
      blocker: !readiness.hasActiveClientService
        ? "Activate a Client Service before creating its delivery Obligation."
        : undefined,
    },
  ];
  const incomplete = steps.filter((step) => !step.complete);

  return (
    <section className="mt-5 rounded-2xl border border-amber-200 bg-amber-50 p-5" aria-labelledby="workspace-setup-heading">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <p className="text-xs font-bold uppercase tracking-[0.14em] text-amber-700">Workspace setup</p>
          <h2 id="workspace-setup-heading" className="mt-1 text-xl font-bold text-amber-950">Build the pilot foundation</h2>
          <p className="mt-1 max-w-3xl text-sm text-amber-900">
            Complete the missing authoritative setup below in order. Owner or Administrator authority is required.
          </p>
        </div>
        <span className="rounded-full bg-white px-3 py-1 text-sm font-bold text-amber-900 shadow-sm">
          {5 - incomplete.length} of 5 configured
        </span>
      </div>
      <ol className="mt-4 grid gap-3 lg:grid-cols-2">
        {incomplete.map((step) => (
          <li key={step.title} className="rounded-xl border border-amber-200 bg-white p-4 shadow-sm">
            <h3 className="font-bold text-slate-950">{step.title}</h3>
            <p className="mt-1 text-sm text-slate-700">{step.why}</p>
            <p className="mt-2 text-xs font-semibold uppercase tracking-[0.1em] text-slate-500">
              Who can resolve: Owner or Administrator
            </p>
            {step.blocker ? (
              <p className="mt-2 text-sm font-semibold text-amber-900">Blocker: {step.blocker}</p>
            ) : null}
            <Link
              href={step.destination}
              className="mt-3 inline-flex rounded-lg bg-slate-950 px-3 py-2 text-sm font-bold text-white outline-offset-2 hover:bg-slate-800 focus-visible:outline-2 focus-visible:outline-slate-950"
            >
              {step.action}
            </Link>
          </li>
        ))}
      </ol>
    </section>
  );
}

export function FirstUseReadinessPanel({ readiness }: { readiness: FirstUseReadiness }) {
  if (readiness.projection === "detailed") {
    return <DetailedReadiness readiness={readiness} />;
  }

  if (readiness.setupState === "operational") {
    return (
      <section className="mt-5 rounded-2xl border border-sky-200 bg-sky-50 p-5">
        <p className="text-xs font-bold uppercase tracking-[0.14em] text-sky-700">Workspace setup</p>
        <h2 className="mt-1 text-lg font-bold text-sky-950">Pilot foundation configured</h2>
        <p className="mt-1 text-sm text-sky-900">The Organization has the core configuration needed to begin a Client Service workflow.</p>
      </section>
    );
  }

  return (
    <section className="mt-5 rounded-2xl border border-amber-200 bg-amber-50 p-5">
      <p className="text-xs font-bold uppercase tracking-[0.14em] text-amber-700">Workspace setup</p>
      <h2 className="mt-1 text-lg font-bold text-amber-950">Workspace setup needs administrator attention</h2>
      <p className="mt-1 max-w-3xl text-sm text-amber-900">
        An Owner or Administrator must finish the Organization&apos;s core pilot configuration. Atlas withholds the underlying setup details because they are outside your role&apos;s visibility.
      </p>
    </section>
  );
}
