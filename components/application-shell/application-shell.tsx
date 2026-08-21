import { Sidebar } from "./sidebar";

interface ApplicationShellProps {
  children: React.ReactNode;
  organizationName: string;
  role: string;
}

export function ApplicationShell({
  children,
  organizationName,
  role,
}: ApplicationShellProps) {
  return (
    <div className="min-h-screen bg-slate-100 text-slate-950 lg:grid lg:grid-cols-[250px_1fr]">
      <Sidebar organizationName={organizationName} role={role} />
      <main className="min-w-0">{children}</main>
    </div>
  );
}
