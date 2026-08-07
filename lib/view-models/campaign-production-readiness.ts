export const CAMPAIGN_PRODUCTION_STATUSES = [
  "draft",
  "selling",
  "artwork_collection",
  "proofing",
  "ready_for_print",
  "sent_to_printer",
  "mailed_or_published",
  "completed",
  "canceled",
] as const;

export type CampaignProductionStatus =
  (typeof CAMPAIGN_PRODUCTION_STATUSES)[number];

export const CAMPAIGN_PRODUCTION_BLOCKER_CODES = [
  "campaign_not_available",
  "wrong_campaign_status",
  "campaign_data_invalid",
  "no_slots",
  "slot_count_mismatch",
  "house_ad_unsupported",
  "slot_not_ready",
  "placement_conflict",
  "relationship_conflict",
  "category_conflict",
  "artwork_not_ready",
  "artwork_conflict",
  "financial_not_ready",
  "financial_requirement_missing",
  "financial_unsatisfied",
  "financial_conflict",
  "resource_limit",
] as const;

export type CampaignProductionReadinessBlockerCode =
  (typeof CAMPAIGN_PRODUCTION_BLOCKER_CODES)[number];

export type CampaignProductionReadinessRawRow = {
  campaign_id: string;
  campaign_status: CampaignProductionStatus;
  configured_slot_count: number | null;
  actual_slot_count: number | null;
  eligible_placement_count: number | null;
  artwork_ready_placement_count: number | null;
  financially_satisfied_placement_count: number | null;
  composition_ready: boolean;
  artwork_ready: boolean;
  financial_ready: boolean;
  overall_ready: boolean;
  evidence_conflict_detected: boolean;
  blocker_code: CampaignProductionReadinessBlockerCode | null;
  released: boolean;
  released_at: string | null;
};

export type CampaignProductionReadinessViewModel = {
  campaignId: string;
  campaignStatus: CampaignProductionStatus;
  counts: {
    configuredSlots: number | null;
    actualSlots: number | null;
    eligiblePlacements: number | null;
    artworkReadyPlacements: number | null;
    financiallyReadyPlacements: number | null;
  };
  composition: { ready: boolean };
  artwork: { ready: boolean };
  financial: { ready: boolean };
  overallReady: boolean;
  evidenceConflictDetected: boolean;
  blocker: {
    code: CampaignProductionReadinessBlockerCode | null;
    label: string | null;
    explanation: string | null;
  };
  released: {
    present: boolean;
    releasedAt: string | null;
    releasedAtDisplay: string | null;
  };
};

const BLOCKER_COPY: Record<CampaignProductionReadinessBlockerCode, {
  label: string;
  explanation: string;
}> = {
  campaign_not_available: {
    label: "Campaign unavailable",
    explanation: "This campaign is not available in the selected workspace.",
  },
  wrong_campaign_status: {
    label: "Campaign status not eligible",
    explanation: "Production readiness is not available for the current campaign status.",
  },
  campaign_data_invalid: {
    label: "Campaign data needs review",
    explanation: "Campaign production data could not be verified safely.",
  },
  no_slots: {
    label: "No production slots",
    explanation: "The campaign has no production slots.",
  },
  slot_count_mismatch: {
    label: "Slot count mismatch",
    explanation: "The configured and actual production slot counts do not match.",
  },
  house_ad_unsupported: {
    label: "House ad not supported",
    explanation: "One or more production slots use an unsupported house ad.",
  },
  slot_not_ready: {
    label: "Slots not ready",
    explanation: "One or more production slots are not finalized.",
  },
  placement_conflict: {
    label: "Placement conflict",
    explanation: "Placement evidence could not be verified safely.",
  },
  relationship_conflict: {
    label: "Campaign relationship conflict",
    explanation: "Campaign placement relationships could not be verified safely.",
  },
  category_conflict: {
    label: "Category conflict",
    explanation: "Campaign category exclusivity could not be satisfied.",
  },
  artwork_not_ready: {
    label: "Artwork not ready",
    explanation: "One or more finalized Placements still need print-ready artwork.",
  },
  artwork_conflict: {
    label: "Artwork conflict",
    explanation: "Artwork evidence could not be verified safely.",
  },
  financial_not_ready: {
    label: "Financial requirements not ready",
    explanation: "Financial requirements are not ready for production.",
  },
  financial_requirement_missing: {
    label: "Payment requirement missing",
    explanation: "One or more Placements do not yet have a payment requirement.",
  },
  financial_unsatisfied: {
    label: "Payment requirement not satisfied",
    explanation: "One or more payment requirements are not yet satisfied.",
  },
  financial_conflict: {
    label: "Financial evidence conflict",
    explanation: "Financial readiness evidence could not be verified safely.",
  },
  resource_limit: {
    label: "Campaign too large to evaluate",
    explanation: "Production readiness could not be evaluated within supported limits.",
  },
};

const UTC_MONTHS = [
  "Jan", "Feb", "Mar", "Apr", "May", "Jun",
  "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
] as const;

function formatUtcTimestampDisplay(timestamp: string): string {
  const date = new Date(timestamp);
  if (!Number.isFinite(date.getTime())) {
    throw new Error("INVALID_CAMPAIGN_PRODUCTION_READINESS_TIMESTAMP");
  }

  const hour = date.getUTCHours();
  const displayHour = hour % 12 || 12;
  const minute = String(date.getUTCMinutes()).padStart(2, "0");
  const period = hour < 12 ? "AM" : "PM";
  return `${UTC_MONTHS[date.getUTCMonth()]} ${date.getUTCDate()}, ${date.getUTCFullYear()}, ${displayHour}:${minute} ${period} UTC`;
}

export function buildCampaignProductionReadinessViewModel(
  row: CampaignProductionReadinessRawRow,
): CampaignProductionReadinessViewModel {
  const blockerCode = row.blocker_code;
  const blockerCopy = blockerCode === null
    ? null
    : BLOCKER_COPY[blockerCode];

  if (blockerCode !== null && !blockerCopy) {
    throw new Error("UNKNOWN_CAMPAIGN_PRODUCTION_READINESS_BLOCKER");
  }

  const releasedAt = row.released_at === null
    ? null
    : new Date(row.released_at).toISOString();

  return {
    campaignId: row.campaign_id,
    campaignStatus: row.campaign_status,
    counts: {
      configuredSlots: row.configured_slot_count,
      actualSlots: row.actual_slot_count,
      eligiblePlacements: row.eligible_placement_count,
      artworkReadyPlacements: row.artwork_ready_placement_count,
      financiallyReadyPlacements: row.financially_satisfied_placement_count,
    },
    composition: { ready: row.composition_ready },
    artwork: { ready: row.artwork_ready },
    financial: { ready: row.financial_ready },
    overallReady: row.overall_ready,
    evidenceConflictDetected: row.evidence_conflict_detected,
    blocker: {
      code: blockerCode,
      label: blockerCopy?.label ?? null,
      explanation: blockerCopy?.explanation ?? null,
    },
    released: {
      present: row.released,
      releasedAt,
      releasedAtDisplay: releasedAt === null
        ? null
        : formatUtcTimestampDisplay(releasedAt),
    },
  };
}
