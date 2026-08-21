import type { Client360Summary } from "@/lib/client-360";

function CountCard({ label, value }: { label: string; value: number }) {
  return (
    <article className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm">
      <p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-500">{label}</p>
      <p className="mt-2 text-3xl font-black tracking-tight text-slate-950">
        {value.toLocaleString("en-US")}
      </p>
    </article>
  );
}

export function Client360SummaryPanel({ summary }: { summary: Client360Summary }) {
  const operational = summary.projection === "operational";
  return (
    <section aria-labelledby="client-360-heading" className="overflow-hidden rounded-2xl border border-slate-300 bg-slate-50 shadow-sm">
      <div className="border-b border-slate-200 bg-slate-950 p-5 text-white">
        <p className="text-xs font-bold uppercase tracking-[0.16em] text-amber-300">Operational overview</p>
        <h2 id="client-360-heading" className="mt-1 text-2xl font-black tracking-tight">Client 360</h2>
        <p className="mt-1 max-w-3xl text-sm text-slate-300">
          {operational
            ? "Authoritative relationship and Service delivery facts for this Client."
            : "Authoritative commercial Service facts available to your role."}
        </p>
      </div>
      <div className={`grid gap-3 p-4 sm:p-5 ${operational ? "sm:grid-cols-2 xl:grid-cols-3" : "sm:grid-cols-2"}`}>
        {operational ? (
          <article className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm">
            <p className="text-xs font-bold uppercase tracking-[0.12em] text-slate-500">Relationship setup</p>
            <p className="mt-2 font-bold text-slate-950">
              {summary.hasPrimaryContact && summary.hasPrimaryLocation
                ? "Primary contact and location recorded"
                : !summary.hasPrimaryContact && !summary.hasPrimaryLocation
                  ? "Primary contact and location needed"
                  : summary.hasPrimaryContact
                    ? "Primary location needed"
                    : "Primary contact needed"}
            </p>
          </article>
        ) : null}
        <CountCard label="Current Services" value={summary.currentServiceCount} />
        <CountCard label="Active Services" value={summary.activeServiceCount} />
        {operational ? (
          <>
            <CountCard label="Active Obligations" value={summary.activeObligationCount} />
            <CountCard label="Tracked open Occurrences" value={summary.openOccurrenceCount} />
          </>
        ) : null}
      </div>
      <p className="border-t border-slate-200 px-5 py-3 text-xs leading-5 text-slate-600">
        {operational
          ? "Occurrence totals include only materialized current delivery records. A zero is not a complete-health claim."
          : "Relationship and delivery-detail signals are withheld from this role."}
      </p>
    </section>
  );
}
