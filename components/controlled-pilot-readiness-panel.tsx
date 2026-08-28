import Link from "next/link";

import type { ControlledPilotReadiness } from "@/lib/controlled-pilot-readiness";

export function ControlledPilotReadinessPanel({
  readiness,
}: {
  readiness: ControlledPilotReadiness[];
}) {
  return (
    <section className="mt-5 rounded-2xl border border-amber-300 bg-amber-50 p-6 shadow-sm">
      <p className="text-xs font-bold uppercase tracking-[0.18em] text-amber-900">
        Controlled pilot readiness
      </p>
      <h2 className="mt-2 text-xl font-black">Authoritative launch evidence</h2>
      <p className="mt-2 max-w-3xl text-sm text-slate-700">
        These states are derived from current Atlas authority and accepted evidence. They are not a checklist.
      </p>
      {readiness.length === 0 ? (
        <p className="mt-4 rounded-xl bg-white p-4 text-sm text-slate-700">
          No provisioned managed Client is available for readiness evaluation.
        </p>
      ) : (
        <ul className="mt-5 grid gap-4">
          {readiness.map((item) => (
            <li key={item.key} className="rounded-xl border border-amber-200 bg-white p-5">
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div>
                  <h3 className="font-black">{item.organizationName}</h3>
                  <p className="mt-1 text-sm font-semibold text-slate-600">
                    Hosted preview not established / Production configuration incomplete
                  </p>
                </div>
                <span className={`rounded-full px-3 py-1 text-xs font-bold uppercase tracking-wide ${
                  item.localPilotState === "ready"
                    ? "bg-emerald-100 text-emerald-900"
                    : "bg-rose-100 text-rose-900"
                }`}>
                  {item.localPilotState === "ready" ? "Local pilot ready" : "Local pilot blocked"}
                </span>
              </div>
              <ul className="mt-4 grid gap-2 md:grid-cols-2">
                {item.facts.map((fact) => (
                  <li key={fact.code} className="rounded-lg border border-slate-200 p-3">
                    <div className="flex items-start justify-between gap-2">
                      <p className="text-sm font-bold text-slate-900">{fact.label}</p>
                      <span className={`rounded-full px-2 py-0.5 text-xs font-bold ${
                        fact.state === "ready" ? "bg-emerald-50 text-emerald-800"
                          : fact.state === "blocked" ? "bg-rose-50 text-rose-800"
                            : "bg-slate-100 text-slate-600"
                      }`}>
                        {fact.state === "not_required" ? "Not required" : fact.state}
                      </span>
                    </div>
                    <p className="mt-2 text-sm text-slate-600">{fact.detail}</p>
                    {fact.state === "blocked" ? (
                      <p className="mt-2 text-xs font-semibold text-slate-600">
                        Resolver: {fact.resolver}.{" "}
                        <Link className="text-amber-900 underline" href={fact.destination}>Open repair destination</Link>
                      </p>
                    ) : null}
                  </li>
                ))}
              </ul>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
