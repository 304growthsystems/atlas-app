import { randomUUID } from "node:crypto";

import { TrustedWebsiteSourceConfigurationForm } from "@/components/trusted-website-source-configuration-form";
import {
  trustedWebsiteFailureLabel,
  type TrustedWebsiteSourceWorkspace,
} from "@/lib/trusted-website-source-provisioning";

const dateTime = new Intl.DateTimeFormat("en-US", {
  dateStyle: "medium", timeStyle: "short", timeZone: "UTC",
});

export function TrustedWebsiteSourcePanel({ workspace }: { workspace: TrustedWebsiteSourceWorkspace }) {
  return (
    <section className="mt-5 rounded-2xl border border-sky-300 bg-sky-50 p-6 shadow-sm">
      <p className="text-xs font-bold uppercase tracking-[0.18em] text-sky-900">Trusted Website intake</p>
      <h2 className="mt-2 text-xl font-black">Provision a signed Sites Studio Lead source</h2>
      <p className="mt-2 max-w-3xl text-sm text-slate-700">
        Atlas fixes the target and routing owner from this platform-controlled configuration.
        Only the Ed25519 public verification key is stored. Sites Studio production delivery
        remains external and human-gated.
      </p>
      {workspace.targets.length === 0 ? (
        <p className="mt-4 rounded-xl bg-white p-4 text-sm font-semibold text-rose-800">
          No active managed Client has an eligible Sales routing owner. Repair managed Sales access first.
        </p>
      ) : (
        <TrustedWebsiteSourceConfigurationForm operationId={randomUUID()} workspace={workspace} />
      )}
      <div className="mt-6 border-t border-sky-200 pt-5">
        <h3 className="font-bold">Source readiness</h3>
        {workspace.sources.length === 0 ? (
          <p className="mt-3 rounded-xl bg-white p-4 text-sm text-slate-700">No trusted Website source is configured.</p>
        ) : (
          <ul className="mt-3 grid gap-3">
            {workspace.sources.map((source) => (
              <li key={source.controlKey} className="rounded-xl border border-sky-200 bg-white p-4">
                <div className="flex flex-wrap items-start justify-between gap-2">
                  <div><p className="font-bold">{source.organizationName} / {source.label}</p><p className="text-sm text-slate-600">{source.externalSystemReference} / {source.externalSiteReference}{source.externalFormReference ? ` / ${source.externalFormReference}` : ""}</p></div>
                  <span className={`rounded-full px-2.5 py-1 text-xs font-bold ${source.status === "active" && source.routingOwnerEligible ? "bg-emerald-100 text-emerald-900" : "bg-amber-100 text-amber-950"}`}>
                    {source.status === "active" && source.routingOwnerEligible ? "Ready locally" : "Attention required"}
                  </span>
                </div>
                <dl className="mt-3 grid gap-2 text-sm sm:grid-cols-2 lg:grid-cols-3">
                  <Fact label="Public key" value={`Valid / ${source.verificationKeyFingerprint}`} />
                  <Fact label="Routing owner" value={`${source.routingOwnerName} / ${source.routingOwnerEligible ? "eligible" : "ineligible"}`} />
                  <Fact label="Source state" value={source.status} />
                  <Fact label="Last accepted" value={source.lastAcceptedSubmissionAt ? `${dateTime.format(new Date(source.lastAcceptedSubmissionAt))} UTC` : "No accepted submission"} />
                  <Fact label="Last safe failure" value={trustedWebsiteFailureLabel(source.lastSafeFailureCategory)} />
                  <Fact label="Sites Studio production" value="External configuration incomplete" />
                </dl>
                <p className="mt-3 text-xs text-slate-500">Policy: {source.replayWindowSeconds}s replay window / {source.maxBodyBytes} byte body limit / {source.followUpDays} day follow-up.</p>
              </li>
            ))}
          </ul>
        )}
      </div>
    </section>
  );
}

function Fact({ label, value }: { label: string; value: string }) {
  return <div><dt className="text-xs font-bold uppercase tracking-wide text-slate-500">{label}</dt><dd className="mt-1 font-semibold text-slate-800">{value}</dd></div>;
}
