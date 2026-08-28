import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ useActionState: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});

import { InitialClientAccessIssueForm } from "./initial-client-access-issue-form";

const candidate = {
  key: `mcp1_${"a".repeat(64)}`,
  organizationName: "Fictional Client",
  preparedOwnerEmail: "owner@example.test",
  ownerStatus: "not_issued" as const,
  administratorStatus: "not_issued" as const,
};

describe("InitialClientAccessIssueForm", () => {
  beforeEach(() => vi.clearAllMocks());

  it("shows the link only in the one-time success state with truthful delivery language", () => {
    const url = `http://127.0.0.1:3000/invitations/aci1_${"c".repeat(64)}`;
    mocks.useActionState.mockReturnValue([{ success: true, message: "Atlas has not sent an email.", invitationUrl: url }, vi.fn(), false]);
    const html = renderToStaticMarkup(<InitialClientAccessIssueForm operationId="81000000-0000-4000-8000-000000000001" candidates={[candidate]} />);
    expect(html).toContain(url);
    expect(html).toContain("Atlas has not sent an email");
    expect(html).toContain("will not reveal it again");
    expect(html).not.toContain(candidate.key);
  });

  it("locks issuance while pending and omits a consumed secret", () => {
    mocks.useActionState.mockReturnValue([{ success: true, message: "already completed" }, vi.fn(), true]);
    const html = renderToStaticMarkup(<InitialClientAccessIssueForm operationId="81000000-0000-4000-8000-000000000001" candidates={[candidate]} />);
    expect(html).toContain("<button disabled=\"\"");
    expect(html).toContain("Issuing…");
    expect(html).not.toContain("aci1_");
  });
});
