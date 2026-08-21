import { describe, expect, it } from "vitest";

import ClientsLayout from "./layout";

describe("Client Core route boundary", () => {
  it("renders the Client route tree without a module entitlement lookup", () => {
    const child = <div>Client workspace</div>;
    expect(ClientsLayout({ children: child })).toBe(child);
  });
});
