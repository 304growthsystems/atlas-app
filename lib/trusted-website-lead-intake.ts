import { createPublicKey, verify as verifyDetachedSignature } from "node:crypto";
import { z } from "zod";

export const TRUSTED_INTAKE_SIGNATURE_VERSION = "atlas-ed25519-v1";
export const TRUSTED_INTAKE_SCHEMA_VERSION = "atlas.website-lead.v1";
export const TRUSTED_INTAKE_HARD_BODY_LIMIT = 32_768;

const SOURCE_KEY = /^wli1_[0-9a-f]{64}$/u;
const RECEIPT_KEY = /^wlr1_[0-9a-f]{64}$/u;
const SUBMISSION_ID = /^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/u;
const SERVICE_CODE = /^[a-z][a-z0-9_]{0,63}$/u;
const METADATA_KEY = /^[a-z][a-z0-9_]{0,31}$/u;
const SIGNED_AT = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?Z$/u;
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/u;
const PHONE = /^\+?[0-9() .-]{7,40}$/u;
const UNSAFE_TEXT = /[<>\u0000-\u001f\u007f-\u009f]|\p{Cf}/u;
const SENSITIVE_TEXT = /(password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)\s*[:=]|(^|[^0-9])[0-9][0-9 -]{11,23}[0-9]([^0-9]|$)|(^|[^A-Za-z0-9])(sk|pk|rk)_[A-Za-z0-9_-]{16,}|eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/iu;
const ED25519_SPKI_PREFIX = Buffer.from("302a300506032b6570032100", "hex");

const payloadSchema = z.object({
  schema_version: z.string(),
  source_submission_id: z.string(),
  occurred_at: z.string(),
  site_reference: z.string(),
  form_reference: z.string().optional(),
  contact_name: z.string(),
  business_name: z.string().optional(),
  email: z.string().optional(),
  phone: z.string().optional(),
  message: z.string().optional(),
  primary_service_code: z.string().optional(),
  additional_service_interest_codes: z.array(z.string()).max(5).optional(),
  contact_permission: z.enum(["email", "phone", "email_and_phone"]),
  consent_reference: z.string().optional(),
  source_metadata: z.record(z.string(), z.string()).optional(),
}).strict();

export type TrustedWebsiteLeadSourcePolicy = {
  acceptedSchemaVersion: string;
  verificationPublicKey: Uint8Array;
  verificationKeySha256Checksum: string;
  replayWindowSeconds: number;
  maxBodyBytes: number;
};

export type TrustedWebsiteLeadPayload = {
  schemaVersion: string;
  sourceSubmissionId: string;
  occurredAt: string;
  siteReference: string;
  formReference: string | null;
  contactName: string;
  businessName: string | null;
  email: string | null;
  phone: string | null;
  message: string | null;
  primaryServiceCode: string | null;
  additionalServiceCodes: string[];
  contactPermission: "email" | "phone" | "email_and_phone";
  consentReference: string | null;
  sourceMetadata: Record<string, string>;
};

export type TrustedWebsiteLeadIntakeResult = {
  leadId: string;
  receiptKey: string;
  leadStage: "new";
  replayed: boolean;
};

export class TrustedWebsiteLeadMutationError extends Error {
  constructor(public readonly kind: "conflict" | "configuration" | "verification") {
    super("TRUSTED_WEBSITE_LEAD_MUTATION_FAILED");
    this.name = "TrustedWebsiteLeadMutationError";
  }
}

export type TrustedWebsiteLeadIntakeDependencies = {
  lookupSource: (sourceKey: string) => Promise<TrustedWebsiteLeadSourcePolicy | null>;
  ingest: (input: {
    sourceKey: string;
    verificationKeySha256Checksum: string;
    payload: TrustedWebsiteLeadPayload;
    signedAt: string;
  }) => Promise<TrustedWebsiteLeadIntakeResult>;
  recordFailure?: (sourceKey: string, category: TrustedWebsiteLeadFailureCategory) => Promise<void>;
  now?: () => Date;
};

export type TrustedWebsiteLeadFailureCategory =
  | "invalid_payload"
  | "unsupported_schema"
  | "replay_conflict"
  | "routing_unavailable"
  | "temporary_failure";

class ProtocolFailure extends Error {
  constructor(public readonly status: number, public readonly publicMessage: string) {
    super("TRUSTED_WEBSITE_LEAD_PROTOCOL_FAILED");
  }
}

function safeJson(status: number, body: Record<string, string>): Response {
  return Response.json(body, {
    status,
    headers: {
      "cache-control": "no-store",
      "x-content-type-options": "nosniff",
    },
  });
}

function fail(status: number, message: string): never {
  throw new ProtocolFailure(status, message);
}

function canonicalText(value: string, maxLength: number): string {
  const normalized = value.normalize("NFKC").trim();
  if (normalized.length === 0 || Array.from(normalized).length > maxLength
    || UNSAFE_TEXT.test(normalized) || SENSITIVE_TEXT.test(normalized)) {
    fail(400, "The submission is invalid.");
  }
  return normalized;
}

function optionalText(value: string | undefined, maxLength: number): string | null {
  return value === undefined ? null : canonicalText(value, maxLength);
}

function parseTimestamp(value: string, signedHeader = false): string {
  if ((signedHeader && !SIGNED_AT.test(value)) || !Number.isFinite(Date.parse(value))) {
    fail(signedHeader ? 401 : 400,
      signedHeader ? "The submission could not be verified." : "The submission is invalid.");
  }
  return new Date(value).toISOString();
}

function normalizePayload(raw: unknown): TrustedWebsiteLeadPayload {
  const parsed = payloadSchema.safeParse(raw);
  if (!parsed.success) fail(400, "The submission is invalid.");
  const value = parsed.data;
  const sourceSubmissionId = canonicalText(value.source_submission_id, 128);
  if (!SUBMISSION_ID.test(sourceSubmissionId)) fail(400, "The submission is invalid.");
  const email = optionalText(value.email, 320)?.toLowerCase() ?? null;
  const phone = optionalText(value.phone, 40);
  if ((!email && !phone) || (email && !EMAIL.test(email)) || (phone && !PHONE.test(phone))) {
    fail(400, "The submission is invalid.");
  }
  if ((value.contact_permission === "email" && !email)
    || (value.contact_permission === "phone" && !phone)
    || (value.contact_permission === "email_and_phone" && (!email || !phone))) {
    fail(400, "The submission is invalid.");
  }
  const primaryServiceCode = value.primary_service_code === undefined
    ? null : canonicalText(value.primary_service_code, 64).toLowerCase();
  if (primaryServiceCode && !SERVICE_CODE.test(primaryServiceCode)) {
    fail(400, "The submission is invalid.");
  }
  const additionalServiceCodes = (value.additional_service_interest_codes ?? [])
    .map((code) => canonicalText(code, 64).toLowerCase()).sort();
  if (additionalServiceCodes.some((code) => !SERVICE_CODE.test(code))
    || new Set(additionalServiceCodes).size !== additionalServiceCodes.length
    || (primaryServiceCode !== null && additionalServiceCodes.includes(primaryServiceCode))) {
    fail(400, "The submission is invalid.");
  }
  const metadataEntries = Object.entries(value.source_metadata ?? {});
  if (metadataEntries.length > 8) fail(400, "The submission is invalid.");
  const sourceMetadata: Record<string, string> = {};
  for (const [key, metadataValue] of metadataEntries.sort(([left], [right]) => left.localeCompare(right))) {
    if (!METADATA_KEY.test(key)) fail(400, "The submission is invalid.");
    sourceMetadata[key] = canonicalText(metadataValue, 160);
  }
  return {
    schemaVersion: canonicalText(value.schema_version, 64),
    sourceSubmissionId,
    occurredAt: parseTimestamp(value.occurred_at),
    siteReference: canonicalText(value.site_reference, 160),
    formReference: optionalText(value.form_reference, 120),
    contactName: canonicalText(value.contact_name, 160),
    businessName: optionalText(value.business_name, 160),
    email,
    phone,
    message: optionalText(value.message, 2000),
    primaryServiceCode,
    additionalServiceCodes,
    contactPermission: value.contact_permission,
    consentReference: optionalText(value.consent_reference, 160),
    sourceMetadata,
  };
}

async function readBoundedBody(request: Request, maxBytes: number): Promise<Uint8Array> {
  const contentLength = request.headers.get("content-length");
  if (contentLength !== null) {
    if (!/^\d+$/u.test(contentLength) || Number(contentLength) > maxBytes) {
      fail(413, "The submission is too large.");
    }
  }
  if (!request.body) return new Uint8Array();
  const reader = request.body.getReader();
  const chunks: Uint8Array[] = [];
  let length = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    length += value.byteLength;
    if (length > maxBytes) {
      await reader.cancel();
      fail(413, "The submission is too large.");
    }
    chunks.push(value);
  }
  const body = new Uint8Array(length);
  let offset = 0;
  for (const chunk of chunks) {
    body.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return body;
}

function decodeBase64(value: string, expectedBytes: number): Buffer {
  const expectedLength = Math.ceil(expectedBytes / 3) * 4;
  if (value.length !== expectedLength || !/^[A-Za-z0-9+/]+={0,2}$/u.test(value)) {
    fail(401, "The submission could not be verified.");
  }
  const decoded = Buffer.from(value, "base64");
  if (decoded.byteLength !== expectedBytes || decoded.toString("base64") !== value) {
    fail(401, "The submission could not be verified.");
  }
  return decoded;
}

function verifySignature(input: {
  sourceKey: string;
  signedAt: string;
  rawBody: Uint8Array;
  signature: string;
  publicKey: Uint8Array;
}): void {
  if (input.publicKey.byteLength !== 32) fail(503, "Intake is temporarily unavailable.");
  const signedPrefix = Buffer.from(
    `${TRUSTED_INTAKE_SIGNATURE_VERSION}\n${input.sourceKey}\n${input.signedAt}\n`, "utf8",
  );
  const message = Buffer.concat([signedPrefix, Buffer.from(input.rawBody)]);
  const key = createPublicKey({
    key: Buffer.concat([ED25519_SPKI_PREFIX, Buffer.from(input.publicKey)]),
    format: "der",
    type: "spki",
  });
  if (!verifyDetachedSignature(null, message, key, decodeBase64(input.signature, 64))) {
    fail(401, "The submission could not be verified.");
  }
}

export async function handleTrustedWebsiteLeadIntake(
  request: Request,
  dependencies: TrustedWebsiteLeadIntakeDependencies,
): Promise<Response> {
  let verifiedSourceKey: string | null = null;
  try {
    if (request.method !== "POST") {
      return new Response(null, { status: 405, headers: { allow: "POST", "cache-control": "no-store" } });
    }
    if (request.headers.get("content-type") !== "application/json") {
      fail(415, "The content type is not supported.");
    }
    const signatureVersion = request.headers.get("x-atlas-signature-version");
    const sourceKey = request.headers.get("x-atlas-source");
    const signedAtHeader = request.headers.get("x-atlas-signed-at");
    const signature = request.headers.get("x-atlas-signature");
    if (signatureVersion !== TRUSTED_INTAKE_SIGNATURE_VERSION
      || sourceKey === null || !SOURCE_KEY.test(sourceKey)
      || signedAtHeader === null || signature === null) {
      fail(401, "The submission could not be verified.");
    }
    const signedAt = parseTimestamp(signedAtHeader, true);
    const source = await dependencies.lookupSource(sourceKey);
    if (!source) fail(401, "The submission could not be verified.");
    if (source.acceptedSchemaVersion !== TRUSTED_INTAKE_SCHEMA_VERSION
      || source.verificationPublicKey.byteLength !== 32
      || !/^[0-9a-f]{64}$/u.test(source.verificationKeySha256Checksum)
      || !Number.isInteger(source.replayWindowSeconds)
      || source.replayWindowSeconds < 60 || source.replayWindowSeconds > 900
      || !Number.isInteger(source.maxBodyBytes)
      || source.maxBodyBytes < 1024 || source.maxBodyBytes > TRUSTED_INTAKE_HARD_BODY_LIMIT) {
      fail(503, "Intake is temporarily unavailable.");
    }
    const now = (dependencies.now ?? (() => new Date()))().getTime();
    const signedTime = Date.parse(signedAt);
    if (signedTime < now - source.replayWindowSeconds * 1000 || signedTime > now + 60_000) {
      fail(401, "The submission could not be verified.");
    }
    const rawBody = await readBoundedBody(request, source.maxBodyBytes);
    verifySignature({ sourceKey, signedAt: signedAtHeader, rawBody, signature,
      publicKey: source.verificationPublicKey });
    verifiedSourceKey = sourceKey;
    let rawPayload: unknown;
    try {
      rawPayload = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(rawBody));
    } catch {
      fail(400, "The submission is invalid.");
    }
    const payload = normalizePayload(rawPayload);
    if (payload.schemaVersion !== source.acceptedSchemaVersion) {
      fail(422, "The submission schema is not supported.");
    }
    const result = await dependencies.ingest({
      sourceKey,
      verificationKeySha256Checksum: source.verificationKeySha256Checksum,
      payload,
      signedAt,
    });
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/iu.test(result.leadId)
      || !RECEIPT_KEY.test(result.receiptKey) || result.leadStage !== "new"
      || typeof result.replayed !== "boolean") {
      fail(503, "Intake is temporarily unavailable.");
    }
    return safeJson(result.replayed ? 200 : 201, {
      status: result.replayed ? "replayed" : "accepted",
      receipt: result.receiptKey,
    });
  } catch (error) {
    if (verifiedSourceKey && dependencies.recordFailure) {
      let category: TrustedWebsiteLeadFailureCategory = "temporary_failure";
      if (error instanceof ProtocolFailure && error.status === 400) category = "invalid_payload";
      if (error instanceof ProtocolFailure && error.status === 422) category = "unsupported_schema";
      if (error instanceof TrustedWebsiteLeadMutationError && error.kind === "conflict") {
        category = "replay_conflict";
      }
      if (error instanceof TrustedWebsiteLeadMutationError && error.kind === "configuration") {
        category = "routing_unavailable";
      }
      await dependencies.recordFailure(verifiedSourceKey, category).catch(() => undefined);
    }
    if (error instanceof ProtocolFailure) {
      return safeJson(error.status, { error: error.publicMessage });
    }
    if (error instanceof TrustedWebsiteLeadMutationError) {
      if (error.kind === "conflict") return safeJson(409, { error: "The submission conflicts with an earlier delivery." });
      if (error.kind === "verification") return safeJson(401, { error: "The submission could not be verified." });
    }
    return safeJson(503, { error: "Intake is temporarily unavailable." });
  }
}
