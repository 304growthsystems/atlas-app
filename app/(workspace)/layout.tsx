import { ApplicationShell } from "@/components/application-shell/application-shell";
import { getCurrentContext } from "@/lib/auth";

export default async function WorkspaceLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  const { membership } = await getCurrentContext();
  return (
    <ApplicationShell
      role={membership.role}
      organizationName={membership.organizations.name}
    >
      {children}
    </ApplicationShell>
  );
}
