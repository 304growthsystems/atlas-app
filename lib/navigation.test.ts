import { describe, expect, it } from "vitest";

import { navigationItemsForRole } from "./navigation";

describe("role-aware workspace navigation", () => {
  const enabled = { clientOperations: true, directMail: true };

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
      "/dashboard", "/clients", "/services", "/tasks", "/organizations/settings",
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
});
