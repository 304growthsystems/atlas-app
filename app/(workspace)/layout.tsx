import { ApplicationShell } from "@/components/application-shell/application-shell";
import { getCurrentContext } from "@/lib/auth";
import { loadWorkspaceModuleAccess } from "@/lib/module-entitlements";

export default async function WorkspaceLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  const [{ membership }, moduleAccess] = await Promise.all([
    getCurrentContext(),
    loadWorkspaceModuleAccess(),
  ]);
  return (
    <ApplicationShell
      role={membership.role}
      moduleAccess={moduleAccess}
      organizationName={membership.organizations.name}
    >
      {children}
    </ApplicationShell>
  );
}
