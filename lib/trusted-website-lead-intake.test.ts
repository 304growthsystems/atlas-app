import { createHash, generateKeyPairSync, sign } from "node:crypto";

import { describe, expect, it, vi } from "vitest";

import {
  TRUSTED_INTAKE_SCHEMA_VERSION,
  TRUSTED_INTAKE_SIGNATURE_VERSION,
  TrustedWebsiteLeadMutationError,
  handleTrustedWebsiteLeadIntake,
  type TrustedWebsiteLeadIntakeDependencies,
  type TrustedWebsiteLeadPayload,
} from "@/lib/trusted-website-lead-intake";

const NOW = new Date("2026-08-26T16:00:00.000Z");
const SOURCE_KEY = `wli1_${"a".repeat(64)}`;
const RECEIPT_KEY = `wlr1_${"b".repeat(64)}`;
const LEAD_ID = "12345678-1234-4abc-8abc-1234567890ab";
const keys = generateKeyPairSync("ed25519");
const wrongKeys = generateKeyPairSync("ed25519");
const publicKey = keys.publicKey.export({ type: "spki", format: "der" }).subarray(-32);
const keyChecksum = createHash("sha256").update(publicKey).digest("hex");

const basePayload = {
  schema_version: TRUSTED_INTAKE_SCHEMA_VERSION,
  source_submission_id: "fixture-submission-001",
  occurred_at: "2026-08-26T15:59:00-00:00",
  site_reference: "fixture-site",
  form_reference: "contact",
  contact_name: "  Avery Customer  ",
  business_name: "  Example Studio  ",
  email: "AVERY@EXAMPLE.COM",
  message: "Please tell me about website care.",
  primary_service_code: "website_care",
  additional_service_interest_codes: ["seo_review", "content_care"],
  contact_permission: "email" as const,
  consent_reference: "consent-001",
  source_metadata: { campaign: " fictional ", page: "contact" },
};

function dependencies(overrides: Partial<TrustedWebsiteLeadIntakeDependencies> = {}) {
  const ingest = vi.fn<TrustedWebsiteLeadIntakeDependencies["ingest"]>(async () => ({
    leadId: LEAD_ID, receiptKey: RECEIPT_KEY, leadStage: "new" as const, replayed: false,
  }));
  const value: TrustedWebsiteLeadIntakeDependencies = {
    now: () => NOW,
    lookupSource: vi.fn(async () => ({
      acceptedSchemaVersion: TRUSTED_INTAKE_SCHEMA_VERSION,
      verificationPublicKey: publicKey,
      verificationKeySha256Checksum: keyChecksum,
      replayWindowSeconds: 300,
      maxBodyBytes: 1024,
    })),
    ingest,
    recordFailure: vi.fn(async () => undefined),
    ...overrides,
  };
  return { value, ingest };
}

function signedRequest(options: {
  payload?: unknown;
  rawBody?: string;
  method?: string;
  contentType?: string;
  sourceKey?: string;
  signedAt?: string;
  privateKey?: typeof keys.privateKey;
  signature?: string;
} = {}): Request {
  const rawBody = options.rawBody ?? JSON.stringify(options.payload ?? basePayload);
  const sourceKey = options.sourceKey ?? SOURCE_KEY;
  const signedAt = options.signedAt ?? NOW.toISOString();
  const signedBytes = Buffer.concat([
    Buffer.from(`${TRUSTED_INTAKE_SIGNATURE_VERSION}\n${sourceKey}\n${signedAt}\n`, "utf8"),
    Buffer.from(rawBody, "utf8"),
  ]);
  const signature = options.signature ?? sign(
    null, signedBytes, options.privateKey ?? keys.privateKey,
  ).toString("base64");
  return new Request("http://localhost/api/trusted-intake/website-leads", {
    method: options.method ?? "POST",
    headers: {
      "content-type": options.contentType ?? "application/json",
      "x-atlas-signature-version": TRUSTED_INTAKE_SIGNATURE_VERSION,
      "x-atlas-source": sourceKey,
      "x-atlas-signed-at": signedAt,
      "x-atlas-signature": signature,
    },
    body: options.method === "GET" ? undefined : rawBody,
  });
}

async function body(response: Response): Promise<Record<string, string>> {
  return response.json() as Promise<Record<string, string>>;
}

describe("trusted website Lead HTTP intake", () => {
  it("accepts a valid Ed25519 signature and forwards only normalized bounded data", async () => {
    const { value, ingest } = dependencies();
    const response = await handleTrustedWebsiteLeadIntake(signedRequest(), value);
    expect(response.status).toBe(201);
    expect(await body(response)).toEqual({ status: "accepted", receipt: RECEIPT_KEY });
    expect(response.headers.get("cache-control")).toBe("no-store");
    const input = ingest.mock.calls[0]?.[0];
    expect(input?.payload).toMatchObject({
      contactName: "Avery Customer",
      businessName: "Example Studio",
      email: "avery@example.com",
      occurredAt: "2026-08-26T15:59:00.000Z",
      additionalServiceCodes: ["content_care", "seo_review"],
      sourceMetadata: { campaign: "fictional", page: "contact" },
    } satisfies Partial<TrustedWebsiteLeadPayload>);
    expect(JSON.stringify(await body(new Response(JSON.stringify({ ok: true }))))).not.toContain(LEAD_ID);
  });

  it("returns the established receipt for an exact replay", async () => {
    const { value } = dependencies({
      ingest: vi.fn<TrustedWebsiteLeadIntakeDependencies["ingest"]>(async () => ({
        leadId: LEAD_ID, receiptKey: RECEIPT_KEY, leadStage: "new" as const, replayed: true,
      })),
    });
    const response = await handleTrustedWebsiteLeadIntake(signedRequest(), value);
    expect(response.status).toBe(200);
    expect(await body(response)).toEqual({ status: "replayed", receipt: RECEIPT_KEY });
  });

  it("rejects wrong methods before source lookup", async () => {
    const { value } = dependencies();
    const lookup = value.lookupSource as ReturnType<typeof vi.fn>;
    const response = await handleTrustedWebsiteLeadIntake(
      signedRequest({ method: "GET" }), value,
    );
    expect(response.status).toBe(405);
    expect(response.headers.get("allow")).toBe("POST");
    expect(lookup).not.toHaveBeenCalled();
  });

  it("requires the exact JSON content type", async () => {
    const { value } = dependencies();
    const response = await handleTrustedWebsiteLeadIntake(
      signedRequest({ contentType: "application/json; charset=utf-8" }), value,
    );
    expect(response.status).toBe(415);
  });

  it.each([
    ["wrong key", signedRequest({ privateKey: wrongKeys.privateKey })],
    ["changed exact bytes", (() => {
      const original = signedRequest();
      return new Request(original.url, { method: "POST", headers: original.headers,
        body: `${JSON.stringify(basePayload)} ` });
    })()],
    ["malformed signature", signedRequest({ signature: "not-base64" })],
  ])("rejects %s without mutation", async (_label, request) => {
    const { value, ingest } = dependencies();
    const response = await handleTrustedWebsiteLeadIntake(request, value);
    expect(response.status).toBe(401);
    expect(await body(response)).toEqual({ error: "The submission could not be verified." });
    expect(ingest).not.toHaveBeenCalled();
    expect(value.recordFailure).not.toHaveBeenCalled();
  });

  it("does not distinguish inactive and unknown sources", async () => {
    const { value, ingest } = dependencies({ lookupSource: vi.fn(async () => null) });
    const response = await handleTrustedWebsiteLeadIntake(signedRequest(), value);
    expect(response.status).toBe(401);
    expect(await body(response)).toEqual({ error: "The submission could not be verified." });
    expect(ingest).not.toHaveBeenCalled();
  });

  it.each([
    ["stale", "2026-08-26T15:54:59.000Z"],
    ["future", "2026-08-26T16:01:01.000Z"],
  ])("rejects a %s signed timestamp", async (_label, signedAt) => {
    const { value, ingest } = dependencies();
    const response = await handleTrustedWebsiteLeadIntake(signedRequest({ signedAt }), value);
    expect(response.status).toBe(401);
    expect(ingest).not.toHaveBeenCalled();
  });

  it("rejects a validly signed malformed body without echoing it", async () => {
    const { value, ingest } = dependencies();
    const rawBody = "{\"message\":\"Private payload that must not echo\"";
    const response = await handleTrustedWebsiteLeadIntake(signedRequest({ rawBody }), value);
    expect(response.status).toBe(400);
    expect(JSON.stringify(await body(response))).not.toContain("Private payload");
    expect(ingest).not.toHaveBeenCalled();
    expect(value.recordFailure).toHaveBeenCalledWith(SOURCE_KEY, "invalid_payload");
  });

  it("rejects unsupported schema after successful verification", async () => {
    const { value, ingest } = dependencies();
    const response = await handleTrustedWebsiteLeadIntake(signedRequest({
      payload: { ...basePayload, schema_version: "atlas.website-lead.v2" },
    }), value);
    expect(response.status).toBe(422);
    expect(ingest).not.toHaveBeenCalled();
    expect(value.recordFailure).toHaveBeenCalledWith(SOURCE_KEY, "unsupported_schema");
  });

  it("streams and rejects bodies above the source policy limit", async () => {
    const { value, ingest } = dependencies();
    const response = await handleTrustedWebsiteLeadIntake(signedRequest({
      rawBody: JSON.stringify({ ...basePayload, message: "x".repeat(1200) }),
    }), value);
    expect(response.status).toBe(413);
    expect(ingest).not.toHaveBeenCalled();
  });

  it.each([
    { ...basePayload, email: undefined, contact_permission: "email" },
    { ...basePayload, source_submission_id: "contains spaces" },
    { ...basePayload, source_metadata: { key: "secret=do-not-store" } },
    { ...basePayload, additional_service_interest_codes: ["website_care"] },
    { ...basePayload, unexpected: "field" },
  ])("rejects malformed or unsafe payload %#", async (payload) => {
    const { value, ingest } = dependencies();
    const response = await handleTrustedWebsiteLeadIntake(signedRequest({ payload }), value);
    expect(response.status).toBe(400);
    expect(ingest).not.toHaveBeenCalled();
  });

  it.each([
    ["conflict", 409],
    ["configuration", 503],
    ["verification", 401],
  ] as const)("redacts %s database failures", async (kind, expectedStatus) => {
    const { value } = dependencies({
      ingest: vi.fn(async () => { throw new TrustedWebsiteLeadMutationError(kind); }),
    });
    const response = await handleTrustedWebsiteLeadIntake(signedRequest(), value);
    expect(response.status).toBe(expectedStatus);
    const serialized = JSON.stringify(await body(response));
    expect(serialized).not.toContain(SOURCE_KEY);
    expect(serialized).not.toContain(LEAD_ID);
    expect(serialized).not.toContain("TRUSTED_INTAKE");
  });
});
