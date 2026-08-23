import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

const mocks = vi.hoisted(() => ({ getCurrentContext: vi.fn() }));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));

import {
  clientActivityEvaluation,
  loadClientActivityTimeline,
} from "./client-activity";
import { ApplicationQueryError } from "./query";

const organizationId = "10000000-0000-4000-8000-000000000001";
const clientId = "20000000-0000-4000-8000-000000000001";
const activityKey = `act1_${"a".repeat(64)}`;
const requestKey = `msp1_${"b".repeat(64)}`;

const baseRow = {
  activity_key: activityKey,
  activity_kind: "client_request_created",
  summary_text: "Client Request created.",
  context_label: "Approve website copy",
  actor_category: "provider",
  occurred_at: "2028-01-02T15:30:00.000Z",
  destination_kind: "client_request",
  destination_key: requestKey,
  organization_timezone: "America/New_York",
  window_days: 30,
  evaluated_activity_count: 1,
  is_truncated: false,
  evaluation_complete: true,
};
const malformedPayloads: unknown[] = [
  [{ ...baseRow, organization_id: organizationId }],
  [{ ...baseRow, context_label: clientId }],
  [{ ...baseRow, summary_text: "operation_id leaked" }],
  [{ ...baseRow, destination_key: clientId }],
  [{ ...baseRow, activity_kind: "contact_created", destination_kind: "client_request" }],
  [{ ...baseRow, organization_timezone: "Not/A-Timezone" }],
  [{ ...baseRow, evaluated_activity_count: 51, is_truncated: false }],
  [{ ...baseRow, activity_key: "not-opaque" }],
  [{ ...baseRow, occurred_at: "January 2" }],
  [baseRow, baseRow],
];

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.getCurrentContext.mockResolvedValue({ organizationId, supabase: { rpc } });
  return rpc;
}

beforeEach(() => vi.clearAllMocks());

describe("Client activity timeline projection", () => {
  it("maps the exact browser-safe row and retains evaluation metadata", async () => {
    const rpc = arrange([baseRow]);
    const items = await loadClientActivityTimeline(clientId);

    expect(items).toEqual([{
      activityKey,
      kind: "client_request_created",
      summary: "Client Request created.",
      contextLabel: "Approve website copy",
      actorCategory: "provider",
      occurredAt: "2028-01-02T15:30:00.000Z",
      destination: { kind: "client_request", key: requestKey },
    }]);
    expect(clientActivityEvaluation(items)).toEqual({
      organizationTimezone: "America/New_York",
      windowDays: 30,
      evaluatedActivityCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    });
    expect(rpc).toHaveBeenCalledWith("get_client_activity_timeline", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_window_days: 30,
      p_limit: 50,
    });
  });

  it("accepts complete and timezone-incomplete zero-row sentinels without conflating them", async () => {
    const sentinel = {
      activity_key: null,
      activity_kind: null,
      summary_text: null,
      context_label: null,
      actor_category: null,
      occurred_at: null,
      destination_kind: null,
      destination_key: null,
      organization_timezone: "America/New_York",
      window_days: 90,
      evaluated_activity_count: 0,
      is_truncated: false,
      evaluation_complete: true,
    };
    arrange([sentinel]);
    const complete = await loadClientActivityTimeline(clientId, 90);
    expect(complete).toEqual([]);
    expect(clientActivityEvaluation(complete).evaluationComplete).toBe(true);

    arrange([{ ...sentinel, organization_timezone: null, evaluation_complete: false }]);
    const incomplete = await loadClientActivityTimeline(clientId, 90);
    expect(incomplete).toEqual([]);
    expect(clientActivityEvaluation(incomplete)).toEqual({
      organizationTimezone: null,
      windowDays: 90,
      evaluatedActivityCount: 0,
      isTruncated: false,
      evaluationComplete: false,
    });
  });

  it("accepts only consistent truncation metadata at the requested bound", async () => {
    arrange([{
      ...baseRow,
      evaluated_activity_count: 2,
      is_truncated: true,
      evaluation_complete: false,
    }]);
    const items = await loadClientActivityTimeline(clientId, 30, 1);
    expect(clientActivityEvaluation(items)).toMatchObject({
      evaluatedActivityCount: 2,
      isTruncated: true,
      evaluationComplete: false,
    });
  });

  it.each(malformedPayloads)(
    "fails closed for malformed or over-broad rows %#",
    async (data) => {
    arrange(data);
    await expect(loadClientActivityTimeline(clientId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    },
  );

  it("rejects out-of-order rows and inconsistent row metadata", async () => {
    const newer = {
      ...baseRow,
      activity_key: `act1_${"c".repeat(64)}`,
      activity_kind: "contact_created",
      context_label: "Client contact",
      occurred_at: "2028-01-03T15:30:00.000Z",
      destination_kind: null,
      destination_key: null,
      evaluated_activity_count: 2,
    };
    arrange([{ ...baseRow, evaluated_activity_count: 2 }, newer]);
    await expect(loadClientActivityTimeline(clientId))
      .rejects.toBeInstanceOf(ApplicationQueryError);

    arrange([newer, { ...baseRow, evaluated_activity_count: 3 }]);
    await expect(loadClientActivityTimeline(clientId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it.each([
    ["not-a-client", 30, 50],
    [clientId, 31, 50],
    [clientId, 30, 0],
    [clientId, 30, 51],
  ])("rejects invalid input before authority lookup", async (id, window, limit) => {
    await expect(loadClientActivityTimeline(
      id,
      window as 30,
      limit,
    )).rejects.toBeInstanceOf(ApplicationQueryError);
    expect(mocks.getCurrentContext).not.toHaveBeenCalled();
  });

  it("preserves safe query error redaction", async () => {
    arrange(null, { code: "XX000", message: "private SQL payload and raw UUID" });
    const error = await loadClientActivityTimeline(clientId).catch((value) => value);
    expect(error).toBeInstanceOf(ApplicationQueryError);
    expect(String(error)).not.toContain("private");
    expect(String(error)).not.toContain("UUID");
  });
});
