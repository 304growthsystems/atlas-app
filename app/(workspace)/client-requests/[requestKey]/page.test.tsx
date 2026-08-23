import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  load: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));

vi.mock("server-only", () => ({}));
vi.mock("@/lib/client-requests", () => ({
  loadClientRequestWorkspace: mocks.load,
}));
vi.mock("@/components/clients/client-request-workspace", () => ({
  ClientRequestWorkspace: ({ request }: { request: { title: string } }) => (
    <article data-testid="client-request-workspace">{request.title}</article>
  ),
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ClientRequestPage from "./page";

const requestKey = `msp1_${"a".repeat(64)}`;
const request = {
  requestKey,
  requestState: "requested" as const,
  requestKind: "approval" as const,
  title: "Approve homepage launch",
  instructions: "Confirm the final headline and launch date.",
  responseOutcome: null,
  responseNote: null,
  sensitivity: "standard" as const,
  channel: "email" as const,
  dueOn: "2026-08-28",
  requestedAt: "2026-08-23T13:00:00.000Z",
  updatedAt: "2026-08-23T13:00:00.000Z",
  requestVersion: 1,
  detailRedacted: false,
  canRecordResponse: true,
  canResolve: false,
  canCancel: false,
};

beforeEach(() => {
  vi.clearAllMocks();
  mocks.load.mockResolvedValue(request);
});

describe("Client Request focused page", () => {
  it("loads the opaque route once and renders the focused workspace", async () => {
    const html = renderToStaticMarkup(await ClientRequestPage({
      params: Promise.resolve({ requestKey }),
    }));
    expect(mocks.load).toHaveBeenCalledOnce();
    expect(mocks.load).toHaveBeenCalledWith(requestKey);
    expect(html).toContain("Client collaboration");
    expect(html).toContain("Client Request");
    expect(html).toContain("Approve homepage launch");
    expect(html.replace(/<[^>]+>/g, "")).not.toContain(requestKey);
  });

  it("rejects malformed opaque keys before any read", async () => {
    await expect(ClientRequestPage({
      params: Promise.resolve({ requestKey: "msp1_forged" }),
    })).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.load).not.toHaveBeenCalled();
  });

  it("coarsens unavailable and failed reads to the same not-found boundary", async () => {
    mocks.load.mockResolvedValueOnce(null);
    await expect(ClientRequestPage({
      params: Promise.resolve({ requestKey }),
    })).rejects.toThrow("NEXT_NOT_FOUND");

    mocks.load.mockRejectedValueOnce(new Error("internal database detail"));
    await expect(ClientRequestPage({
      params: Promise.resolve({ requestKey }),
    })).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.notFound).toHaveBeenCalledTimes(2);
  });
});
