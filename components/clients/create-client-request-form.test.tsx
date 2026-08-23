// @vitest-environment jsdom

import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  create: vi.fn(),
  refresh: vi.fn(),
}));

vi.mock("@/app/client-request-actions", () => ({
  createClientRequestAction: mocks.create,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import { CreateClientRequestForm } from "./create-client-request-form";

describe("CreateClientRequestForm", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    vi.spyOn(globalThis.crypto, "randomUUID").mockReturnValue(
      "00000000-0000-4000-8000-000000000099",
    );
  });

  it("locks duplicate submission and reports authoritative success", async () => {
    let finish!: (value: unknown) => void;
    mocks.create.mockReturnValue(new Promise((resolve) => { finish = resolve; }));
    render(<CreateClientRequestForm
      clientId="00000000-0000-4000-8000-000000000001"
      owners={[{ id: "00000000-0000-4000-8000-000000000002", label: "Pat Owner" }]}
      contacts={[]}
    />);
    fireEvent.change(screen.getByLabelText("Safe title"), { target: { value: "Approve website copy" } });
    fireEvent.change(screen.getByLabelText("Instructions"), { target: { value: "Review through the agreed channel." } });
    const form = screen.getByRole("button", { name: "Create Client Request" }).closest("form")!;
    fireEvent.submit(form);
    fireEvent.submit(form);
    expect(mocks.create).toHaveBeenCalledTimes(1);
    finish({ ok: true, request: {
      requestKey: `msp1_${"a".repeat(64)}`,
      state: "requested", version: 1, replayed: false,
    } });
    await screen.findByText("Client Request created. It is now Waiting on Client.");
    expect(mocks.refresh).toHaveBeenCalledOnce();
  });

  it("fails closed when no eligible internal owner exists", async () => {
    render(<CreateClientRequestForm
      clientId="00000000-0000-4000-8000-000000000001"
      owners={[]}
      contacts={[]}
    />);
    expect(screen.getByText(/eligible internal owner is required/u)).toBeTruthy();
    await waitFor(() => expect(mocks.create).not.toHaveBeenCalled());
  });
});
