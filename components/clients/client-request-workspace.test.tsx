// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  cancel: vi.fn(),
  record: vi.fn(),
  refresh: vi.fn(),
  resolve: vi.fn(),
  uuid: vi.fn(),
}));

vi.mock("@/app/client-request-actions", () => ({
  cancelClientRequestAction: mocks.cancel,
  recordClientRequestResponseAction: mocks.record,
  resolveClientRequestAction: mocks.resolve,
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: mocks.refresh }) }));

import {
  ClientRequestWorkspace,
  type ClientRequestWorkspaceModel,
} from "./client-request-workspace";

const requestKey = `msp1_${"a".repeat(64)}`;
const operationOne = "50000000-0000-4000-8000-000000000001";
const operationTwo = "50000000-0000-4000-8000-000000000002";

function request(overrides: Partial<ClientRequestWorkspaceModel> = {}): ClientRequestWorkspaceModel {
  return {
    requestKey,
    requestState: "requested",
    requestKind: "approval",
    title: "Approve homepage launch",
    instructions: "Confirm the final headline and launch date.",
    responseOutcome: null,
    responseNote: null,
    sensitivity: "standard",
    channel: "email",
    dueOn: "2026-08-28",
    requestedAt: "2026-08-23T13:00:00.000Z",
    updatedAt: "2026-08-23T13:00:00.000Z",
    requestVersion: 1,
    detailRedacted: false,
    canRecordResponse: true,
    canResolve: false,
    canCancel: false,
    ...overrides,
  };
}

function success(replayed = false, state: "received" | "resolved" | "canceled" = "received") {
  return {
    ok: true,
    request: {
      requestKey,
      state,
      version: 2,
      replayed,
    },
  };
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.uuid.mockReset();
  mocks.uuid.mockReturnValueOnce(operationOne).mockReturnValue(operationTwo);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.uuid);
  mocks.cancel.mockResolvedValue(success(false, "canceled"));
  mocks.record.mockResolvedValue(success());
  mocks.resolve.mockResolvedValue(success(false, "resolved"));
});

afterEach(() => {
  vi.restoreAllMocks();
  cleanup();
});

describe("ClientRequestWorkspace", () => {
  it("records kind-constrained Client response evidence", async () => {
    const user = userEvent.setup();
    render(<ClientRequestWorkspace request={request()} />);
    expect(screen.getByRole("option", { name: "Approved" })).toBeTruthy();
    expect(screen.queryByRole("option", { name: "Provided" })).toBeNull();
    await user.selectOptions(screen.getByLabelText("Response outcome"), "changes_requested");
    await user.type(screen.getByLabelText("Response note (optional)"), "  Update the launch date.  ");
    await user.click(screen.getByRole("button", { name: "Record response" }));
    expect(mocks.record).toHaveBeenCalledWith({
      operationId: operationOne,
      requestKey,
      responseOutcome: "changes_requested",
      responseNote: "Update the launch date.",
      expectedVersion: 1,
    });
    expect(mocks.refresh).toHaveBeenCalledOnce();
  });

  it("offers provider review only from received state", async () => {
    const user = userEvent.setup();
    render(<ClientRequestWorkspace request={request({
      requestState: "received",
      responseOutcome: "approved",
      responseNote: "Please proceed.",
      canRecordResponse: false,
      canResolve: true,
      canCancel: true,
    })} />);
    expect(screen.getByText("Please proceed.")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Record response" })).toBeNull();
    await user.click(screen.getByRole("button", { name: "Resolve request" }));
    expect(mocks.resolve).toHaveBeenCalledWith(expect.objectContaining({
      expectedVersion: 1,
    }));
  });

  it.each(["resolved", "canceled"] as const)("keeps %s evidence terminal and read-only", (state) => {
    render(<ClientRequestWorkspace request={request({
      requestState: state,
      responseOutcome: "approved",
      canRecordResponse: false,
      canResolve: false,
      canCancel: false,
    })} />);
    expect(screen.getByText(/recorded evidence is read-only/)).toBeTruthy();
    expect(screen.queryByRole("button")).toBeNull();
  });

  it("redacts restricted detail without inferring hidden evidence", () => {
    render(<ClientRequestWorkspace request={request({
      title: "Restricted request",
      instructions: null,
      requestState: "received",
      responseOutcome: "approved",
      responseNote: null,
      sensitivity: "restricted",
      detailRedacted: true,
      canRecordResponse: false,
    })} />);
    expect(screen.getByText("Request details are restricted")).toBeTruthy();
    expect(screen.getByText("Response detail is restricted.")).toBeTruthy();
    expect(document.body.textContent).not.toContain("Approved");
  });

  it("reuses an operation ID after failure and permanently locks after verified replay", async () => {
    mocks.resolve
      .mockResolvedValueOnce({ ok: false, code: "CLIENT_REQUEST_STALE_VERSION" })
      .mockResolvedValueOnce(success(true, "resolved"));
    const user = userEvent.setup();
    render(<ClientRequestWorkspace request={request({
      requestState: "received",
      responseOutcome: "approved",
      canRecordResponse: false,
      canResolve: true,
    })} />);
    const button = screen.getByRole("button", { name: "Resolve request" });
    await user.click(button);
    expect(await screen.findByText(/changed after it loaded/)).toBeTruthy();
    await user.click(button);
    expect(await screen.findByText(/safely replayed/)).toBeTruthy();
    expect(mocks.resolve.mock.calls.map((call) => call[0].operationId)).toEqual([
      operationOne,
      operationOne,
    ]);
    expect((button as HTMLButtonElement).disabled).toBe(true);
    await user.click(button);
    expect(mocks.resolve).toHaveBeenCalledTimes(2);
  });

  it("prevents same-tick double submit and locks every competing action while pending", async () => {
    let resolve!: (value: ReturnType<typeof success>) => void;
    mocks.resolve.mockReturnValue(new Promise((done) => { resolve = done; }));
    render(<ClientRequestWorkspace request={request({
      requestState: "received",
      responseOutcome: "approved",
      canRecordResponse: false,
      canResolve: true,
      canCancel: true,
    })} />);
    const resolveButton = screen.getByRole("button", { name: "Resolve request" });
    const cancelButton = screen.getByRole("button", { name: "Cancel request" });
    await act(async () => {
      fireEvent.click(resolveButton);
      fireEvent.click(resolveButton);
      fireEvent.click(cancelButton);
    });
    expect(mocks.resolve).toHaveBeenCalledOnce();
    expect((resolveButton as HTMLButtonElement).disabled).toBe(true);
    expect((cancelButton as HTMLButtonElement).disabled).toBe(true);
    resolve(success(false, "resolved"));
    expect((await screen.findByRole("status")).textContent).toContain("Client Request updated.");
  });

  it("contains refresh failure after authoritative success", async () => {
    mocks.refresh.mockImplementation(() => { throw new Error("refresh failed"); });
    const user = userEvent.setup();
    render(<ClientRequestWorkspace request={request({
      requestState: "received",
      responseOutcome: "approved",
      canRecordResponse: false,
      canResolve: true,
    })} />);
    const button = screen.getByRole("button", { name: "Resolve request" });
    await user.click(button);
    expect((await screen.findByRole("status")).textContent).toContain("Client Request updated.");
    expect((button as HTMLButtonElement).disabled).toBe(true);
  });

  it("rejects malformed success without terminal-locking or exposing its content", async () => {
    mocks.resolve
      .mockResolvedValueOnce({ ok: true, request: { replayed: false, internal: "sqlstate 42501" } })
      .mockResolvedValueOnce(success(false, "resolved"));
    const user = userEvent.setup();
    render(<ClientRequestWorkspace request={request({
      requestState: "received",
      responseOutcome: "approved",
      canRecordResponse: false,
      canResolve: true,
    })} />);
    const button = screen.getByRole("button", { name: "Resolve request" });
    await user.click(button);
    expect(await screen.findByText(/result could not be verified/)).toBeTruthy();
    expect(document.body.textContent).not.toContain("sqlstate");
    expect((button as HTMLButtonElement).disabled).toBe(false);
    await user.click(button);
    expect(mocks.resolve).toHaveBeenCalledTimes(2);
  });

  it("keeps opaque request and operation identifiers out of rendered markup", () => {
    const { container } = render(<ClientRequestWorkspace request={request()} />);
    expect(container.textContent).not.toContain(requestKey);
    expect(container.innerHTML).not.toContain(operationOne);
    expect(container.querySelector(".sm\\:grid-cols-2")).toBeTruthy();
  });
});
