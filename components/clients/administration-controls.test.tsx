// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const userEvent = {
  setup: () => ({
    click: async (element: Element) => {
      await act(async () => { fireEvent.click(element); });
    },
  }),
};

const mocks = vi.hoisted(() => ({
  refresh: vi.fn(), push: vi.fn(), uuid: vi.fn(),
  createClient: vi.fn(), updateClient: vi.fn(), setClientOwner: vi.fn(), archiveClient: vi.fn(), restoreClient: vi.fn(),
  createContact: vi.fn(), updateContact: vi.fn(), addContactPurpose: vi.fn(), removeContactPurpose: vi.fn(), primaryContact: vi.fn(), archiveContact: vi.fn(),
  createLocation: vi.fn(), updateLocation: vi.fn(), addLocationPurpose: vi.fn(), removeLocationPurpose: vi.fn(), primaryLocation: vi.fn(), archiveLocation: vi.fn(),
  createService: vi.fn(), setServiceOwner: vi.fn(), activateService: vi.fn(), pauseService: vi.fn(), resumeService: vi.fn(), endService: vi.fn(),
}));

vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: mocks.refresh, push: mocks.push }) }));
vi.mock("@/app/client-actions", () => ({
  createClientAction: mocks.createClient, updateClientIdentityAction: mocks.updateClient,
  setClientAccountOwnerAction: mocks.setClientOwner, archiveClientAction: mocks.archiveClient,
  restoreClientAction: mocks.restoreClient,
}));
vi.mock("@/app/client-resource-actions", () => ({
  createClientContactAction: mocks.createContact, updateClientContactAction: mocks.updateContact,
  addClientContactPurposeAction: mocks.addContactPurpose, removeClientContactPurposeAction: mocks.removeContactPurpose,
  setClientPrimaryContactAction: mocks.primaryContact, archiveClientContactAction: mocks.archiveContact,
  createClientLocationAction: mocks.createLocation, updateClientLocationAction: mocks.updateLocation,
  addClientLocationPurposeAction: mocks.addLocationPurpose, removeClientLocationPurposeAction: mocks.removeLocationPurpose,
  setClientPrimaryLocationAction: mocks.primaryLocation, archiveClientLocationAction: mocks.archiveLocation,
}));
vi.mock("@/app/client-service-actions", () => ({
  createClientServiceFromCatalogAction: mocks.createService, setClientServiceOwnerAction: mocks.setServiceOwner,
  activateClientServiceAction: mocks.activateService, pauseClientServiceAction: mocks.pauseService,
  resumeClientServiceAction: mocks.resumeService, endClientServiceAction: mocks.endService,
}));

import {
  ClientServiceControls, ClientSummaryControls, ContactControls,
  CreateClientControl, CreateClientServiceControl, CreateContactControl,
  CreateLocationControl, LocationControls,
} from "./administration-controls";

const clientId = "40000000-0000-4000-8000-000000000001";
const contactId = "41000000-0000-4000-8000-000000000001";
const locationId = "42000000-0000-4000-8000-000000000001";
const serviceId = "43000000-0000-4000-8000-000000000001";
const definitionId = "44000000-0000-4000-8000-000000000001";
const membershipId = "45000000-0000-4000-8000-000000000001";
const operationOne = "70000000-0000-4000-8000-000000000001";
const operationTwo = "70000000-0000-4000-8000-000000000002";

const ownerOptions = [{ membershipId, displayName: "Olivia Owner", role: "owner" as const }];
const client = {
  clientId, name: "Smith Plumbing", status: "active" as const,
  primaryAccountOwnerDisplayName: "Olivia Owner", hasAccountOwner: true,
  isAdvertiser: false, advertiserStatus: null, createdAt: "2028-01-01T00:00:00.000Z",
  updatedAt: "2028-01-01T00:00:00.000Z", canEdit: true, canAssignOwner: true, canArchive: true,
};
const contact = { contactId, name: "Alex Smith", email: "alex@example.com", phone: "555-0100", purposes: ["service" as const], isPrimary: false, canEdit: true, canDelete: true };
const location = { locationId, addressLine1: "12 Main Street", addressLine2: null, city: "Morgantown", state: "WV", postalCode: "26501", purposes: ["mailing" as const], isPrimary: false, canEdit: true, canDelete: true };
const definition = { serviceCode: "website_care", name: "Website Care", description: null, status: "active" as const, createdAt: "2028-01-01T00:00:00.000Z", updatedAt: "2028-01-01T00:00:00.000Z", canEdit: false, canActivate: false, canRetire: false };
function service(status: "draft" | "active" | "paused" | "ended") {
  return { clientServiceId: serviceId, serviceDefinitionId: definitionId, serviceCode: "website_care", serviceName: "Website Care", status,
    startedOn: status === "draft" ? null : "2028-01-01", endedOn: status === "ended" ? "2028-02-01" : null,
    primaryOwnerDisplayName: status === "draft" ? null : "Olivia Owner", hasPrimaryOwner: status !== "draft", primaryOwnerInactive: false,
    createdAt: "2028-01-01T00:00:00.000Z", updatedAt: "2028-01-01T00:00:00.000Z",
    canAssignOwner: status !== "ended", canActivate: status === "draft", canPause: status === "active", canResume: status === "paused", canEnd: status !== "ended" };
}

const clientSuccess = { ok: true as const, client: { clientId, name: client.name, status: "active" as const, primaryAccountOwnerMembershipId: null, updatedAt: "2028-01-01T00:00:00.000Z", replayed: false } };
const contactSuccess = { ok: true as const, contact: { contactId, status: "active" as const, purposes: [], isPrimary: false, updatedAt: "2028-01-01T00:00:00.000Z", replayed: false } };
const locationSuccess = { ok: true as const, location: { locationId, status: "active" as const, purposes: [], isPrimary: false, updatedAt: "2028-01-01T00:00:00.000Z", replayed: false } };
const serviceSuccess = { ok: true as const, clientService: { clientServiceId: serviceId, serviceDefinitionId: definitionId, status: "draft" as const, startedOn: null, endedOn: null, hasPrimaryOwner: false, createdAt: "2028-01-01T00:00:00.000Z", updatedAt: "2028-01-01T00:00:00.000Z", replayed: false } };
const catalogServiceSuccess = { ok: true as const, clientService: { serviceCode: "website_care", status: "draft" as const, replayed: false } };

function deferred<T>() { let resolve!: (value: T) => void; const promise = new Promise<T>((done) => { resolve = done; }); return { promise, resolve }; }
function submitFor(button: HTMLElement) { fireEvent.submit(button.closest("form") as HTMLFormElement); }
function button(name: string): HTMLButtonElement {
  const match = [...document.querySelectorAll("button")].find((item) => item.textContent === name);
  if (!match) throw new Error(`Missing button: ${name}`);
  return match;
}
function expectSafeDom(container: HTMLElement) {
  expect(container.textContent).not.toMatch(/40000000-|41000000-|42000000-|43000000-|44000000-|45000000-|70000000-/);
  expect(container.innerHTML).not.toMatch(/membershipId|operationId|organizationId|SQLSTATE|fingerprint/i);
  expect(container.querySelector('input[type="hidden"]')).toBeNull();
}

beforeEach(() => {
  vi.clearAllMocks(); mocks.uuid.mockReset().mockReturnValueOnce(operationOne).mockReturnValueOnce(operationTwo);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.uuid);
});
afterEach(() => { cleanup(); vi.restoreAllMocks(); });

describe("Client administration controls", () => {
  it("creates a Client with only accepted inputs and navigates to its detail", async () => {
    mocks.createClient.mockResolvedValue(clientSuccess); const user = userEvent.setup(); const { container } = render(<CreateClientControl ownerOptions={ownerOptions} />);
    await user.click(screen.getByText("New Client")); fireEvent.change(screen.getByLabelText("Client name"), { target: { value: "Smith Plumbing" } }); fireEvent.change(screen.getByLabelText("Initial account owner"), { target: { value: "0" } });
    await user.click(screen.getByRole("button", { name: "Create Client" })); await screen.findByText("Saved successfully.");
    expect(mocks.createClient).toHaveBeenCalledWith({ operationId: operationOne, name: "Smith Plumbing", primaryAccountOwnerMembershipId: membershipId });
    expect(mocks.push).toHaveBeenCalledWith(`/clients/${clientId}`); expectSafeDom(container);
  });

  it("surfaces validation safely and retains one operation ID for an unchanged retry", async () => {
    mocks.createClient.mockResolvedValueOnce({ ok: false, code: "CLIENT_INVALID_INPUT" }).mockResolvedValueOnce(clientSuccess);
    render(<CreateClientControl ownerOptions={[]} />); const input = screen.getByLabelText("Client name"); fireEvent.change(input, { target: { value: "<>" } });
    submitFor(screen.getByRole("button", { name: "Create Client" })); await screen.findByText("Review the Client information and try again.");
    submitFor(screen.getByRole("button", { name: "Create Client" })); await screen.findByText("Saved successfully.");
    expect(mocks.createClient).toHaveBeenCalledTimes(2); expect(mocks.createClient.mock.calls[0][0].operationId).toBe(operationOne); expect(mocks.createClient.mock.calls[1][0].operationId).toBe(operationOne); expect(mocks.uuid).toHaveBeenCalledOnce();
  });

  it("prevents duplicate Client submissions while pending", async () => {
    const pending = deferred<typeof clientSuccess>(); mocks.createClient.mockReturnValue(pending.promise); render(<CreateClientControl ownerOptions={[]} />);
    fireEvent.change(screen.getByLabelText("Client name"), { target: { value: "Smith Plumbing" } }); const button = screen.getByRole("button", { name: "Create Client" });
    submitFor(button); submitFor(button); expect(mocks.createClient).toHaveBeenCalledOnce(); expect(button).toHaveProperty("disabled", true);
    await act(async () => { pending.resolve(clientSuccess); await pending.promise; });
  });

  it("edits identity, changes and unassigns account owner, archives, restores, and maps archive blockers", async () => {
    mocks.updateClient.mockResolvedValue(clientSuccess); mocks.setClientOwner.mockResolvedValue(clientSuccess); mocks.archiveClient.mockResolvedValueOnce({ ok: false, code: "CLIENT_ACTIVE_SERVICE_BLOCK" });
    const user = userEvent.setup(); const view = render(<ClientSummaryControls client={client} ownerOptions={ownerOptions} />);
    await user.click(screen.getByText("Edit Client name")); const name = screen.getByLabelText("Client name"); fireEvent.change(name, { target: { value: "Smith & Sons" } }); await user.click(screen.getByRole("button", { name: "Save name" }));
    expect(mocks.updateClient.mock.calls[0][0].name).toBe("Smith & Sons");
    await user.click(screen.getByText("Change account owner")); fireEvent.change(screen.getByLabelText("Account owner"), { target: { value: "0" } }); await user.click(screen.getByRole("button", { name: "Update owner" })); expect(mocks.setClientOwner.mock.calls[0][0].primaryAccountOwnerMembershipId).toBe(membershipId);
    fireEvent.change(screen.getByLabelText("Account owner"), { target: { value: "unassigned" } }); await user.click(screen.getByRole("button", { name: "Update owner" })); expect(mocks.setClientOwner.mock.calls[1][0].primaryAccountOwnerMembershipId).toBeNull();
    await user.click(screen.getByRole("button", { name: "Archive Client" })); expect(await screen.findByText(/cannot be archived while it has a service/i)).toBeTruthy();
    view.unmount(); mocks.restoreClient.mockResolvedValue(clientSuccess); render(<ClientSummaryControls client={{ ...client, status: "archived", canArchive: false }} ownerOptions={[]} canRestore />); await user.click(screen.getByRole("button", { name: "Restore Client" })); expect(mocks.restoreClient).toHaveBeenCalledOnce();
  });
});

describe("Contact administration controls", () => {
  it("creates a Contact with purposes and maps invalid email safely", async () => {
    mocks.createContact.mockResolvedValueOnce({ ok: false, code: "CLIENT_CONTACT_INVALID_EMAIL" }).mockResolvedValueOnce(contactSuccess); const user = userEvent.setup(); render(<CreateContactControl clientId={clientId} />);
    await user.click(screen.getAllByText("Add Contact")[0]); fireEvent.change(screen.getByLabelText("Name"), { target: { value: "Alex Smith" } }); fireEvent.change(screen.getByLabelText("Email"), { target: { value: "bad@example.com" } }); await user.click(screen.getByLabelText("Billing"));
    await user.click(screen.getByRole("button", { name: "Add Contact" })); expect(await screen.findByText("Enter a valid email address.")).toBeTruthy(); await user.click(screen.getByRole("button", { name: "Add Contact" }));
    expect(mocks.createContact.mock.calls[0][0].purposes).toEqual(["billing"]); expect(mocks.createContact.mock.calls[0][0].operationId).toBe(mocks.createContact.mock.calls[1][0].operationId);
  });

  it("edits, changes purposes, sets primary atomically, and archives a Contact", async () => {
    for (const mock of [mocks.updateContact, mocks.addContactPurpose, mocks.removeContactPurpose, mocks.primaryContact, mocks.archiveContact]) mock.mockResolvedValue(contactSuccess);
    const user = userEvent.setup(); render(<ContactControls clientId={clientId} contact={contact} />); await user.click(screen.getByText("Edit Contact")); await user.click(screen.getByRole("button", { name: "Save Contact" })); expect(mocks.updateContact).toHaveBeenCalledOnce();
    await user.click(screen.getByRole("button", { name: "Add Billing" })); expect(mocks.addContactPurpose.mock.calls[0][0].purpose).toBe("billing");
    await user.click(screen.getByRole("button", { name: "Remove Service" })); expect(mocks.removeContactPurpose.mock.calls[0][0].purpose).toBe("service");
    await user.click(screen.getByRole("button", { name: "Set primary Contact" })); expect(mocks.primaryContact).toHaveBeenCalledOnce();
    await user.click(screen.getByRole("button", { name: "Archive Contact" })); expect(mocks.archiveContact).toHaveBeenCalledOnce();
  });

  it("renders no Contact mutation controls when capabilities are absent", () => {
    const { container } = render(<ContactControls clientId={clientId} contact={{ ...contact, canEdit: false, canDelete: false }} />); expect(container.innerHTML).toBe("");
  });
});

describe("Location administration controls", () => {
  it("creates a Location, retains its operation ID across failure, and prevents pending duplicates", async () => {
    const pending = deferred<typeof locationSuccess>(); mocks.createLocation.mockResolvedValueOnce({ ok: false, code: "CLIENT_LOCATION_INVALID_INPUT" }).mockReturnValueOnce(pending.promise); const user = userEvent.setup(); render(<CreateLocationControl clientId={clientId} />);
    await user.click(screen.getAllByText("Add Location")[0]); fireEvent.change(screen.getByLabelText("Address line 1"), { target: { value: "12 Main Street" } }); fireEvent.change(screen.getByLabelText("City"), { target: { value: "Morgantown" } }); fireEvent.change(screen.getByLabelText("State or region"), { target: { value: "WV" } }); fireEvent.change(screen.getByLabelText("Postal code"), { target: { value: "26501" } }); await user.click(screen.getByLabelText("Mailing"));
    const button = screen.getByRole("button", { name: "Add Location" }); submitFor(button); await screen.findByText("Review the Location information and try again."); submitFor(button); submitFor(button); expect(mocks.createLocation).toHaveBeenCalledTimes(2); expect(mocks.createLocation.mock.calls[0][0].purposes).toEqual(["mailing"]); expect(mocks.createLocation.mock.calls[1][0].operationId).toBe(mocks.createLocation.mock.calls[0][0].operationId);
    await act(async () => { pending.resolve(locationSuccess); await pending.promise; });
  });

  it("edits, changes purposes, sets primary atomically, and archives a Location", async () => {
    for (const mock of [mocks.updateLocation, mocks.addLocationPurpose, mocks.removeLocationPurpose, mocks.primaryLocation, mocks.archiveLocation]) mock.mockResolvedValue(locationSuccess);
    const user = userEvent.setup(); render(<LocationControls clientId={clientId} location={location} />); await user.click(screen.getByText("Edit Location")); await user.click(screen.getByRole("button", { name: "Save Location" })); expect(mocks.updateLocation).toHaveBeenCalledOnce();
    await user.click(screen.getByRole("button", { name: "Add Billing" })); expect(mocks.addLocationPurpose.mock.calls[0][0].purpose).toBe("billing");
    await user.click(screen.getByRole("button", { name: "Remove Mailing" })); expect(mocks.removeLocationPurpose.mock.calls[0][0].purpose).toBe("mailing");
    await user.click(screen.getByRole("button", { name: "Set primary Location" })); expect(mocks.primaryLocation).toHaveBeenCalledOnce(); await user.click(screen.getByRole("button", { name: "Archive Location" })); expect(mocks.archiveLocation).toHaveBeenCalledOnce();
  });

  it("renders no Location mutation controls when capabilities are absent", () => {
    const { container } = render(<LocationControls clientId={clientId} location={{ ...location, canEdit: false, canDelete: false }} />); expect(container.innerHTML).toBe("");
  });
});

describe("Client Service administration controls", () => {
  it("creates only a Draft Service from active projected definitions", async () => {
    mocks.createService.mockResolvedValue(catalogServiceSuccess); const user = userEvent.setup(); const { container } = render(<CreateClientServiceControl clientId={clientId} definitions={[definition]} />); await user.click(screen.getByText("Add Service")); await user.click(screen.getByRole("button", { name: "Add Draft Service" }));
    expect(mocks.createService).toHaveBeenCalledWith({ operationId: operationOne, clientId, serviceCode: "website_care" }); expect(screen.getByLabelText("Active Service Definition").textContent).toContain("Website Care"); expectSafeDom(container);
  });

  it("assigns and unassigns a draft Service owner", async () => {
    mocks.setServiceOwner.mockResolvedValue(serviceSuccess); const user = userEvent.setup(); render(<ClientServiceControls service={service("draft")} ownerOptions={ownerOptions} />);
    fireEvent.change(screen.getByLabelText("Primary Service owner"), { target: { value: "0" } }); await user.click(screen.getByRole("button", { name: "Update Service owner" })); expect(mocks.setServiceOwner.mock.calls[0][0].primaryOwnerMembershipId).toBe(membershipId);
    fireEvent.change(screen.getByLabelText("Primary Service owner"), { target: { value: "unassigned" } }); await user.click(screen.getByRole("button", { name: "Update Service owner" })); expect(mocks.setServiceOwner.mock.calls[1][0].primaryOwnerMembershipId).toBeNull();
  });

  it.each([
    ["draft", "Activate Service", "activateService"], ["draft", "End Service", "endService"],
    ["active", "Pause Service", "pauseService"], ["active", "End Service", "endService"],
    ["paused", "Resume Service", "resumeService"], ["paused", "End Service", "endService"],
  ] as const)("supports %s lifecycle action %s", async (status, label, mockName) => {
    mocks[mockName].mockResolvedValue(serviceSuccess); const user = userEvent.setup(); render(<ClientServiceControls service={service(status)} ownerOptions={ownerOptions} />); await user.click(button(label)); expect(mocks[mockName]).toHaveBeenCalledOnce();
  });

  it("keeps guided activation focused on ownership and activation", () => {
    render(<ClientServiceControls service={service("draft")} ownerOptions={ownerOptions} activationOnly />);
    expect(screen.getByRole("button", { name: "Activate Service" })).toBeTruthy();
    expect(screen.queryByRole("button", { name: "End Service" })).toBeNull();
    expect(screen.getByLabelText("Primary Service owner")).toBeTruthy();
  });

  it("renders ended as terminal with no administration controls", () => {
    const { container } = render(<ClientServiceControls service={service("ended")} ownerOptions={ownerOptions} />); expect(container.innerHTML).toBe("");
  });

  it.each([
    ["draft", "Activate Service", "activateService", "CLIENT_SERVICE_OWNER_REQUIRED", "Assign an active Service owner"],
    ["paused", "Resume Service", "resumeService", "CLIENT_SERVICE_DEFINITION_INACTIVE", "Service Definition is no longer active"],
  ] as const)("surfaces lifecycle blocker %s/%s safely", async (status, label, mockName, code, message) => {
    mocks[mockName].mockResolvedValue({ ok: false, code }); const user = userEvent.setup(); render(<ClientServiceControls service={service(status)} ownerOptions={ownerOptions} />); await user.click(button(label)); expect(await screen.findByText(new RegExp(message))).toBeTruthy();
  });

  it("prevents duplicate lifecycle submission while pending", async () => {
    const pending = deferred<typeof serviceSuccess>(); mocks.pauseService.mockReturnValue(pending.promise); render(<ClientServiceControls service={service("active")} ownerOptions={ownerOptions} />); const pause = button("Pause Service"); fireEvent.click(pause); fireEvent.click(pause); expect(mocks.pauseService).toHaveBeenCalledOnce();
    await act(async () => { pending.resolve(serviceSuccess); await pending.promise; }); await waitFor(() => expect(mocks.refresh).toHaveBeenCalled());
  });
});
