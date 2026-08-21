import type { WorkspaceModuleAccess } from "@/lib/module-entitlements";

export interface NavigationItem {
  label: string;
  href: `/${string}`;
}

export const navigationItems = [
  { label: "Dashboard", href: "/dashboard" },
  { label: "Clients", href: "/clients" },
  { label: "Services", href: "/services" },
  { label: "Campaigns", href: "/campaigns" },
  { label: "Advertisers", href: "/advertisers" },
  { label: "Sales Pipeline", href: "/pipeline" },
  { label: "Artwork", href: "/artwork" },
  { label: "Payments", href: "/payments" },
  { label: "Tasks", href: "/tasks" },
  { label: "Reports", href: "/reports" },
  { label: "Organization Settings", href: "/organizations/settings" },
] as const satisfies readonly NavigationItem[];

const DIRECT_MAIL_DESTINATIONS = new Set([
  "/campaigns", "/advertisers", "/pipeline", "/artwork", "/payments", "/reports",
]);

export function navigationItemsForRole(
  role: string,
  moduleAccess: WorkspaceModuleAccess,
): readonly NavigationItem[] {
  return navigationItems.filter((item) => {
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
    return true;
  });
}
