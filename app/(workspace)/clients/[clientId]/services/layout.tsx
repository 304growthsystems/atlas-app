import { notFound } from "next/navigation";

import { loadWorkspaceModuleAccess } from "@/lib/module-entitlements";

export default async function ClientServicesLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  const access = await loadWorkspaceModuleAccess();
  if (!access.clientOperations) notFound();
  return children;
}
