import "server-only";

import { createClient } from "@supabase/supabase-js";
import {
  TrustedWebsiteLeadMutationError,
  type TrustedWebsiteLeadIntakeDependencies,
  type TrustedWebsiteLeadIntakeResult,
  type TrustedWebsiteLeadSourcePolicy,
} from "@/lib/trusted-website-lead-intake";
import { hasExactOwnDataKeys } from "@/lib/validation";

const SOURCE_KEYS = [
  "accepted_schema_version", "verification_public_key_base64",
  "verification_key_sha256_checksum", "replay_window_seconds", "max_body_bytes",
] as const;
const RESULT_KEYS = ["lead_id", "receipt_key", "lead_stage", "replayed"] as const;

function adminClient() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !serviceRoleKey) throw new TrustedWebsiteLeadMutationError("configuration");
  return createClient(url, serviceRoleKey, {
    auth: { autoRefreshToken: false, detectSessionInUrl: false, persistSession: false },
  });
}

function parseSource(data: unknown): TrustedWebsiteLeadSourcePolicy | null {
  if (!Array.isArray(data) || data.length > 1) throw new TrustedWebsiteLeadMutationError("configuration");
  if (data.length === 0) return null;
  const row = data[0];
  if (!hasExactOwnDataKeys(row, SOURCE_KEYS)
    || row.accepted_schema_version !== "atlas.website-lead.v1"
    || typeof row.verification_public_key_base64 !== "string"
    || typeof row.verification_key_sha256_checksum !== "string"
    || !Number.isInteger(row.replay_window_seconds)
    || !Number.isInteger(row.max_body_bytes)) {
    throw new TrustedWebsiteLeadMutationError("configuration");
  }
  return {
    acceptedSchemaVersion: row.accepted_schema_version,
    verificationPublicKey: Buffer.from(row.verification_public_key_base64, "base64"),
    verificationKeySha256Checksum: row.verification_key_sha256_checksum,
    replayWindowSeconds: row.replay_window_seconds as number,
    maxBodyBytes: row.max_body_bytes as number,
  };
}

function parseResult(data: unknown): TrustedWebsiteLeadIntakeResult {
  if (!Array.isArray(data) || data.length !== 1 || !hasExactOwnDataKeys(data[0], RESULT_KEYS)) {
    throw new TrustedWebsiteLeadMutationError("configuration");
  }
  const row = data[0];
  return {
    leadId: row.lead_id as string,
    receiptKey: row.receipt_key as string,
    leadStage: row.lead_stage as "new",
    replayed: row.replayed as boolean,
  };
}

export const trustedWebsiteLeadIntakeDependencies: TrustedWebsiteLeadIntakeDependencies = {
  async lookupSource(sourceKey) {
    const { data, error } = await adminClient().rpc(
      "get_trusted_website_lead_source_verification", { p_source_key: sourceKey },
    );
    if (error) throw new TrustedWebsiteLeadMutationError("configuration");
    return parseSource(data);
  },
  async ingest({ sourceKey, verificationKeySha256Checksum, payload, signedAt }) {
    const { data, error } = await adminClient().rpc("ingest_trusted_website_lead", {
      p_source_key: sourceKey,
      p_verification_key_sha256_checksum: verificationKeySha256Checksum,
      p_schema_version: payload.schemaVersion,
      p_source_submission_id: payload.sourceSubmissionId,
      p_occurred_at: payload.occurredAt,
      p_site_reference: payload.siteReference,
      p_form_reference: payload.formReference,
      p_contact_name: payload.contactName,
      p_business_name: payload.businessName,
      p_contact_email: payload.email,
      p_contact_phone: payload.phone,
      p_message: payload.message,
      p_primary_service_code: payload.primaryServiceCode,
      p_additional_service_codes: payload.additionalServiceCodes,
      p_contact_permission: payload.contactPermission,
      p_consent_reference: payload.consentReference,
      p_source_metadata: payload.sourceMetadata,
      p_signed_at: signedAt,
    });
    if (error) {
      if (error.message === "TRUSTED_INTAKE_OPERATION_CONFLICT") {
        throw new TrustedWebsiteLeadMutationError("conflict");
      }
      if (error.message === "TRUSTED_INTAKE_NOT_AUTHORIZED") {
        throw new TrustedWebsiteLeadMutationError("verification");
      }
      throw new TrustedWebsiteLeadMutationError("configuration");
    }
    return parseResult(data);
  },
  async recordFailure(sourceKey, category) {
    const { error } = await adminClient().rpc("record_trusted_website_lead_source_failure", {
      p_source_key: sourceKey,
      p_category: category,
    });
    if (error) throw new TrustedWebsiteLeadMutationError("configuration");
  },
};
