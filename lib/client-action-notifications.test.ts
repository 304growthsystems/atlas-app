import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
const mocks = vi.hoisted(() => ({ context: vi.fn() }));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import {
  clientActionNotificationCommandFailure,
  executeClientActionNotificationTransition,
  loadClientActionNotifications,
  resolveClientActionNotificationDestination,
} from "./client-action-notifications";

const organizationId = "20000000-0000-4000-8000-000000000001";
const operationId = "30000000-0000-4000-8000-000000000001";
const notificationKey = `msp1_${"a".repeat(64)}`;
const destinationKey = `msp1_${"b".repeat(64)}`;
const correlationKey = `msp1_${"c".repeat(64)}`;
const base = {
  notification_key: notificationKey,
  family: "client_request_awaiting_response",
  notification_state: "unread",
  notification_version: 1,
  title: "Client Request needs your response",
  detail: "Open the existing Request to review and respond.",
  issued_at: "2026-08-28T14:30:00.000Z",
  destination_kind: "client_request",
  destination_key: destinationKey,
  correlation_key: correlationKey,
  evaluated_notification_count: 1,
  is_truncated: false,
  evaluation_complete: true,
};

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data: error ? null : data, error });
  mocks.context.mockResolvedValue({ organizationId, supabase: { rpc } });
  return rpc;
}

beforeEach(() => vi.clearAllMocks());

describe("Client action notification model", () => {
  it("strictly parses exact client, provider, and Report event projections", async () => {
    const rows = [base, {
      ...base,
      notification_key: `msp1_${"d".repeat(64)}`,
      correlation_key: `msp1_${"e".repeat(64)}`,
      family: "client_response_received",
      title: "Client response received",
      detail: "Open the existing Request to review and resolve the response.",
      evaluated_notification_count: 3,
    }, {
      ...base,
      notification_key: `msp1_${"f".repeat(64)}`,
      correlation_key: `msp1_${"1".repeat(64)}`,
      family: "finalized_report_available",
      title: "Client Service Report is ready",
      detail: "Open the finalized Report to review the latest delivery evidence.",
      destination_kind: "client_service_report",
      evaluated_notification_count: 3,
    }];
    rows[0] = { ...rows[0], evaluated_notification_count: 3 };
    const rpc = arrange(rows);
    await expect(loadClientActionNotifications()).resolves.toMatchObject({
      items: [
        { family: "client_request_awaiting_response", state: "unread", version: 1 },
        { family: "client_response_received" },
        { family: "finalized_report_available" },
      ],
      evaluatedNotificationCount: 3,
      isTruncated: false,
      evaluationComplete: true,
    });
    expect(rpc).toHaveBeenCalledWith("get_client_action_notifications", {
      p_selected_org_id: organizationId,
      p_limit: 50,
    });
  });

  it("accepts only the complete empty sentinel and does not call it workflow health", async () => {
    arrange([Object.fromEntries([
      ...Object.keys(base).slice(0, 10).map((key) => [key, null]),
      ["evaluated_notification_count", 0],
      ["is_truncated", false],
      ["evaluation_complete", true],
    ])]);
    await expect(loadClientActionNotifications()).resolves.toEqual({
      items: [], evaluatedNotificationCount: 0,
      isTruncated: false, evaluationComplete: true,
    });
  });

  it("accepts bounded truncation only when completeness is withheld", async () => {
    arrange([{ ...base,
      evaluated_notification_count: 2,
      is_truncated: true,
      evaluation_complete: false,
    }]);
    await expect(loadClientActionNotifications(1)).resolves.toMatchObject({
      items: [{ notificationKey }],
      evaluatedNotificationCount: 2,
      isTruncated: true,
      evaluationComplete: false,
    });
  });

  it.each([
    ["unexpected field", { ...base, organization_id: organizationId }],
    ["unsafe title", { ...base, title: "Request <script>" }],
    ["internal title", { ...base, title: `Request ${organizationId}` }],
    ["wrong family semantics", { ...base, family: "client_response_received" }],
    ["raw destination", { ...base, destination_key: organizationId }],
    ["false completeness", { ...base, evaluation_complete: false }],
  ])("fails closed for malformed projection: %s", async (_label, row) => {
    arrange([row]);
    await expect(loadClientActionNotifications()).rejects.toThrow(
      "APPLICATION_QUERY_FAILED",
    );
  });

  it("preserves exact command replay evidence", async () => {
    const rpc = arrange([{
      notification_key: notificationKey,
      notification_state: "read",
      notification_version: 2,
      replayed: true,
    }]);
    await expect(executeClientActionNotificationTransition({
      notificationKey, action: "read", operationId, expectedVersion: 1,
    })).resolves.toEqual({
      notificationKey, state: "read", version: 2, replayed: true,
    });
    expect(rpc).toHaveBeenCalledWith("transition_client_action_notification", {
      p_selected_org_id: organizationId,
      p_notification_key: notificationKey,
      p_action: "read",
      p_operation_id: operationId,
      p_expected_version: 1,
    });
  });

  it("resolves only an exact opaque destination", async () => {
    arrange([{
      notification_key: notificationKey,
      destination_kind: "client_service_report",
      destination_key: destinationKey,
    }]);
    await expect(resolveClientActionNotificationDestination(notificationKey))
      .resolves.toBe(`/client-service-reports?report=${destinationKey}`);
  });

  it("coarsens unknown database and provider failures", () => {
    expect(clientActionNotificationCommandFailure({
      message: `operation_id ${operationId} SQLSTATE secret`,
    })).toBe("CLIENT_ACTION_NOTIFICATION_COMMAND_FAILED");
    expect(clientActionNotificationCommandFailure({
      message: "CLIENT_ACTION_NOTIFICATION_STALE_VERSION private detail",
    })).toBe("CLIENT_ACTION_NOTIFICATION_STALE_VERSION");
  });
});
