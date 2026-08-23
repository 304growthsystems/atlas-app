import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  focus: vi.fn(),
  managedContext: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
  useActionState: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});
vi.mock("node:crypto", () => ({
  randomUUID: () => "70000000-0000-4000-8000-000000000001",
}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("@/lib/managed-service", async (importOriginal) => ({
  ...await importOriginal<typeof import("@/lib/managed-service")>(),
  loadCurrentManagedServiceContext: mocks.managedContext,
}));
vi.mock("@/lib/managed-client-portfolio", async (importOriginal) => ({
  ...await importOriginal<typeof import("@/lib/managed-client-portfolio")>(),
  loadManagedClientPortfolioFocus: mocks.focus,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ManagedWorkPage from "./page";

const itemKey = `msp1_${"a".repeat(64)}`;

beforeEach(() => {
  vi.clearAllMocks();
  mocks.useActionState.mockReturnValue([{}, vi.fn(), false]);
  mocks.context.mockResolvedValue({ supabase: { rpc: vi.fn() } });
  mocks.managedContext.mockResolvedValue({
    providerName: "304 Growth Systems",
    clientName: "Fictional Dental Group",
    effectiveRole: "administrator",
    scopes: ["service_delivery"],
  });
  mocks.focus.mockResolvedValue({
    itemKey,
    queue: "human_action_required",
    urgency: "overdue",
    responsibility: "provider_operator",
    managedClientName: "Fictional Dental Group",
    clientName: "Downtown Practice",
    serviceName: "Website Care",
    workTitle: "Review weekly website health",
    reason: "Materialized Service work is overdue.",
    assignedOperatorName: "Pat Operator",
    scheduledOn: "2026-08-20",
    canResolve: true,
    isCurrent: true,
  });
});

describe("managed Portfolio focused work page", () => {
  it("renders the exact revalidated destination and both pending-locked outcomes", async () => {
    const html = renderToStaticMarkup(await ManagedWorkPage({ params: Promise.resolve({ itemKey }) }));
    for (const label of [
      "Fictional Dental Group", "Downtown Practice", "Website Care",
      "Review weekly website health", "Pat Operator", "Complete Service work",
      "Waive Service work", "A nonblank review note is required",
    ]) expect(html).toContain(label);
    expect(html).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i);

    mocks.useActionState.mockReturnValue([{}, vi.fn(), true]);
    const pending = renderToStaticMarkup(await ManagedWorkPage({ params: Promise.resolve({ itemKey }) }));
    expect(pending.match(/<button disabled=""/g)).toHaveLength(2);
    expect(pending.match(/Saving/g)).toHaveLength(2);
  });

  it("shows a safe unavailable surface without stale Client details", async () => {
    mocks.focus.mockResolvedValueOnce(null);
    const html = renderToStaticMarkup(await ManagedWorkPage({ params: Promise.resolve({ itemKey }) }));
    expect(html).toContain("This managed work item is unavailable");
    expect(html).not.toContain("Downtown Practice");
    expect(html).not.toContain("Website Care");
  });

  it("denies forged keys and direct provider context before focus reads", async () => {
    await expect(ManagedWorkPage({ params: Promise.resolve({ itemKey: "msp1_forged" }) }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.context).not.toHaveBeenCalled();

    mocks.managedContext.mockResolvedValueOnce(null);
    await expect(ManagedWorkPage({ params: Promise.resolve({ itemKey }) }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.focus).not.toHaveBeenCalled();
  });
});
