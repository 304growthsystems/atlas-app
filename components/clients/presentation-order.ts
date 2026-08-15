import type {
  ClientContactRow,
  ClientLocationRow,
} from "@/lib/client-resources";

const presentationCollator = new Intl.Collator("en", {
  numeric: true,
  sensitivity: "base",
});

function compareText(left: string, right: string): number {
  return presentationCollator.compare(left, right);
}

/**
 * Keep Contact cards in a deterministic, primary-independent order. The read
 * contract intentionally returns the primary Contact first; presentation must
 * not repeat that behavior or switching Primary visibly moves both cards.
 */
export function orderContactsForPresentation(
  contacts: readonly ClientContactRow[],
): ClientContactRow[] {
  return [...contacts].sort((left, right) => (
    compareText(left.name, right.name)
    || compareText(left.email ?? "", right.email ?? "")
    || compareText(left.contactId, right.contactId)
  ));
}

/**
 * Keep Location cards in a deterministic, primary-independent address order.
 */
export function orderLocationsForPresentation(
  locations: readonly ClientLocationRow[],
): ClientLocationRow[] {
  return [...locations].sort((left, right) => (
    compareText(left.city, right.city)
    || compareText(left.state, right.state)
    || compareText(left.addressLine1, right.addressLine1)
    || compareText(left.addressLine2 ?? "", right.addressLine2 ?? "")
    || compareText(left.postalCode, right.postalCode)
    || compareText(left.locationId, right.locationId)
  ));
}
