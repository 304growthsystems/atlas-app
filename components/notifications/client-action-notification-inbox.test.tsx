// @vitest-environment jsdom

import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  enter: vi.fn(), transition: vi.fn(), push: vi.fn(), refresh: vi.fn(),
}));
vi.mock("@/app/client-action-notification-actions", () => ({
  enterClientActionNotificationAction: mocks.enter,
  transitionClientActionNotificationAction: mocks.transition,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: mocks.push, refresh: mocks.refresh }),
}));

import { ClientActionNotificationInboxView } from "./client-action-notification-inbox";

const notificationKey = `msp1_${"a".repeat(64)}`;
const destinationKey = `msp1_${"b".repeat(64)}`;
const item = {
  notificationKey,
  family: "client_request_awaiting_response" as const,
  state: "unread" as const,
  version: 1,
  title: "Client Request needs your response",
  detail: "Open the existing Request to review and respond.",
  issuedAt: "2026-08-28T14:30:00.000Z",
};
const inbox = {
  items: [item], evaluatedNotificationCount: 1,
  isTruncated: false, evaluationComplete: true as const,
};

beforeEach(() => {
  vi.clearAllMocks();
  vi.stubGlobal("crypto", { randomUUID: () => "30000000-0000-4000-8000-000000000001" });
});
afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

describe("Client action notification inbox", () => {
  it("states the empty inbox without claiming workflow health", () => {
    render(<ClientActionNotificationInboxView inbox={{
      items: [], evaluatedNotificationCount: 0,
      isTruncated: false, evaluationComplete: true,
    }} />);
    expect(screen.getByRole("heading", { name: "No current notifications" })).toBeTruthy();
    expect(screen.getByText(/not a complete workflow-health claim/i)).toBeTruthy();
    expect(screen.queryByText(/no current attention required/i)).toBeNull();
  });

  it("renders only safe awareness copy and no source identifiers", () => {
    const { container } = render(<ClientActionNotificationInboxView inbox={inbox} />);
    expect(screen.getByRole("heading", { name: item.title })).toBeTruthy();
    expect(screen.getByText("Unread")).toBeTruthy();
    expect(screen.getByText(/does not complete its underlying work/i)).toBeTruthy();
    expect(container.textContent).not.toContain(notificationKey);
    expect(container.textContent).not.toContain(destinationKey);
  });

  it("locks a double read submission and applies the terminal result", async () => {
    let release!: (value: unknown) => void;
    mocks.transition.mockReturnValue(new Promise((resolve) => { release = resolve; }));
    render(<ClientActionNotificationInboxView inbox={inbox} />);
    const button = screen.getByRole("button", { name: "Mark read" });
    fireEvent.click(button);
    fireEvent.click(button);
    expect(mocks.transition).toHaveBeenCalledTimes(1);
    expect((button as HTMLButtonElement).disabled).toBe(true);
    release({
      ok: true,
      notification: { notificationKey, state: "read", version: 2, replayed: false },
    });
    await waitFor(() => expect(screen.getByText("Read")).toBeTruthy());
    expect(screen.queryByRole("button", { name: "Mark read" })).toBeNull();
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
  });

  it("dismisses awareness without claiming the Request was completed", async () => {
    mocks.transition.mockResolvedValue({
      ok: true,
      notification: { notificationKey, state: "dismissed", version: 2, replayed: false },
    });
    render(<ClientActionNotificationInboxView inbox={inbox} />);
    fireEvent.click(screen.getByRole("button", { name: "Dismiss" }));
    await waitFor(() => expect(screen.getByRole("heading", {
      name: "No current notifications",
    })).toBeTruthy());
    expect(screen.getByText(/not a complete workflow-health claim/i)).toBeTruthy();
  });

  it("opens only the server-resolved opaque destination", async () => {
    mocks.enter.mockResolvedValue({
      ok: true, destination: `/client-requests/${destinationKey}`,
    });
    render(<ClientActionNotificationInboxView inbox={inbox} />);
    fireEvent.click(screen.getByRole("button", { name: "Open source" }));
    await waitFor(() => expect(mocks.push).toHaveBeenCalledWith(
      `/client-requests/${destinationKey}`,
    ));
  });
});
