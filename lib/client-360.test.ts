import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

const mocks = vi.hoisted(() => ({ getCurrentContext: vi.fn() }));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));

import { loadClient360Summary } from "./client-360";
import { ApplicationQueryError } from "./query";

const organizationId = "10000000-0000-4000-8000-000000000001";
const clientId = "20000000-0000-4000-8000-000000000001";

const operational = {
  projection: "operational",
  service_delivery_enabled: true,
  has_primary_contact: true,
  has_primary_location: false,
  current_service_count: 3,
  active_service_count: 2,
  active_obligation_count: 4,
  open_occurrence_count: 1,
};

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.getCurrentContext.mockResolvedValue({ organizationId, supabase: { rpc } });
  return rpc;
}

beforeEach(() => vi.clearAllMocks());

describe("Client 360 summary projection", () => {
  it("maps the exact operational projection", async () => {
    const rpc = arrange([operational]);
    await expect(loadClient360Summary(clientId)).resolves.toEqual({
      projection: "operational",
      serviceDeliveryEnabled: true,
      hasPrimaryContact: true,
      hasPrimaryLocation: false,
      currentServiceCount: 3,
      activeServiceCount: 2,
      activeObligationCount: 4,
      openOccurrenceCount: 1,
    });
    expect(rpc).toHaveBeenCalledWith("get_client_360_summary", {
      p_org_id: organizationId,
      p_client_id: clientId,
    });
  });

  it("accepts only the nullable commercial role projection", async () => {
    arrange([{
      ...operational,
      projection: "commercial",
      has_primary_contact: null,
      has_primary_location: null,
      active_obligation_count: null,
      open_occurrence_count: null,
    }]);
    await expect(loadClient360Summary(clientId)).resolves.toEqual({
      projection: "commercial",
      serviceDeliveryEnabled: true,
      hasPrimaryContact: null,
      hasPrimaryLocation: null,
      currentServiceCount: 3,
      activeServiceCount: 2,
      activeObligationCount: null,
      openOccurrenceCount: null,
    });
  });

  it("accepts a Core-only projection only when every Service fact is null", async () => {
    arrange([{
      ...operational,
      service_delivery_enabled: false,
      current_service_count: null,
      active_service_count: null,
      active_obligation_count: null,
      open_occurrence_count: null,
    }]);
    await expect(loadClient360Summary(clientId)).resolves.toEqual({
      projection: "operational",
      serviceDeliveryEnabled: false,
      hasPrimaryContact: true,
      hasPrimaryLocation: false,
      currentServiceCount: null,
      activeServiceCount: null,
      activeObligationCount: null,
      openOccurrenceCount: null,
    });
  });

  it("coarsens an authorized missing Client to null", async () => {
    arrange([]);
    await expect(loadClient360Summary(clientId)).resolves.toBeNull();
  });

  it.each([
    { data: [{ ...operational, organization_id: organizationId }] },
    { data: [{ ...operational, projection: "unknown" }] },
    { data: [{ ...operational, current_service_count: -1 }] },
    { data: [{ ...operational, active_service_count: 4 }] },
    { data: [{ ...operational, open_occurrence_count: "1" }] },
    { data: [{ ...operational, projection: "commercial" }] },
    { data: [{ ...operational, service_delivery_enabled: false }] },
    { data: [operational, operational] },
  ])("fails closed for malformed or over-broad payload %#", async ({ data }) => {
    arrange(data);
    await expect(loadClient360Summary(clientId)).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects malformed identifiers before authority lookup", async () => {
    await expect(loadClient360Summary("not-a-client"))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    expect(mocks.getCurrentContext).not.toHaveBeenCalled();
  });

  it("preserves safe query error redaction", async () => {
    arrange(null, { message: "private client summary SQL failure" });
    const error = await loadClient360Summary(clientId).catch((value) => value);
    expect(error).toBeInstanceOf(ApplicationQueryError);
    expect(String(error)).not.toContain("private");
  });
});
