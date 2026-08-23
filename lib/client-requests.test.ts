import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import {
  clientRequestCommandFailure,
  executeCreateClientRequest,
  executeTransitionClientRequest,
  loadClientRequestAttention,
  loadClientRequestWorkspace,
  loadClientRequests360,
  loadManagedClientRequestPortfolio,
} from "./client-requests";

const organizationId = "20000000-0000-4000-8000-000000000001";
const clientId = "30000000-0000-4000-8000-000000000001";
const membershipId = "40000000-0000-4000-8000-000000000001";
const operationId = "50000000-0000-4000-8000-000000000001";
const requestKey = `msp1_${"a".repeat(64)}`;
const requestedAt = "2026-08-23T12:00:00.000Z";

const requestRow = {
  request_key: requestKey,
  request_state: "requested",
  request_kind: "approval",
  title: "Approve launch plan",
  instructions: "Review the final launch plan.",
  response_outcome: null,
  response_note: null,
  sensitivity: "standard",
  channel: "email",
  due_on: "2026-08-25",
  requested_at: requestedAt,
  updated_at: requestedAt,
  detail_redacted: false,
  evaluated_request_count: 1,
  is_truncated: false,
  evaluation_complete: true,
};

const attentionRow = {
  item_key: requestKey,
  queue_code: "waiting_on_client",
  urgency_code: "urgent",
  client_name: "Atlas Bakery",
  title: "Approve launch plan",
  reason: "Waiting on Client",
  due_on: "2026-08-22",
  detail_redacted: false,
  evaluated_request_count: 1,
  is_truncated: false,
  evaluation_complete: true,
};

const portfolioRow = {
  item_key: requestKey,
  queue_code: "human_review_required",
  urgency_code: "standard",
  managed_client_name: "North Region",
  client_name: "Atlas Bakery",
  title: "Approve launch plan",
  reason: "Client response requires human review",
  due_on: null,
  detail_redacted: false,
  evaluated_relationship_count: 2,
  evaluated_request_count: 1,
  is_truncated: false,
  evaluation_complete: true,
};

const focusRow = {
  request_key: requestKey,
  request_state: "requested",
  request_kind: "approval",
  title: "Approve launch plan",
  instructions: "Review the final launch plan.",
  response_outcome: null,
  response_note: null,
  sensitivity: "standard",
  channel: "email",
  due_on: "2026-08-25",
  requested_at: requestedAt,
  updated_at: requestedAt,
  request_version: 1,
  detail_redacted: false,
  can_record_response: true,
  can_resolve: false,
  can_cancel: true,
};

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.context.mockResolvedValue({
    organizationId,
    supabase: { rpc },
    membership: { id: membershipId, role: "owner", status: "active" },
  });
  return rpc;
}

describe("Client Request data contract", () => {
  beforeEach(() => vi.clearAllMocks());

  it("strictly parses the Client 360 projection without exposing raw IDs", async () => {
    const rpc = arrange([requestRow]);
    await expect(loadClientRequests360(clientId)).resolves.toEqual([{
      requestKey,
      state: "requested",
      kind: "approval",
      title: "Approve launch plan",
      instructions: "Review the final launch plan.",
      responseOutcome: null,
      responseNote: null,
      sensitivity: "standard",
      channel: "email",
      dueOn: "2026-08-25",
      requestedAt,
      updatedAt: requestedAt,
      detailRedacted: false,
      evaluatedRequestCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    }]);
    expect(rpc).toHaveBeenCalledWith("get_client_request_360", {
      p_org_id: organizationId, p_client_id: clientId, p_limit: 100,
    });
    expect(JSON.stringify(await loadClientRequests360(clientId)))
      .not.toMatch(/organizationId|membershipId|operationId/);
  });

  it("accepts the fixed restricted Client 360 projection", async () => {
    arrange([{ ...requestRow, sensitivity: "restricted", title: "Restricted request",
      instructions: null, response_note: null, detail_redacted: true }]);
    await expect(loadClientRequests360(clientId)).resolves.toMatchObject([{
      title: "Restricted request", instructions: null, detailRedacted: true,
    }]);
  });

  it("strictly parses Command Center attention and Portfolio rows", async () => {
    let rpc = arrange([attentionRow]);
    await expect(loadClientRequestAttention()).resolves.toMatchObject([{
      itemKey: requestKey, queue: "waiting_on_client", urgency: "urgent",
      clientName: "Atlas Bakery", evaluationComplete: true,
    }]);
    expect(rpc).toHaveBeenCalledWith("get_client_request_attention", {
      p_org_id: organizationId, p_limit: 100,
    });

    rpc = arrange([portfolioRow]);
    await expect(loadManagedClientRequestPortfolio()).resolves.toMatchObject([{
      itemKey: requestKey, queue: "human_review_required",
      managedClientName: "North Region", evaluatedRelationshipCount: 2,
    }]);
    expect(rpc).toHaveBeenCalledWith("get_managed_client_request_portfolio", {
      p_limit: 100,
    });
  });

  it("loads the exact workspace model for the selected Organization", async () => {
    const rpc = arrange([focusRow]);
    await expect(loadClientRequestWorkspace(requestKey)).resolves.toEqual({
      requestKey,
      requestState: "requested",
      requestKind: "approval",
      title: "Approve launch plan",
      instructions: "Review the final launch plan.",
      responseOutcome: null,
      responseNote: null,
      sensitivity: "standard",
      channel: "email",
      dueOn: "2026-08-25",
      requestedAt,
      updatedAt: requestedAt,
      requestVersion: 1,
      detailRedacted: false,
      canRecordResponse: true,
      canResolve: false,
      canCancel: true,
    });
    expect(rpc).toHaveBeenCalledWith("get_client_request_focus", {
      p_org_id: organizationId,
      p_request_key: requestKey,
    });
  });

  it("returns null for a current-authority focus miss", async () => {
    arrange([]);
    await expect(loadClientRequestWorkspace(requestKey)).resolves.toBeNull();
  });

  it("accepts a redacted focus without leaking outcome or detail", async () => {
    arrange([{
      ...focusRow,
      title: "Restricted request",
      instructions: null,
      sensitivity: "restricted",
      detail_redacted: true,
      can_record_response: false,
    }]);
    const result = await loadClientRequestWorkspace(requestKey);
    expect(result).toMatchObject({
      title: "Restricted request", instructions: null,
      responseOutcome: null, responseNote: null, detailRedacted: true,
    });
  });

  it.each([
    ["extra field", { ...focusRow, organization_id: organizationId }],
    ["wrong key", { ...focusRow, request_key: `msp1_${"b".repeat(64)}` }],
    ["unsafe detail", { ...focusRow, instructions: "operation_id" }],
    ["invalid requested capability", { ...focusRow, can_record_response: false }],
    ["invalid resolve capability", { ...focusRow, can_resolve: true }],
    ["redacted outcome leak", { ...focusRow, title: "Restricted request",
      instructions: null, detail_redacted: true, response_outcome: "approved",
      can_record_response: false }],
  ])("rejects malformed workspace evidence: %s", async (_label, row) => {
    arrange([row]);
    await expect(loadClientRequestWorkspace(requestKey))
      .rejects.toThrow("APPLICATION_QUERY_FAILED");
  });

  it("rejects malformed workspace keys and safely maps RPC failures", async () => {
    await expect(loadClientRequestWorkspace("msp1_bad"))
      .rejects.toThrow("APPLICATION_QUERY_FAILED");
    expect(mocks.context).not.toHaveBeenCalled();

    arrange(null, { message: `NOT_AUTHORIZED operation_id ${operationId}` });
    await expect(loadClientRequestWorkspace(requestKey))
      .rejects.toThrow("APPLICATION_QUERY_FAILED");
  });

  it.each([
    ["extra column", { ...requestRow, organization_id: organizationId }],
    ["unsafe title", { ...requestRow, title: "<script>" }],
    ["internal identifier", { ...requestRow, title: `Case ${membershipId}` }],
    ["bad state evidence", { ...requestRow, request_state: "received" }],
    ["inconsistent truncation", { ...requestRow, is_truncated: true }],
  ])("rejects malformed Client 360 evidence: %s", async (_label, row) => {
    arrange([row]);
    await expect(loadClientRequests360(clientId)).rejects.toThrow(
      "APPLICATION_QUERY_FAILED",
    );
  });

  it.each([
    ["wrong queue reason", { ...attentionRow, reason: "Review this" }],
    ["review marked urgent", { ...portfolioRow, urgency_code: "urgent" }],
    ["raw internal token", { ...attentionRow, title: "operation_id" }],
    ["extra column", { ...portfolioRow, assignment_id: membershipId }],
  ])("rejects malformed attention evidence: %s", async (_label, row) => {
    const portfolio = Object.hasOwn(row, "managed_client_name");
    arrange([row]);
    await expect(portfolio
      ? loadManagedClientRequestPortfolio()
      : loadClientRequestAttention()).rejects.toThrow("APPLICATION_QUERY_FAILED");
  });

  it("maps RPC failures and malformed cardinality to safe query failures", async () => {
    arrange(null, { message: `operation_id ${operationId}` });
    await expect(loadClientRequestAttention()).rejects.toThrow("APPLICATION_QUERY_FAILED");
    arrange([attentionRow, attentionRow]);
    await expect(loadClientRequestAttention(1)).rejects.toThrow("APPLICATION_QUERY_FAILED");
  });

  it("calls the exact create command and preserves replay evidence", async () => {
    const rpc = arrange([{
      request_key: requestKey, request_state: "requested",
      request_version: 1, replayed: true,
    }]);
    await expect(executeCreateClientRequest({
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
    })).resolves.toEqual({
      requestKey, state: "requested", version: 1, replayed: true,
    });
    expect(rpc).toHaveBeenCalledWith("create_client_request", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_kind: "approval",
      p_title: "Approve launch plan",
      p_instructions: "Review the final launch plan.",
      p_responsible_owner_membership_id: membershipId,
      p_client_contact_id: null,
      p_channel: "email",
      p_due_on: "2026-08-25",
      p_sensitivity: "standard",
      p_linked_task_id: null,
      p_source_system: null,
      p_source_reference: null,
      p_operation_id: operationId,
    });
  });

  it("calls the exact versioned transition command", async () => {
    const rpc = arrange([{
      request_key: requestKey, request_state: "received",
      request_version: 2, replayed: false,
    }]);
    await expect(executeTransitionClientRequest({
      requestKey,
      action: "record_response",
      responseOutcome: "approved",
      responseNote: "Approved for launch.",
      operationId,
      expectedVersion: 1,
    })).resolves.toMatchObject({ state: "received", version: 2, replayed: false });
    expect(rpc).toHaveBeenCalledWith("transition_client_request", {
      p_org_id: organizationId,
      p_request_key: requestKey,
      p_action: "record_response",
      p_response_outcome: "approved",
      p_response_note: "Approved for launch.",
      p_operation_id: operationId,
      p_expected_version: 1,
    });
  });

  it("exposes only stable command failures", () => {
    expect(clientRequestCommandFailure({ message: "CLIENT_REQUEST_STALE_VERSION secret" }))
      .toBe("CLIENT_REQUEST_STALE_VERSION");
    expect(clientRequestCommandFailure({ message: `SQL operation_id ${operationId}` }))
      .toBe("CLIENT_REQUEST_COMMAND_FAILED");
  });
});
