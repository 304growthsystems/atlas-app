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
});
