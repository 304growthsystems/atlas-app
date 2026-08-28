"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";

import {
  INITIAL_CLIENT_ACCESS_ROLES,
  type InitialClientAccessCandidate,
  type InitialClientAccessRole,
} from "@/lib/initial-client-access";
import { getTrustedAppUrl } from "@/lib/security";
import { createClient } from "@/lib/supabase/server";
import { hasExactOwnDataKeys, isCanonicalUuid, type ActionState } from "@/lib/validation";

const INVITATION_KEY = /^ica1_[0-9a-f]{64}$/u;
const SECRET = /^aci1_[0-9a-f]{64}$/u;
const EMAIL = /^[^\s@]+@[^\s@]+$/u;

export type InitialClientAccessIssueState = ActionState & {
  invitationUrl?: string;
};

function safeMessage(error: unknown): string {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message)
    : "";
  if (message.includes("CLIENT_ACCESS_INVITATION_ALREADY_EXISTS")) {
    return "An active invitation already exists for that initial role.";
  }
  if (message.includes("CLIENT_ACCESS_INVITATION_STALE")) {
    return "That invitation changed. Refresh and try again.";
  }
  if (message.includes("CLIENT_ACCESS_INVITATION_MEMBERSHIP_CONFLICT")
    || message.includes("CLIENT_ACCESS_INVITATION_PROFILE_CONFLICT")) {
    return "This account already has access that conflicts with the invitation.";
  }
  if (message.includes("CLIENT_ACCESS_INVITATION_UNAVAILABLE")) {
    return "This invitation is unavailable. It may be expired, revoked, used, or intended for another account.";
  }
  if (message.includes("CLIENT_ACCESS_INVITATION_OPERATION_CONFLICT")) {
    return "This request no longer matches the original invitation action. Refresh and try again.";
  }
  return "The invitation action could not be completed. Refresh and try again.";
}

function logFailure(action: string, error: unknown): void {
  const code = typeof error === "object" && error !== null && "code" in error
    && /^[A-Z0-9_]{1,20}$/u.test(String(error.code))
    ? String(error.code)
    : "UNEXPECTED";
  console.error(`Initial Client invitation ${action} failed`, { code });
}

export async function issueInitialClientAccessInvitation(
  operationId: string,
  candidates: readonly InitialClientAccessCandidate[],
  _: InitialClientAccessIssueState,
  formData: FormData,
): Promise<InitialClientAccessIssueState> {
  const candidateIndex = formData.get("candidateIndex");
  const invitedRole = formData.get("invitedRole");
  const suppliedEmail = formData.get("administratorEmail");
  const candidate = typeof candidateIndex === "string" && /^\d{1,3}$/u.test(candidateIndex)
    ? candidates[Number(candidateIndex)]
    : undefined;
  const normalizedEmail = invitedRole === "owner"
    ? candidate?.preparedOwnerEmail
    : typeof suppliedEmail === "string"
      ? suppliedEmail.normalize("NFKC").trim().toLowerCase()
      : undefined;
  if (!isCanonicalUuid(operationId) || operationId !== operationId.toLowerCase()
    || !candidate || typeof invitedRole !== "string"
    || !(INITIAL_CLIENT_ACCESS_ROLES as readonly string[]).includes(invitedRole)
    || typeof normalizedEmail !== "string" || normalizedEmail.length > 320
    || !EMAIL.test(normalizedEmail)) {
    return { message: "Review the initial Client invitation details." };
  }

  let invitationOrigin: string;
  try {
    invitationOrigin = getTrustedAppUrl("/");
  } catch (error) {
    logFailure("issuance", error);
    return { message: "Invitation links are not configured for this Atlas environment." };
  }

  try {
    const supabase = await createClient();
    const result = await (supabase as unknown as {
      rpc: (name: string, args: Record<string, unknown>) => Promise<{
        data: unknown;
        error: unknown;
      }>;
    }).rpc("issue_initial_client_access_invitation", {
      p_client_key: candidate.key,
      p_invited_role: invitedRole as InitialClientAccessRole,
      p_invited_email: normalizedEmail,
      p_expires_in_hours: 168,
      p_operation_id: operationId,
    });
    if (result.error || !Array.isArray(result.data) || result.data.length !== 1
      || !hasExactOwnDataKeys(result.data[0], [
        "invitation_key", "organization_name", "invited_role", "expires_at",
        "acceptance_path", "replayed",
      ]) || typeof result.data[0].invitation_key !== "string"
      || !INVITATION_KEY.test(result.data[0].invitation_key)
      || typeof result.data[0].organization_name !== "string"
      || result.data[0].invited_role !== invitedRole
      || typeof result.data[0].expires_at !== "string"
      || typeof result.data[0].replayed !== "boolean"
      || (result.data[0].acceptance_path !== null
        && (typeof result.data[0].acceptance_path !== "string"
          || !/^\/invitations\/aci1_[0-9a-f]{64}$/u.test(result.data[0].acceptance_path)))) {
      logFailure("issuance", result.error);
      return { message: safeMessage(result.error) };
    }
    revalidatePath("/managed-clients");
    if (result.data[0].replayed || result.data[0].acceptance_path === null) {
      return {
        success: true,
        message: "This exact issuance was already completed. The one-time link is no longer available in Atlas.",
      };
    }
    return {
      success: true,
      message: `Invitation created for ${result.data[0].organization_name}. Atlas has not sent an email. Share this link securely; it will not be shown again.`,
      invitationUrl: new URL(result.data[0].acceptance_path, invitationOrigin).toString(),
    };
  } catch (error) {
    logFailure("issuance", error);
    return { message: safeMessage(error) };
  }
}

export async function revokeInitialClientAccessInvitation(
  operationId: string,
  invitationKey: string,
  expectedVersion: number,
  previousState: ActionState,
  formData: FormData,
): Promise<ActionState> {
  void previousState;
  void formData;
  if (!isCanonicalUuid(operationId) || operationId !== operationId.toLowerCase()
    || !INVITATION_KEY.test(invitationKey)
    || !Number.isSafeInteger(expectedVersion) || expectedVersion < 1) {
    return { message: "Refresh and select a valid invitation." };
  }
  try {
    const supabase = await createClient();
    const result = await (supabase as unknown as {
      rpc: (name: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: unknown }>;
    }).rpc("revoke_initial_client_access_invitation", {
      p_invitation_key: invitationKey,
      p_expected_version: expectedVersion,
      p_operation_id: operationId,
    });
    if (result.error || !Array.isArray(result.data) || result.data.length !== 1
      || !hasExactOwnDataKeys(result.data[0], ["status", "replayed"])
      || result.data[0].status !== "revoked" || typeof result.data[0].replayed !== "boolean") {
      logFailure("revocation", result.error);
      return { message: safeMessage(result.error) };
    }
    revalidatePath("/managed-clients");
    return { success: true, message: "The invitation is revoked and can no longer be accepted." };
  } catch (error) {
    logFailure("revocation", error);
    return { message: safeMessage(error) };
  }
}

export async function acceptInitialClientAccessInvitation(
  operationId: string,
  previousState: ActionState,
  formData: FormData,
): Promise<ActionState> {
  void previousState;
  const acceptanceSecret = formData.get("acceptanceSecret");
  const invitationKey = formData.get("invitationKey");
  const rawExpectedVersion = formData.get("expectedVersion");
  const expectedVersion = typeof rawExpectedVersion === "string" && /^\d{1,16}$/u.test(rawExpectedVersion)
    ? Number(rawExpectedVersion)
    : Number.NaN;
  if (!isCanonicalUuid(operationId) || operationId !== operationId.toLowerCase()
    || typeof acceptanceSecret !== "string" || !SECRET.test(acceptanceSecret)
    || typeof invitationKey !== "string" || !INVITATION_KEY.test(invitationKey)
    || !Number.isSafeInteger(expectedVersion) || expectedVersion < 1) {
    return { message: "This invitation is unavailable. Refresh the original invitation link." };
  }
  let destination: string | null = null;
  try {
    const supabase = await createClient();
    const result = await (supabase as unknown as {
      rpc: (name: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: unknown }>;
    }).rpc("accept_initial_client_access_invitation", {
      p_acceptance_secret: acceptanceSecret,
      p_invitation_key: invitationKey,
      p_expected_version: expectedVersion,
      p_operation_id: operationId,
    });
    if (result.error || !Array.isArray(result.data) || result.data.length !== 1
      || !hasExactOwnDataKeys(result.data[0], [
        "organization_name", "accepted_role", "start_path", "replayed",
      ]) || typeof result.data[0].organization_name !== "string"
      || !INITIAL_CLIENT_ACCESS_ROLES.includes(result.data[0].accepted_role as InitialClientAccessRole)
      || result.data[0].start_path !== "/client-home"
      || typeof result.data[0].replayed !== "boolean") {
      logFailure("acceptance", result.error);
      return { message: safeMessage(result.error) };
    }
    destination = result.data[0].start_path;
  } catch (error) {
    logFailure("acceptance", error);
    return { message: safeMessage(error) };
  }
  redirect(destination);
}
