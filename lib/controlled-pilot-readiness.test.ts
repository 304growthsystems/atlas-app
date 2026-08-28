import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import {
  ControlledPilotReadinessQueryError,
  loadControlledPilotReadiness,
} from "./controlled-pilot-readiness";

const key = `cpr1_${"a".repeat(64)}`;
const fact = {
  code: "organization",
  label: "Organization and timezone",
  state: "ready",
  detail: "Active with a confirmed IANA timezone.",
  resolver: "Platform operator",
  destination: "/managed-clients",
};
const facts = [
  fact,
  ...["modules", "relationship", "operator", "owner_access", "service_delivery", "sales", "trusted_intake", "reporting"]
    .map((code) => ({ ...fact, code, label: code.replaceAll("_", " "), destination: "/managed-clients" })),
];
const row = {
  readiness_key: key,
  organization_name: "Fictional Pilot Client",
  local_pilot_state: "ready",
  hosted_preview_state: "not_established",
  production_state: "configuration_incomplete",
  facts,
};

describe("controlled pilot readiness query boundary", () => {
  const rpc = vi.fn();

  beforeEach(() => rpc.mockReset());

  it("parses an exact evidence-derived readiness row", async () => {
    rpc.mockResolvedValue({ data: [row], error: null });
    await expect(loadControlledPilotReadiness({ rpc })).resolves.toEqual([{
      key,
      organizationName: "Fictional Pilot Client",
      localPilotState: "ready",
      hostedPreviewState: "not_established",
      productionState: "configuration_incomplete",
      facts,
    }]);
    expect(rpc).toHaveBeenCalledWith("get_controlled_pilot_readiness");
  });

  it("returns null when PostgreSQL withholds platform capability", async () => {
    rpc.mockResolvedValue({ data: null, error: { message: "private detail" } });
    await expect(loadControlledPilotReadiness({ rpc })).resolves.toBeNull();
  });

  it.each([
    { ...row, extra: "unexpected" },
    { ...row, readiness_key: `mcp1_${"a".repeat(64)}` },
    { ...row, organization_name: "Client <script>" },
    { ...row, hosted_preview_state: "ready" },
    { ...row, production_state: "ready" },
    { ...row, facts: facts.slice(0, 8) },
    { ...row, facts: facts.map((value, index) => index ? value : { ...value, destination: "/admin" }) },
    { ...row, local_pilot_state: "ready", facts: facts.map((value, index) => index ? value : { ...value, state: "blocked" }) },
  ])("rejects malformed or overstated projections", async (malformed) => {
    rpc.mockResolvedValue({ data: [malformed], error: null });
    await expect(loadControlledPilotReadiness({ rpc }))
      .rejects.toBeInstanceOf(ControlledPilotReadinessQueryError);
  });
});
