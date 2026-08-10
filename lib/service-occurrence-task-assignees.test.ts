import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn(), rpc: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import {
  loadServiceOccurrenceTaskAssignees,
  ServiceOccurrenceTaskAssigneeError,
} from "@/lib/service-occurrence-task-assignees";

const organizationId = "10000000-0000-4000-8000-000000000001";
const occurrenceId = "20000000-0000-4000-8000-000000000001";
const ownerMembershipId = "30000000-0000-4000-8000-000000000001";

beforeEach(() => {
  mocks.rpc.mockReset().mockResolvedValue({
    data: [{
      membership_id: ownerMembershipId,
      display_name: "Atlas Owner",
      role: "owner",
    }],
    error: null,
  });
  mocks.context.mockReset().mockResolvedValue({
    organizationId,
    membership: { id: ownerMembershipId, role: "owner" },
    supabase: { rpc: mocks.rpc },
  });
});

describe("service occurrence Task assignee loader", () => {
  it("uses trusted Organization context and the narrow safe RPC", async () => {
    await expect(loadServiceOccurrenceTaskAssignees(occurrenceId)).resolves.toEqual([{
      membershipId: ownerMembershipId,
      displayName: "Atlas Owner",
      role: "owner",
    }]);
    expect(mocks.rpc).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledWith(
      "get_service_occurrence_task_assignee_options",
      { p_org_id: organizationId, p_occurrence_id: occurrenceId },
    );
  });

  it("rejects callers outside Owner and Administrator before RPC", async () => {
    mocks.context.mockResolvedValue({
      organizationId,
      membership: { id: ownerMembershipId, role: "sales_manager" },
      supabase: { rpc: mocks.rpc },
    });
    await expect(loadServiceOccurrenceTaskAssignees(occurrenceId))
      .rejects.toBeInstanceOf(ServiceOccurrenceTaskAssigneeError);
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it.each([
    [{ membership_id: ownerMembershipId, display_name: "owner@example.com", role: "owner" }],
    [{ membership_id: ownerMembershipId, display_name: "Atlas Owner", role: "finance" }],
    [{ membership_id: ownerMembershipId, display_name: "Atlas Owner", role: "owner", user_id: occurrenceId }],
    [{ membership_id: ownerMembershipId, display_name: occurrenceId, role: "owner" }],
  ])("rejects unsafe or over-broad rows", async (data) => {
    mocks.rpc.mockResolvedValue({ data, error: null });
    await expect(loadServiceOccurrenceTaskAssignees(occurrenceId))
      .rejects.toBeInstanceOf(ServiceOccurrenceTaskAssigneeError);
  });

  it("rejects invalid occurrence IDs without loading trusted context", async () => {
    await expect(loadServiceOccurrenceTaskAssignees("not-a-uuid"))
      .rejects.toBeInstanceOf(ServiceOccurrenceTaskAssigneeError);
    expect(mocks.context).not.toHaveBeenCalled();
    expect(mocks.rpc).not.toHaveBeenCalled();
  });
});
