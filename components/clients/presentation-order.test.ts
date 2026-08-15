import { describe, expect, it } from "vitest";

import type {
  ClientContactRow,
  ClientLocationRow,
} from "@/lib/client-resources";
import {
  orderContactsForPresentation,
  orderLocationsForPresentation,
} from "./presentation-order";

const contactBase: Pick<
  ClientContactRow,
  "email" | "phone" | "purposes" | "canEdit" | "canDelete"
> = {
  email: null,
  phone: null,
  purposes: [],
  canEdit: true,
  canDelete: true,
};

const locationBase: Pick<
  ClientLocationRow,
  "addressLine2" | "state" | "postalCode" | "purposes" | "canEdit" | "canDelete"
> = {
  addressLine2: null,
  state: "WV",
  postalCode: "26501",
  purposes: [],
  canEdit: true,
  canDelete: true,
};

describe("Client resource presentation order", () => {
  it("keeps Contact cards stable when Primary switches", () => {
    const alex = {
      ...contactBase,
      contactId: "41000000-0000-4000-8000-000000000001",
      name: "Alex Smith",
      isPrimary: true,
    };
    const zoe = {
      ...contactBase,
      contactId: "41000000-0000-4000-8000-000000000002",
      name: "Zoe Smith",
      isPrimary: false,
    };

    const before = orderContactsForPresentation([alex, zoe]);
    const after = orderContactsForPresentation([
      { ...zoe, isPrimary: true },
      { ...alex, isPrimary: false },
    ]);

    expect(before.map((contact) => contact.contactId)).toEqual([
      alex.contactId,
      zoe.contactId,
    ]);
    expect(after.map((contact) => contact.contactId)).toEqual(
      before.map((contact) => contact.contactId),
    );
  });

  it("keeps Location cards stable when Primary switches", () => {
    const charleston = {
      ...locationBase,
      locationId: "42000000-0000-4000-8000-000000000001",
      addressLine1: "20 Capitol Street",
      city: "Charleston",
      isPrimary: true,
    };
    const morgantown = {
      ...locationBase,
      locationId: "42000000-0000-4000-8000-000000000002",
      addressLine1: "12 Main Street",
      city: "Morgantown",
      isPrimary: false,
    };

    const before = orderLocationsForPresentation([charleston, morgantown]);
    const after = orderLocationsForPresentation([
      { ...morgantown, isPrimary: true },
      { ...charleston, isPrimary: false },
    ]);

    expect(before.map((location) => location.locationId)).toEqual([
      charleston.locationId,
      morgantown.locationId,
    ]);
    expect(after.map((location) => location.locationId)).toEqual(
      before.map((location) => location.locationId),
    );
  });

  it("does not mutate the loaded collections", () => {
    const contacts = [
      {
        ...contactBase,
        contactId: "41000000-0000-4000-8000-000000000002",
        name: "Zoe Smith",
        isPrimary: true,
      },
      {
        ...contactBase,
        contactId: "41000000-0000-4000-8000-000000000001",
        name: "Alex Smith",
        isPrimary: false,
      },
    ];
    const originalIds = contacts.map((contact) => contact.contactId);

    orderContactsForPresentation(contacts);

    expect(contacts.map((contact) => contact.contactId)).toEqual(originalIds);
  });
});
