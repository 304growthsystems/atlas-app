import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import {
  materializeServiceObligationOccurrencesAction,
  satisfyServiceObligationOccurrenceAction,
  waiveServiceObligationOccurrenceAction,
} from "./service-obligation-occurrence-actions";

const organizationId = "20000000-0000-4000-8000-000000000001";
const obligationId = "30000000-0000-4000-8000-000000000001";
const occurrenceId = "40000000-0000-4000-8000-000000000001";
const membershipId = "50000000-0000-4000-8000-000000000001";
const operationId = "60000000-0000-4000-8000-000000000001";
const timestamp = "2028-01-02T12:00:00.000Z";

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.context.mockResolvedValue({
    supabase: { rpc }, organizationId,
    membership: { id: membershipId, role: "owner", status: "active" },
  });
  return rpc;
}

describe("Service Obligation Occurrence Server Actions", () => {
  beforeEach(() => vi.clearAllMocks());

  it("materializes with default limit through exactly one RPC", async () => {
    const rpc = arrange([{
      created_occurrence_ids: [occurrenceId], created_count: 1,
      has_more: false, replayed: false,
    }]);
    await expect(materializeServiceObligationOccurrencesAction({
      operationId, serviceObligationId: obligationId,
    })).resolves.toMatchObject({ ok: true, materialization: {
      createdOccurrenceIds: [occurrenceId],
    } });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith(
      "materialize_service_obligation_occurrences",
      {
        p_org_id: organizationId,
        p_operation_id: operationId,
        p_service_obligation_id: obligationId,
        p_limit: 100,
      },
    );
  });

  it.each([
    [satisfyServiceObligationOccurrenceAction,
      "satisfy_service_obligation_occurrence", "  Completed manually.  ",
      "Completed manually."],
    [waiveServiceObligationOccurrenceAction,
      "waive_service_obligation_occurrence", "  Intentionally excused.  ",
      "Intentionally excused."],
  ] as const)("uses one strict resolution RPC %#", async (
    action, rpcName, inputSummary, canonicalSummary,
  ) => {
    const status = rpcName.startsWith("satisfy") ? "satisfied" : "waived";
    const rpc = arrange([{
      service_obligation_occurrence_id: occurrenceId,
      status,
      satisfied_at: status === "satisfied" ? timestamp : null,
      waived_at: status === "waived" ? timestamp : null,
      resolution_summary: canonicalSummary,
      replayed: false,
    }]);
    await expect(action({
      operationId, occurrenceId, summary: inputSummary,
    })).resolves.toMatchObject({ ok: true, resolution: { status } });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith(rpcName, {
      p_org_id: organizationId,
      p_occurrence_id: occurrenceId,
      p_operation_id: operationId,
      p_summary: canonicalSummary,
    });
  });

  it.each([
    [materializeServiceObligationOccurrencesAction,
      { operationId, serviceObligationId: obligationId, limit: 0 }],
    [materializeServiceObligationOccurrencesAction,
      { operationId, serviceObligationId: obligationId, limit: 201 }],
    [materializeServiceObligationOccurrencesAction,
      { operationId, serviceObligationId: obligationId, throughDate: "2028-01-01" }],
    [satisfyServiceObligationOccurrenceAction,
      { operationId, occurrenceId, summary: " " }],
    [waiveServiceObligationOccurrenceAction,
      { operationId, occurrenceId, summary: "<unsafe>" }],
    [waiveServiceObligationOccurrenceAction,
      { operationId, occurrenceId, summary: "Reason", actorRole: "owner" }],
  ] as const)("rejects invalid or authority-expanded input %#", async (
    action, input,
  ) => {
    await expect(action(input)).resolves.toEqual({
      ok: false, code: "SERVICE_OCCURRENCE_INVALID_INPUT",
    });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("rejects inherited and accessor-bearing browser input", async () => {
    const inherited = Object.assign(Object.create({ role: "owner" }), {
      operationId, occurrenceId, summary: "Done",
    });
    await expect(satisfyServiceObligationOccurrenceAction(inherited))
      .resolves.toEqual({
        ok: false, code: "SERVICE_OCCURRENCE_INVALID_INPUT",
      });
    const accessor = { operationId, occurrenceId, summary: "Excused" };
    Object.defineProperty(accessor, "operationId", {
      enumerable: true, get: () => operationId,
    });
    await expect(waiveServiceObligationOccurrenceAction(accessor))
      .resolves.toEqual({
        ok: false, code: "SERVICE_OCCURRENCE_INVALID_INPUT",
      });
  });

  it("preserves operation UUID and exact replay evidence", async () => {
    const rpc = arrange([{
      created_occurrence_ids: [], created_count: 0,
      has_more: false, replayed: true,
    }]);
    await expect(materializeServiceObligationOccurrencesAction({
      operationId, serviceObligationId: obligationId, limit: 200,
    })).resolves.toMatchObject({
      ok: true, materialization: { replayed: true },
    });
    expect(rpc.mock.calls[0][1].p_operation_id).toBe(operationId);
  });

  it("returns stable errors while redacting database details", async () => {
    arrange(null, {
      message: "SERVICE_OCCURRENCE_OPERATION_CONFLICT: private fingerprint",
    });
    await expect(satisfyServiceObligationOccurrenceAction({
      operationId, occurrenceId, summary: "Done",
    })).resolves.toEqual({
      ok: false, code: "SERVICE_OCCURRENCE_OPERATION_CONFLICT",
    });
    arrange(null, { message: "service_occurrence_secret_constraint" });
    await expect(waiveServiceObligationOccurrenceAction({
      operationId, occurrenceId, summary: "Excused",
    })).resolves.toEqual({
      ok: false, code: "SERVICE_OCCURRENCE_COMMAND_FAILED",
    });
  });
});
