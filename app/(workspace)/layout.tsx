import { ApplicationShell } from "@/components/application-shell/application-shell";
import { getCurrentContext } from "@/lib/auth";
import { loadCurrentManagedServiceContext } from "@/lib/managed-service";
import { loadWorkspaceModuleAccess } from "@/lib/module-entitlements";

export default async function WorkspaceLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  const context = await getCurrentContext();
  const [moduleAccess, managedContext] = await Promise.all([
    loadWorkspaceModuleAccess(),
    loadCurrentManagedServiceContext(context.supabase),
  ]);
  const { membership } = context;
  return (
    <ApplicationShell
      role={membership.role}
      moduleAccess={moduleAccess}
      managedContext={managedContext}
      organizationName={membership.organizations.name}
    >
      {children}
    </ApplicationShell>
  );
}
