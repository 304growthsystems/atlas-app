import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import {
  loadManagedClientPortfolio,
  loadManagedClientPortfolioFocus,
} from "./managed-client-portfolio";

const itemKey = `msp1_${"a".repeat(64)}`;
const metadata = {
  evaluated_relationship_count: 2,
  evaluated_service_queue_count: 2,
  is_truncated: false,
  evaluation_complete: true,
};
const row = {
  item_key: itemKey,
  queue_code: "human_action_required",
  urgency_code: "overdue",
  responsibility_code: "provider_operator",
  managed_client_name: "Fictional Dental Group",
  client_name: "Downtown Practice",
  service_name: "Website Care",
  work_title: "Review weekly website health",
  reason: "Materialized Service work is 2 days overdue.",
  assigned_operator_name: "Pat Operator",
  scheduled_on: "2026-08-20",
  ...metadata,
};

function client(data: unknown, error: unknown = null) {
  return { rpc: vi.fn().mockResolvedValue({ data, error }) };
}

describe("managed client portfolio parser", () => {
  it("parses safe cross-client evidence and stable completeness metadata", async () => {
    const rpcClient = client([row, {
      ...row,
      item_key: `msp1_${"b".repeat(64)}`,
      queue_code: "upcoming",
      urgency_code: "upcoming",
      managed_client_name: "Fictional Auto Group",
      scheduled_on: "2026-08-25",
    }]);
    await expect(loadManagedClientPortfolio(rpcClient)).resolves.toMatchObject({
      evaluatedRelationshipCount: 2,
      evaluatedServiceQueueCount: 2,
      resultsComplete: true,
      items: [
        { managedClientName: "Fictional Dental Group", urgency: "overdue" },
        { managedClientName: "Fictional Auto Group", urgency: "upcoming" },
      ],
    });
    expect(rpcClient.rpc).toHaveBeenCalledWith("get_managed_client_portfolio", { p_limit: 100 });
  });

  it("accepts only an exact sentinel before making a healthy empty claim", async () => {
    const sentinel = Object.fromEntries(Object.keys(row).map((key) => [key, null]));
    Object.assign(sentinel, metadata);
    const result = await loadManagedClientPortfolio(client([sentinel]));
    expect(result).toEqual({
      items: [],
      evaluatedRelationshipCount: 2,
      evaluatedServiceQueueCount: 2,
      isTruncated: false,
      evaluationComplete: true,
      resultsComplete: true,
    });
  });

  it("keeps incomplete and truncated results explicitly non-complete", async () => {
    const result = await loadManagedClientPortfolio(client([{
      ...row,
      evaluation_complete: false,
      is_truncated: true,
    }]));
    expect(result.resultsComplete).toBe(false);
  });

  it.each([
    [{ ...row, managed_client_name: "private organization_id" }],
    [{ ...row, managed_client_name: "70000000-0000-4000-8000-000000000001" }],
    [{ ...row, queue_code: "waiting_on_client" }],
    [{ ...row, urgency_code: "recent" }],
    [{ ...row, item_key: "msp1_FORGED" }],
    [{ ...row, evaluation_complete: true, is_truncated: true }],
  ])("rejects unsafe or internally inconsistent rows", async (rows) => {
    await expect(loadManagedClientPortfolio(client(rows))).rejects.toThrow(
      "MANAGED_CLIENT_PORTFOLIO_QUERY_FAILED",
    );
  });

  it("parses one revalidated opaque focus without identifiers", async () => {
    const {
      evaluated_relationship_count: _relationships,
      evaluated_service_queue_count: _queues,
      is_truncated: _truncated,
      evaluation_complete: _complete,
      ...focusRow
    } = row;
    void _relationships;
    void _queues;
    void _truncated;
    void _complete;
    const rpcClient = client([{ ...focusRow, can_resolve: true, is_current: true }]);
    await expect(loadManagedClientPortfolioFocus(rpcClient, itemKey)).resolves.toMatchObject({
      itemKey,
      canResolve: true,
      isCurrent: true,
    });
    expect(rpcClient.rpc).toHaveBeenCalledWith("get_managed_client_portfolio_focus", {
      p_item_key: itemKey,
    });
  });
});
