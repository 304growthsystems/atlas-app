import { describe, expect, it } from "vitest";
import {
  CampaignProductionCloseoutValidationError,
  buildCampaignProductionCloseoutViewModel,
  validateCampaignProductionCloseoutResult,
} from "./campaign-production-closeout";

const campaignId = "a5000000-0000-4000-8000-000000000001";
const base = {
  campaign_id: campaignId,
  campaign_status: "sent_to_printer",
  package_integrity_verified: true,
  submission_present: true,
  fulfillment_present: false,
  fulfillment_kind: null,
  occurred_at: null,
  actual_quantity: null,
  confirmation_source: null,
  evidence_reference: null,
  discrepancy_note: null,
  recorded_by_display_name: null,
  completion_present: false,
  completed_at: null,
  completed_by_display_name: null,
  confirmed_placement_count: 2,
  completed_placement_count: 0,
};

describe("campaign production closeout view model", () => {
  it("accepts the exact pre-fulfillment state", () => {
    const model = buildCampaignProductionCloseoutViewModel(
      validateCampaignProductionCloseoutResult(base, campaignId),
    );
    expect(model).toMatchObject({ campaignId, campaignStatus: "sent_to_printer", fulfillment: { present: false } });
  });

  it("accepts immutable fulfillment and completion evidence", () => {
    const row = {
      ...base, campaign_status: "completed", fulfillment_present: true,
      fulfillment_kind: "mailed", occurred_at: "2026-09-01T12:00:00Z",
      actual_quantity: 1000, confirmation_source: "Mail house manifest",
      evidence_reference: "DROP-42", discrepancy_note: null,
      recorded_by_display_name: "Morgan Lee", completion_present: true,
      completed_at: "2026-09-01T13:00:00Z", completed_by_display_name: "Alex Kim",
      confirmed_placement_count: 0, completed_placement_count: 2,
    };
    const model = buildCampaignProductionCloseoutViewModel(
      validateCampaignProductionCloseoutResult(row, campaignId),
    );
    expect(model.fulfillment).toMatchObject({ kind: "mailed", evidenceReference: "DROP-42" });
    expect(model.completion).toMatchObject({ present: true, completedByDisplayName: "Alex Kim" });
    expect(JSON.stringify(model)).not.toMatch(/organization_id|operation_id|package_id|sha256|storage/i);
  });

  it.each([
    { ...base, operation_id: "secret" },
    { ...base, fulfillment_present: true },
    { ...base, campaign_id: "foreign" },
    { ...base, package_integrity_verified: "true" },
    Object.assign(Object.create({ organization_id: "secret" }), base),
  ])("rejects malformed or over-broad rows", (value) => {
    expect(() => validateCampaignProductionCloseoutResult(value, campaignId))
      .toThrow(CampaignProductionCloseoutValidationError);
  });
});
