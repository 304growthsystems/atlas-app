import { randomUUID } from "node:crypto";

import { provisionManagedClient } from "@/app/managed-client-provisioning-actions";
import { ActionForm } from "@/components/forms/action-form";
import {
  MANAGED_CLIENT_MODULES,
  managedClientModuleLabel,
  type ManagedClientProvisioningWorkspace,
} from "@/lib/managed-client-provisioning";
import { MANAGED_EFFECTIVE_ROLES, MANAGED_SERVICE_SCOPES, managedScopeLabel } from "@/lib/managed-service";

export function ManagedClientProvisioningForm({
  workspace,
}: {
  workspace: ManagedClientProvisioningWorkspace;
}) {
  return (
    <section className="mt-5 rounded-2xl border border-amber-300 bg-amber-50 p-6 shadow-sm">
      <p className="text-xs font-bold uppercase tracking-[0.18em] text-amber-800">Platform capability</p>
      <h2 className="mt-2 text-xl font-black">Provision a managed Client</h2>
      <p className="mt-2 max-w-3xl text-sm text-slate-700">
        This atomic workflow creates or selects the Client Organization, confirms its timezone,
        enables only general Atlas modules, establishes {workspace.providerName} access, assigns
        one named operator, and prepares initial Owner access. Direct Mail is never enabled.
      </p>
      {workspace.operators.length === 0 ? (
        <p className="mt-4 rounded-xl bg-white p-4 text-sm font-semibold text-rose-800">
          No eligible provider operator is available. Add an active internal provider member first.
        </p>
      ) : (
        <ActionForm
          action={provisionManagedClient.bind(null, randomUUID(), workspace.organizations, workspace.operators)}
          submitLabel="Provision managed Client"
          className="mt-5 grid gap-5"
        >
          <fieldset className="grid gap-3 sm:grid-cols-2">
            <legend className="text-sm font-bold">Organization path</legend>
            <label className="rounded-xl border border-amber-200 bg-white p-4 text-sm font-semibold">
              <input name="mode" value="create" type="radio" defaultChecked className="mr-2" />
              Create a new Client Organization
            </label>
            <label className="rounded-xl border border-amber-200 bg-white p-4 text-sm font-semibold">
              <input name="mode" value="existing" type="radio" className="mr-2" />
              Select an eligible Organization
            </label>
          </fieldset>
          <label className="grid gap-2 text-sm font-semibold">
            New Organization name
            <input name="organizationName" maxLength={160} className="rounded-lg border border-slate-300 bg-white p-3 font-normal" />
          </label>
          <label className="grid gap-2 text-sm font-semibold">
            Eligible existing Organization
            <select name="organizationIndex" defaultValue="" className="rounded-lg border border-slate-300 bg-white p-3 font-normal">
              <option value="">Select only when using the existing path</option>
              {workspace.organizations.map((organization, index) => (
                <option key={organization.key} value={index}>{organization.name}</option>
              ))}
            </select>
          </label>
          <label className="grid gap-2 text-sm font-semibold">
            Confirmed IANA timezone
            <input name="timezone" defaultValue="America/New_York" maxLength={100} required className="rounded-lg border border-slate-300 bg-white p-3 font-normal" />
          </label>
          <fieldset>
            <legend className="text-sm font-bold">Customer modules</legend>
            <div className="mt-2 grid gap-2 sm:grid-cols-2">
              {MANAGED_CLIENT_MODULES.map((module) => (
                <label key={module} className="rounded-lg border border-amber-200 bg-white p-3 text-sm">
                  <input name="module" value={module} type="checkbox" defaultChecked className="mr-2" />
                  {managedClientModuleLabel(module)}
                </label>
              ))}
            </div>
          </fieldset>
          <ScopeChoices name="relationshipScope" title="Managed relationship scopes" />
          <label className="grid gap-2 text-sm font-semibold">
            Initial provider operator
            <select name="operatorIndex" defaultValue="" required className="rounded-lg border border-slate-300 bg-white p-3 font-normal">
              <option value="" disabled>Select a named operator</option>
              {workspace.operators.map((operator, index) => (
                <option key={operator.key} value={index}>{operator.name} ({operator.role.replaceAll("_", " ")})</option>
              ))}
            </select>
          </label>
          <label className="grid gap-2 text-sm font-semibold">
            Effective Client role
            <select name="effectiveRole" defaultValue="administrator" required className="rounded-lg border border-slate-300 bg-white p-3 font-normal">
              {MANAGED_EFFECTIVE_ROLES.map((role) => <option key={role} value={role}>{role.replaceAll("_", " ")}</option>)}
            </select>
          </label>
          <ScopeChoices name="assignmentScope" title="Operator assignment scopes" />
          <label className="grid gap-2 text-sm font-semibold">
            Initial Client Owner email
            <input name="ownerEmail" type="email" maxLength={320} required autoComplete="off" className="rounded-lg border border-slate-300 bg-white p-3 font-normal" />
            <span className="text-xs font-normal text-slate-600">
              Access is prepared for a later one-time invitation. Atlas does not send email in this workflow.
            </span>
          </label>
        </ActionForm>
      )}
    </section>
  );
}

function ScopeChoices({ name, title }: { name: string; title: string }) {
  return (
    <fieldset>
      <legend className="text-sm font-bold">{title}</legend>
      <div className="mt-2 grid gap-2 sm:grid-cols-2">
        {MANAGED_SERVICE_SCOPES.filter((scope) => scope !== "financial_read").map((scope) => (
          <label key={scope} className="rounded-lg border border-amber-200 bg-white p-3 text-sm">
            <input name={name} value={scope} type="checkbox" defaultChecked className="mr-2" />
            {managedScopeLabel(scope)}
          </label>
        ))}
      </div>
    </fieldset>
  );
}
