import { describe, expect, it } from "vitest";
import {
  buildCampaignProductionReadinessViewModel,
  type CampaignProductionReadinessRawRow,
} from "./campaign-production-readiness";

const campaignId = "10000000-0000-4000-8000-000000000001";

function readyRow(
  overrides: Partial<CampaignProductionReadinessRawRow> = {},
): CampaignProductionReadinessRawRow {
  return {
    campaign_id: campaignId,
    campaign_status: "proofing",
    configured_slot_count: 2,
    actual_slot_count: 2,
    eligible_placement_count: 2,
    artwork_ready_placement_count: 2,
    financially_satisfied_placement_count: 2,
    composition_ready: true,
    artwork_ready: true,
    financial_ready: true,
    overall_ready: true,
    evidence_conflict_detected: false,
    blocker_code: null,
    released: false,
    released_at: null,
    ...overrides,
  };
}

describe("buildCampaignProductionReadinessViewModel", () => {
  it("builds the fully ready model with exact count preservation", () => {
    const model = buildCampaignProductionReadinessViewModel(readyRow());

    expect(model).toMatchObject({
      campaignId,
      campaignStatus: "proofing",
      counts: {
        configuredSlots: 2,
        actualSlots: 2,
        eligiblePlacements: 2,
        artworkReadyPlacements: 2,
        financiallyReadyPlacements: 2,
      },
      composition: { ready: true },
      artwork: { ready: true },
      financial: { ready: true },
      overallReady: true,
      evidenceConflictDetected: false,
      blocker: { code: null, label: null, explanation: null },
      released: { present: false, releasedAt: null, releasedAtDisplay: null },
    });
  });

  it("maps a composition blocker to concise operational copy", () => {
    const model = buildCampaignProductionReadinessViewModel(readyRow({
      composition_ready: false,
      artwork_ready: false,
      financial_ready: false,
      overall_ready: false,
      blocker_code: "slot_not_ready",
    }));

    expect(model.blocker).toEqual({
      code: "slot_not_ready",
      label: "Slots not ready",
      explanation: "One or more production slots are not finalized.",
    });
  });

  it("maps artwork incomplete and conflict blockers without evidence details", () => {
    const incomplete = buildCampaignProductionReadinessViewModel(readyRow({
      artwork_ready: false,
      overall_ready: false,
      blocker_code: "artwork_not_ready",
    }));
    const conflict = buildCampaignProductionReadinessViewModel(readyRow({
      artwork_ready: false,
      overall_ready: false,
      evidence_conflict_detected: true,
      blocker_code: "artwork_conflict",
    }));

    expect(incomplete.blocker.explanation).toBe(
      "One or more finalized Placements still need print-ready artwork.",
    );
    expect(conflict.blocker.explanation).toBe(
      "Artwork evidence could not be verified safely.",
    );
  });

  it.each([
    ["financial_requirement_missing", "One or more Placements do not yet have a payment requirement."],
    ["financial_unsatisfied", "One or more payment requirements are not yet satisfied."],
    ["financial_conflict", "Financial readiness evidence could not be verified safely."],
  ] as const)("maps the precise %s blocker safely", (code, explanation) => {
    const model = buildCampaignProductionReadinessViewModel(readyRow({
      financial_ready: false,
      overall_ready: false,
      blocker_code: code,
    }));

    expect(model.blocker.code).toBe(code);
    expect(model.blocker.explanation).toBe(explanation);
  });

  it("maps the coarse financial blocker without an underlying reason", () => {
    const model = buildCampaignProductionReadinessViewModel(readyRow({
      financially_satisfied_placement_count: null,
      financial_ready: false,
      overall_ready: false,
      blocker_code: "financial_not_ready",
    }));

    expect(model.counts.financiallyReadyPlacements).toBeNull();
    expect(model.blocker).toEqual({
      code: "financial_not_ready",
      label: "Financial requirements not ready",
      explanation: "Financial requirements are not ready for production.",
    });
  });

  it("preserves historical release independently of the current campaign status", () => {
    const model = buildCampaignProductionReadinessViewModel(readyRow({
      campaign_status: "completed",
      actual_slot_count: null,
      eligible_placement_count: null,
      artwork_ready_placement_count: null,
      financially_satisfied_placement_count: null,
      composition_ready: false,
      artwork_ready: false,
      financial_ready: false,
      overall_ready: false,
      blocker_code: "wrong_campaign_status",
      released: true,
      released_at: "2026-08-06T14:30:45.123+00:00",
    }));

    expect(model.campaignStatus).toBe("completed");
    expect(model.released).toEqual({
      present: true,
      releasedAt: "2026-08-06T14:30:45.123Z",
      releasedAtDisplay: "Aug 6, 2026, 2:30 PM UTC",
    });
  });

  it("formats equivalent timestamp offsets to the same deterministic UTC display", () => {
    const first = buildCampaignProductionReadinessViewModel(readyRow({
      released: true,
      released_at: "2026-08-06T10:30:00-04:00",
    }));
    const second = buildCampaignProductionReadinessViewModel(readyRow({
      released: true,
      released_at: "2026-08-06T14:30:00Z",
    }));

    expect(first.released).toEqual(second.released);
  });

  it("contains no money fields, evidence IDs, raw role, or database blocker token", () => {
    const model = buildCampaignProductionReadinessViewModel(readyRow({
      financial_ready: false,
      overall_ready: false,
      blocker_code: "financial_unsatisfied",
    }));
    const serialized = JSON.stringify(model);

    expect(serialized).not.toMatch(/amount|cents|waiver|receipt|reversal|payment_method/i);
    expect(serialized).not.toMatch(/placementId|releaseId|operationId|artworkId|membershipId|role/i);
    expect(serialized).not.toContain("CAMPAIGN_RELEASE_");
  });

  it("rejects an unknown blocker instead of returning partial copy", () => {
    const row = readyRow({
      overall_ready: false,
      blocker_code: "financial_unsatisfied",
    }) as unknown as Record<string, unknown>;
    row.blocker_code = "raw_database_exception";

    expect(() => buildCampaignProductionReadinessViewModel(
      row as CampaignProductionReadinessRawRow,
    )).toThrow("UNKNOWN_CAMPAIGN_PRODUCTION_READINESS_BLOCKER");
  });
});
