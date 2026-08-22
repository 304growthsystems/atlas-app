import "server-only";

import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import { isInternalRole, type InternalRole } from "@/lib/security";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

const ORGANIZATION_KEY = /^(?:org1|msp1)_[0-9a-f]{64}$/;
const MEMBERSHIP_ROLES = new Set([
  "owner", "administrator", "sales_manager", "salesperson",
  "designer", "finance", "advertiser",
]);

type RpcClient = {
  rpc: (name: string, args?: Record<string, never>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

export type OrganizationChoice = {
  organizationKey: string;
  organizationName: string;
  role: string;
};

export type CurrentMembershipContext = {
  id: string;
  organization_id: string;
  role: InternalRole;
  status: "active";
  organizations: {
    id: string;
    name: string;
    status: "active";
  };
};

const UNSAFE_PRESENTATION = /[<>\u0000-\u001f\u007f-\u009f]|\p{Cf}/u;
const UUID_IN_TEXT = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const INTERNAL_TOKEN = /(?:org1_[0-9a-f]{64}|[0-9a-f]{64}|organization_id|membership_id|profile_id|user_id|operation_id|storage\/|artwork-assets\/|artwork-intakes\/)/iu;

function presentationName(value: unknown, fallback: string): string {
  if (typeof value !== "string") throw new ApplicationQueryError("organization name");
  const normalized = value.normalize("NFKC").trim();
  if ([...normalized].length < 1
    || [...normalized].length > 160
    || UNSAFE_PRESENTATION.test(normalized)
    || UUID_IN_TEXT.test(normalized)
    || INTERNAL_TOKEN.test(normalized)
    || normalized.includes("@")) {
    return fallback;
  }
  return normalized;
}

export async function loadOrganizationChoices(
  supabase: RpcClient,
): Promise<OrganizationChoice[]> {
  const rows = requireQueryArrayData(
    "organization choices",
    await supabase.rpc("get_my_organization_choices"),
    1000,
  );
  return rows.map((row, index) => {
    if (!hasExactOwnDataKeys(row, [
      "organization_key", "organization_name", "membership_role",
    ])
      || typeof row.organization_key !== "string"
      || !ORGANIZATION_KEY.test(row.organization_key)
      || typeof row.organization_name !== "string"
      || typeof row.membership_role !== "string"
      || !MEMBERSHIP_ROLES.has(row.membership_role)) {
      throw new ApplicationQueryError("organization choices");
    }
    return {
      organizationKey: row.organization_key,
      organizationName: presentationName(
        row.organization_name,
        `Organization ${index + 1}`,
      ),
      role: row.membership_role,
    };
  });
}

export async function loadCurrentMembershipContext(
  supabase: RpcClient,
): Promise<CurrentMembershipContext | null> {
  const rows = requireQueryArrayData(
    "current membership context",
    await supabase.rpc("get_current_membership_context"),
    1,
  );
  if (rows.length === 0) return null;
  const row = rows[0];
  if (!hasExactOwnDataKeys(row, [
    "membership_id", "organization_id", "organization_name",
    "membership_role", "membership_status",
  ])
    || !isCanonicalUuid(row.membership_id)
    || !isCanonicalUuid(row.organization_id)
    || typeof row.organization_name !== "string"
    || typeof row.membership_role !== "string"
    || !isInternalRole(row.membership_role)
    || row.membership_status !== "active") {
    throw new ApplicationQueryError("current membership context");
  }
  return {
    id: row.membership_id,
    organization_id: row.organization_id,
    role: row.membership_role,
    status: "active",
    organizations: {
      id: row.organization_id,
      name: presentationName(row.organization_name, "Organization"),
      status: "active",
    },
  };
}
