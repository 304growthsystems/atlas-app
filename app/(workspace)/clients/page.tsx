import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";

import { ApplicationHeader } from "@/components/application-shell/application-header";
import { PageContainer } from "@/components/application-shell/page-container";
import { CreateClientControl } from "@/components/clients/administration-controls";
import {
  EmptyState,
  ScopeNavigation,
  StatusBadge,
} from "@/components/clients/read-workspace";
import {
  loadClients,
  loadClientAccountOwnerOptions,
  type ClientStatusScope,
} from "@/lib/client-access";
import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import { canAccessClientWorkspace, canManageFirstSlice } from "@/lib/security";

export const metadata: Metadata = { title: "Clients" };

function resolveScope(value: string | string[] | undefined): ClientStatusScope {
  return typeof value === "string"
    && ["active", "archived", "all"].includes(value)
    ? value as ClientStatusScope
    : "active";
}

export default async function ClientsPage({
  searchParams,
}: {
  searchParams: Promise<{ status?: string | string[] }>;
}) {
  const [{ membership }, query] = await Promise.all([
    getCurrentContext(),
    searchParams,
  ]);
  if (!canAccessClientWorkspace(membership.role)) notFound();
  const scope = resolveScope(query.status);

  const canCreateClient = canManageFirstSlice(membership.role);
  let clients;
  let ownerOptions = [];
  try {
    [clients, ownerOptions] = await Promise.all([
      loadClients(scope),
      canCreateClient ? loadClientAccountOwnerOptions() : Promise.resolve([]),
    ]);
  } catch (error) {
    if (error instanceof ApplicationQueryError) notFound();
    throw error;
  }

  return (
    <>
      <ApplicationHeader title="Clients" />
      <PageContainer>
        <section className="space-y-4 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm">
          <div>
            <h2 className="text-lg font-bold">Client directory</h2>
            <p className="mt-1 text-sm text-slate-600">
              Open a Client to review its relationship and service delivery records.
            </p>
          </div>
          <ScopeNavigation
            label="Client status"
            selected={scope}
            options={[
              { value: "active", label: "Active", href: "/clients" },
              { value: "archived", label: "Archived", href: "/clients?status=archived" },
              { value: "all", label: "All", href: "/clients?status=all" },
            ]}
          />
          {canCreateClient ? <CreateClientControl ownerOptions={ownerOptions} /> : null}
        </section>

        {clients.length > 0 ? (
          <div className="overflow-x-auto rounded-2xl border border-slate-200 bg-white shadow-sm">
            <table className="min-w-full divide-y divide-slate-200 text-left text-sm">
              <thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-600">
                <tr>
                  <th scope="col" className="px-5 py-3">Client</th>
                  <th scope="col" className="px-5 py-3">Status</th>
                  <th scope="col" className="px-5 py-3">Account owner</th>
                  <th scope="col" className="px-5 py-3">Advertiser</th>
                  <th scope="col" className="px-5 py-3"><span className="sr-only">Open Client</span></th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {clients.map((client) => (
                  <tr key={client.clientId}>
                    <th scope="row" className="whitespace-nowrap px-5 py-4 font-bold text-slate-950">
                      {client.name}
                    </th>
                    <td className="px-5 py-4"><StatusBadge value={client.status} /></td>
                    <td className="px-5 py-4 text-slate-700">
                      {client.primaryAccountOwnerDisplayName
                        ?? (client.hasAccountOwner ? "Recorded owner" : "Unassigned")}
                    </td>
                    <td className="px-5 py-4 text-slate-700">
                      {client.isAdvertiser ? (
                        <span className="flex flex-wrap items-center gap-2">
                          Yes
                          {client.advertiserStatus
                            ? <StatusBadge value={client.advertiserStatus} />
                            : null}
                        </span>
                      ) : "No"}
                    </td>
                    <td className="whitespace-nowrap px-5 py-4 text-right">
                      <Link
                        href={`/clients/${client.clientId}`}
                        aria-label={`Open ${client.name}`}
                        className="font-bold text-red-700 hover:underline"
                      >
                        Open
                      </Link>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ) : (
          <EmptyState>
            {scope === "active"
              ? "No active Clients are visible in this view."
              : scope === "archived"
                ? "No archived Clients are visible in this view."
                : "No Clients are visible in this view."}
          </EmptyState>
        )}
      </PageContainer>
    </>
  );
}
