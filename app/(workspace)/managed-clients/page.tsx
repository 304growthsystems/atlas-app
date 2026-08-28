import { randomUUID } from "node:crypto";

import Link from "next/link";
import { notFound } from "next/navigation";

import {
  assignManagedServiceOperator,
  revokeManagedServiceOperator,
  revokeManagedServiceRelationship,
} from "@/app/managed-service-actions";
import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ActionForm } from "@/components/forms/action-form";
import { ManagedClientProvisioningForm } from "@/components/managed-client-provisioning-form";
import { InitialClientAccessPanel } from "@/components/initial-client-access-panel";
import { ControlledPilotReadinessPanel } from "@/components/controlled-pilot-readiness-panel";
import { TrustedWebsiteSourcePanel } from "@/components/trusted-website-source-panel";
import { getCurrentContext } from "@/lib/auth";
import { loadControlledPilotReadiness } from "@/lib/controlled-pilot-readiness";
import { loadInitialClientAccessWorkspace } from "@/lib/initial-client-access";
import { loadManagedClientProvisioningWorkspace } from "@/lib/managed-client-provisioning";
import { loadTrustedWebsiteSourceWorkspace } from "@/lib/trusted-website-source-provisioning";
import {
  MANAGED_EFFECTIVE_ROLES,
  loadCurrentManagedServiceContext,
  loadManagedOperatorAssignments,
  loadManagedOperatorCandidates,
  loadManagedRelationships,
  managedScopeLabel,
  type ManagedOperatorAssignment,
  type ManagedOperatorCandidate,
  type ManagedRelationship,
} from "@/lib/managed-service";

type RelationshipDetails = {
  relationship: ManagedRelationship;
  assignments: ManagedOperatorAssignment[];
  candidates: ManagedOperatorCandidate[];
};

export default async function ManagedClientsPage() {
  const { supabase, membership } = await getCurrentContext();
  if (membership.role !== "owner" && membership.role !== "administrator") notFound();
  if (await loadCurrentManagedServiceContext(supabase)) notFound();

  let relationships: ManagedRelationship[];
  const provisioningWorkspacePromise = loadManagedClientProvisioningWorkspace(supabase)
    .catch(() => null);
  const initialAccessWorkspacePromise = loadInitialClientAccessWorkspace(supabase)
    .catch(() => null);
  const trustedSourceWorkspacePromise = loadTrustedWebsiteSourceWorkspace(supabase)
    .catch(() => null);
  const pilotReadinessPromise = loadControlledPilotReadiness(supabase)
    .catch(() => null);
  try {
    relationships = await loadManagedRelationships(supabase);
  } catch {
    notFound();
  }

  const details = await Promise.all(relationships.map(async (relationship) => {
    if (relationship.perspective !== "provider") {
      return { relationship, assignments: [], candidates: [] };
    }
    const [assignments, candidates] = await Promise.all([
      loadManagedOperatorAssignments(supabase, relationship.relationshipKey),
      relationship.status === "active"
        ? loadManagedOperatorCandidates(supabase, relationship.relationshipKey)
        : Promise.resolve([]),
    ]);
    return { relationship, assignments, candidates };
  }));
  const provisioningWorkspace = await provisioningWorkspacePromise;
  const initialAccessWorkspace = await initialAccessWorkspacePromise;
  const trustedSourceWorkspace = await trustedSourceWorkspacePromise;
  const pilotReadiness = await pilotReadinessPromise;

  return (
    <>
      <ApplicationHeader eyebrow="Managed service control plane" title="Managed Clients" />
      <PageContainer>
        <section className="overflow-hidden rounded-2xl border border-slate-900 bg-slate-950 p-6 text-white shadow-sm">
          <p className="text-xs font-bold uppercase tracking-[0.18em] text-amber-300">
            Explicit authority only
          </p>
          <h2 className="mt-2 text-2xl font-black">One login, individually scoped client access</h2>
          <p className="mt-2 max-w-3xl text-sm text-slate-300">
            Each operator assignment is tied to an active provider relationship and the scopes shown below.
            Direct Mail is never inherited, and financial access is always a separate read-only scope.
          </p>
          <Link href="/managed-portfolio" className="mt-4 inline-flex rounded-lg bg-white px-4 py-2 text-sm font-bold text-slate-950">
            Open provider Portfolio
          </Link>
        </section>

        {provisioningWorkspace ? (
          <ManagedClientProvisioningForm workspace={provisioningWorkspace} />
        ) : null}

        {initialAccessWorkspace ? (
          <InitialClientAccessPanel workspace={initialAccessWorkspace} />
        ) : null}

        {trustedSourceWorkspace ? (
          <TrustedWebsiteSourcePanel workspace={trustedSourceWorkspace} />
        ) : null}

        {pilotReadiness ? (
          <ControlledPilotReadinessPanel readiness={pilotReadiness} />
        ) : null}

        {details.length === 0 ? (
          <section className="mt-5 rounded-2xl border border-slate-200 bg-white p-6 shadow-sm">
            <h2 className="text-xl font-bold">No managed-service relationships</h2>
            <p className="mt-2 text-sm text-slate-600">
              This Organization is not currently part of a relationship visible to your role.
              Provisioning is controlled by the Atlas platform.
            </p>
          </section>
        ) : (
          <div className="mt-5 grid gap-5">
            {details.map((detail) => (
              <RelationshipCard key={detail.relationship.relationshipKey} detail={detail} />
            ))}
          </div>
        )}
      </PageContainer>
    </>
  );
}

function RelationshipCard({ detail }: { detail: RelationshipDetails }) {
  const { relationship, assignments, candidates } = detail;
  const active = relationship.status === "active";
  const counterpartLabel = relationship.perspective === "provider"
    ? "Managed client"
    : "Service provider";
  return (
    <article className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
        <div>
          <p className="text-xs font-bold uppercase tracking-[0.14em] text-slate-500">
            {counterpartLabel}
          </p>
          <h2 className="mt-1 text-xl font-black">{relationship.counterpartName}</h2>
        </div>
        <span className={`w-fit rounded-full px-3 py-1 text-xs font-bold uppercase tracking-wide ${
          active ? "bg-emerald-50 text-emerald-800" : "bg-slate-100 text-slate-600"
        }`}>
          {relationship.status}
        </span>
      </div>

      <section className="mt-4" aria-label={`Granted scopes for ${relationship.counterpartName}`}>
        <h3 className="text-sm font-bold text-slate-800">Relationship scopes</h3>
        <div className="mt-2 flex flex-wrap gap-2">
          {relationship.scopes.map((scope) => (
            <span key={scope} className="rounded-full bg-slate-100 px-3 py-1 text-xs font-semibold text-slate-700">
              {managedScopeLabel(scope)}
            </span>
          ))}
        </div>
      </section>

      {relationship.perspective === "provider" ? (
        <ProviderControls
          relationship={relationship}
          assignments={assignments}
          candidates={candidates}
        />
      ) : active ? (
        <section className="mt-5 border-t border-slate-200 pt-5">
          <h3 className="font-bold text-slate-900">Client authority</h3>
          <p className="mt-1 text-sm text-slate-600">
            Revocation immediately blocks new delegated access. Historical evidence remains unchanged.
          </p>
          <ActionForm
            action={revokeManagedServiceRelationship.bind(
              null,
              randomUUID(),
              relationship.relationshipKey,
              relationship.version,
            )}
            submitLabel="Revoke managed access"
            className="mt-3 space-y-3"
          >
            <p className="text-sm font-semibold text-rose-800">
              This relationship cannot be reactivated. A future relationship requires fresh platform authorization.
            </p>
          </ActionForm>
        </section>
      ) : null}
    </article>
  );
}

function ProviderControls({
  relationship,
  assignments,
  candidates,
}: {
  relationship: ManagedRelationship;
  assignments: ManagedOperatorAssignment[];
  candidates: ManagedOperatorCandidate[];
}) {
  return (
    <section className="mt-5 border-t border-slate-200 pt-5">
      <h3 className="font-bold text-slate-900">Assigned operators</h3>
      {assignments.length === 0 ? (
        <p className="mt-2 text-sm text-slate-600">No individual operator has delegated access.</p>
      ) : (
        <ul className="mt-3 grid gap-3">
          {assignments.map((assignment) => (
            <li key={assignment.assignmentKey} className="rounded-xl border border-slate-200 p-4">
              <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                <div>
                  <p className="font-bold">{assignment.displayName}</p>
                  <p className="mt-1 text-sm capitalize text-slate-600">
                    {assignment.effectiveRole.replaceAll("_", " ")} / {assignment.status}
                  </p>
                  <p className="mt-2 text-xs font-semibold text-slate-600">
                    {assignment.scopes.map(managedScopeLabel).join(" / ")}
                  </p>
                </div>
                {assignment.status === "active" ? (
                  <ActionForm
                    action={revokeManagedServiceOperator.bind(
                      null,
                      randomUUID(),
                      assignment.assignmentKey,
                      assignment.version,
                    )}
                    submitLabel="Revoke operator"
                    className="space-y-2"
                  >
                    <span className="sr-only">Revoke {assignment.displayName}</span>
                  </ActionForm>
                ) : null}
              </div>
            </li>
          ))}
        </ul>
      )}

      {relationship.status === "active" && candidates.length > 0 ? (
        <ActionForm
          action={assignManagedServiceOperator.bind(
            null,
            randomUUID(),
            relationship.relationshipKey,
            relationship.version,
            candidates.map((candidate) => candidate.operatorKey),
          )}
          submitLabel="Assign operator"
          className="mt-5 grid gap-4 rounded-xl border border-slate-200 bg-slate-50 p-4"
        >
          <h4 className="font-bold">New operator assignment</h4>
          <label className="grid gap-2 text-sm font-semibold">
            Provider operator
            <select name="operatorIndex" required defaultValue="" className="rounded-lg border border-slate-300 bg-white p-3 font-normal">
              <option value="" disabled>Select an operator</option>
              {candidates.map((candidate, index) => (
                <option key={candidate.operatorKey} value={index}>
                  {candidate.displayName} ({candidate.providerRole.replaceAll("_", " ")})
                </option>
              ))}
            </select>
          </label>
          <label className="grid gap-2 text-sm font-semibold">
            Effective client role
            <select name="effectiveRole" required defaultValue="" className="rounded-lg border border-slate-300 bg-white p-3 font-normal">
              <option value="" disabled>Select a least-privilege role</option>
              {MANAGED_EFFECTIVE_ROLES.map((role) => (
                <option key={role} value={role}>{role.replaceAll("_", " ")}</option>
              ))}
            </select>
          </label>
          <fieldset>
            <legend className="text-sm font-semibold">Assignment scopes</legend>
            <div className="mt-2 grid gap-2 sm:grid-cols-2">
              {relationship.scopes.map((scope) => (
                <label key={scope} className="flex items-center gap-2 rounded-lg border border-slate-200 bg-white p-3 text-sm">
                  <input name="scope" value={scope} type="checkbox" />
                  {managedScopeLabel(scope)}
                </label>
              ))}
            </div>
          </fieldset>
        </ActionForm>
      ) : null}
    </section>
  );
}
