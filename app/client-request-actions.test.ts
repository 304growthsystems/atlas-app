import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  createClient: vi.fn(),
  redirect: vi.fn((path: string) => { throw new Error(`NEXT_REDIRECT:${path}`); }),
  revalidatePath: vi.fn(),
}));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("@/lib/supabase/server", () => ({ createClient: mocks.createClient }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));
vi.mock("next/navigation", () => ({ redirect: mocks.redirect }));

import {
  cancelClientRequestAction,
  createClientRequestAction,
  enterManagedClientRequestPortfolioItem,
  recordClientRequestResponseAction,
  resolveClientRequestAction,
} from "./client-request-actions";

const organizationId = "20000000-0000-4000-8000-000000000001";
const clientId = "30000000-0000-4000-8000-000000000001";
const membershipId = "40000000-0000-4000-8000-000000000001";
const operationId = "50000000-0000-4000-8000-000000000001";
const requestKey = `msp1_${"a".repeat(64)}`;

const commandRow = {
  request_key: requestKey,
  request_state: "requested",
  request_version: 1,
  replayed: false,
};

const createInput = {
  clientId,
  kind: "approval",
  title: "Approve launch plan",
  instructions: "Review the final launch plan.",
  responsibleOwnerMembershipId: membershipId,
  clientContactId: null,
  channel: "email",
  dueOn: "2026-08-25",
  sensitivity: "standard",
  linkedTaskId: null,
  sourceSystem: null,
  sourceReference: null,
  operationId,
} as const;

function arrangeCommand(data: unknown = [commandRow], error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data: error ? null : data, error });
  mocks.context.mockResolvedValue({
    organizationId,
    supabase: { rpc },
    membership: { id: membershipId, role: "owner", status: "active" },
  });
  return rpc;
}

function arrangeEntry(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data: error ? null : data, error });
  mocks.createClient.mockResolvedValue({ rpc });
  return rpc;
}

describe("Client Request actions", () => {
  beforeEach(() => vi.clearAllMocks());

  it("normalizes and creates through the exact authoritative RPC", async () => {
    const rpc = arrangeCommand();
    await expect(createClientRequestAction({
      ...createInput,
      title: "  Approve \u212B launch  ",
      sourceSystem: "  CRM.Sync  ",
      sourceReference: "  request-42  ",
    })).resolves.toEqual({
      ok: true,
      request: { requestKey, state: "requested", version: 1, replayed: false },
    });
    expect(rpc).toHaveBeenCalledWith("create_client_request", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_kind: "approval",
      p_title: "Approve \u00c5 launch",
      p_instructions: "Review the final launch plan.",
      p_responsible_owner_membership_id: membershipId,
      p_client_contact_id: null,
      p_channel: "email",
      p_due_on: "2026-08-25",
      p_sensitivity: "standard",
      p_linked_task_id: null,
      p_source_system: "crm.sync",
      p_source_reference: "request-42",
      p_operation_id: operationId,
    });
    expect(mocks.revalidatePath.mock.calls).toEqual([
      ["/clients"], ["/client-home"], ["/dashboard"], ["/managed-portfolio"],
    ]);
  });

  it("counts normalized Unicode code points rather than UTF-16 units", async () => {
    arrangeCommand();
    await expect(createClientRequestAction({
      ...createInput, instructions: "\ud83d\ude80".repeat(4_000),
    })).resolves.toMatchObject({ ok: true });
    expect(mocks.context).toHaveBeenCalledTimes(1);

    vi.clearAllMocks();
    await expect(createClientRequestAction({
      ...createInput, instructions: "\ud83d\ude80".repeat(4_001),
    })).resolves.toEqual({ ok: false, code: "CLIENT_REQUEST_INVALID_INPUT" });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it.each([
    ["blank required instructions", { ...createInput, instructions: "  " }],
    ["unsafe title", { ...createInput, title: "<approve>" }],
    ["Unicode format control", { ...createInput, title: "Approve\u200bnow" }],
    ["secret-bearing note", { ...createInput, instructions: "api_key=sk_test_1234567890123456" }],
    ["control is not silently trimmed", { ...createInput, title: "\tApprove\t" }],
    ["unpaired source", { ...createInput, sourceSystem: "crm", sourceReference: null }],
    ["extra authority", { ...createInput, actorRole: "owner" }],
    ["malformed owner", { ...createInput, responsibleOwnerMembershipId: requestKey }],
  ])("rejects invalid browser input without invoking authority: %s", async (_label, input) => {
    await expect(createClientRequestAction(input)).resolves.toEqual({
      ok: false, code: "CLIENT_REQUEST_INVALID_INPUT",
    });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("records a response with version evidence and preserves replay", async () => {
    const rpc = arrangeCommand([{
      ...commandRow, request_state: "received", request_version: 2, replayed: true,
    }]);
    await expect(recordClientRequestResponseAction({
      requestKey,
      responseOutcome: "approved",
      responseNote: "  Approved.  ",
      operationId,
      expectedVersion: 1,
    })).resolves.toMatchObject({
      ok: true, request: { state: "received", version: 2, replayed: true },
    });
    expect(rpc).toHaveBeenCalledWith("transition_client_request", {
      p_org_id: organizationId,
      p_request_key: requestKey,
      p_action: "record_response",
      p_response_outcome: "approved",
      p_response_note: "Approved.",
      p_operation_id: operationId,
      p_expected_version: 1,
    });
  });

  it.each([
    [resolveClientRequestAction, "resolve_request", "resolved"],
    [cancelClientRequestAction, "cancel_request", "canceled"],
  ] as const)("runs the narrow terminal action %s", async (action, rpcAction, state) => {
    const rpc = arrangeCommand([{
      ...commandRow, request_state: state, request_version: 2,
    }]);
    await expect(action({ requestKey, operationId, expectedVersion: 1 }))
      .resolves.toMatchObject({ ok: true, request: { state } });
    expect(rpc).toHaveBeenCalledWith("transition_client_request", {
      p_org_id: organizationId,
      p_request_key: requestKey,
      p_action: rpcAction,
      p_response_outcome: null,
      p_response_note: null,
      p_operation_id: operationId,
      p_expected_version: 1,
    });
  });

  it("preserves stale-version behavior and redacts unknown database detail", async () => {
    arrangeCommand(null, { message: "CLIENT_REQUEST_STALE_VERSION private" });
    await expect(resolveClientRequestAction({ requestKey, operationId, expectedVersion: 1 }))
      .resolves.toEqual({ ok: false, code: "CLIENT_REQUEST_STALE_VERSION" });
    expect(mocks.revalidatePath).not.toHaveBeenCalled();

    arrangeCommand(null, { message: `operation_id ${operationId} SQLSTATE 99999` });
    await expect(resolveClientRequestAction({ requestKey, operationId, expectedVersion: 1 }))
      .resolves.toEqual({ ok: false, code: "CLIENT_REQUEST_COMMAND_FAILED" });
  });

  it("enters a current Request through the item-bound authoritative RPC", async () => {
    const rpc = arrangeEntry([{
      item_key: requestKey, destination_kind: "client_request",
    }]);
    const formData = new FormData();
    formData.set("itemKey", requestKey);
    await expect(enterManagedClientRequestPortfolioItem({}, formData))
      .rejects.toThrow(`NEXT_REDIRECT:/client-requests/${requestKey}`);
    expect(rpc).toHaveBeenCalledWith(
      "enter_managed_client_request_portfolio_item",
      { p_item_key: requestKey },
    );
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/", "layout");
  });

  it.each([
    ["malformed key", "msp1_bad", null],
    ["wrong returned key", requestKey, [{ item_key: `msp1_${"b".repeat(64)}`,
      destination_kind: "client_request" }]],
    ["wrong destination", requestKey, [{ item_key: requestKey,
      destination_kind: "managed_service_work" }]],
    ["extra field", requestKey, [{ item_key: requestKey,
      destination_kind: "client_request", organization_id: organizationId }]],
  ])("fails closed for Portfolio entry: %s", async (_label, submitted, data) => {
    if (data !== null) arrangeEntry(data);
    const formData = new FormData();
    formData.set("itemKey", submitted);
    await expect(enterManagedClientRequestPortfolioItem({}, formData)).resolves.toEqual({
      message: "This Client Request is no longer available. Refresh the Portfolio and try again.",
    });
    expect(mocks.redirect).not.toHaveBeenCalled();
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    if (data === null) expect(mocks.createClient).not.toHaveBeenCalled();
  });
});
