import { randomUUID } from "node:crypto";

import {
  revokeInitialClientAccessInvitation,
} from "@/app/initial-client-access-actions";
import { ActionForm } from "@/components/forms/action-form";
import { InitialClientAccessIssueForm } from "@/components/initial-client-access-issue-form";
import type { InitialClientAccessWorkspace } from "@/lib/initial-client-access";

export function InitialClientAccessPanel({ workspace }: { workspace: InitialClientAccessWorkspace }) {
  return (
    <section className="mt-5 rounded-2xl border border-cyan-300 bg-cyan-50 p-6 shadow-sm">
      <p className="text-xs font-bold uppercase tracking-[0.18em] text-cyan-900">Initial Client access</p>
      <h2 className="mt-2 text-xl font-black">Issue a one-time Owner or Administrator invitation</h2>
      <p className="mt-2 max-w-3xl text-sm text-slate-700">
        Organization and role are fixed by Atlas. The invitee cannot choose provider access,
        delegated scopes, modules, or Direct Mail entitlement.
      </p>
      {workspace.candidates.length > 0 ? (
        <InitialClientAccessIssueForm operationId={randomUUID()} candidates={workspace.candidates} />
      ) : (
        <p className="mt-4 rounded-xl bg-white p-4 text-sm font-semibold text-slate-700">
          Provision a managed Client before issuing initial access.
        </p>
      )}
      {workspace.invitations.length > 0 ? (
        <div className="mt-6 border-t border-cyan-200 pt-5">
          <h3 className="font-bold">Invitation history</h3>
          <ul className="mt-3 grid gap-3">
            {workspace.invitations.map((invitation) => (
              <li key={invitation.key} className="rounded-xl border border-cyan-200 bg-white p-4">
                <p className="font-bold">{invitation.organizationName}</p>
                <p className="mt-1 text-sm text-slate-700">
                  {invitation.invitedRole} / {invitation.invitedEmail} / {invitation.status}
                </p>
                <p className="mt-1 text-xs text-slate-500">
                  Expires {new Intl.DateTimeFormat("en-US", { dateStyle: "medium", timeStyle: "short", timeZone: "UTC" }).format(new Date(invitation.expiresAt))} UTC
                </p>
                {invitation.status === "pending" ? (
                  <ActionForm
                    action={revokeInitialClientAccessInvitation.bind(
                      null, randomUUID(), invitation.key, invitation.version,
                    )}
                    submitLabel="Revoke invitation"
                    className="mt-3 space-y-2"
                  >
                    <span className="sr-only">Revoke {invitation.invitedRole} invitation for {invitation.organizationName}</span>
                  </ActionForm>
                ) : null}
              </li>
            ))}
          </ul>
        </div>
      ) : null}
    </section>
  );
}
