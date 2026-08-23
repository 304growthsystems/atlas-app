import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import type {
  ClientActivityEvaluation,
  ClientActivityItem,
} from "@/lib/client-activity";
import { ClientActivityTimeline } from "./client-activity-timeline";

const activityKey = `act1_${"a".repeat(64)}`;
const requestKey = `msp1_${"b".repeat(64)}`;
const items: ClientActivityItem[] = [{
  activityKey,
  kind: "client_request_created",
  summary: "Client Request created.",
  contextLabel: "Approve website copy",
  actorCategory: "provider",
  occurredAt: "2028-01-02T15:30:00.000Z",
  destination: { kind: "client_request", key: requestKey },
}];
const complete: ClientActivityEvaluation = {
  organizationTimezone: "America/New_York",
  windowDays: 30,
  evaluatedActivityCount: 1,
  isTruncated: false,
  evaluationComplete: true,
};

function render(
  activityItems = items,
  evaluation = complete,
): string {
  return renderToStaticMarkup(<ClientActivityTimeline
    items={activityItems}
    evaluation={evaluation}
    thirtyDayHref="/clients/safe"
    ninetyDayHref="/clients/safe?activity=90"
  />);
}

describe("Client activity timeline presentation", () => {
  it("shows local time, coarse actor identity, window navigation, and safe destination", () => {
    const html = render();
    expect(html).toContain("Recent Client Activity");
    expect(html).toContain("Approve website copy");
    expect(html).toContain("304 team");
    expect(html).toContain("Jan 2, 2028, 10:30 AM");
    expect(html).toContain("Times shown in America/New_York");
    expect(html).toContain(`href="/client-requests/${requestKey}"`);
    expect(html).toContain("href=\"/clients/safe?activity=90\"");
    expect(html).not.toContain(activityKey);
  });

  it("makes the bounded no-activity statement only for a complete evaluation", () => {
    const html = render([], { ...complete, evaluatedActivityCount: 0 });
    expect(html).toContain("No supported Client activity was recorded in this 30-day window.");
    expect(html).not.toContain("Activity timing is unavailable");
  });

  it("withholds no-activity semantics when timezone evaluation is incomplete", () => {
    const html = render([], {
      organizationTimezone: null,
      windowDays: 90,
      evaluatedActivityCount: 0,
      isTruncated: false,
      evaluationComplete: false,
    });
    expect(html).toContain("Activity timing is unavailable");
    expect(html).toContain("No no-activity conclusion is shown");
    expect(html).not.toContain("No supported Client activity");
    expect(html).not.toContain("Times shown in");
  });

  it("states exact bounded counts instead of implying complete history", () => {
    const html = render(items, {
      ...complete,
      evaluatedActivityCount: 72,
      isTruncated: true,
      evaluationComplete: false,
    });
    expect(html).toContain("newest 1 of 72 supported activity records");
    expect(html).not.toContain("No supported Client activity");
  });

  it("renders all actor categories without personal identity", () => {
    const actorItems: ClientActivityItem[] = [
      { ...items[0], actorCategory: "client", activityKey: `act1_${"c".repeat(64)}` },
      { ...items[0], actorCategory: "provider", activityKey: `act1_${"d".repeat(64)}` },
      { ...items[0], actorCategory: "atlas", activityKey: `act1_${"e".repeat(64)}` },
    ];
    const html = render(actorItems, { ...complete, evaluatedActivityCount: 3 });
    expect(html).toContain("Client team");
    expect(html).toContain("304 team");
    expect(html).toContain("Atlas");
    expect(html).not.toContain("Membership");
  });
});
