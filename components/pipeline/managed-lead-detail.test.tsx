import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import type { ManagedLeadDetailSnapshot } from "@/lib/managed-lead-detail";
import { ManagedLeadDetailView } from "./managed-lead-detail";

const leadKey = `msp1_${"a".repeat(64)}`;
const attemptKey = `msp1_${"b".repeat(64)}`;

function snapshot(overrides: Partial<ManagedLeadDetailSnapshot> = {}): ManagedLeadDetailSnapshot {
  return {
    lead: {
      leadKey,
      viewer: "provider",
      businessName: "Atlas Dental",
      contactName: "Morgan Lee",
      contactEmail: "morgan@example.com",
      contactPhone: null,
      sourceLabel: "Referral",
      contextNote: "Requested ongoing website support.",
      stage: "follow_up",
      assignedOperatorName: "Pat Operator",
      nextFollowUpOn: "2026-08-28",
      createdAt: "2026-08-24T14:00:00.000Z",
      updatedAt: "2026-08-24T16:00:00.000Z",
      organizationTimezone: "America/New_York",
    },
    attempts: [{
      attemptKey,
      channel: "email",
      outcome: "email_sent",
      summary: "Sent the service outline.",
      resultingStage: "follow_up",
      nextFollowUpOn: "2026-08-28",
      attemptedAt: "2026-08-24T15:00:00.000Z",
      recordedByName: "Pat Operator",
    }],
    evaluatedAttemptCount: 1,
    isTruncated: false,
    evaluationComplete: true,
    ...overrides,
  };
}

describe("managed lead detail", () => {
  it("renders provider-only context and Client-local immutable history without identifiers", () => {
    const html = renderToStaticMarkup(<ManagedLeadDetailView snapshot={snapshot()} />);
    expect(html).toContain("Provider context");
    expect(html).toContain("Requested ongoing website support.");
    expect(html).toContain("Sent the service outline.");
    expect(html).toContain("Pat Operator");
    expect(html).toContain("Aug 24, 2026");
    expect(html).not.toContain(leadKey);
    expect(html).not.toContain(attemptKey);
    expect(html).not.toMatch(/organization_id|assignment_id|relationship_id/i);
  });

  it("keeps private notes and individual attribution out of direct Client HTML", () => {
    const value = snapshot();
    value.lead = {
      ...value.lead,
      viewer: "client",
      contextNote: null,
      assignedOperatorName: "304 team",
    };
    value.attempts = [{ ...value.attempts[0], summary: null, recordedByName: "304 team" }];
    const html = renderToStaticMarkup(<ManagedLeadDetailView snapshot={value} />);
    expect(html).toContain('href="/client-home"');
    expect(html).toContain("Internal provider notes and individual operator attribution are not included");
    expect(html).toContain("304 recorded this contact attempt");
    expect(html).not.toContain("Pat Operator");
    expect(html).not.toContain("Sent the service outline.");
  });

  it("distinguishes complete empty, bounded, and timezone-incomplete history", () => {
    const empty = snapshot({ attempts: [], evaluatedAttemptCount: 0 });
    expect(renderToStaticMarkup(<ManagedLeadDetailView snapshot={empty} />))
      .toContain("No contact attempts have been recorded");

    const bounded = snapshot({ evaluatedAttemptCount: 12, isTruncated: true, evaluationComplete: false });
    expect(renderToStaticMarkup(<ManagedLeadDetailView snapshot={bounded} />))
      .toContain("newest 1 of 12 contact attempts");

    const noTimezone = snapshot({ evaluationComplete: false });
    noTimezone.lead = { ...noTimezone.lead, organizationTimezone: null };
    const html = renderToStaticMarkup(<ManagedLeadDetailView snapshot={noTimezone} />);
    expect(html).toContain("Client-local time unavailable");
    expect(html).toContain("attempt timeline cannot be presented as complete");
    expect(html).not.toContain("Sent the service outline.");
  });

  it("shows the Sales destination for a converted terminal Lead", () => {
    const value = snapshot();
    value.lead = {
      ...value.lead,
      stage: "converted",
      nextFollowUpOn: null,
    };
    const html = renderToStaticMarkup(<ManagedLeadDetailView snapshot={value} />);
    expect(html).toContain("Open Sales Opportunities");
    expect(html).toContain('href="/sales-opportunities"');
  });
});
