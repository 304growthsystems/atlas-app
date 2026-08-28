import type { WorkspaceModuleAccess } from "@/lib/module-entitlements";
import type { ManagedServiceContext } from "@/lib/managed-service";

export interface NavigationItem {
  label: string;
  href: `/${string}`;
}

export const navigationItems = [
  { label: "Dashboard", href: "/dashboard" },
  { label: "Notifications", href: "/notifications" },
  { label: "Home", href: "/client-home" },
  { label: "Service Reports", href: "/client-service-reports" },
  { label: "Managed Leads", href: "/managed-leads" },
  { label: "Sales Opportunities", href: "/sales-opportunities" },
  { label: "Clients", href: "/clients" },
  { label: "Services", href: "/services" },
  { label: "Campaigns", href: "/campaigns" },
  { label: "Advertisers", href: "/advertisers" },
  { label: "Sales Pipeline", href: "/pipeline" },
  { label: "Artwork", href: "/artwork" },
  { label: "Payments", href: "/payments" },
  { label: "Tasks", href: "/tasks" },
  { label: "Reports", href: "/reports" },
  { label: "Portfolio", href: "/managed-portfolio" },
  { label: "Managed Clients", href: "/managed-clients" },
  { label: "Organization Settings", href: "/organizations/settings" },
] as const satisfies readonly NavigationItem[];

const DIRECT_MAIL_DESTINATIONS = new Set([
  "/campaigns", "/advertisers", "/pipeline", "/artwork", "/payments", "/reports",
]);

export function navigationItemsForRole(
  role: string,
  moduleAccess: WorkspaceModuleAccess,
  managedContext: ManagedServiceContext | null = null,
): readonly NavigationItem[] {
  return navigationItems.filter((item) => {
    if (managedContext) {
      if (item.href === "/notifications") {
        return ["administrator", "sales_manager", "salesperson"].includes(role);
      }
      if (item.href === "/client-service-reports") {
        return ["reporting", "client_core", "service_delivery", "client_requests"]
          .every((scope) => managedContext.scopes.includes(scope as never))
          && moduleAccess.clientOperations
          && ["administrator", "sales_manager", "salesperson"].includes(role);
      }
      if (item.href === "/managed-leads") {
        return managedContext.scopes.includes("sales")
          && ["administrator", "sales_manager", "salesperson"].includes(role);
      }
      if (item.href === "/sales-opportunities") {
        return managedContext.scopes.includes("sales")
          && ["administrator", "sales_manager", "salesperson"].includes(role);
      }
      if (item.href === "/clients") {
        return managedContext.scopes.includes("client_core")
          && ["administrator", "sales_manager", "salesperson", "finance"].includes(role);
      }
      if (item.href === "/services") {
        return managedContext.scopes.includes("service_delivery")
          && moduleAccess.clientOperations
          && ["administrator", "sales_manager", "salesperson", "designer", "finance"].includes(role);
      }
      return item.href === "/dashboard";
    }
    if (item.href === "/client-home") {
      return role === "owner" || role === "administrator";
    }
    if (item.href === "/notifications") return role !== "advertiser";
    if (item.href === "/client-service-reports") {
      return moduleAccess.clientOperations
        && (role === "owner" || role === "administrator");
    }
    if (item.href === "/managed-leads") return false;
    if (item.href === "/sales-opportunities") {
      return ["owner", "administrator", "sales_manager", "salesperson"].includes(role);
    }
    if (DIRECT_MAIL_DESTINATIONS.has(item.href) && !moduleAccess.directMail) {
      return false;
    }
    if (item.href === "/clients") {
      return ["owner", "administrator", "sales_manager", "salesperson", "finance"]
        .includes(role);
    }
    if (item.href === "/services") {
      return moduleAccess.clientOperations
        && ["owner", "administrator", "sales_manager", "salesperson", "designer", "finance"]
        .includes(role);
    }
    if (item.href === "/organizations/settings") {
      return role === "owner" || role === "administrator";
    }
    if (item.href === "/managed-clients") {
      return role === "owner" || role === "administrator";
    }
    if (item.href === "/managed-portfolio") {
      return ["owner", "administrator", "sales_manager", "salesperson"]
        .includes(role);
    }
    return true;
  });
}
