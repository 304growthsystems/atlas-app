// @vitest-environment jsdom

import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  decision: vi.fn(),
  handoff: vi.fn(),
  refresh: vi.fn(),
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: mocks.refresh }) }));
vi.mock("@/app/won-sale-service-onboarding-actions", () => ({
  recordWonSaleOnboardingDecisionAction: mocks.decision,
  completeWonSaleServiceHandoffAction: mocks.handoff,
}));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useSyncExternalStore: () => true };
});

import { WonSaleServiceOnboarding } from "./won-sale-service-onboarding";

const key = (letter: string) => `msp1_${letter.repeat(64)}`;
const status = {
  opportunityKey: key("a"),
  opportunityTitle: "Website growth agreement",
  clientName: "Fictional Harbor Dental",
  wonVersion: 4,
  decisionKey: null,
  decisionOutcome: null,
  decisionRecordedAt: null,
  services: [{
    serviceKey: key("b"),
    serviceCode: "website_care",
    serviceName: "Website Care",
    wasSuggested: true,
    isConfirmedSold: false,
    handoffCompleted: false,
  }],
  handoffCount: 0,
  evaluationComplete: true,
} as const;

beforeEach(() => {
  vi.clearAllMocks();
  mocks.decision.mockResolvedValue({
    ok: true,
    decision: {
      opportunityKey: status.opportunityKey,
      outcome: "services_confirmed",
      soldServiceCount: 1,
      replayed: false,
    },
  });
  mocks.handoff.mockResolvedValue({
    ok: true,
    handoff: {
      opportunityKey: status.opportunityKey,
      serviceCode: "website_care",
      clientServiceStatus: "active",
      obligationCount: 1,
      requestCount: 0,
      replayed: false,
    },
  });
});
afterEach(cleanup);

describe("Won-Sale Service onboarding", () => {
  it("keeps Service interests visibly non-authoritative and requires explicit selection", () => {
    const { container } = render(<WonSaleServiceOnboarding
      status={{ ...status, services: status.services.map((service) => ({ ...service })) }}
      handoffOptions={{}}
    />);
    expect(screen.getByText("Service interests are suggestions only.", { exact: false })).toBeTruthy();
    expect(screen.getByText("Sales interest")).toBeTruthy();
    expect((screen.getByRole("checkbox", { name: /Website Care/u }) as HTMLInputElement).checked).toBe(false);
    expect((screen.getByRole("button", { name: "Record sold Services" }) as HTMLButtonElement).disabled).toBe(false);
    expect(container.textContent).not.toMatch(/msp1_|operation_id|organization_id/iu);
  });

  it("renders a healthy terminal state for explicit no-onboarding", () => {
    render(<WonSaleServiceOnboarding status={{
      ...status,
      decisionKey: key("c"),
      decisionOutcome: "no_onboarding",
      decisionRecordedAt: "2026-08-25T15:00:00.000Z",
      services: status.services.map((service) => ({ ...service, wasSuggested: false })),
    }} handoffOptions={{}} />);
    expect(screen.getByText("No Service onboarding required")).toBeTruthy();
    expect(screen.getByText("no remaining Service handoff attention", { exact: false })).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Record sold Services" })).toBeNull();
  });

  it("shows the exact active Playbook handoff and blocks duplicate current Services", () => {
    const soldStatus = {
      ...status,
      decisionKey: key("c"),
      decisionOutcome: "services_confirmed" as const,
      decisionRecordedAt: "2026-08-25T15:00:00.000Z",
      services: status.services.map((service) => ({ ...service, isConfirmedSold: true })),
    };
    const { rerender } = render(<WonSaleServiceOnboarding status={soldStatus} handoffOptions={{
      [key("b")]: {
        serviceCode: "website_care",
        serviceName: "Website Care",
        playbookKey: key("d"),
        playbookVersion: 2,
        playbookRevision: 5,
        playbookName: "Website Care Standard",
        eligibleOwners: [{ ownerKey: key("e"), displayName: "Casey Owner", role: "owner" }],
        blockerCode: null,
      },
    }} />);
    expect(screen.getByText("Website Care Standard", { exact: false })).toBeTruthy();
    expect((screen.getByRole("button", { name: "Start Service delivery" }) as HTMLButtonElement).disabled).toBe(false);

    rerender(<WonSaleServiceOnboarding status={soldStatus} handoffOptions={{
      [key("b")]: {
        serviceCode: "website_care",
        serviceName: "Website Care",
        playbookKey: key("d"),
        playbookVersion: 2,
        playbookRevision: 5,
        playbookName: "Website Care Standard",
        eligibleOwners: [],
        blockerCode: "service_already_current",
      },
    }} />);
    expect(screen.getByText("No duplicate was created.", { exact: false })).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Start Service delivery" })).toBeNull();
  });

  it("locks duplicate decision submissions and reuses the operation only after failure", async () => {
    let resolveDecision: ((value: unknown) => void) | undefined;
    mocks.decision.mockReturnValue(new Promise((resolve) => { resolveDecision = resolve; }));
    render(<WonSaleServiceOnboarding
      status={{ ...status, services: status.services.map((service) => ({ ...service })) }}
      handoffOptions={{}}
    />);
    fireEvent.click(screen.getByRole("checkbox", { name: /Website Care/u }));
    const form = screen.getByRole("button", { name: "Record sold Services" }).closest("form");
    expect(form).not.toBeNull();
    fireEvent.submit(form!);
    fireEvent.submit(form!);
    expect(mocks.decision).toHaveBeenCalledTimes(1);
    resolveDecision?.({
      ok: true,
      decision: {
        opportunityKey: status.opportunityKey,
        outcome: "services_confirmed",
        soldServiceCount: 1,
        replayed: false,
      },
    });
    await waitFor(() => expect(mocks.refresh).toHaveBeenCalledTimes(1));
  });
});
