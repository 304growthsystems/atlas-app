import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  loadLeads: vi.fn(), loadAssignees: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/managed-leads", () => ({
  loadManagedLeads: mocks.loadLeads,
  loadManagedLeadAssignees: mocks.loadAssignees,
}));
vi.mock("@/components/pipeline/managed-lead-workspace", () => ({
  ManagedLeadWorkspace: ({ snapshot, assignees }: {
    snapshot: { leads: Array<{ businessName: string }> };
    assignees: Array<{ assigneeName: string }>;
  }) => <div>{snapshot.leads[0]?.businessName} / {assignees[0]?.assigneeName}</div>,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ManagedLeadsPage from "./page";

beforeEach(() => {
  vi.clearAllMocks();
  mocks.loadLeads.mockResolvedValue({
    leads: [{ businessName: "Atlas Dental" }],
    evaluatedLeadCount: 1, isTruncated: false, evaluationComplete: true,
  });
  mocks.loadAssignees.mockResolvedValue([{ assigneeName: "Pat Operator" }]);
});

describe("managed leads page", () => {
  it("loads both authoritative projections and renders the direct-route workspace", async () => {
    const html = renderToStaticMarkup(await ManagedLeadsPage());
    expect(html).toContain("Managed sales");
    expect(html).toContain("Lead Intake and Follow-Up");
    expect(html).toContain("Every lead has an owner and a next step");
    expect(html).toContain("Atlas Dental / Pat Operator");
    expect(mocks.loadLeads).toHaveBeenCalledOnce();
    expect(mocks.loadAssignees).toHaveBeenCalledOnce();
  });

  it.each(["lead projection", "assignee projection"])(
    "coarsens %s failures to the same not-found boundary",
    async (source) => {
      if (source === "lead projection") {
        mocks.loadLeads.mockRejectedValueOnce(new Error("private database detail"));
      } else {
        mocks.loadAssignees.mockRejectedValueOnce(new Error("private relationship detail"));
      }
      await expect(ManagedLeadsPage()).rejects.toThrow("NEXT_NOT_FOUND");
      expect(mocks.notFound).toHaveBeenCalledOnce();
    },
  );
});
