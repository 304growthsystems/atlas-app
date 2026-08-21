import { Sidebar } from "./sidebar";
import type { WorkspaceModuleAccess } from "@/lib/module-entitlements";

interface ApplicationShellProps {
  children: React.ReactNode;
  moduleAccess: WorkspaceModuleAccess;
  organizationName: string;
  role: string;
}

export function ApplicationShell({
  children,
  moduleAccess,
  organizationName,
  role,
}: ApplicationShellProps) {
  return (
    <div className="min-h-screen bg-slate-100 text-slate-950 lg:grid lg:grid-cols-[250px_1fr]">
      <Sidebar
        moduleAccess={moduleAccess}
        organizationName={organizationName}
        role={role}
      />
      <main className="min-w-0">{children}</main>
    </div>
  );
}
