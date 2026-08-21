import { notFound } from "next/navigation";

import { loadWorkspaceModuleAccess } from "@/lib/module-entitlements";

export async function requireDirectMailAccess() {
  const access = await loadWorkspaceModuleAccess();
  if (!access.directMail) notFound();
}

export async function DirectMailBoundary({ children }: Readonly<{
  children: React.ReactNode;
}>) {
  await requireDirectMailAccess();
  return children;
}
