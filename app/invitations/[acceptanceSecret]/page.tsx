import Link from "next/link";

import { InitialClientAccessAcceptForm } from "@/components/initial-client-access-accept-form";
import {
  isInitialClientAccessSecret,
  loadInitialClientAccessPreview,
} from "@/lib/initial-client-access";
import { createClient } from "@/lib/supabase/server";

export default async function InitialClientAccessInvitationPage({
  params,
}: {
  params: Promise<{ acceptanceSecret: string }>;
}) {
  const { acceptanceSecret } = await params;
  const validShape = isInitialClientAccessSecret(acceptanceSecret);
  const supabase = await createClient();
  const { data: { user } } = await supabase.auth.getUser();
  const continuation = validShape ? `/invitations/${acceptanceSecret}` : "/login";

  if (!user) {
    return (
      <InvitationShell title="Sign in to review your invitation">
        <p className="mt-3 text-sm text-slate-600">
          Use the exact email address this invitation was issued to. Atlas will verify the identity
          before showing any Client or role information.
        </p>
        <Link href={`/login?next=${encodeURIComponent(continuation)}`} className="mt-6 inline-flex rounded-lg bg-red-700 px-4 py-2.5 font-bold text-white">
          Sign in securely
        </Link>
      </InvitationShell>
    );
  }

  const preview = validShape
    ? await loadInitialClientAccessPreview(supabase, acceptanceSecret).catch(() => null)
    : null;
  if (!preview) {
    return (
      <InvitationShell title="Invitation unavailable">
        <p className="mt-3 text-sm text-slate-600">
          This invitation may be expired, revoked, already used, or intended for another account.
          Ask the authorized provider contact to verify access.
        </p>
      </InvitationShell>
    );
  }

  return (
    <InvitationShell title={`Join ${preview.organizationName}`}>
      <p className="mt-3 text-sm text-slate-600">
        Review the fixed access below. Acceptance is recorded once and then opens Client Home.
      </p>
      <InitialClientAccessAcceptForm acceptanceSecret={acceptanceSecret} preview={preview} />
    </InvitationShell>
  );
}

function InvitationShell({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <main className="grid min-h-screen place-items-center bg-[radial-gradient(circle_at_top_left,_#cffafe,_#f8fafc_42%,_#fee2e2)] p-6">
      <section className="w-full max-w-xl rounded-3xl border border-white/80 bg-white/95 p-8 shadow-xl">
        <p className="text-xs font-black uppercase tracking-[0.2em] text-red-700">Atlas Client access</p>
        <h1 className="mt-2 text-3xl font-black text-slate-950">{title}</h1>
        {children}
      </section>
    </main>
  );
}
