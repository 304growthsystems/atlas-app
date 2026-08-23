// @vitest-environment jsdom

import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  refresh: vi.fn(),
  create: vi.fn(),
  update: vi.fn(),
  activate: vi.fn(),
  retire: vi.fn(),
}));

vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: mocks.refresh }) }));
vi.mock("@/app/service-definition-actions", () => ({
  createServiceDefinitionAction: mocks.create,
  updateServiceDefinitionAction: mocks.update,
  activateServiceDefinitionAction: mocks.activate,
  retireServiceDefinitionAction: mocks.retire,
}));

import { ServiceCatalog } from "./service-catalog";
import type { ServiceCatalogRow } from "@/lib/service-definitions";

const operationId = "50000000-0000-4000-8000-000000000001";
const definition: ServiceCatalogRow = {
  serviceCode: "website_care",
  name: "Website Care",
  description: "Managed website support.",
  status: "draft",
  createdAt: "2028-01-01T00:00:00.000Z",
  updatedAt: "2028-01-01T00:00:00.000Z",
  canEdit: true,
  canActivate: true,
  canRetire: true,
};
const activeDefinition: ServiceCatalogRow = {
  ...definition,
  serviceCode: "content_care",
  name: "Content Care",
  status: "active",
  canActivate: false,
};

function success(overrides: Partial<typeof definition> = {}) {
  return {
    ok: true as const,
    serviceDefinition: {
      serviceCode: "website_care",
      name: "Website Care",
      description: "Managed website support.",
      status: "draft" as const,
      createdAt: definition.createdAt,
      updatedAt: definition.updatedAt,
      replayed: false,
      ...overrides,
    },
  };
}

describe("Service Catalog controls", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    vi.spyOn(globalThis.crypto, "randomUUID").mockReturnValue(operationId);
    mocks.create.mockResolvedValue(success());
    mocks.update.mockResolvedValue(success());
    mocks.activate.mockResolvedValue(success({ status: "active" }));
    mocks.retire.mockResolvedValue(success({ status: "retired" }));
  });

  afterEach(() => {
    cleanup();
    vi.restoreAllMocks();
  });

  it("renders only projected controls and keeps identifiers out of mounted markup", () => {
    const { container } = render(
      <ServiceCatalog definitions={[definition, activeDefinition]} canCreate canAssignClients />,
    );
    expect(screen.getByText("Add a Service")).not.toBeNull();
    expect(screen.getAllByText("Edit Service details")).toHaveLength(2);
    expect(screen.getByRole("button", { name: "Activate Service" })).not.toBeNull();
    expect(screen.getAllByText("Retire Service")).toHaveLength(2);
    expect(screen.getAllByRole("link", { name: "Delivery Playbook" }).map((link) => link.getAttribute("href"))).toEqual([
      "/services/website_care/playbooks",
      "/services/content_care/playbooks",
    ]);
    expect(screen.getByRole("link", { name: "Assign from Clients" }).getAttribute("href")).toBe("/clients");
    expect(container.innerHTML).not.toMatch(/[0-9a-f]{8}-[0-9a-f-]{27}/i);
    expect(container.innerHTML).not.toContain(operationId);
  });

  it("renders a safe read-only projection without management affordances", () => {
    render(<ServiceCatalog definitions={[{
      ...definition,
      status: "active",
      canEdit: false,
      canActivate: false,
      canRetire: false,
    }]} canCreate={false} canAssignClients={false} />);
    expect(screen.queryByText("Add a Service")).toBeNull();
    expect(screen.queryByText("Edit Service details")).toBeNull();
    expect(screen.queryByRole("button")).toBeNull();
    expect(screen.queryByRole("link", { name: "Assign from Clients" })).toBeNull();
    expect(screen.queryByRole("link", { name: "Delivery Playbook" })).toBeNull();
  });

  it("creates a canonical draft and locks duplicate submissions", async () => {
    let resolveAction: ((value: ReturnType<typeof success>) => void) | undefined;
    mocks.create.mockReturnValue(new Promise((resolve) => { resolveAction = resolve; }));
    render(<ServiceCatalog definitions={[]} canCreate canAssignClients />);
    fireEvent.click(screen.getByText("Add a Service"));
    fireEvent.change(screen.getByLabelText("Service name"), { target: { value: "  Website Care  " } });
    fireEvent.change(screen.getByLabelText(/^Service key/), { target: { value: "website_care" } });
    fireEvent.change(screen.getByLabelText("Description"), { target: { value: "  Managed support  " } });
    const form = screen.getByRole("button", { name: "Create draft Service" }).closest("form")!;
    fireEvent.submit(form);
    fireEvent.submit(form);
    expect(mocks.create).toHaveBeenCalledTimes(1);
    expect(mocks.create).toHaveBeenCalledWith({
      operationId,
      code: "website_care",
      name: "Website Care",
      description: "Managed support",
    });
    expect((screen.getByRole("button", { name: "Create draft Service" }) as HTMLButtonElement).disabled).toBe(true);
    resolveAction?.(success());
    await waitFor(() => expect(mocks.refresh).toHaveBeenCalledTimes(1));
  });

  it("reuses the operation UUID after a lost response and rotates it after input changes", async () => {
    const secondOperationId = "50000000-0000-4000-8000-000000000002";
    vi.spyOn(globalThis.crypto, "randomUUID")
      .mockReturnValueOnce(operationId)
      .mockReturnValueOnce(secondOperationId);
    mocks.create
      .mockRejectedValueOnce(new Error("response lost after dispatch"))
      .mockResolvedValueOnce(success())
      .mockResolvedValueOnce(success({ name: "Website Care Plus" }));
    render(<ServiceCatalog definitions={[]} canCreate canAssignClients />);
    fireEvent.click(screen.getByText("Add a Service"));
    fireEvent.change(screen.getByLabelText("Service name"), { target: { value: "Website Care" } });
    fireEvent.change(screen.getByLabelText(/^Service key/), { target: { value: "website_care" } });
    const form = screen.getByRole("button", { name: "Create draft Service" }).closest("form")!;
    fireEvent.submit(form);
    await screen.findByText(/could not be completed/i);
    fireEvent.submit(form);
    await screen.findByText("Service saved.");
    expect(mocks.create.mock.calls[0][0].operationId).toBe(operationId);
    expect(mocks.create.mock.calls[1][0].operationId).toBe(operationId);

    fireEvent.change(screen.getByLabelText("Service name"), { target: { value: "Website Care Plus" } });
    fireEvent.change(screen.getByLabelText(/^Service key/), { target: { value: "website_care_plus" } });
    fireEvent.submit(form);
    await waitFor(() => expect(mocks.create).toHaveBeenCalledTimes(3));
    expect(mocks.create.mock.calls[2][0].operationId).toBe(secondOperationId);
  });

  it("locks repeated lifecycle submissions while one command is pending", async () => {
    let resolveAction: ((value: ReturnType<typeof success>) => void) | undefined;
    mocks.activate.mockReturnValue(new Promise((resolve) => { resolveAction = resolve; }));
    render(<ServiceCatalog definitions={[definition]} canCreate={false} canAssignClients={false} />);
    const activate = screen.getByRole("button", { name: "Activate Service" });
    fireEvent.click(activate);
    fireEvent.click(activate);
    expect(mocks.activate).toHaveBeenCalledTimes(1);
    expect((activate as HTMLButtonElement).disabled).toBe(true);
    resolveAction?.(success({ status: "active" }));
    await waitFor(() => expect(mocks.refresh).toHaveBeenCalledTimes(1));
  });

  it("redacts unexpected action failures", async () => {
    mocks.activate.mockRejectedValue(new Error("private_database_constraint"));
    render(<ServiceCatalog definitions={[definition]} canCreate={false} canAssignClients={false} />);
    fireEvent.click(screen.getByRole("button", { name: "Activate Service" }));
    expect((await screen.findByRole("status")).textContent).toContain("could not be completed");
    expect(screen.queryByText(/private_database_constraint/i)).toBeNull();
  });

  it("requires explicit confirmation before retiring a projected draft", async () => {
    render(<ServiceCatalog definitions={[definition]} canCreate={false} canAssignClients={false} />);
    expect(mocks.retire).not.toHaveBeenCalled();
    fireEvent.click(screen.getByText("Retire Service"));
    fireEvent.click(screen.getByRole("button", { name: "Confirm retirement" }));
    await waitFor(() => expect(mocks.retire).toHaveBeenCalledWith({
      operationId,
      serviceCode: definition.serviceCode,
      expectedUpdatedAt: definition.updatedAt,
    }));
  });

  it("renders a stable stale-state message without private detail", async () => {
    mocks.update.mockResolvedValue({ ok: false, code: "SERVICE_DEFINITION_STALE" });
    render(<ServiceCatalog definitions={[definition]} canCreate={false} canAssignClients={false} />);
    fireEvent.click(screen.getByText("Edit Service details"));
    fireEvent.change(screen.getByLabelText("Service name"), { target: { value: "Changed" } });
    fireEvent.submit(screen.getByRole("button", { name: "Save Service details" }).closest("form")!);
    expect(await screen.findByText(/changed after the page loaded/i)).not.toBeNull();
  });
});
