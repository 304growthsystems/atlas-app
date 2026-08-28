import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  transition: vi.fn(), destination: vi.fn(), failure: vi.fn(), revalidatePath: vi.fn(),
}));
vi.mock("server-only", () => ({}));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));
vi.mock("@/lib/client-action-notifications", async (loadOriginal) => {
  const original = await loadOriginal<typeof import("@/lib/client-action-notifications")>();
  return {
    ...original,
    executeClientActionNotificationTransition: mocks.transition,
    resolveClientActionNotificationDestination: mocks.destination,
    clientActionNotificationCommandFailure: mocks.failure,
  };
});

import {
  enterClientActionNotificationAction,
  transitionClientActionNotificationAction,
} from "./client-action-notification-actions";

const notificationKey = `msp1_${"a".repeat(64)}`;
const operationId = "30000000-0000-4000-8000-000000000001";
const organizationId = "20000000-0000-4000-8000-000000000001";

beforeEach(() => {
  vi.clearAllMocks();
  mocks.failure.mockReturnValue("CLIENT_ACTION_NOTIFICATION_COMMAND_FAILED");
});

describe("Client action notification Server Actions", () => {
  it("delegates an exact transition and refreshes only the inbox", async () => {
    mocks.transition.mockResolvedValue({
      notificationKey, state: "read", version: 2, replayed: false,
    });
    await expect(transitionClientActionNotificationAction({
      notificationKey, action: "read", operationId, expectedVersion: 1,
    })).resolves.toEqual({
      ok: true,
      notification: { notificationKey, state: "read", version: 2, replayed: false },
    });
    expect(mocks.transition).toHaveBeenCalledWith({
      notificationKey, action: "read", operationId, expectedVersion: 1,
    });
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/notifications");
  });

  it.each([
    null,
    { notificationKey: "bad", action: "read", operationId, expectedVersion: 1 },
    { notificationKey, action: "unread", operationId, expectedVersion: 1 },
    { notificationKey, action: "read", operationId, expectedVersion: 0 },
    { notificationKey, action: "read", operationId, expectedVersion: 1, role: "owner" },
    Object.assign({ notificationKey, action: "read", operationId, expectedVersion: 1 }, {
      [Symbol("organizationId")]: operationId,
    }),
  ])("rejects malformed or extra authority input without invoking PostgreSQL", async (input) => {
    await expect(transitionClientActionNotificationAction(input)).resolves.toEqual({
      ok: false, code: "CLIENT_ACTION_NOTIFICATION_INVALID_INPUT",
    });
    expect(mocks.transition).not.toHaveBeenCalled();
  });

  it("preserves stale behavior and redacts unknown failures", async () => {
    mocks.transition.mockRejectedValueOnce(new Error("CLIENT_ACTION_NOTIFICATION_STALE_VERSION private"));
    mocks.failure.mockReturnValueOnce("CLIENT_ACTION_NOTIFICATION_STALE_VERSION");
    await expect(transitionClientActionNotificationAction({
      notificationKey, action: "dismiss", operationId, expectedVersion: 1,
    })).resolves.toEqual({ ok: false, code: "CLIENT_ACTION_NOTIFICATION_STALE_VERSION" });
    expect(mocks.revalidatePath).not.toHaveBeenCalled();

    mocks.transition.mockRejectedValueOnce(new Error(`SQLSTATE operation_id ${operationId}`));
    mocks.failure.mockReturnValueOnce("CLIENT_ACTION_NOTIFICATION_COMMAND_FAILED");
    expect(JSON.stringify(await transitionClientActionNotificationAction({
      notificationKey, action: "dismiss", operationId, expectedVersion: 1,
    }))).not.toMatch(/sqlstate|operation_id|30000000/i);
  });

  it("returns a safe focused destination and revalidates switched context", async () => {
    mocks.destination.mockResolvedValue(`/client-requests/msp1_${"b".repeat(64)}`);
    await expect(enterClientActionNotificationAction({ notificationKey }))
      .resolves.toMatchObject({ ok: true });
    expect(mocks.destination).toHaveBeenCalledWith(notificationKey);
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/", "layout");
  });

  it("fails destination entry closed without leaking provider detail", async () => {
    mocks.destination.mockRejectedValue(new Error(`SQLSTATE ${organizationId}`));
    await expect(enterClientActionNotificationAction({ notificationKey }))
      .resolves.toEqual({ ok: false, message: "This notification is no longer available." });
  });
});
