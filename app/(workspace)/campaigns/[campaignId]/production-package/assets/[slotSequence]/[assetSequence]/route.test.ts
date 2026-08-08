import { createHash } from "node:crypto";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  getUser: vi.fn(),
  getCurrentContext: vi.fn(),
  rpc: vi.fn(),
  storageFrom: vi.fn(),
  download: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/supabase/server", () => ({
  createClient: async () => ({ auth: { getUser: mocks.getUser } }),
}));
vi.mock("@/lib/supabase/storage-admin", () => ({
  createStorageAdminClient: () => ({
    rpc: mocks.rpc,
    storage: { from: mocks.storageFrom },
  }),
}));

import { GET } from "./route";

const campaignId = "a6000000-0000-4000-8000-000000000001";
const organizationId = "a6000000-0000-4000-8000-000000000002";
const userId = "a6000000-0000-4000-8000-000000000003";
const objectId = "a6000000-0000-4000-8000-000000000004";

function resolverRow(payload: Uint8Array, mediaType = "image/png", extension = "png", overrides: Record<string, unknown> = {}) {
  return {
    package_path: `artwork/slot-001-front/01-front.${extension}`,
    media_type: mediaType,
    byte_size: String(payload.byteLength),
    sha256_checksum: createHash("sha256").update(payload).digest("hex"),
    storage_bucket: "trusted-private-bucket",
    storage_path: "trusted/internal/object",
    storage_object_id: objectId,
    storage_object_version: "trusted-version",
    ...overrides,
  };
}

function request({ id = campaignId, slot = "1", asset = "1" } = {}) {
  return GET(new Request(`http://localhost/campaigns/${id}/production-package/assets/${slot}/${asset}`), {
    params: Promise.resolve({ campaignId: id, slotSequence: slot, assetSequence: asset }),
  });
}

function arrange(payload = new Uint8Array([1, 2, 3]), mediaType = "image/png", extension = "png") {
  const row = resolverRow(payload, mediaType, extension);
  mocks.rpc.mockResolvedValue({ data: [row], error: null });
  mocks.download.mockResolvedValue({ data: new Blob([payload], { type: mediaType }), error: null });
  return row;
}

describe("production package asset GET", () => {
  beforeEach(() => {
    mocks.getUser.mockReset().mockResolvedValue({ data: { user: { id: userId } }, error: null });
    mocks.getCurrentContext.mockReset().mockResolvedValue({ organizationId, user: { id: userId }, membership: { role: "owner" } });
    mocks.rpc.mockReset();
    mocks.storageFrom.mockReset().mockImplementation(() => ({ download: mocks.download }));
    mocks.download.mockReset();
    arrange();
  });

  it.each([
    ["PNG", "image/png", "png"],
    ["JPEG", "image/jpeg", "jpg"],
    ["WebP", "image/webp", "webp"],
    ["SVG", "image/svg+xml", "svg"],
    ["PDF", "application/pdf", "pdf"],
  ])("returns exact verified %s bytes as an attachment", async (_label, mediaType, extension) => {
    const payload = new TextEncoder().encode(`${mediaType}-bytes`);
    arrange(payload, mediaType, extension);
    const response = await request();
    expect(response.status).toBe(200);
    expect(new Uint8Array(await response.arrayBuffer())).toEqual(payload);
    expect(response.headers.get("content-type")).toBe(mediaType);
    expect(response.headers.get("content-length")).toBe(String(payload.byteLength));
    expect(response.headers.get("content-disposition")).toBe(`attachment; filename="01-front.${extension}"`);
    expect(response.headers.get("cache-control")).toBe("private, no-store, max-age=0");
    expect(response.headers.get("x-content-type-options")).toBe("nosniff");
  });

  it("calls only the service resolver with trusted context and downloads only its locator", async () => {
    await request({ slot: "2", asset: "3" });
    expect(mocks.rpc).toHaveBeenCalledWith("resolve_campaign_production_package_asset_access", {
      p_org_id: organizationId,
      p_campaign_id: campaignId,
      p_slot_sequence: 2,
      p_asset_sequence: 3,
      p_actor_user_id: userId,
    });
    expect(mocks.storageFrom).toHaveBeenCalledWith("trusted-private-bucket");
    expect(mocks.download).toHaveBeenCalledWith("trusted/internal/object");
    expect(mocks.storageFrom).not.toHaveBeenCalledWith(expect.stringContaining("2"));
  });

  it.each([
    ["Campaign UUID", { id: "A6000000-0000-4000-8000-000000000001" }],
    ["zero slot", { slot: "0" }],
    ["leading-zero slot", { slot: "01" }],
    ["signed slot", { slot: "+1" }],
    ["decimal slot", { slot: "1.0" }],
    ["exponent slot", { slot: "1e0" }],
    ["space slot", { slot: " 1" }],
    ["oversized slot", { slot: "501" }],
    ["zero asset", { asset: "0" }],
    ["leading-zero asset", { asset: "01" }],
    ["oversized asset", { asset: "51" }],
  ])("rejects noncanonical %s before authentication", async (_label, params) => {
    const response = await request(params);
    expect(response.status).toBe(404);
    expect(mocks.getUser).not.toHaveBeenCalled();
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it("returns 401 without resolving or downloading when unauthenticated", async () => {
    mocks.getUser.mockResolvedValue({ data: { user: null }, error: null });
    const response = await request();
    expect(response.status).toBe(401);
    expect(await response.text()).toBe("Authentication required.");
    expect(mocks.rpc).not.toHaveBeenCalled();
    expect(mocks.download).not.toHaveBeenCalled();
  });

  it.each([
    ["CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED", 403],
    ["CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID", 403],
    ["CAMPAIGN_NOT_FOUND", 404],
    ["CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED", 404],
    ["CAMPAIGN_PRODUCTION_PACKAGE_ASSET_NOT_FOUND", 404],
    ["CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE", 404],
    ["CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH", 409],
  ])("maps resolver failure %s without starting Storage download", async (token, status) => {
    mocks.rpc.mockResolvedValue({ data: null, error: { message: `private ${token} uuid` } });
    const response = await request();
    expect(response.status).toBe(status);
    expect(await response.text()).not.toMatch(/private|uuid/i);
    expect(mocks.download).not.toHaveBeenCalled();
  });

  it("fails closed on malformed resolver cardinality and sensitive extra fields", async () => {
    for (const data of [null, [], [resolverRow(new Uint8Array([1])), resolverRow(new Uint8Array([1]))], [{ ...resolverRow(new Uint8Array([1])), source_asset_id: "secret" }]]) {
      mocks.rpc.mockResolvedValue({ data, error: null });
      expect((await request()).status).toBe(409);
      expect(mocks.download).not.toHaveBeenCalled();
    }
  });

  it("rejects Blob MIME mismatch before hashing a response", async () => {
    const payload = new Uint8Array([1, 2, 3]); arrange(payload);
    mocks.download.mockResolvedValue({ data: new Blob([payload], { type: "image/jpeg" }), error: null });
    expect((await request()).status).toBe(409);
  });

  it("rejects Blob byte-size mismatch", async () => {
    arrange(new Uint8Array([1, 2, 3]));
    mocks.download.mockResolvedValue({ data: new Blob([new Uint8Array([1, 2])], { type: "image/png" }), error: null });
    expect((await request()).status).toBe(409);
  });

  it("counts streamed bytes and rejects a truncated replayable Blob stream", async () => {
    const payload = new Uint8Array([1, 2, 3]);
    arrange(payload);
    class TruncatedBlob extends Blob {
      override stream(): ReturnType<Blob["stream"]> {
        return new Blob([new Uint8Array([1, 2])]).stream();
      }
    }
    mocks.download.mockResolvedValue({
      data: new TruncatedBlob([payload], { type: "image/png" }),
      error: null,
    });
    expect((await request()).status).toBe(409);
  });

  it("incrementally hashes and rejects Blob digest mismatch", async () => {
    const payload = new Uint8Array([1, 2, 3]);
    mocks.rpc.mockResolvedValue({ data: [resolverRow(payload, "image/png", "png", { sha256_checksum: "c".repeat(64) })], error: null });
    mocks.download.mockResolvedValue({ data: new Blob([payload], { type: "image/png" }), error: null });
    const response = await request();
    expect(response.status).toBe(409);
    expect(await response.text()).toBe("Production package integrity could not be verified.");
  });

  it("hides Storage download failures", async () => {
    mocks.download.mockResolvedValue({ data: null, error: { message: "provider secret path" } });
    const response = await request();
    expect(response.status).toBe(409);
    expect(await response.text()).not.toMatch(/provider|path/i);
  });

  it("does not request signed URLs or create evidence/audit mutations", async () => {
    expect((await request()).status).toBe(200);
    expect(mocks.rpc).toHaveBeenCalledTimes(1);
    expect(mocks.download).toHaveBeenCalledTimes(1);
    expect(Object.keys(mocks)).toEqual(["getUser", "getCurrentContext", "rpc", "storageFrom", "download"]);
  });
});
