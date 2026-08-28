import { randomUUID } from "node:crypto";

import { acceptInitialClientAccessInvitation } from "@/app/initial-client-access-actions";
import { ActionForm } from "@/components/forms/action-form";
import type { InitialClientAccessPreview } from "@/lib/initial-client-access";

export function InitialClientAccessAcceptForm({
  acceptanceSecret,
  preview,
}: {
  acceptanceSecret: string;
  preview: InitialClientAccessPreview;
}) {
  return (
    <ActionForm
      action={acceptInitialClientAccessInvitation.bind(null, randomUUID())}
      submitLabel={`Accept ${preview.invitedRole} access`}
      className="mt-6 space-y-4"
    >
      <input type="hidden" name="acceptanceSecret" value={acceptanceSecret} />
      <input type="hidden" name="invitationKey" value={preview.key} />
      <input type="hidden" name="expectedVersion" value={preview.version} />
      <p className="rounded-xl bg-slate-100 p-4 text-sm text-slate-700">
        Atlas will add this signed-in account to <strong>{preview.organizationName}</strong> as
        its initial <strong className="capitalize">{preview.invitedRole}</strong>. The Organization,
        role, and access boundary cannot be changed here.
      </p>
    </ActionForm>
  );
}
