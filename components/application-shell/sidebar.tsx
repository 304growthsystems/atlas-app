import Link from "next/link";

import { SidebarNavigation } from "./sidebar-navigation";
import { signout } from "@/app/actions";
import { returnToProviderWorkspace } from "@/app/managed-service-actions";
import type { ManagedServiceContext } from "@/lib/managed-service";
import type { WorkspaceModuleAccess } from "@/lib/module-entitlements";

export function Sidebar({
  organizationName,
  managedContext = null,
  moduleAccess,
  role,
}: {
  managedContext?: ManagedServiceContext | null;
  moduleAccess: WorkspaceModuleAccess;
  organizationName: string;
  role: string;
}) {
  return (
    <aside className="bg-slate-950 px-5 py-6 text-white">
      <div className="flex items-center gap-3 border-b border-white/10 pb-6">
        <div className="grid h-11 w-11 place-items-center rounded-xl bg-red-700 text-xl font-black">
          A
        </div>
        <div>
          <p className="text-xl font-bold">Atlas</p>
          <p className="text-xs text-slate-400">
            {moduleAccess.directMail ? "Campaign Operating System" : "Operations Workspace"}
          </p>
        </div>
      </div>

      <section aria-label="Selected organization" className="mt-5 rounded-xl border border-white/10 bg-white/5 p-3">
        <p className="text-[0.65rem] font-bold uppercase tracking-[0.14em] text-slate-400">
          Selected organization
        </p>
        <p className="mt-1 break-words text-sm font-semibold text-white [overflow-wrap:anywhere]">
          {organizationName}
        </p>
        {managedContext ? (
          <div className="mt-3 border-t border-amber-300/20 pt-3">
            <p className="text-[0.65rem] font-bold uppercase tracking-[0.14em] text-amber-300">
              Managed client workspace
            </p>
            <p className="mt-1 text-xs text-slate-300">
              Operating via {managedContext.providerName} as {managedContext.effectiveRole.replaceAll("_", " ")}
            </p>
            <form action={returnToProviderWorkspace}>
              <button className="mt-2 text-xs font-bold text-amber-300 hover:text-amber-200">
                Return to provider workspace
              </button>
            </form>
          </div>
        ) : (
          <Link
            href="/organizations/select"
            className="mt-2 inline-block text-xs font-bold text-amber-300 hover:text-amber-200"
          >
            Switch organization
          </Link>
        )}
      </section>

      <SidebarNavigation
        role={role}
        moduleAccess={moduleAccess}
        managedContext={managedContext}
      />

      <div className="mt-8 border-t border-white/10 pt-5 text-xs text-slate-500 lg:mt-20">
        <p>Project Atlas</p>
        <p className="mt-1">Prototype Build 0.1</p>
      </div>
      <form action={signout} className="mt-4"><button className="text-sm font-semibold text-slate-300 hover:text-white">Sign out</button></form>
    </aside>
  );
}
