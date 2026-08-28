import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
const mocks = vi.hoisted(() => ({
  load: vi.fn(), notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));
vi.mock("@/lib/client-action-notifications", () => ({
  loadClientActionNotifications: mocks.load,
}));
vi.mock("@/components/notifications/client-action-notification-inbox", () => ({
  ClientActionNotificationInboxView: ({ inbox }: { inbox: { items: unknown[] } }) => (
    <div>Inbox items: {inbox.items.length}</div>
  ),
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import NotificationsPage from "./page";

beforeEach(() => {
  vi.clearAllMocks();
  mocks.load.mockResolvedValue({
    items: [], evaluatedNotificationCount: 0,
    isTruncated: false, evaluationComplete: true,
  });
});

describe("Notifications page", () => {
  it("renders truthful in-app-only positioning", async () => {
    const html = renderToStaticMarkup(await NotificationsPage());
    expect(html).toContain("Notifications");
    expect(html).toContain("Atlas has not sent email or SMS");
    expect(html).toContain("underlying workspace remains authoritative");
    expect(html).toContain("Inbox items: 0");
  });

  it("fails closed when recipient projection is unavailable", async () => {
    mocks.load.mockRejectedValue(new Error("private SQLSTATE"));
    await expect(NotificationsPage()).rejects.toThrow("NEXT_NOT_FOUND");
  });
});
