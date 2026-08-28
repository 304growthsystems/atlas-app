import { describe, expect, it } from "vitest";

import { navigationItemsForRole } from "./navigation";

describe("role-aware workspace navigation", () => {
  const enabled = { clientOperations: true, directMail: true };

  it("exposes general Sales independently from Direct Mail", () => {
    const disabled = { clientOperations: true, directMail: false };
    for (const role of ["owner", "administrator", "sales_manager", "salesperson"]) {
      expect(navigationItemsForRole(role, disabled)).toContainEqual({
        label: "Sales Opportunities", href: "/sales-opportunities",
      });
    }
    expect(navigationItemsForRole("finance", disabled).some(
      (item) => item.href === "/sales-opportunities",
    )).toBe(false);
  });

  it.each(["owner", "administrator", "sales_manager", "salesperson", "finance"])(
    "includes Clients for %s",
    (role) => {
      expect(navigationItemsForRole(role, enabled)).toContainEqual({
        label: "Clients",
        href: "/clients",
      });
    },
  );

  it.each(["designer", "advertiser", "unknown"])(
    "does not expose Clients to %s",
    (role) => {
      expect(navigationItemsForRole(role, enabled).some((item) => item.href === "/clients"))
        .toBe(false);
    },
  );

  it("keeps Client Core visible when Service Delivery is disabled", () => {
    for (const role of ["owner", "administrator", "sales_manager", "salesperson", "finance"]) {
      expect(navigationItemsForRole(role, { clientOperations: false, directMail: true }).some(
        (item) => item.href === "/clients",
      )).toBe(true);
    }
  });

  it.each(["owner", "administrator", "sales_manager", "salesperson", "designer", "finance"])(
    "includes Services for internal role %s",
    (role) => {
      expect(navigationItemsForRole(role, enabled)).toContainEqual({
        label: "Services",
        href: "/services",
      });
    },
  );

  it("hides Service Delivery navigation when its entitlement is disabled", () => {
    expect(navigationItemsForRole("owner", {
      clientOperations: false,
      directMail: true,
    }).some((item) => item.href === "/services")).toBe(false);
  });

  it("hides every Direct Mail destination when its private entitlement is disabled", () => {
    const visibleHrefs = navigationItemsForRole("owner", {
      clientOperations: true,
      directMail: false,
    }).map((item) => item.href);

    expect(visibleHrefs).toEqual([
      "/dashboard", "/notifications", "/client-home", "/client-service-reports", "/sales-opportunities",
      "/clients", "/services", "/tasks", "/managed-portfolio", "/managed-clients",
      "/organizations/settings",
    ]);
  });

  it.each(["advertiser", "unknown"])(
    "does not expose Services to %s",
    (role) => {
      expect(navigationItemsForRole(role, enabled).some((item) => item.href === "/services"))
        .toBe(false);
    },
  );

  it.each(["owner", "administrator"])(
    "makes Organization Settings discoverable for %s",
    (role) => {
      expect(navigationItemsForRole(role, enabled)).toContainEqual({
        label: "Organization Settings",
        href: "/organizations/settings",
      });
    },
  );

  it.each(["sales_manager", "salesperson", "finance", "designer", "advertiser"])(
    "does not expose Organization Settings to %s",
    (role) => {
      expect(navigationItemsForRole(role, enabled).some(
        (item) => item.href === "/organizations/settings",
      )).toBe(false);
    },
  );

  it.each(["owner", "administrator"])("shows Client Home in direct context for %s", (role) => {
    expect(navigationItemsForRole(role, enabled)).toContainEqual({
      label: "Home", href: "/client-home",
    });
  });

  it.each(["sales_manager", "salesperson", "finance", "designer", "advertiser"])(
    "hides Client Home from direct %s",
    (role) => expect(navigationItemsForRole(role, enabled).some(
      (item) => item.href === "/client-home",
    )).toBe(false),
  );

  it.each(["owner", "administrator"])(
    "makes Managed Clients discoverable in direct context for %s",
    (role) => {
      expect(navigationItemsForRole(role, enabled)).toContainEqual({
        label: "Managed Clients",
        href: "/managed-clients",
      });
    },
  );

  it.each(["sales_manager", "salesperson", "finance", "designer", "advertiser", "unknown"])(
    "does not expose Managed Clients in direct context to %s",
    (role) => {
      expect(navigationItemsForRole(role, enabled).some(
        (item) => item.href === "/managed-clients",
      )).toBe(false);
    },
  );

  it.each(["owner", "administrator", "sales_manager", "salesperson"])(
    "makes the provider Portfolio discoverable for internal role %s",
    (role) => {
      expect(navigationItemsForRole(role, enabled)).toContainEqual({
        label: "Portfolio",
        href: "/managed-portfolio",
      });
    },
  );

  it.each(["designer", "finance", "advertiser", "unknown"])(
    "does not expose the provider Portfolio to %s",
    (role) => {
      expect(navigationItemsForRole(role, enabled).some(
        (item) => item.href === "/managed-portfolio",
      )).toBe(false);
    },
  );

  it("limits managed context to Dashboard plus explicitly scoped Client surfaces", () => {
    const managedContext = {
      providerName: "304 Growth Systems",
      clientName: "Acme Dental",
      effectiveRole: "administrator" as const,
      scopes: ["client_core", "service_delivery", "sales", "reporting", "financial_read"] as const,
    };
    expect(navigationItemsForRole("administrator", enabled, managedContext)).toEqual([
      { label: "Dashboard", href: "/dashboard" },
      { label: "Notifications", href: "/notifications" },
      { label: "Managed Leads", href: "/managed-leads" },
      { label: "Sales Opportunities", href: "/sales-opportunities" },
      { label: "Clients", href: "/clients" },
      { label: "Services", href: "/services" },
    ]);
  });

  it("requires every Reporting source scope before exposing Service Reports", () => {
    const base = {
      providerName: "304 Growth Systems", clientName: "Acme Dental",
      effectiveRole: "administrator" as const,
    };
    expect(navigationItemsForRole("administrator", enabled, {
      ...base,
      scopes: ["reporting", "client_core", "service_delivery", "client_requests"] as const,
    })).toContainEqual({ label: "Service Reports", href: "/client-service-reports" });
    expect(navigationItemsForRole("administrator", enabled, {
      ...base, scopes: ["reporting", "client_core", "service_delivery"] as const,
    }).some((item) => item.href === "/client-service-reports")).toBe(false);
  });

  it("does not infer managed destinations from roles, unrelated scopes, or provider modules", () => {
    const managedContext = {
      providerName: "304 Growth Systems",
      clientName: "Acme Dental",
      effectiveRole: "finance" as const,
      scopes: ["sales", "reporting", "financial_read"] as const,
    };
    expect(navigationItemsForRole("finance", enabled, managedContext)).toEqual([
      { label: "Dashboard", href: "/dashboard" },
    ]);
  });

  it("requires the target Service Delivery entitlement as well as delegated scope", () => {
    const managedContext = {
      providerName: "304 Growth Systems",
      clientName: "Acme Dental",
      effectiveRole: "designer" as const,
      scopes: ["service_delivery"] as const,
    };
    expect(navigationItemsForRole("designer", {
      clientOperations: false,
      directMail: true,
    }, managedContext)).toEqual([{ label: "Dashboard", href: "/dashboard" }]);
    expect(navigationItemsForRole("designer", enabled, managedContext)).toEqual([
      { label: "Dashboard", href: "/dashboard" },
      { label: "Services", href: "/services" },
    ]);
  });
});
