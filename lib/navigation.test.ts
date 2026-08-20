import { describe, expect, it } from "vitest";

import { navigationItemsForRole } from "./navigation";

describe("role-aware workspace navigation", () => {
  it.each(["owner", "administrator", "sales_manager", "salesperson", "finance"])(
    "includes Clients for %s",
    (role) => {
      expect(navigationItemsForRole(role)).toContainEqual({
        label: "Clients",
        href: "/clients",
      });
    },
  );

  it.each(["designer", "advertiser", "unknown"])(
    "does not expose Clients to %s",
    (role) => {
      expect(navigationItemsForRole(role).some((item) => item.href === "/clients"))
        .toBe(false);
    },
  );

  it.each(["owner", "administrator", "sales_manager", "salesperson", "designer", "finance"])(
    "includes Services for internal role %s",
    (role) => {
      expect(navigationItemsForRole(role)).toContainEqual({
        label: "Services",
        href: "/services",
      });
    },
  );

  it.each(["advertiser", "unknown"])(
    "does not expose Services to %s",
    (role) => {
      expect(navigationItemsForRole(role).some((item) => item.href === "/services"))
        .toBe(false);
    },
  );

  it.each(["owner", "administrator"])(
    "makes Organization Settings discoverable for %s",
    (role) => {
      expect(navigationItemsForRole(role)).toContainEqual({
        label: "Organization Settings",
        href: "/organizations/settings",
      });
    },
  );

  it.each(["sales_manager", "salesperson", "finance", "designer", "advertiser"])(
    "does not expose Organization Settings to %s",
    (role) => {
      expect(navigationItemsForRole(role).some(
        (item) => item.href === "/organizations/settings",
      )).toBe(false);
    },
  );
});
