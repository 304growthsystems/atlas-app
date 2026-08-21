import type { Metadata } from "next";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { ScopeNavigation } from "@/components/clients/read-workspace";
import { ServiceCatalog } from "@/components/services/service-catalog";
import { getCurrentContext } from "@/lib/auth";
import { loadWorkspaceModuleAccess } from "@/lib/module-entitlements";
import { ApplicationQueryError } from "@/lib/query";
import {
  loadServiceCatalog,
  type ServiceDefinitionStatusScope,
} from "@/lib/service-definitions";
import {
  canManageFirstSlice,
  isInternalRole,
} from "@/lib/security";

export const metadata: Metadata = { title: "Service Catalog" };

function resolveScope(value: string | string[] | undefined): ServiceDefinitionStatusScope {
  return typeof value === "string"
    && ["active", "draft", "retired", "all"].includes(value)
    ? value as ServiceDefinitionStatusScope
    : "active";
}

function scopeOptions(role: string): Array<{
  value: ServiceDefinitionStatusScope;
  label: string;
  href: string;
}> {
  if (role === "owner" || role === "administrator" || role === "sales_manager") {
    return [
      { value: "active", label: "Active", href: "/services" },
      { value: "draft", label: "Draft", href: "/services?status=draft" },
      { value: "retired", label: "Retired", href: "/services?status=retired" },
      { value: "all", label: "All", href: "/services?status=all" },
    ];
  }
  if (role === "finance") {
    return [
      { value: "active", label: "Active", href: "/services" },
      { value: "retired", label: "Retired", href: "/services?status=retired" },
      { value: "all", label: "All", href: "/services?status=all" },
    ];
  }
  return [{ value: "active", label: "Active", href: "/services" }];
}

export default async function ServicesPage({
  searchParams,
}: {
  searchParams: Promise<{ status?: string | string[] }>;
}) {
  const [{ membership }, query, moduleAccess] = await Promise.all([
    getCurrentContext(),
    searchParams,
    loadWorkspaceModuleAccess(),
  ]);
  if (!isInternalRole(membership.role) || !moduleAccess.clientOperations) notFound();
  const requestedScope = resolveScope(query.status);
  const options = scopeOptions(membership.role);
  const scope = options.some((option) => option.value === requestedScope)
    ? requestedScope
    : "active";

  let definitions;
  try {
    definitions = await loadServiceCatalog(scope);
  } catch (error) {
    if (error instanceof ApplicationQueryError) notFound();
    throw error;
  }

  return (
    <>
      <ApplicationHeader title="Service Catalog" />
      <PageContainer>
        <section className="space-y-4 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
          <div>
            <h2 className="text-lg font-bold">What your Organization offers</h2>
            <p className="mt-1 max-w-3xl text-sm leading-6 text-slate-600">
              Review the Services available for Client work. Lifecycle actions appear only when your role and the current Service state permit them.
            </p>
          </div>
          <ScopeNavigation
            label="Service status"
            selected={scope}
            options={options}
          />
        </section>
        <ServiceCatalog
          definitions={definitions}
          canCreate={canManageFirstSlice(membership.role)}
          canAssignClients={
            canManageFirstSlice(membership.role)
          }
        />
      </PageContainer>
    </>
  );
}
