import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ getCurrentContext: vi.fn(), rpc: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));

import {
  CommandCenterEvaluationError,
  loadCommandCenterEvaluation,
} from "@/lib/command-center-evaluation";

beforeEach(() => {
  mocks.rpc.mockReset().mockResolvedValue({
    data: [{
      evaluated_at: "2026-08-19T12:00:00+00:00",
      workflow_count: 0,
      service_count: 0,
      task_count: 0,
      evaluation_complete: true,
      no_visible_attention: true,
    }],
    error: null,
  });
  mocks.getCurrentContext.mockReset().mockResolvedValue({
    organizationId: "10000000-0000-4000-8000-000000000001",
    supabase: { rpc: mocks.rpc },
  });
});

describe("Command Center evaluation", () => {
  it("accepts one internally consistent single-statement evaluation", async () => {
    await expect(loadCommandCenterEvaluation()).resolves.toEqual({
      evaluatedAt: "2026-08-19T12:00:00.000Z",
      workflowCount: 0,
      serviceCount: 0,
      taskCount: 0,
      complete: true,
      noVisibleAttention: true,
    });
    expect(mocks.rpc).toHaveBeenCalledWith("get_command_center_evaluation", {
      p_org_id: "10000000-0000-4000-8000-000000000001",
      p_limit: 100,
    });
  });

  it("rejects an affirmative empty claim with rows or incomplete coverage", async () => {
    mocks.rpc.mockResolvedValue({
      data: [{
        evaluated_at: "2026-08-19T12:00:00+00:00",
        workflow_count: 1,
        service_count: 0,
        task_count: 0,
        evaluation_complete: true,
        no_visible_attention: true,
      }],
      error: null,
    });
    await expect(loadCommandCenterEvaluation()).rejects.toBeInstanceOf(
      CommandCenterEvaluationError,
    );
  });

  it("accepts the truncation sentinel for a non-default limit", async () => {
    mocks.rpc.mockResolvedValue({
      data: [{
        evaluated_at: "2026-08-19T12:00:00+00:00",
        workflow_count: 200,
        service_count: 0,
        task_count: 0,
        evaluation_complete: false,
        no_visible_attention: false,
      }],
      error: null,
    });
    await expect(loadCommandCenterEvaluation(199)).resolves.toMatchObject({
      workflowCount: 200,
      complete: false,
    });
  });

  it("redacts context and database failures", async () => {
    mocks.rpc.mockResolvedValue({ data: null, error: { message: "SQLSTATE secret" } });
    const error = await loadCommandCenterEvaluation().catch((caught) => caught);
    expect(error).toEqual(new CommandCenterEvaluationError());
    expect(String(error)).not.toContain("SQLSTATE");
  });
});
