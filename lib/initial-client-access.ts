import "server-only";

import { hasExactOwnDataKeys } from "@/lib/validation";

const CLIENT_KEY = /^mcp1_[0-9a-f]{64}$/u;
const INVITATION_KEY = /^ica1_[0-9a-f]{64}$/u;
const SECRET = /^aci1_[0-9a-f]{64}$/u;
const SAFE_TEXT = /^[^<>\u0000-\u001f\u007f-\u009f]+$/u;
const UUID = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;

export const INITIAL_CLIENT_ACCESS_ROLES = ["owner", "administrator"] as const;
export type InitialClientAccessRole = typeof INITIAL_CLIENT_ACCESS_ROLES[number];
export type InitialClientAccessStatus = "not_issued" | "pending" | "expired" | "accepted" | "revoked";

export type InitialClientAccessCandidate = {
  key: string;
  organizationName: string;
  preparedOwnerEmail: string;
  ownerStatus: InitialClientAccessStatus;
  administratorStatus: InitialClientAccessStatus;
};

export type InitialClientAccessInvitation = {
  key: string;
  organizationName: string;
  invitedRole: InitialClientAccessRole;
  invitedEmail: string;
  status: Exclude<InitialClientAccessStatus, "not_issued">;
  expiresAt: string;
  version: number;
};

export type InitialClientAccessWorkspace = {
  candidates: InitialClientAccessCandidate[];
  invitations: InitialClientAccessInvitation[];
};

export type InitialClientAccessPreview = {
  key: string;
  organizationName: string;
  invitedRole: InitialClientAccessRole;
  expiresAt: string;
  version: number;
};

type RpcClient = {
  rpc: (name: string, args?: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

export class InitialClientAccessQueryError extends Error {
  constructor() {
    super("INITIAL_CLIENT_ACCESS_QUERY_FAILED");
    this.name = "InitialClientAccessQueryError";
  }
}

function safeName(value: unknown, fallback: string): string {
  if (typeof value !== "string") return fallback;
  const normalized = value.normalize("NFKC").trim();
  return [...normalized].length >= 1 && [...normalized].length <= 160
    && SAFE_TEXT.test(normalized) && !UUID.test(normalized) && !normalized.includes("@")
    ? normalized
    : fallback;
}

function safeEmail(value: unknown): string {
  if (typeof value !== "string") throw new InitialClientAccessQueryError();
  const normalized = value.normalize("NFKC").trim().toLowerCase();
  if (normalized.length < 3 || normalized.length > 320 || !/^[^\s@]+@[^\s@]+$/u.test(normalized)) {
    throw new InitialClientAccessQueryError();
  }
  return normalized;
}

function rows(result: { data: unknown; error: unknown }, limit: number): unknown[] {
  if (result.error || !Array.isArray(result.data) || result.data.length > limit) {
    throw new InitialClientAccessQueryError();
  }
  return result.data;
}

function status(value: unknown): InitialClientAccessStatus {
  if (typeof value !== "string" || ![
    "not_issued", "pending", "expired", "accepted", "revoked",
  ].includes(value)) {
    throw new InitialClientAccessQueryError();
  }
  return value as InitialClientAccessStatus;
}

function role(value: unknown): InitialClientAccessRole {
  if (value !== "owner" && value !== "administrator") {
    throw new InitialClientAccessQueryError();
  }
  return value;
}

function timestamp(value: unknown): string {
  if (typeof value !== "string" || !Number.isFinite(Date.parse(value))) {
    throw new InitialClientAccessQueryError();
  }
  return value;
}

function positiveVersion(value: unknown): number {
  if (typeof value !== "number" || !Number.isSafeInteger(value) || value < 1) {
    throw new InitialClientAccessQueryError();
  }
  return value;
}

export async function loadInitialClientAccessWorkspace(
  supabase: RpcClient,
): Promise<InitialClientAccessWorkspace | null> {
  const [candidateResult, invitationResult] = await Promise.all([
    supabase.rpc("get_initial_client_access_invitation_candidates"),
    supabase.rpc("get_initial_client_access_invitations"),
  ]);
  if (candidateResult.error || invitationResult.error) return null;
  const candidateRows = rows(candidateResult, 200);
  const invitationRows = rows(invitationResult, 100);
  return {
    candidates: candidateRows.map((row, index) => {
      if (!hasExactOwnDataKeys(row, [
        "client_key", "organization_name", "prepared_owner_email",
        "owner_invitation_status", "administrator_invitation_status",
      ]) || typeof row.client_key !== "string" || !CLIENT_KEY.test(row.client_key)) {
        throw new InitialClientAccessQueryError();
      }
      return {
        key: row.client_key,
        organizationName: safeName(row.organization_name, `Managed Client ${index + 1}`),
        preparedOwnerEmail: safeEmail(row.prepared_owner_email),
        ownerStatus: status(row.owner_invitation_status),
        administratorStatus: status(row.administrator_invitation_status),
      };
    }),
    invitations: invitationRows.map((row, index) => {
      if (!hasExactOwnDataKeys(row, [
        "invitation_key", "organization_name", "invited_role", "invited_email",
        "effective_status", "expires_at", "version",
      ]) || typeof row.invitation_key !== "string" || !INVITATION_KEY.test(row.invitation_key)) {
        throw new InitialClientAccessQueryError();
      }
      const effectiveStatus = status(row.effective_status);
      if (effectiveStatus === "not_issued") throw new InitialClientAccessQueryError();
      return {
        key: row.invitation_key,
        organizationName: safeName(row.organization_name, `Managed Client ${index + 1}`),
        invitedRole: role(row.invited_role),
        invitedEmail: safeEmail(row.invited_email),
        status: effectiveStatus,
        expiresAt: timestamp(row.expires_at),
        version: positiveVersion(row.version),
      };
    }),
  };
}

export async function loadInitialClientAccessPreview(
  supabase: RpcClient,
  acceptanceSecret: string,
): Promise<InitialClientAccessPreview | null> {
  if (!SECRET.test(acceptanceSecret)) return null;
  const result = await supabase.rpc("get_initial_client_access_invitation_preview", {
    p_acceptance_secret: acceptanceSecret,
  });
  if (result.error) return null;
  const previewRows = rows(result, 1);
  if (previewRows.length !== 1 || !hasExactOwnDataKeys(previewRows[0], [
    "invitation_key", "organization_name", "invited_role", "expires_at", "version",
  ]) || typeof previewRows[0].invitation_key !== "string"
    || !INVITATION_KEY.test(previewRows[0].invitation_key)) {
    throw new InitialClientAccessQueryError();
  }
  return {
    key: previewRows[0].invitation_key,
    organizationName: safeName(previewRows[0].organization_name, "Invited Organization"),
    invitedRole: role(previewRows[0].invited_role),
    expiresAt: timestamp(previewRows[0].expires_at),
    version: positiveVersion(previewRows[0].version),
  };
}

export function isInitialClientAccessSecret(value: string): boolean {
  return SECRET.test(value);
}
