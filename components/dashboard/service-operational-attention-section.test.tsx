import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import type { ServiceOperationalAttention } from "@/lib/service-operational-attention";
import { ServiceOperationalAttentionSection } from "./service-operational-attention-section";

const clientId = "20000000-0000-4000-8000-000000000001";
const clientServiceId = "30000000-0000-4000-8000-000000000001";
const obligationId = "40000000-0000-4000-8000-000000000001";
const occurrenceId = "50000000-0000-4000-8000-000000000001";

function row(
  overrides: Partial<ServiceOperationalAttention> = {},
): ServiceOperationalAttention {
  return {
    attentionKey: `soa1_${"a".repeat(64)}`,
    correlationKey: `cc1_${"a".repeat(64)}`,
    urgencyWindow: "immediate",
    conditionCode: "service_occurrence_overdue",
    severity: "action_required",
    queueScope: "organization",
    subject: { type: "service_obligation_occurrence", id: occurrenceId },
    navigation: { clientId, clientServiceId, serviceObligationId: obligationId },
    display: {
      title: "Monthly Website Review is overdue",
      detail: "Atlas Client · Website Care · scheduled 2026-08-12",
    },
    scheduledOn: "2026-08-12",
    daysRelative: -2,
    activeTaskHandoff: null,
    actionCode: "service_obligation_review",
    canAct: true,
    ...overrides,
  };
}

function render(rows: ServiceOperationalAttention[], isTruncated = false) {
  return renderToStaticMarkup(
    <ServiceOperationalAttentionSection rows={rows} isTruncated={isTruncated} />,
  );
}

function visibleText(html: string): string {
  return html.replace(/<[^>]+>/g, " ");
}

describe("Service Operational Attention section", () => {
  it("renders independently with semantic configuration, overdue, and due-today groups", () => {
    const html = render([
      row({
        attentionKey: `soa1_${"1".repeat(64)}`,
        conditionCode: "service_operational_timezone_invalid",
        severity: "critical",
        subject: {
          type: "organization_configuration",
          id: "70000000-0000-4000-8000-000000000001",
        },
        navigation: { clientId: null, clientServiceId: null, serviceObligationId: null },
        display: {
          title: "Service attention timezone needs review",
          detail: "Service due dates cannot be evaluated until the organization timezone is corrected.",
        },
        scheduledOn: null,
        daysRelative: null,
        actionCode: "service_configuration_review",
      }),
      row({ attentionKey: `soa1_${"2".repeat(64)}` }),
      row({
        attentionKey: `soa1_${"3".repeat(64)}`,
        conditionCode: "service_occurrence_due_today",
        subject: {
          type: "service_obligation_occurrence",
          id: "50000000-0000-4000-8000-000000000003",
        },
        display: {
          title: "Weekly Website Check is due today",
          detail: "Atlas Client · Website Care · scheduled 2026-08-14",
        },
        scheduledOn: "2026-08-14",
        daysRelative: 0,
      }),
    ]);

    expect(html).toMatch(/<h2[^>]*>Service Operational Attention<\/h2>/);
    expect(html).toMatch(/<h3[^>]*>Configuration<\/h3>/);
    expect(html).toMatch(/<h3[^>]*>Overdue<\/h3>/);
    expect(html).toMatch(/<h3[^>]*>Due Today<\/h3>/);
    expect(html).toContain("Critical service configuration");
    expect(html).toContain("2 days overdue · 2026-08-12");
    expect(html).toContain("Due today · 2026-08-14");
    expect(html).toContain("Next action: Correct the service attention configuration");
    expect(html).toContain('href="/organizations/settings#timezone"');
    expect(html).toContain("Manage Timezone");
  });

  it("shows the healthy empty state without client-side role guessing", () => {
    const html = render([]);
    expect(html).toContain("No service attention items are visible for your role right now.");
    expect(html).not.toContain("owner");
    expect(html).not.toContain("salesperson");
  });

  it("keeps occurrence attention visible with bounded active Task context", () => {
    const html = render([row({
      activeTaskHandoff: {
        status: "in_progress",
        title: "Coordinate the monthly review",
        assigneeDisplayName: "Avery Administrator",
      },
    })]);

    expect(html).toContain("Monthly Website Review is overdue");
    expect(html).toContain("Active Task handoff");
    expect(html).toContain("In progress");
    expect(html).toContain("Coordinate the monthly review");
    expect(html).toContain("Assignee: Avery Administrator");
    expect(html).not.toContain("/tasks/");
  });

  it("keeps occurrence attention visible when G5A returns no active handoff", () => {
    const html = render([row({ activeTaskHandoff: null })]);
    expect(html).toContain("Monthly Website Review is overdue");
    expect(html).toContain("No active Task handoff");
  });

  it("keeps occurrence attention visible after a historical terminal Task", () => {
    const html = render([row({ activeTaskHandoff: null })]);
    expect(html).toContain("Monthly Website Review is overdue");
    expect(html).not.toContain("Completed");
    expect(html).not.toContain("Cancelled");
  });

  it("uses wrapped text and an understandable keyboard-operable link", () => {
    const longTitle = "A very long Client Service Obligation name ".repeat(5).trim();
    const html = render([row({ display: { title: longTitle, detail: longTitle } })]);
    expect(html).toContain("[overflow-wrap:anywhere]");
    expect(html).toContain("focus-visible:outline-2");
    expect(html).toContain(`aria-label="Review Obligation: ${longTitle}"`);
  });

  it("does not expose attention keys or internal identifiers as visible text", () => {
    const html = render([row({
      activeTaskHandoff: {
        status: "open",
        title: "Coordinate review",
        assigneeDisplayName: null,
      },
    })]);
    const text = visibleText(html);
    expect(text).not.toContain(`soa1_${"a".repeat(64)}`);
    expect(text).not.toContain(occurrenceId);
    expect(text).not.toContain(clientId);
    expect(text).not.toContain(clientServiceId);
    expect(text).not.toContain(obligationId);
    expect(text).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i);
    expect(text).not.toContain("Task ID");
    expect(text).not.toContain("Membership ID");
  });

  it("keeps safe read navigation while withholding unknown actions", () => {
    const readOnlyHtml = render([row({ canAct: false })]);
    expect(readOnlyHtml).toContain("Review Obligation");
    expect(readOnlyHtml).toContain("Next action: Review the service obligation");
    expect(readOnlyHtml).toContain("Blocked here: your role cannot perform this action.");
    expect(render([row({
      actionCode: "unknown" as ServiceOperationalAttention["actionCode"],
    })])).not.toContain("Review Obligation");
  });

  it("shows truncation independently", () => {
    expect(render([row()], true)).toContain("Showing the first 100 Service attention items.");
  });
});
