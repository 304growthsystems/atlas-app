import { createHash, randomBytes, randomUUID } from "node:crypto";
import { spawn, spawnSync } from "node:child_process";
import { createClient } from "@supabase/supabase-js";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const userIdPlaceholder = "91000000-0000-0000-0000-000000000001";
const advertiserA = randomUUID();
const advertiserB = randomUUID();
const campaignId = randomUUID();
const slotA = randomUUID();
const slotB = randomUUID();
const opportunityId = randomUUID();
const placementId = randomUUID();
const paymentRequirementId = randomUUID();
const paymentReceiptId = randomUUID();
const paymentClearanceId = randomUUID();
const paymentAllocationId = randomUUID();
const duplicateConfirmationOperationId = randomUUID();
const competingConfirmationOperationA = randomUUID();
const competingConfirmationOperationB = randomUUID();
const cancellationConfirmationOperationId = randomUUID();
const reversalConfirmationOperationId = randomUUID();
const paymentReversalOperationId = randomUUID();
const taskTargetUserId = randomUUID();
const taskTargetMembershipId = randomUUID();
const phaseDProductionProbeNames = [
  "duplicateRelease",
  "genericTransition",
  "controlledCancellation",
  "paymentReversal",
  "artworkRevision",
  "slotMutation",
];
const phaseEProductionProbeNames = [
  "e6PackageDuplicate",
  "e6PackageDifferent",
  "e6PackageOperationReuseA",
  "e6PackageOperationReuseB",
  "e6PackageCancelCancellationFirst",
  "e6PackageCancelPackageFirst",
  "e6PackageSubmissionSubmissionFirst",
  "e6PackageSubmissionPackageFirst",
  "e6AdvertiserRename",
  "e6ArtworkMutation",
  "e6StorageMutation",
  "e6SubmissionDuplicate",
  "e6SubmissionDifferent",
  "e6SubmissionOperationReuseA",
  "e6SubmissionOperationReuseB",
  "e6SubmissionCancelCancellationFirst",
  "e6SubmissionCancelSubmissionFirst",
  "e6SubmissionGeneric",
  "e6SubmissionDirect",
  "e6SubmissionMailed",
  "e6LifecycleReplay",
  "e6CanceledReplay",
];
const productionProbeNames = [
  ...phaseDProductionProbeNames,
  ...phaseEProductionProbeNames,
];
const productionFixtures = Object.fromEntries(productionProbeNames.map((name) => [name, {
  campaignId: randomUUID(),
  slotId: randomUUID(),
  advertiserId: randomUUID(),
  opportunityId: randomUUID(),
  placementId: randomUUID(),
  packageId: randomUUID(),
  versionId: randomUUID(),
  reviewId: randomUUID(),
  assetId: randomUUID(),
  storageObjectId: randomUUID(),
  requirementId: randomUUID(),
  receiptId: randomUUID(),
  clearanceId: randomUUID(),
  allocationId: randomUUID(),
  releaseOperationId: randomUUID(),
  packageOperationA: randomUUID(),
  packageOperationB: randomUUID(),
  submissionOperationA: randomUUID(),
  submissionOperationB: randomUUID(),
  reversalOperationId: randomUUID(),
  laterVersionId: randomUUID(),
}]));
const cli = process.platform === "win32" ? "npx.cmd" : "npx";

const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const jsonb = (value) => `${quote(JSON.stringify(value))}::jsonb`;
const sha256Hex = (value) => createHash("sha256").update(value).digest("hex");

const canonicalJson = (value) => {
  if (value === null || typeof value === "boolean" || typeof value === "string" || typeof value === "number") {
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) return `[${value.map(canonicalJson).join(",")}]`;
  const keys = Object.keys(value).sort();
  return `{${keys.map((key) => `${JSON.stringify(key)}:${canonicalJson(value[key])}`).join(",")}}`;
};

const productionPackageSpecifications = {
  finished_width: "9",
  finished_height: "12.25",
  dimension_unit: "in",
  bleed: "0.125",
  safe_margin: "0.25",
  printed_sides: 2,
  color_mode: "CMYK",
  minimum_resolution_dpi: 300,
  stock_substrate: "Gloss cover",
  finish_coating: "Aqueous",
  output_profile: null,
  preferred_print_method: null,
  proof_type: null,
  quantity_tolerance_percent: null,
  notes: null,
};

const extensionForMime = (mimeType) => ({
  "image/png": "png",
  "image/jpeg": "jpg",
  "image/webp": "webp",
  "image/svg+xml": "svg",
  "application/pdf": "pdf",
})[mimeType];

const safeProductionPathComponent = (value, fallback) => {
  let component = value.normalize("NFKC").toLowerCase()
    .replace(/[^a-z0-9]+/gu, "-").replace(/^-+|-+$/gu, "")
    .slice(0, 60).replace(/-+$/gu, "");
  if (!component) component = fallback;
  if (/^(?:con|prn|aux|nul|com[1-9]|lpt[1-9])$/u.test(component)) component = `safe-${component}`;
  return component;
};

const productionPackagePath = (slot, asset) => {
  const slotNumber = String(slot.slot_sequence).padStart(3, "0");
  const assetNumber = String(asset.asset_sequence).padStart(2, "0");
  return `artwork/slot-${slotNumber}-${safeProductionPathComponent(slot.identifier, `slot-${slotNumber}`)}/${assetNumber}-${safeProductionPathComponent(asset.asset_role, `asset-${assetNumber}`)}.${extensionForMime(asset.mime_type)}`;
};

function localSupabaseConfiguration() {
  let url = process.env.SUPABASE_URL ?? process.env.NEXT_PUBLIC_SUPABASE_URL;
  let anonKey = process.env.SUPABASE_ANON_KEY ?? process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  let serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !anonKey || !serviceRoleKey) {
    const statusCommand = process.platform === "win32" ? (process.env.ComSpec ?? "cmd.exe") : cli;
    const statusArgs = process.platform === "win32"
      ? ["/d", "/s", "/c", cli, "supabase", "status", "-o", "json"]
      : ["supabase", "status", "-o", "json"];
    const result = spawnSync(statusCommand, statusArgs, {
      encoding: "utf8",
      windowsHide: true,
    });
    if (result.status !== 0) {
      const detail = result.stderr || result.stdout || result.error?.message || "unknown error";
      throw new Error(`local Supabase status unavailable: ${detail.trim()}`);
    }
    let status;
    try { status = JSON.parse(result.stdout); } catch { throw new Error("local Supabase status returned invalid JSON"); }
    const statusUrl = status.API_URL ?? status.api_url;
    if (url && statusUrl && new URL(url).origin !== new URL(statusUrl).origin) {
      throw new Error("fixture prerequisite failed: environment points to a different local Supabase instance");
    }
    url ??= statusUrl;
    anonKey ??= status.ANON_KEY ?? status.PUBLISHABLE_KEY ?? status.anon_key;
    serviceRoleKey ??= status.SERVICE_ROLE_KEY ?? status.SECRET_KEY ?? status.service_role_key;
  }
  if (!url || !anonKey || !serviceRoleKey) throw new Error("fixture prerequisite failed: local Supabase URL and keys are unavailable");
  const parsed = new URL(url);
  if (!["127.0.0.1", "localhost", "::1", "[::1]"].includes(parsed.hostname.toLowerCase())) {
    throw new Error("fixture prerequisite failed: concurrency harness refuses non-loopback Supabase URLs");
  }
  return { url: parsed.origin, anonKey, serviceRoleKey };
}

const psql = (sql) => new Promise((resolve) => {
  const child = spawn("docker", ["exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq"], { stdio: ["pipe", "pipe", "pipe"], windowsHide: true });
  let stdout = "";
  let stderr = "";
  let settled = false;
  const finish = (result) => { if (!settled) { settled = true; resolve(result); } };
  child.stdout.on("data", (chunk) => { stdout += chunk; });
  child.stderr.on("data", (chunk) => { stderr += chunk; });
  child.on("error", (error) => finish({ ok: false, stdout: "", stderr: error.message }));
  child.on("close", (code) => finish({ ok: code === 0, stdout: stdout.trim(), stderr: stderr.trim() }));
  child.stdin.end(sql);
});

const must = async (name, sql) => {
  const result = await psql(sql);
  if (!result.ok) throw new Error(`${name}: ${result.stderr}`);
  return result;
};

let fixtureUserId;
let organizationId;
let membershipId;
let anonClient;
let adminClient;

const authenticatedSql = (statement) => `
  begin;
  set local request.jwt.claim.sub=${quote(fixtureUserId ?? userIdPlaceholder)};
  set local role authenticated;
  ${statement}
  rollback;
`;

const concurrentSql = (statement) => `
  set default_transaction_isolation='read committed';
  set lock_timeout='5s';
  set statement_timeout='10s';
  set request.jwt.claim.sub=${quote(fixtureUserId)};
  set role authenticated;
  ${statement}
`;

const databaseErrorToken = (result) => {
  const errorLine = result.stderr
    .split(/\r?\n/u)
    .find((line) => line.startsWith("ERROR:"));
  return errorLine?.slice("ERROR:".length).trim() ?? null;
};

const validateRaceFailures = (name, results, acceptableFailures) => {
  for (const result of results.filter((item) => !item.ok)) {
    if (result.stderr.includes("deadlock detected") || result.stderr.includes("lock timeout")) {
      throw new Error(`${name}: lock-order failure: ${result.stderr}`);
    }
    if (!acceptableFailures.some((message) => result.stderr.includes(message))) {
      throw new Error(`${name}: unsafe failure: ${result.stderr}`);
    }
  }
};

const race = async (name, statements, verify, acceptableFailures, assertOutcome) => {
  const results = await Promise.all(statements.map((statement) => psql(concurrentSql(statement))));
  validateRaceFailures(name, results, acceptableFailures);
  assertOutcome(results);
  await must(`${name} committed-state verification`, verify(results));
  console.log(`PASS: ${name}`);
};

const orderedRace = async (
  name,
  signalId,
  leaderStatement,
  followerStatement,
  verify,
  acceptableFailures,
  assertOutcome,
) => {
  const leader = psql(concurrentSql(leaderStatement));
  let signaled = false;
  for (let attempt = 0; attempt < 50; attempt += 1) {
    const lock = await psql(`select count(*) from pg_catalog.pg_locks where locktype='advisory' and classid=8606 and objid=${signalId} and objsubid=2 and granted;`);
    if (!lock.ok) throw new Error(`${name}: leader synchronization failed: ${lock.stderr}`);
    if (lock.stdout === "1") {
      signaled = true;
      break;
    }
    await new Promise((resolve) => setTimeout(resolve, 20));
  }
  if (!signaled) {
    const leaderResult = await leader;
    throw new Error(`${name}: leader did not publish its advisory synchronization lock: ${leaderResult.stderr || leaderResult.stdout}`);
  }
  const follower = psql(concurrentSql(followerStatement));
  const results = await Promise.all([leader, follower]);
  validateRaceFailures(name, results, acceptableFailures);
  assertOutcome(results);
  await must(`${name} committed-state verification`, verify(results));
  console.log(`PASS: ${name}`);
};

const commonAuthorizationChecks = () => `
  if not exists(select 1 from auth.users where id=${quote(fixtureUserId)}::uuid) then raise exception 'fixture prerequisite failed: auth user missing from harness database'; end if;
  if not exists(select 1 from public.organizations where id=${quote(organizationId)}::uuid) then raise exception 'fixture prerequisite failed: organization missing'; end if;
  if not exists(select 1 from public.organizations where id=${quote(organizationId)}::uuid and status='active') then raise exception 'fixture prerequisite failed: organization inactive'; end if;
  if not exists(select 1 from public.organization_memberships where organization_id=${quote(organizationId)}::uuid and user_id=${quote(fixtureUserId)}::uuid) then raise exception 'fixture prerequisite failed: membership missing'; end if;
  if not exists(select 1 from public.organization_memberships where organization_id=${quote(organizationId)}::uuid and user_id=${quote(fixtureUserId)}::uuid and status='active') then raise exception 'fixture prerequisite failed: membership inactive'; end if;
  if not exists(select 1 from public.organization_memberships where organization_id=${quote(organizationId)}::uuid and user_id=${quote(fixtureUserId)}::uuid and status='active' and role in ('owner','administrator','sales_manager')) then raise exception 'fixture prerequisite failed: membership role not permitted'; end if;
  if not exists(select 1 from public.profiles where id=${quote(fixtureUserId)}::uuid) then raise exception 'fixture prerequisite failed: profile missing'; end if;
  if not exists(select 1 from public.profiles where id=${quote(fixtureUserId)}::uuid and status='active') then raise exception 'fixture prerequisite failed: profile inactive'; end if;
  if not exists(select 1 from public.profiles where id=${quote(fixtureUserId)}::uuid and status='active' and active_organization_id=${quote(organizationId)}::uuid) then raise exception 'fixture prerequisite failed: active organization mismatch'; end if;
`;

const preflight = async (name, recordChecks, rpcStatements) => {
  const { data: { user }, error } = await anonClient.auth.getUser();
  if (error || !user) throw new Error(`${name} preflight: anon-client session is unavailable`);
  if (user.id !== fixtureUserId) throw new Error(`${name} preflight: session belongs to the wrong disposable user`);
  await must(`${name} authorization preflight`, `do $preflight$ begin ${commonAuthorizationChecks()} ${recordChecks} end $preflight$;`);
  for (const [index, statement] of rpcStatements.entries()) {
    await must(`${name} RPC preflight ${index + 1}`, authenticatedSql(statement));
  }
  console.log(`PASS: ${name} authorization preflight`);
};

const advertiserPayload = (name) => ({
  name, category: "Services", contact_name: "Race Contact", email: "race@local.test", phone: "",
  address_line_1: "2 Race St", address_line_2: "", city: "Atlas", state: "NY", postal_code: "10002",
});
const campaignPayload = (slotCount) => ({
  name: "Cancel Race", territory: "A", product_type: "Postcard", currency: "USD", publication_date: "2028-03-05",
  sales_deadline: "2028-03-01", artwork_deadline: "2028-03-02", proof_deadline: "2028-03-03", print_deadline: "2028-03-04",
  mailing_quantity: 100, estimated_printing_cost_cents: 0, estimated_postage_cost_cents: 0, slot_count: slotCount,
  standard_slot_price_cents: 10000, category_exclusivity_enabled: false,
});

const productionFixtureSetupSql = () => Object.entries(productionFixtures).map(([name, fixture]) => {
  const assetPath = `d3b4-concurrency/${organizationId}/${fixture.assetId}.png`;
  return `
    insert into public.advertisers(id,organization_id,name,normalized_name,category)
      values(${quote(fixture.advertiserId)},${quote(organizationId)},${quote(`D3B4 ${name}`)},${quote(`d3b4 ${name} ${fixture.advertiserId}`)},'Services');
    insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,status)
      values(${quote(fixture.campaignId)},${quote(organizationId)},${quote(`D3B4 ${name}`)},'A','Postcard','USD','2028-07-05','2028-07-01','2028-07-02','2028-07-03','2028-07-04',100,0,0,1,10000,'proofing');
    insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency)
      values(${quote(fixture.slotId)},${quote(organizationId)},${quote(fixture.campaignId)},'Slot 1','Front','sold',10000,'USD');
    insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage,estimated_value_cents)
      values(${quote(fixture.opportunityId)},${quote(organizationId)},${quote(fixture.advertiserId)},${quote(fixture.campaignId)},${quote(membershipId)},'won',10000);
    insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category,artwork_status)
      values(${quote(fixture.placementId)},${quote(organizationId)},${quote(fixture.campaignId)},${quote(fixture.slotId)},${quote(fixture.advertiserId)},${quote(fixture.opportunityId)},${quote(membershipId)},'confirmed',10000,'USD','Services','print_ready');
    insert into public.artwork_packages(id,organization_id,placement_id,requirement_summary,required_asset_count,due_at,requested_by_membership_id)
      values(${quote(fixture.packageId)},${quote(organizationId)},${quote(fixture.placementId)},'Final production artwork',1,now()+interval '1 day',${quote(membershipId)});
    insert into public.artwork_versions(id,organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id)
      values(${quote(fixture.versionId)},${quote(organizationId)},${quote(fixture.packageId)},1,'designer_created',${quote(membershipId)});
    update public.artwork_packages set current_version_id=${quote(fixture.versionId)}::uuid where id=${quote(fixture.packageId)}::uuid;
    insert into public.artwork_review_decisions(id,organization_id,placement_id,artwork_package_id,artwork_version_id,reviewing_membership_id,decision)
      values(${quote(fixture.reviewId)},${quote(organizationId)},${quote(fixture.placementId)},${quote(fixture.packageId)},${quote(fixture.versionId)},${quote(membershipId)},'approve');
    insert into public.artwork_assets(id,organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size,metadata)
      values(${quote(fixture.assetId)},${quote(organizationId)},${quote(fixture.versionId)},'final_artwork','artwork-assets',${quote(assetPath)},'final.png','image/png',100,'{}'::jsonb);
    insert into storage.objects(id,bucket_id,name,metadata,version)
      values(${quote(fixture.storageObjectId)},'artwork-assets',${quote(assetPath)},jsonb_build_object('size','100','mimetype','image/png'),${quote(`fixture-${fixture.assetId}`)});
    insert into public.artwork_print_ready_releases(organization_id,placement_id,artwork_package_id,artwork_version_id,approval_review_decision_id,releasing_membership_id)
      values(${quote(organizationId)},${quote(fixture.placementId)},${quote(fixture.packageId)},${quote(fixture.versionId)},${quote(fixture.reviewId)},${quote(membershipId)});
    insert into public.placement_payment_requirements(id,organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
      values(${quote(fixture.requirementId)},${quote(organizationId)},${quote(fixture.placementId)},${quote(fixture.advertiserId)},${quote(fixture.campaignId)},10000,'USD','full_sale_price',${quote(membershipId)});
    insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id,operation_id)
      values(${quote(fixture.receiptId)},${quote(organizationId)},${quote(fixture.advertiserId)},10000,'USD',now()-interval '3 minutes','ach',${quote(membershipId)},${quote(randomUUID())});
    insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at)
      values(${quote(fixture.clearanceId)},${quote(organizationId)},${quote(fixture.receiptId)},${quote(membershipId)},now()-interval '2 minutes');
    insert into public.payment_allocations(id,organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id,operation_id)
      values(${quote(fixture.allocationId)},${quote(organizationId)},${quote(fixture.receiptId)},${quote(fixture.requirementId)},${quote(fixture.placementId)},${quote(fixture.advertiserId)},10000,${quote(membershipId)},${quote(randomUUID())});
  `;
}).join("\n");

const productionRecords = (fixture) => `
  if not exists(select 1 from public.campaigns where id=${quote(fixture.campaignId)}::uuid and organization_id=${quote(organizationId)}::uuid and status='proofing') then raise exception 'fixture prerequisite failed: D3B4 campaign unavailable'; end if;
  if not exists(select 1 from public.campaign_slots where id=${quote(fixture.slotId)}::uuid and campaign_id=${quote(fixture.campaignId)}::uuid and status='sold') then raise exception 'fixture prerequisite failed: D3B4 slot unavailable'; end if;
  if not exists(select 1 from public.placements where id=${quote(fixture.placementId)}::uuid and campaign_id=${quote(fixture.campaignId)}::uuid and campaign_slot_id=${quote(fixture.slotId)}::uuid and status='confirmed' and artwork_status='print_ready') then raise exception 'fixture prerequisite failed: D3B4 Placement unavailable'; end if;
  if not exists(select 1 from public.calculate_campaign_production_readiness(${quote(organizationId)}::uuid,${quote(fixture.campaignId)}::uuid) where overall_ready and primary_blocker is null) then raise exception 'fixture prerequisite failed: D3B4 readiness unavailable'; end if;
  if exists(select 1 from public.campaign_production_releases where campaign_id=${quote(fixture.campaignId)}::uuid) then raise exception 'fixture prerequisite failed: D3B4 release residue'; end if;
`;

const releaseStatement = (fixture) => `select * from public.release_campaign_to_ready_for_print(${quote(organizationId)},${quote(fixture.campaignId)},${quote(fixture.releaseOperationId)});`;
const finalizePackageCall = (payload, operationId = payload.operationId) => `select * from public.finalize_campaign_production_package(
  ${quote(organizationId)}::uuid,
  ${quote(payload.campaignId)}::uuid,
  ${quote(operationId)}::uuid,
  ${quote(fixtureUserId)}::uuid,
  ${jsonb(payload.manifest)},
  ${quote(payload.manifestDigest)},
  ${quote(payload.packageFingerprint)},
  ${jsonb(payload.preflight)}
);`;
const finalizePackageStatement = (payload, operationId = payload.operationId) => `
  reset role;
  set role service_role;
  ${finalizePackageCall(payload, operationId)}
  reset role;
`;
const printerSubmissionStatement = (fixture, operationId = fixture.submissionOperationA) => `select * from public.submit_campaign_to_printer(
  ${quote(organizationId)}::uuid,
  ${quote(fixture.campaignId)}::uuid,
  ${quote(operationId)}::uuid,
  'email',
  'E6 Printer',
  'E6-REFERENCE'
);`;
const fulfillmentStatement = (fixture, operationId, occurredAt) => `select * from public.record_campaign_fulfillment(
  ${quote(organizationId)}::uuid,
  ${quote(fixture.campaignId)}::uuid,
  ${quote(operationId)}::uuid,
  'mailed',
  ${quote(occurredAt)}::timestamptz,
  null,
  'E6 Mail House',
  'E6-FULFILLMENT',
  'E6 concurrency evidence differs from the planned publication date.'
);`;
const closeoutStatement = (fixture, operationId) => `select * from public.complete_campaign_closeout(
  ${quote(organizationId)}::uuid,
  ${quote(fixture.campaignId)}::uuid,
  ${quote(operationId)}::uuid
);`;
const leaderSignal = (signalId) => `
  select pg_catalog.pg_advisory_xact_lock(8606,${signalId});
  select pg_catalog.pg_sleep(1.5);
`;

const preparePackagePayload = async (
  fixture,
  operationId = fixture.packageOperationA,
  releaseCampaign = true,
) => {
  if (releaseCampaign) {
    await must(`E6 release ${fixture.campaignId}`, concurrentSql(releaseStatement(fixture)));
  }
  const sourceResult = await must(`E6 source preparation ${fixture.campaignId}`, `
    set role service_role;
    select source_json::text from public.resolve_campaign_production_package_source(
      ${quote(organizationId)}::uuid,
      ${quote(fixture.campaignId)}::uuid,
      ${quote(operationId)}::uuid,
      ${quote(fixtureUserId)}::uuid
    );
    reset role;
  `);
  const source = JSON.parse(sourceResult.stdout);
  const assetDigest = sha256Hex(Buffer.alloc(100, 6));
  const preflight = [];
  const manifestSlots = source.slots.map((slot) => ({
    sequence: slot.slot_sequence,
    label: slot.identifier,
    section: slot.side_or_section,
    advertiser_name: slot.advertiser_name,
    artwork: slot.assets.map((asset) => {
      const packagePath = productionPackagePath(slot, asset);
      preflight.push({
        source_artwork_asset_id: asset.source_artwork_asset_id,
        storage_object_id: asset.storage_object_id,
        storage_object_version: asset.storage_object_version,
        slot_sequence: slot.slot_sequence,
        asset_sequence: asset.asset_sequence,
        package_path: packagePath,
        mime_type: asset.mime_type,
        byte_size: asset.byte_size,
        sha256_checksum: assetDigest,
        advertiser_name: slot.advertiser_name,
      });
      return {
        sequence: asset.asset_sequence,
        role: asset.asset_role,
        path: packagePath,
        media_type: asset.mime_type,
        bytes: Number(asset.byte_size),
        sha256: assetDigest,
      };
    }),
  }));
  const manifest = {
    schema: "atlas.production-manifest.v1",
    campaign: {
      name: source.campaign.name,
      territory: source.campaign.territory,
      product_type: source.campaign.product_type,
      publication_date: source.campaign.publication_date,
      print_deadline: source.campaign.print_deadline,
      mailing_quantity: source.campaign.mailing_quantity,
      slot_count: source.campaign.slot_count,
    },
    production: productionPackageSpecifications,
    release: { released_at: source.campaign.released_at },
    slots: manifestSlots,
  };
  const manifestDigest = sha256Hex(canonicalJson(manifest));
  const packageFingerprint = sha256Hex(canonicalJson({
    manifest_sha256: manifestDigest,
    assets: preflight.map((asset) => ({
      path: asset.package_path,
      sha256: asset.sha256_checksum,
      storage_object_id: asset.storage_object_id,
      storage_object_version: asset.storage_object_version,
    })),
  }));
  return {
    operationId,
    campaignId: fixture.campaignId,
    advertiserName: source.slots[0].advertiser_name,
    manifest,
    manifestDigest,
    packageFingerprint,
    preflight,
  };
};

const createPackage = (name, payload, operationId = payload.operationId) => must(
  name,
  concurrentSql(finalizePackageStatement(payload, operationId)),
);
const productionPlacementIdsSql = () => Object.values(productionFixtures).map((fixture) => quote(fixture.placementId)).join(",");
const productionOpportunityIdsSql = () => Object.values(productionFixtures).map((fixture) => quote(fixture.opportunityId)).join(",");
const productionAssetPaths = () => Object.values(productionFixtures).map((fixture) => `d3b4-concurrency/${organizationId}/${fixture.assetId}.png`);

const resetCancellationFixture = async (name) => must(name, `
  begin;
  delete from public.audit_events where organization_id=${quote(organizationId)}::uuid and event_type<>'organization.created';
  delete from public.placements where organization_id=${quote(organizationId)}::uuid and id<>${quote(placementId)}::uuid and id not in (${productionPlacementIdsSql()});
  delete from public.opportunities where organization_id=${quote(organizationId)}::uuid and id<>${quote(opportunityId)}::uuid and id not in (${productionOpportunityIdsSql()});
  update public.campaigns set status='selling',configured_slot_count=2 where id=${quote(campaignId)}::uuid;
  update public.placements set status='reserved',canceled_at=null,cancellation_reason=null where id=${quote(placementId)}::uuid;
  update public.opportunities set stage='reserved' where id=${quote(opportunityId)}::uuid;
  update public.campaign_slots set status='reserved' where id=${quote(slotA)}::uuid;
  insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency)
    values(${quote(slotB)},${quote(organizationId)},${quote(campaignId)},'Slot 2','Back','available',10000,'USD')
    on conflict(id) do update set status='available';
  commit;
`);

const resetConfirmationFixture = async (name) => must(name, `
  begin;
  alter table public.placement_confirmations disable trigger placement_confirmations_reject_mutation;
  delete from public.placement_confirmations where organization_id=${quote(organizationId)}::uuid and placement_id=${quote(placementId)}::uuid;
  alter table public.placement_confirmations enable trigger placement_confirmations_reject_mutation;
  alter table public.payment_allocation_reversals disable trigger payment_allocation_reversals_reject_mutation;
  delete from public.payment_allocation_reversals where organization_id=${quote(organizationId)}::uuid and payment_allocation_id=${quote(paymentAllocationId)}::uuid;
  alter table public.payment_allocation_reversals enable trigger payment_allocation_reversals_reject_mutation;
  delete from public.audit_events where organization_id=${quote(organizationId)}::uuid and event_type in ('placement.confirmed','placement.canceled','slot.released','opportunity.status_changed','payment_allocation_reversal.recorded');
  update public.campaigns set status='selling' where id=${quote(campaignId)}::uuid;
  update public.campaign_slots set status='reserved' where id=${quote(slotA)}::uuid;
  update public.placements set status='reserved',canceled_at=null,cancellation_reason=null where id=${quote(placementId)}::uuid;
  update public.opportunities set stage='reserved' where id=${quote(opportunityId)}::uuid;
  commit;
`);

let runError;
try {
  const local = localSupabaseConfiguration();
  adminClient = createClient(local.url, local.serviceRoleKey, { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } });
  const email = `atlas-concurrency-${randomUUID()}@local.test`;
  const password = randomBytes(24).toString("base64url");
  const { data: created, error: createError } = await adminClient.auth.admin.createUser({ email, password, email_confirm: true, user_metadata: { display_name: "Atlas Concurrency" } });
  if (createError || !created.user) throw new Error(`disposable Auth user creation failed: ${createError?.message ?? "user missing"}`);
  fixtureUserId = created.user.id;

  anonClient = createClient(local.url, local.anonKey, { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } });
  const { data: signedIn, error: signInError } = await anonClient.auth.signInWithPassword({ email, password });
  if (signInError || !signedIn.session || signedIn.user.id !== fixtureUserId) throw new Error(`disposable Auth sign-in failed: ${signInError?.message ?? "session mismatch"}`);

  const { data: onboarded, error: onboardingError } = await anonClient.rpc("create_organization_with_owner", { org_name: `Concurrency Local ${randomUUID()}` });
  if (onboardingError || !onboarded) throw new Error(`fixture onboarding failed: ${onboardingError?.message ?? "organization missing"}`);
  organizationId = onboarded;
  const membership = await must("committed onboarding membership lookup", `select id from public.organization_memberships where organization_id=${quote(organizationId)}::uuid and user_id=${quote(fixtureUserId)}::uuid;`);
  membershipId = membership.stdout;
  if (!membershipId) throw new Error("fixture onboarding failed: committed membership missing");

  await must("domain fixture setup", `
    begin;
    insert into public.advertisers(id,organization_id,name,normalized_name,category) values
      (${quote(advertiserA)},${quote(organizationId)},'Race A','race a','Dental'),
      (${quote(advertiserB)},${quote(organizationId)},'Race B','race b','Retail');
    insert into public.advertiser_contacts(organization_id,advertiser_id,name,email,is_primary) values
      (${quote(organizationId)},${quote(advertiserA)},'Race A Contact','race-a@local.test',true),
      (${quote(organizationId)},${quote(advertiserB)},'Race B Contact','race-b@local.test',true);
    insert into public.advertiser_locations(organization_id,advertiser_id,address_line_1,city,state,postal_code,is_primary) values
      (${quote(organizationId)},${quote(advertiserA)},'1 Race A St','Atlas','NY','10001',true),
      (${quote(organizationId)},${quote(advertiserB)},'1 Race B St','Atlas','NY','10001',true);
    insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,status)
      values(${quote(campaignId)},${quote(organizationId)},'Cancel Race','A','Postcard','USD','2028-03-05','2028-03-01','2028-03-02','2028-03-03','2028-03-04',100,0,0,2,10000,'selling');
    insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency) values
      (${quote(slotA)},${quote(organizationId)},${quote(campaignId)},'Slot 1','Front','reserved',10000,'USD'),
      (${quote(slotB)},${quote(organizationId)},${quote(campaignId)},'Slot 2','Back','available',10000,'USD');
    insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage)
      values(${quote(opportunityId)},${quote(organizationId)},${quote(advertiserA)},${quote(campaignId)},${quote(membershipId)},'reserved');
    insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category)
      values(${quote(placementId)},${quote(organizationId)},${quote(campaignId)},${quote(slotA)},${quote(advertiserA)},${quote(opportunityId)},${quote(membershipId)},'reserved',10000,'USD','Dental');
    insert into public.placement_payment_requirements(id,organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
      values(${quote(paymentRequirementId)},${quote(organizationId)},${quote(placementId)},${quote(advertiserA)},${quote(campaignId)},10000,'USD','full_sale_price',${quote(membershipId)});
    insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id)
      values(${quote(paymentReceiptId)},${quote(organizationId)},${quote(advertiserA)},10000,'USD','2026-01-01','ach',${quote(membershipId)});
    insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at)
      values(${quote(paymentClearanceId)},${quote(organizationId)},${quote(paymentReceiptId)},${quote(membershipId)},'2026-01-02');
    insert into public.payment_allocations(id,organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id)
      values(${quote(paymentAllocationId)},${quote(organizationId)},${quote(paymentReceiptId)},${quote(paymentRequirementId)},${quote(placementId)},${quote(advertiserA)},10000,${quote(membershipId)});
    ${productionFixtureSetupSql()}
    commit;
  `);

  await preflight("concurrent advertiser normalized-name collision", `
    if (select count(*) from public.advertisers where id in (${quote(advertiserA)},${quote(advertiserB)}) and organization_id=${quote(organizationId)}::uuid and status='active')<>2 then raise exception 'fixture prerequisite failed: advertiser targets missing, inactive, or cross-organization'; end if;
    if (select count(distinct normalized_name) from public.advertisers where id in (${quote(advertiserA)},${quote(advertiserB)}))<>2 then raise exception 'fixture prerequisite failed: advertiser starting names are not distinct'; end if;
    if (select count(*) from public.advertiser_contacts where advertiser_id in (${quote(advertiserA)},${quote(advertiserB)}) and organization_id=${quote(organizationId)}::uuid and status='active' and is_primary)<>2 then raise exception 'fixture prerequisite failed: primary contacts missing'; end if;
    if (select count(*) from public.advertiser_locations where advertiser_id in (${quote(advertiserA)},${quote(advertiserB)}) and organization_id=${quote(organizationId)}::uuid and status='active' and is_primary)<>2 then raise exception 'fixture prerequisite failed: primary locations missing'; end if;
  `, [
    `select public.update_advertiser_with_details(${quote(organizationId)},${quote(advertiserA)},${jsonb(advertiserPayload("Race A"))});`,
    `select public.update_advertiser_with_details(${quote(organizationId)},${quote(advertiserB)},${jsonb(advertiserPayload("Race B"))});`,
  ]);
  await race("concurrent advertiser normalized-name collision", [
    `select public.update_advertiser_with_details(${quote(organizationId)},${quote(advertiserA)},${jsonb(advertiserPayload("Shared Name"))});`,
    `select public.update_advertiser_with_details(${quote(organizationId)},${quote(advertiserB)},${jsonb(advertiserPayload("Shared Name"))});`,
  ], () => `do $verify$ begin
    if (select count(*) from public.advertisers where organization_id=${quote(organizationId)}::uuid and normalized_name='shared name')<>1 then raise exception 'advertiser invariant failed: normalized winner count'; end if;
    if (select count(*) from public.advertisers a join public.advertiser_contacts c on c.advertiser_id=a.id and c.is_primary and c.status='active' join public.advertiser_locations l on l.advertiser_id=a.id and l.is_primary and l.status='active' where a.id in (${quote(advertiserA)},${quote(advertiserB)}) and a.normalized_name='shared name' and c.name='Race Contact' and c.email='race@local.test' and l.address_line_1='2 Race St' and l.postal_code='10002')<>1 then raise exception 'advertiser invariant failed: winning aggregate incomplete'; end if;
    if (select count(*) from public.advertisers a join public.advertiser_contacts c on c.advertiser_id=a.id and c.is_primary and c.status='active' join public.advertiser_locations l on l.advertiser_id=a.id and l.is_primary and l.status='active' where (a.id=${quote(advertiserA)}::uuid and a.name='Race A' and c.name='Race A Contact' and l.address_line_1='1 Race A St') or (a.id=${quote(advertiserB)}::uuid and a.name='Race B' and c.name='Race B Contact' and l.address_line_1='1 Race B St'))<>1 then raise exception 'advertiser invariant failed: losing aggregate partially updated'; end if;
    if (select count(*) from public.audit_events where actor_user_id=${quote(fixtureUserId)}::uuid and event_type='advertiser.updated' and entity_id in (${quote(advertiserA)},${quote(advertiserB)}) and details->>'name'='Shared Name')<>1 then raise exception 'advertiser invariant failed: committed audit count'; end if;
  end $verify$;`, ["DUPLICATE_ADVERTISER", "duplicate key value"], (results) => {
    if (results.filter((result) => result.ok).length !== 1 || results.filter((result) => !result.ok).length !== 1) throw new Error("concurrent advertiser normalized-name collision: expected exactly one success and one duplicate-name failure");
  });

  const campaignRecords = `
    if not exists(select 1 from public.campaigns where id=${quote(campaignId)}::uuid and organization_id=${quote(organizationId)}::uuid and status='selling') then raise exception 'fixture prerequisite failed: campaign missing, cross-organization, or not Selling'; end if;
    if not exists(select 1 from public.campaign_slots where id=${quote(slotB)}::uuid and organization_id=${quote(organizationId)}::uuid and campaign_id=${quote(campaignId)}::uuid and status='available') then raise exception 'fixture prerequisite failed: target slot unavailable or cross-organization'; end if;
    if not exists(select 1 from public.advertisers where id=${quote(advertiserB)}::uuid and organization_id=${quote(organizationId)}::uuid and status='active') then raise exception 'fixture prerequisite failed: reservation advertiser unavailable or cross-organization'; end if;
  `;
  await preflight("campaign transition racing reservation", campaignRecords, [
    `select * from public.transition_campaign_status(${quote(organizationId)},${quote(campaignId)},'artwork_collection');`,
    `select * from public.reserve_campaign_slot(${quote(organizationId)},${quote(slotB)},${quote(advertiserB)},10000);`,
  ]);
  await orderedRace(
    "campaign transition racing reservation",
    31,
    `reset role; set deadlock_timeout='5s'; begin;
      select 1 from public.organizations where id=${quote(organizationId)}::uuid for update;
      ${leaderSignal(31)}
      set local role authenticated;
      select * from public.reserve_campaign_slot(${quote(organizationId)},${quote(slotB)},${quote(advertiserB)},10000);
      commit;`,
    `reset role; set deadlock_timeout='2s'; set role authenticated;
      select * from public.transition_campaign_status(${quote(organizationId)},${quote(campaignId)},'artwork_collection');`,
    (results) => {
      const reservationCommitted = results[0].ok;
      const transitionCommitted = results[1].ok;
      return `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(campaignId)}::uuid and status='${transitionCommitted ? "artwork_collection" : "selling"}') then raise exception 'transition invariant failed: winner-specific Campaign state'; end if;
      if not exists(select 1 from public.campaign_slots where id=${quote(slotB)}::uuid and status='${reservationCommitted ? "reserved" : "available"}') then raise exception 'transition invariant failed: winner-specific slot state'; end if;
      if (select count(*) from public.placements where campaign_slot_id=${quote(slotB)}::uuid)<>${reservationCommitted ? 1 : 0} then raise exception 'transition invariant failed: winner-specific Placement count'; end if;
      if (select count(*) from public.opportunities where organization_id=${quote(organizationId)}::uuid and campaign_id=${quote(campaignId)}::uuid and advertiser_id=${quote(advertiserB)}::uuid and stage='reserved')<>${reservationCommitted ? 1 : 0} then raise exception 'transition invariant failed: winner-specific Opportunity count'; end if;
      if not exists(select 1 from public.opportunities where id=${quote(opportunityId)}::uuid and advertiser_id=${quote(advertiserA)}::uuid and stage='reserved') then raise exception 'transition invariant failed: unrelated Opportunity changed'; end if;
      if (select count(*) from public.audit_events where event_type='campaign.status_changed' and entity_id=${quote(campaignId)}::uuid and details->>'new_status'='artwork_collection')<>${transitionCommitted ? 1 : 0} then raise exception 'transition invariant failed: winner-specific transition audit count'; end if;
      if (select count(*) from public.audit_events where event_type='opportunity.created' and details->>'campaign_id'=${quote(campaignId)})<>${reservationCommitted ? 1 : 0} then raise exception 'transition invariant failed: winner-specific Opportunity audit count'; end if;
      if (select count(*) from public.audit_events where event_type='placement.created' and details->>'slot_id'=${quote(slotB)})<>${reservationCommitted ? 1 : 0} then raise exception 'transition invariant failed: winner-specific Placement audit count'; end if;
      if (select count(*) from public.audit_events where event_type='slot.reserved' and entity_id=${quote(slotB)}::uuid)<>${reservationCommitted ? 1 : 0} then raise exception 'transition invariant failed: winner-specific slot audit count'; end if;
      if exists(select 1 from public.reservation_opportunity_operations where campaign_slot_id=${quote(slotB)}::uuid) then raise exception 'transition invariant failed: losing reservation left operation residue'; end if;
      if exists(select 1 from public.tasks where related_entity_id=${quote(slotB)}::uuid) then raise exception 'transition invariant failed: losing reservation left Task residue'; end if;
    end $verify$;`;
  }, ["RESERVATION_CONCURRENT_STATE_CHANGE"], (results) => {
    if (!results[0].ok || results[1].ok) throw new Error("campaign transition racing reservation: expected reservation to commit and transition to be the transaction victim");
    if (databaseErrorToken(results[1]) !== "RESERVATION_CONCURRENT_STATE_CHANGE") throw new Error("campaign transition racing reservation: transition loser did not report the exact concurrent-state token");
  });

  await must("slot reduction race reset", `begin; delete from public.audit_events where organization_id=${quote(organizationId)}::uuid and event_type<>'organization.created'; delete from public.placements where campaign_slot_id=${quote(slotB)}::uuid; delete from public.opportunities where campaign_id=${quote(campaignId)}::uuid and advertiser_id=${quote(advertiserB)}::uuid; update public.campaign_slots set status='available' where id=${quote(slotB)}::uuid; update public.campaigns set status='selling',configured_slot_count=2 where id=${quote(campaignId)}::uuid; commit;`);
  await preflight("slot reduction racing reservation", campaignRecords, [
    `select public.update_campaign_with_slots(${quote(organizationId)},${quote(campaignId)},${jsonb(campaignPayload(1))});`,
    `select * from public.reserve_campaign_slot(${quote(organizationId)},${quote(slotB)},${quote(advertiserB)},10000);`,
  ]);
  await race("slot reduction racing reservation", [
    `select public.update_campaign_with_slots(${quote(organizationId)},${quote(campaignId)},${jsonb(campaignPayload(1))});`,
    `select * from public.reserve_campaign_slot(${quote(organizationId)},${quote(slotB)},${quote(advertiserB)},10000);`,
  ], (results) => results[0].ok
    ? `do $verify$ begin if not exists(select 1 from public.campaigns where id=${quote(campaignId)}::uuid and configured_slot_count=1) or (select count(*) from public.campaign_slots where campaign_id=${quote(campaignId)}::uuid)<>1 or exists(select 1 from public.placements where campaign_slot_id=${quote(slotB)}::uuid) or exists(select 1 from public.opportunities where campaign_id=${quote(campaignId)}::uuid and advertiser_id=${quote(advertiserB)}::uuid) then raise exception 'resize invariant failed: committed reduction'; end if; if (select count(*) from public.audit_events where event_type='campaign.updated' and entity_id=${quote(campaignId)}::uuid)<>1 or exists(select 1 from public.audit_events where event_type in ('opportunity.created','placement.created','slot.reserved') and (entity_id=${quote(slotB)}::uuid or details->>'campaign_id'=${quote(campaignId)} or details->>'slot_id'=${quote(slotB)})) then raise exception 'resize invariant failed: committed audits'; end if; if exists(select 1 from public.reservation_opportunity_operations where campaign_slot_id=${quote(slotB)}::uuid) or exists(select 1 from public.tasks where related_entity_id=${quote(slotB)}::uuid) then raise exception 'resize invariant failed: loser residue'; end if; if not exists(select 1 from public.opportunities where id=${quote(opportunityId)}::uuid and stage='reserved') then raise exception 'resize invariant failed: unrelated Opportunity changed'; end if; end $verify$;`
    : `do $verify$ begin if not exists(select 1 from public.campaigns where id=${quote(campaignId)}::uuid and configured_slot_count=2) or not exists(select 1 from public.campaign_slots where id=${quote(slotB)}::uuid and status='reserved') or (select count(*) from public.placements where campaign_slot_id=${quote(slotB)}::uuid and status in ('held','reserved','confirmed'))<>1 or (select count(*) from public.opportunities where campaign_id=${quote(campaignId)}::uuid and advertiser_id=${quote(advertiserB)}::uuid and stage='reserved')<>1 then raise exception 'resize invariant failed: committed reservation'; end if; if exists(select 1 from public.audit_events where event_type='campaign.updated' and entity_id=${quote(campaignId)}::uuid) or (select count(*) from public.audit_events where event_type='opportunity.created' and details->>'campaign_id'=${quote(campaignId)})<>1 or (select count(*) from public.audit_events where event_type='placement.created' and details->>'slot_id'=${quote(slotB)})<>1 or (select count(*) from public.audit_events where event_type='slot.reserved' and entity_id=${quote(slotB)}::uuid)<>1 then raise exception 'resize invariant failed: committed audits'; end if; if exists(select 1 from public.reservation_opportunity_operations where campaign_slot_id=${quote(slotB)}::uuid) or exists(select 1 from public.tasks where related_entity_id=${quote(slotB)}::uuid) then raise exception 'resize invariant failed: unexpected residue'; end if; if not exists(select 1 from public.opportunities where id=${quote(opportunityId)}::uuid and stage='reserved') then raise exception 'resize invariant failed: unrelated Opportunity changed'; end if; end $verify$;`,
  ["INVALID_RESERVATION", "RESERVATION_UNAVAILABLE", "RESERVATION_CONCURRENT_STATE_CHANGE", "SLOT_COUNT_BELOW_OCCUPIED"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("slot reduction racing reservation: expected exactly one committed operation");
    if (!results[1].ok && !["INVALID_RESERVATION", "RESERVATION_UNAVAILABLE", "RESERVATION_CONCURRENT_STATE_CHANGE"].includes(databaseErrorToken(results[1]))) throw new Error("slot reduction racing reservation: reservation loser did not report an exact scenario-safe token");
    if (!results[0].ok && databaseErrorToken(results[0]) !== "SLOT_COUNT_BELOW_OCCUPIED") throw new Error("slot reduction racing reservation: reduction loser did not report the exact occupied-slot blocker");
  });

  await resetCancellationFixture("repeated cancellation fixture reset");
  const cancellationRecords = `
    if not exists(select 1 from public.campaigns where id=${quote(campaignId)}::uuid and organization_id=${quote(organizationId)}::uuid and status='selling') then raise exception 'fixture prerequisite failed: cancellation campaign unavailable'; end if;
    if not exists(select 1 from public.campaign_slots where id=${quote(slotA)}::uuid and organization_id=${quote(organizationId)}::uuid and campaign_id=${quote(campaignId)}::uuid and status='reserved') then raise exception 'fixture prerequisite failed: cancellation slot unavailable'; end if;
    if not exists(select 1 from public.opportunities where id=${quote(opportunityId)}::uuid and organization_id=${quote(organizationId)}::uuid and campaign_id=${quote(campaignId)}::uuid and stage='reserved') then raise exception 'fixture prerequisite failed: cancellation opportunity unavailable'; end if;
    if not exists(select 1 from public.placements where id=${quote(placementId)}::uuid and organization_id=${quote(organizationId)}::uuid and campaign_id=${quote(campaignId)}::uuid and status='reserved') then raise exception 'fixture prerequisite failed: cancellation placement unavailable'; end if;
  `;
  await preflight("concurrent repeated reservation cancellation", cancellationRecords, [`select * from public.cancel_reservation(${quote(organizationId)},${quote(placementId)},'Preflight');`]);
  await race("concurrent repeated reservation cancellation", [
    `select * from public.cancel_reservation(${quote(organizationId)},${quote(placementId)},'Concurrent cancel A');`,
    `select * from public.cancel_reservation(${quote(organizationId)},${quote(placementId)},'Concurrent cancel B');`,
  ], () => `do $verify$ begin if not exists(select 1 from public.placements where id=${quote(placementId)}::uuid and status='canceled') or not exists(select 1 from public.opportunities where id=${quote(opportunityId)}::uuid and stage='lost') or not exists(select 1 from public.campaign_slots where id=${quote(slotA)}::uuid and status='available') then raise exception 'repeat cancellation invariant failed: aggregate state'; end if; if (select count(*) from public.audit_events where event_type='placement.canceled' and entity_id=${quote(placementId)}::uuid)<>1 or (select count(*) from public.audit_events where event_type='slot.released' and entity_id=${quote(slotA)}::uuid)<>1 then raise exception 'repeat cancellation invariant failed: audit count'; end if; end $verify$;`, ["RESERVATION_ALREADY_CANCELED"], (results) => { if (results.filter((result) => result.ok).length !== 1) throw new Error("concurrent repeated reservation cancellation: expected exactly one success"); });

  await resetCancellationFixture("simultaneous campaign cancellation fixture reset");
  await preflight("two simultaneous campaign cancellations", cancellationRecords, [`select * from public.cancel_campaign(${quote(organizationId)},${quote(campaignId)},'Preflight');`]);
  await race("two simultaneous campaign cancellations", [
    `select * from public.cancel_campaign(${quote(organizationId)},${quote(campaignId)},'Campaign no longer viable');`,
    `select * from public.cancel_campaign(${quote(organizationId)},${quote(campaignId)},'Campaign no longer viable');`,
  ], () => `do $verify$ begin if not exists(select 1 from public.campaigns where id=${quote(campaignId)}::uuid and status='canceled') or not exists(select 1 from public.placements where id=${quote(placementId)}::uuid and status='canceled') or not exists(select 1 from public.opportunities where id=${quote(opportunityId)}::uuid and stage='lost') or not exists(select 1 from public.campaign_slots where id=${quote(slotA)}::uuid and status='available') then raise exception 'campaign cancellation invariant failed: aggregate state'; end if; if (select count(*) from public.audit_events where event_type='campaign.status_changed' and entity_id=${quote(campaignId)}::uuid and details->>'new_status'='canceled')<>1 or (select count(*) from public.audit_events where event_type='placement.canceled' and entity_id=${quote(placementId)}::uuid)<>1 or (select count(*) from public.audit_events where event_type='slot.released' and entity_id=${quote(slotA)}::uuid)<>1 then raise exception 'campaign cancellation invariant failed: audit count'; end if; end $verify$;`, ["CAMPAIGN_ALREADY_TERMINAL"], (results) => { if (results.filter((result) => result.ok).length !== 1) throw new Error("two simultaneous campaign cancellations: expected exactly one success"); });

  await resetCancellationFixture("overlapping cancellation fixture reset");
  await preflight("campaign cancellation overlapping reservation cancellation", cancellationRecords, [
    `select * from public.cancel_campaign(${quote(organizationId)},${quote(campaignId)},'Preflight campaign');`,
    `select * from public.cancel_reservation(${quote(organizationId)},${quote(placementId)},'Preflight reservation');`,
  ]);
  await race("campaign cancellation overlapping reservation cancellation", [
    `select * from public.cancel_campaign(${quote(organizationId)},${quote(campaignId)},'Overlap campaign cancellation');`,
    `select * from public.cancel_reservation(${quote(organizationId)},${quote(placementId)},'Overlap reservation cancellation');`,
  ], () => `do $verify$ begin if not exists(select 1 from public.campaigns where id=${quote(campaignId)}::uuid and status='canceled') or not exists(select 1 from public.placements where id=${quote(placementId)}::uuid and status='canceled') or not exists(select 1 from public.opportunities where id=${quote(opportunityId)}::uuid and stage='lost') or not exists(select 1 from public.campaign_slots where id=${quote(slotA)}::uuid and status='available') then raise exception 'overlap cancellation invariant failed: aggregate state'; end if; if (select count(*) from public.audit_events where event_type='campaign.status_changed' and entity_id=${quote(campaignId)}::uuid and details->>'new_status'='canceled')<>1 or (select count(*) from public.audit_events where event_type='placement.canceled' and entity_id=${quote(placementId)}::uuid)<>1 or (select count(*) from public.audit_events where event_type='slot.released' and entity_id=${quote(slotA)}::uuid)<>1 then raise exception 'overlap cancellation invariant failed: audit count'; end if; end $verify$;`, ["RESERVATION_ALREADY_CANCELED"], (results) => { if (!results[0].ok) throw new Error("campaign cancellation overlapping reservation cancellation: campaign cancellation did not commit"); });

  const isolation = await must("placement confirmation isolation level", "show transaction_isolation;");
  if (isolation.stdout !== "read committed") throw new Error(`placement confirmation concurrency requires documented READ COMMITTED isolation, found ${isolation.stdout}`);
  console.log("PASS: placement confirmation probes use READ COMMITTED; blocking row/advisory locks have 5s lock and 10s statement timeouts");

  const confirmationRecords = `
    if not exists(select 1 from public.campaigns where id=${quote(campaignId)}::uuid and organization_id=${quote(organizationId)}::uuid and status='selling') then raise exception 'fixture prerequisite failed: confirmation campaign unavailable'; end if;
    if not exists(select 1 from public.campaign_slots where id=${quote(slotA)}::uuid and organization_id=${quote(organizationId)}::uuid and campaign_id=${quote(campaignId)}::uuid and status='reserved') then raise exception 'fixture prerequisite failed: confirmation slot unavailable'; end if;
    if not exists(select 1 from public.opportunities where id=${quote(opportunityId)}::uuid and organization_id=${quote(organizationId)}::uuid and advertiser_id=${quote(advertiserA)}::uuid and campaign_id=${quote(campaignId)}::uuid and stage='reserved') then raise exception 'fixture prerequisite failed: confirmation opportunity unavailable'; end if;
    if not exists(select 1 from public.placements where id=${quote(placementId)}::uuid and organization_id=${quote(organizationId)}::uuid and campaign_id=${quote(campaignId)}::uuid and campaign_slot_id=${quote(slotA)}::uuid and advertiser_id=${quote(advertiserA)}::uuid and opportunity_id=${quote(opportunityId)}::uuid and status='reserved') then raise exception 'fixture prerequisite failed: confirmation Placement unavailable'; end if;
    if not exists(select 1 from public.calculate_placement_financial_clearance(${quote(organizationId)}::uuid,${quote(placementId)}::uuid) where payment_requirement_id=${quote(paymentRequirementId)}::uuid and required_amount_cents=10000 and currency='USD' and requirement_satisfied and not evidence_conflict_detected) then raise exception 'fixture prerequisite failed: financial clearance unavailable'; end if;
  `;

  await resetConfirmationFixture("duplicate confirmation fixture reset");
  await preflight("duplicate Placement confirmation", confirmationRecords, [
    `select * from public.confirm_reserved_placement(${quote(organizationId)},${quote(placementId)},${quote(duplicateConfirmationOperationId)});`,
  ]);
  await race("duplicate Placement confirmation", [
    `select * from public.confirm_reserved_placement(${quote(organizationId)},${quote(placementId)},${quote(duplicateConfirmationOperationId)});`,
    `select * from public.confirm_reserved_placement(${quote(organizationId)},${quote(placementId)},${quote(duplicateConfirmationOperationId)});`,
  ], () => `do $verify$ begin
    if not exists(select 1 from public.placements where id=${quote(placementId)}::uuid and status='confirmed') or not exists(select 1 from public.campaign_slots where id=${quote(slotA)}::uuid and status='sold') or not exists(select 1 from public.opportunities where id=${quote(opportunityId)}::uuid and stage='won') then raise exception 'duplicate confirmation invariant failed: aggregate state'; end if;
    if (select count(*) from public.placement_confirmations where organization_id=${quote(organizationId)}::uuid and placement_id=${quote(placementId)}::uuid and operation_id=${quote(duplicateConfirmationOperationId)}::uuid)<>1 then raise exception 'duplicate confirmation invariant failed: evidence count'; end if;
    if (select count(*) from public.audit_events where organization_id=${quote(organizationId)}::uuid and event_type='placement.confirmed' and entity_id=${quote(placementId)}::uuid)<>1 then raise exception 'duplicate confirmation invariant failed: audit count'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("duplicate Placement confirmation: both sessions must succeed");
    const replayFlags = results.map((result) => result.stdout.split("|").at(-1)).sort();
    if (replayFlags.join(",") !== "f,t") throw new Error(`duplicate Placement confirmation: expected first success and exact replay, found ${replayFlags.join(",")}`);
  });

  await resetConfirmationFixture("competing confirmation fixture reset");
  await preflight("competing Placement confirmation operations", confirmationRecords, [
    `select * from public.confirm_reserved_placement(${quote(organizationId)},${quote(placementId)},${quote(competingConfirmationOperationA)});`,
    `select * from public.confirm_reserved_placement(${quote(organizationId)},${quote(placementId)},${quote(competingConfirmationOperationB)});`,
  ]);
  await race("competing Placement confirmation operations", [
    `select * from public.confirm_reserved_placement(${quote(organizationId)},${quote(placementId)},${quote(competingConfirmationOperationA)});`,
    `select * from public.confirm_reserved_placement(${quote(organizationId)},${quote(placementId)},${quote(competingConfirmationOperationB)});`,
  ], () => `do $verify$ begin
    if (select count(*) from public.placement_confirmations where organization_id=${quote(organizationId)}::uuid and placement_id=${quote(placementId)}::uuid)<>1 then raise exception 'competing confirmation invariant failed: evidence count'; end if;
    if (select count(*) from public.audit_events where organization_id=${quote(organizationId)}::uuid and event_type='placement.confirmed' and entity_id=${quote(placementId)}::uuid)<>1 then raise exception 'competing confirmation invariant failed: audit count'; end if;
    if not exists(select 1 from public.placements where id=${quote(placementId)}::uuid and status='confirmed') or not exists(select 1 from public.campaign_slots where id=${quote(slotA)}::uuid and status='sold') then raise exception 'competing confirmation invariant failed: aggregate state'; end if;
  end $verify$;`, ["PLACEMENT_ALREADY_CONFIRMED"], (results) => {
    if (results.filter((result) => result.ok).length !== 1 || results.filter((result) => !result.ok).length !== 1) throw new Error("competing Placement confirmation operations: expected one success and one already-confirmed failure");
  });

  await resetConfirmationFixture("confirmation cancellation race fixture reset");
  await preflight("Placement confirmation racing controlled cancellation", confirmationRecords, [
    `select * from public.confirm_reserved_placement(${quote(organizationId)},${quote(placementId)},${quote(cancellationConfirmationOperationId)});`,
    `select * from public.cancel_reservation(${quote(organizationId)},${quote(placementId)},'Confirmation race preflight');`,
  ]);
  await race("Placement confirmation racing controlled cancellation", [
    `select * from public.confirm_reserved_placement(${quote(organizationId)},${quote(placementId)},${quote(cancellationConfirmationOperationId)});`,
    `select * from public.cancel_reservation(${quote(organizationId)},${quote(placementId)},'Concurrent confirmation cancellation');`,
  ], (results) => {
    const confirmations = results[0].ok ? 1 : 0;
    return `do $verify$ begin
      if not exists(select 1 from public.placements where id=${quote(placementId)}::uuid and status='canceled') or not exists(select 1 from public.campaign_slots where id=${quote(slotA)}::uuid and status='available') or not exists(select 1 from public.opportunities where id=${quote(opportunityId)}::uuid and stage='lost') then raise exception 'confirmation cancellation invariant failed: final aggregate state'; end if;
      if exists(select 1 from public.campaign_slots slot join public.placements placement on placement.campaign_slot_id=slot.id where slot.id=${quote(slotA)}::uuid and slot.status='sold' and placement.status in ('canceled','reserved')) then raise exception 'confirmation cancellation invariant failed: sold slot mismatch'; end if;
      if (select count(*) from public.placement_confirmations where organization_id=${quote(organizationId)}::uuid and placement_id=${quote(placementId)}::uuid)<>${confirmations} or (select count(*) from public.audit_events where organization_id=${quote(organizationId)}::uuid and event_type='placement.confirmed' and entity_id=${quote(placementId)}::uuid)<>${confirmations} then raise exception 'confirmation cancellation invariant failed: evidence/audit count'; end if;
    end $verify$;`;
  }, ["PLACEMENT_CONFIRMATION_SOURCE_STATUS_INVALID"], (results) => {
    if (!results[1].ok) throw new Error("Placement confirmation racing controlled cancellation: cancellation must commit");
  });

  await resetConfirmationFixture("confirmation reversal race fixture reset");
  await preflight("Placement confirmation racing payment reversal", confirmationRecords, [
    `select * from public.confirm_reserved_placement(${quote(organizationId)},${quote(placementId)},${quote(reversalConfirmationOperationId)});`,
    `select * from public.record_payment_allocation_reversal(${quote(organizationId)},${quote(paymentReversalOperationId)},${quote(paymentAllocationId)},'refund',1,'2026-01-03','Confirmation race preflight');`,
  ]);
  await race("Placement confirmation racing payment reversal", [
    `select * from public.confirm_reserved_placement(${quote(organizationId)},${quote(placementId)},${quote(reversalConfirmationOperationId)});`,
    `select * from public.record_payment_allocation_reversal(${quote(organizationId)},${quote(paymentReversalOperationId)},${quote(paymentAllocationId)},'refund',1,'2026-01-03','Concurrent confirmation reversal');`,
  ], (results) => {
    const confirmations = results[0].ok ? 1 : 0;
    const placementStatus = confirmations ? "confirmed" : "reserved";
    const slotStatus = confirmations ? "sold" : "reserved";
    const opportunityStage = confirmations ? "won" : "reserved";
    return `do $verify$ begin
      if not exists(select 1 from public.payment_allocation_reversals where organization_id=${quote(organizationId)}::uuid and payment_allocation_id=${quote(paymentAllocationId)}::uuid and operation_id=${quote(paymentReversalOperationId)}::uuid and reversal_amount_cents=1) then raise exception 'confirmation reversal invariant failed: reversal missing'; end if;
      if not exists(select 1 from public.calculate_placement_financial_clearance(${quote(organizationId)}::uuid,${quote(placementId)}::uuid) where not requirement_satisfied and not evidence_conflict_detected) then raise exception 'confirmation reversal invariant failed: financial result'; end if;
      if not exists(select 1 from public.placements where id=${quote(placementId)}::uuid and status='${placementStatus}') or not exists(select 1 from public.campaign_slots where id=${quote(slotA)}::uuid and status='${slotStatus}') or not exists(select 1 from public.opportunities where id=${quote(opportunityId)}::uuid and stage='${opportunityStage}') then raise exception 'confirmation reversal invariant failed: aggregate state'; end if;
      if (select count(*) from public.placement_confirmations where organization_id=${quote(organizationId)}::uuid and placement_id=${quote(placementId)}::uuid)<>${confirmations} or (select count(*) from public.audit_events where organization_id=${quote(organizationId)}::uuid and event_type='placement.confirmed' and entity_id=${quote(placementId)}::uuid)<>${confirmations} then raise exception 'confirmation reversal invariant failed: evidence/audit count'; end if;
    end $verify$;`;
  }, ["PLACEMENT_CONFIRMATION_PAYMENT_NOT_SATISFIED"], (results) => {
    if (!results[1].ok) throw new Error("Placement confirmation racing payment reversal: reversal must commit");
  });

  const productionIsolation = await must("D3B4 production-release isolation level", "show transaction_isolation;");
  if (productionIsolation.stdout !== "read committed") throw new Error(`D3B4 concurrency requires READ COMMITTED isolation, found ${productionIsolation.stdout}`);
  console.log("PASS: D3B4 probes use READ COMMITTED with 5s lock and 10s statement timeouts");

  const duplicateRelease = productionFixtures.duplicateRelease;
  await preflight("D3B4 duplicate release", productionRecords(duplicateRelease), [releaseStatement(duplicateRelease)]);
  await race("D3B4 duplicate release", [
    releaseStatement(duplicateRelease),
    releaseStatement(duplicateRelease),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.campaigns where id=${quote(duplicateRelease.campaignId)}::uuid and status='ready_for_print') then raise exception 'D3B4 duplicate release invariant failed: campaign state'; end if;
    if (select count(*) from public.campaign_production_releases where campaign_id=${quote(duplicateRelease.campaignId)}::uuid and operation_id=${quote(duplicateRelease.releaseOperationId)}::uuid)<>1 then raise exception 'D3B4 duplicate release invariant failed: evidence count'; end if;
    if (select count(*) from public.audit_events where entity_id=${quote(duplicateRelease.campaignId)}::uuid and event_type='campaign.production_released')<>1 then raise exception 'D3B4 duplicate release invariant failed: audit count'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("D3B4 duplicate release: both sessions must succeed");
    const replayFlags = results.map((result) => result.stdout.split("|").at(-1)).sort();
    if (replayFlags.join(",") !== "f,t") throw new Error(`D3B4 duplicate release: expected one first success and one replay, found ${replayFlags.join(",")}`);
  });

  const genericTransition = productionFixtures.genericTransition;
  await preflight("D3B4 generic transition race", productionRecords(genericTransition), [
    releaseStatement(genericTransition),
    `do $preflight$ begin
      begin
        perform public.transition_campaign_status(${quote(organizationId)},${quote(genericTransition.campaignId)},'ready_for_print');
        raise exception 'D3B4_GENERIC_TRANSITION_UNEXPECTEDLY_ALLOWED';
      exception when others then
        if sqlerrm<>'CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED' then raise; end if;
      end;
    end $preflight$;`,
  ]);
  await race("D3B4 generic transition race", [
    releaseStatement(genericTransition),
    `select * from public.transition_campaign_status(${quote(organizationId)},${quote(genericTransition.campaignId)},'ready_for_print');`,
  ], () => `do $verify$ begin
    if not exists(select 1 from public.campaigns where id=${quote(genericTransition.campaignId)}::uuid and status='ready_for_print') then raise exception 'D3B4 generic transition invariant failed: campaign state'; end if;
    if (select count(*) from public.campaign_production_releases where campaign_id=${quote(genericTransition.campaignId)}::uuid)<>1 then raise exception 'D3B4 generic transition invariant failed: evidence count'; end if;
    if (select count(*) from public.audit_events where entity_id=${quote(genericTransition.campaignId)}::uuid and event_type='campaign.production_released')<>1 then raise exception 'D3B4 generic transition invariant failed: audit count'; end if;
  end $verify$;`, ["CAMPAIGN_PRODUCTION_RELEASE_RPC_REQUIRED"], (results) => {
    if (!results[0].ok || results[1].ok) throw new Error("D3B4 generic transition race: expected dedicated release success and generic-path denial");
  });

  const controlledCancellation = productionFixtures.controlledCancellation;
  await preflight("D3B4 controlled campaign cancellation race", productionRecords(controlledCancellation), [
    releaseStatement(controlledCancellation),
    `select * from public.cancel_campaign(${quote(organizationId)},${quote(controlledCancellation.campaignId)},'D3B4 cancellation preflight');`,
  ]);
  await race("D3B4 controlled campaign cancellation race", [
    releaseStatement(controlledCancellation),
    `select * from public.cancel_campaign(${quote(organizationId)},${quote(controlledCancellation.campaignId)},'D3B4 concurrent cancellation');`,
  ], (results) => {
    const releaseCount = results[0].ok ? 1 : 0;
    return `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(controlledCancellation.campaignId)}::uuid and status='canceled') then raise exception 'D3B4 cancellation invariant failed: campaign state'; end if;
      if not exists(select 1 from public.placements where id=${quote(controlledCancellation.placementId)}::uuid and status='canceled') or not exists(select 1 from public.campaign_slots where id=${quote(controlledCancellation.slotId)}::uuid and status='available') or not exists(select 1 from public.opportunities where id=${quote(controlledCancellation.opportunityId)}::uuid and stage='lost') then raise exception 'D3B4 cancellation invariant failed: dependent state'; end if;
      if exists(select 1 from public.campaign_slots slot join public.placements placement on placement.campaign_slot_id=slot.id where slot.id=${quote(controlledCancellation.slotId)}::uuid and slot.status='sold' and placement.status in ('canceled','reserved')) then raise exception 'D3B4 cancellation invariant failed: sold slot mismatch'; end if;
      if (select count(*) from public.campaign_production_releases where campaign_id=${quote(controlledCancellation.campaignId)}::uuid)<>${releaseCount} or (select count(*) from public.audit_events where entity_id=${quote(controlledCancellation.campaignId)}::uuid and event_type='campaign.production_released')<>${releaseCount} then raise exception 'D3B4 cancellation invariant failed: release evidence/audit count'; end if;
      if (select count(*) from public.audit_events where entity_id=${quote(controlledCancellation.campaignId)}::uuid and event_type='campaign.status_changed' and details->>'new_status'='canceled')<>1 then raise exception 'D3B4 cancellation invariant failed: cancellation audit count'; end if;
    end $verify$;`;
  }, ["CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID"], (results) => {
    if (!results[1].ok) throw new Error("D3B4 controlled campaign cancellation race: cancellation must commit");
    if (results.filter((result) => result.ok).length < 1) throw new Error("D3B4 controlled campaign cancellation race: no accepted winner");
  });

  const paymentReversal = productionFixtures.paymentReversal;
  const paymentReversalStatement = `select * from public.record_payment_allocation_reversal(${quote(organizationId)},${quote(paymentReversal.reversalOperationId)},${quote(paymentReversal.allocationId)},'refund',1,now()-interval '30 seconds','D3B4 concurrent reversal');`;
  await preflight("D3B4 payment reversal race", productionRecords(paymentReversal), [
    releaseStatement(paymentReversal),
    paymentReversalStatement,
  ]);
  await race("D3B4 payment reversal race", [
    releaseStatement(paymentReversal),
    paymentReversalStatement,
  ], (results) => {
    const releaseCount = results[0].ok ? 1 : 0;
    const reversalCount = results[1].ok ? 1 : 0;
    const expectedStatus = releaseCount ? "ready_for_print" : "proofing";
    return `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(paymentReversal.campaignId)}::uuid and status='${expectedStatus}') then raise exception 'D3B4 reversal invariant failed: campaign state'; end if;
      if (select count(*) from public.campaign_production_releases where campaign_id=${quote(paymentReversal.campaignId)}::uuid)<>${releaseCount} or (select count(*) from public.payment_allocation_reversals where operation_id=${quote(paymentReversal.reversalOperationId)}::uuid)<>${reversalCount} then raise exception 'D3B4 reversal invariant failed: evidence count'; end if;
      if exists(select 1 from public.campaigns campaign join public.campaign_production_releases release on release.campaign_id=campaign.id join public.payment_allocations allocation on allocation.placement_id=${quote(paymentReversal.placementId)}::uuid join public.payment_allocation_reversals reversal on reversal.payment_allocation_id=allocation.id where campaign.id=${quote(paymentReversal.campaignId)}::uuid and campaign.status='ready_for_print') then raise exception 'D3B4 reversal invariant failed: ready campaign has committed invalidating reversal'; end if;
    end $verify$;`;
  }, ["CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED", "CAMPAIGN_PRODUCTION_REVERSAL_BLOCKED"], (results) => {
    if (results.filter((result) => result.ok).length !== 1 || results.filter((result) => !result.ok).length !== 1) throw new Error("D3B4 payment reversal race: expected exactly one accepted winner");
  });

  const artworkRevision = productionFixtures.artworkRevision;
  const artworkRevisionStatement = `reset role;
    begin;
    select 1 from public.placements where id=${quote(artworkRevision.placementId)}::uuid for update;
    insert into public.artwork_versions(id,organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id)
      values(${quote(artworkRevision.laterVersionId)},${quote(organizationId)},${quote(artworkRevision.packageId)},2,'designer_created',${quote(membershipId)});
    commit;`;
  await preflight("D3B4 artwork revision race", productionRecords(artworkRevision), [releaseStatement(artworkRevision)]);
  await must("D3B4 artwork revision privileged preflight", `begin; ${artworkRevisionStatement.replace("begin;", "").replace("commit;", "")} rollback;`);
  await race("D3B4 artwork revision race", [
    releaseStatement(artworkRevision),
    artworkRevisionStatement,
  ], (results) => {
    const releaseCount = results[0].ok ? 1 : 0;
    const revisionCount = results[1].ok ? 1 : 0;
    const expectedStatus = releaseCount ? "ready_for_print" : "proofing";
    return `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(artworkRevision.campaignId)}::uuid and status='${expectedStatus}') then raise exception 'D3B4 artwork invariant failed: campaign state'; end if;
      if (select count(*) from public.campaign_production_releases where campaign_id=${quote(artworkRevision.campaignId)}::uuid)<>${releaseCount} or (select count(*) from public.artwork_versions where id=${quote(artworkRevision.laterVersionId)}::uuid)<>${revisionCount} then raise exception 'D3B4 artwork invariant failed: evidence count'; end if;
      if exists(select 1 from public.campaigns campaign join public.campaign_production_releases release on release.campaign_id=campaign.id join public.placements placement on placement.campaign_id=campaign.id join public.artwork_packages package on package.placement_id=placement.id join public.artwork_versions version on version.artwork_package_id=package.id and version.version_number>1 where campaign.id=${quote(artworkRevision.campaignId)}::uuid and campaign.status='ready_for_print') then raise exception 'D3B4 artwork invariant failed: ready campaign has later version'; end if;
    end $verify$;`;
  }, ["CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE", "CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT", "CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE"], (results) => {
    if (results.filter((result) => result.ok).length !== 1 || results.filter((result) => !result.ok).length !== 1) throw new Error("D3B4 artwork revision race: expected exactly one accepted winner");
  });

  const slotMutation = productionFixtures.slotMutation;
  const slotMutationStatement = `reset role;
    begin;
    select 1 from public.campaigns where id=${quote(slotMutation.campaignId)}::uuid for update;
    update public.campaign_slots set status='available' where id=${quote(slotMutation.slotId)}::uuid;
    commit;`;
  await preflight("D3B4 slot mutation race", productionRecords(slotMutation), [releaseStatement(slotMutation)]);
  await must("D3B4 slot mutation privileged preflight", `begin; ${slotMutationStatement.replace("begin;", "").replace("commit;", "")} rollback;`);
  await race("D3B4 slot mutation race", [
    releaseStatement(slotMutation),
    slotMutationStatement,
  ], (results) => {
    const releaseCount = results[0].ok ? 1 : 0;
    const mutationCount = results[1].ok ? 1 : 0;
    const expectedCampaignStatus = releaseCount ? "ready_for_print" : "proofing";
    const expectedSlotStatus = mutationCount ? "available" : "sold";
    return `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(slotMutation.campaignId)}::uuid and status='${expectedCampaignStatus}') or not exists(select 1 from public.campaign_slots where id=${quote(slotMutation.slotId)}::uuid and status='${expectedSlotStatus}') then raise exception 'D3B4 slot invariant failed: aggregate state'; end if;
      if (select count(*) from public.campaign_production_releases where campaign_id=${quote(slotMutation.campaignId)}::uuid)<>${releaseCount} then raise exception 'D3B4 slot invariant failed: release evidence count'; end if;
      if exists(select 1 from public.campaigns campaign join public.campaign_production_releases release on release.campaign_id=campaign.id join public.campaign_slots slot on slot.campaign_id=campaign.id where campaign.id=${quote(slotMutation.campaignId)}::uuid and campaign.status='ready_for_print' and slot.status<>'sold') then raise exception 'D3B4 slot invariant failed: ready campaign has changed composition'; end if;
    end $verify$;`;
  }, ["CAMPAIGN_RELEASE_SLOT_INCOMPLETE", "CAMPAIGN_RELEASE_UNSUPPORTED_SLOT_STATE", "CAMPAIGN_RELEASE_PLACEMENT_CONFLICT", "CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT", "CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE"], (results) => {
    if (results.filter((result) => result.ok).length !== 1 || results.filter((result) => !result.ok).length !== 1) throw new Error("D3B4 slot mutation race: expected exactly one accepted winner");
  });

  const phaseEIsolation = await must("E6 isolation level", "show transaction_isolation;");
  if (phaseEIsolation.stdout !== "read committed") throw new Error(`E6 concurrency requires READ COMMITTED isolation, found ${phaseEIsolation.stdout}`);
  console.log("PASS: E6 probes use READ COMMITTED with 5s lock and 10s statement timeouts; ordered winner cases use advisory synchronization");

  const packageDuplicate = productionFixtures.e6PackageDuplicate;
  const packageDuplicatePayload = await preparePackagePayload(packageDuplicate);
  await race("E6 duplicate package finalization with the same operation", [
    finalizePackageStatement(packageDuplicatePayload),
    finalizePackageStatement(packageDuplicatePayload),
  ], () => `do $verify$ begin
    if (select count(*) from public.campaign_production_packages where campaign_id=${quote(packageDuplicate.campaignId)}::uuid)<>1 then raise exception 'E6 duplicate package invariant failed: parent count'; end if;
    if (select count(*) from public.campaign_production_package_assets asset join public.campaign_production_packages package on package.id=asset.campaign_production_package_id where package.campaign_id=${quote(packageDuplicate.campaignId)}::uuid)<>1 then raise exception 'E6 duplicate package invariant failed: child count'; end if;
    if (select count(*) from public.audit_events where entity_id=${quote(packageDuplicate.campaignId)}::uuid and event_type='campaign.production_package_created')<>1 then raise exception 'E6 duplicate package invariant failed: audit count'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("E6 duplicate package finalization: both sessions must succeed");
    const replayFlags = results.map((result) => result.stdout.split("|").at(-1)).sort();
    if (replayFlags.join(",") !== "f,t") throw new Error(`E6 duplicate package finalization: expected first success and replay, found ${replayFlags.join(",")}`);
  });

  const packageDifferent = productionFixtures.e6PackageDifferent;
  const packageDifferentPayload = await preparePackagePayload(packageDifferent);
  await race("E6 competing package finalizations with different operations", [
    finalizePackageStatement(packageDifferentPayload, packageDifferent.packageOperationA),
    finalizePackageStatement(packageDifferentPayload, packageDifferent.packageOperationB),
  ], () => `do $verify$ begin
    if (select count(*) from public.campaign_production_packages where campaign_id=${quote(packageDifferent.campaignId)}::uuid)<>1 then raise exception 'E6 competing package invariant failed: parent count'; end if;
    if (select count(*) from public.campaign_production_package_assets asset join public.campaign_production_packages package on package.id=asset.campaign_production_package_id where package.campaign_id=${quote(packageDifferent.campaignId)}::uuid)<>1 then raise exception 'E6 competing package invariant failed: child count'; end if;
    if (select count(*) from public.audit_events where entity_id=${quote(packageDifferent.campaignId)}::uuid and event_type='campaign.production_package_created')<>1 then raise exception 'E6 competing package invariant failed: audit count'; end if;
  end $verify$;`, ["CAMPAIGN_PRODUCTION_PACKAGE_ALREADY_EXISTS"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("E6 competing package finalizations: expected one success");
  });

  const packageOperationReuseA = productionFixtures.e6PackageOperationReuseA;
  const packageOperationReuseB = productionFixtures.e6PackageOperationReuseB;
  const sharedPackageOperation = packageOperationReuseA.packageOperationA;
  const packageOperationReusePayloadA = await preparePackagePayload(packageOperationReuseA, sharedPackageOperation);
  const packageOperationReusePayloadB = await preparePackagePayload(packageOperationReuseB, sharedPackageOperation);
  await race("E6 package operation reuse across Campaigns", [
    finalizePackageStatement(packageOperationReusePayloadA, sharedPackageOperation),
    finalizePackageStatement(packageOperationReusePayloadB, sharedPackageOperation),
  ], () => `do $verify$ begin
    if (select count(*) from public.campaign_production_packages where campaign_id in (${quote(packageOperationReuseA.campaignId)}::uuid,${quote(packageOperationReuseB.campaignId)}::uuid))<>1 then raise exception 'E6 package operation reuse invariant failed: parent count'; end if;
    if (select count(*) from public.audit_events where entity_id in (${quote(packageOperationReuseA.campaignId)}::uuid,${quote(packageOperationReuseB.campaignId)}::uuid) and event_type='campaign.production_package_created')<>1 then raise exception 'E6 package operation reuse invariant failed: audit count'; end if;
  end $verify$;`, ["CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("E6 package operation reuse: expected one success and one conflict");
  });

  const packageCancelCancellationFirst = productionFixtures.e6PackageCancelCancellationFirst;
  const packageCancelCancellationFirstPayload = await preparePackagePayload(packageCancelCancellationFirst);
  await orderedRace(
    "E6 package finalization versus cancellation with cancellation first",
    1,
    `reset role; begin;
      select 1 from public.campaigns where id=${quote(packageCancelCancellationFirst.campaignId)}::uuid for update;
      ${leaderSignal(1)}
      set local role authenticated;
      select * from public.cancel_campaign(${quote(organizationId)}::uuid,${quote(packageCancelCancellationFirst.campaignId)}::uuid,'E6 cancellation wins');
      commit;`,
    finalizePackageStatement(packageCancelCancellationFirstPayload),
    () => `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(packageCancelCancellationFirst.campaignId)}::uuid and status='canceled') then raise exception 'E6 cancellation-first package invariant failed: state'; end if;
      if exists(select 1 from public.campaign_production_packages where campaign_id=${quote(packageCancelCancellationFirst.campaignId)}::uuid) then raise exception 'E6 cancellation-first package invariant failed: parent residue'; end if;
      if exists(select 1 from public.audit_events where entity_id=${quote(packageCancelCancellationFirst.campaignId)}::uuid and event_type='campaign.production_package_created') then raise exception 'E6 cancellation-first package invariant failed: audit residue'; end if;
    end $verify$;`,
    ["CAMPAIGN_PRODUCTION_PACKAGE_SOURCE_STATUS_INVALID"],
    (results) => {
      if (!results[0].ok || results[1].ok) throw new Error("E6 cancellation-first package race: expected cancellation success and finalization denial");
    },
  );

  const packageCancelPackageFirst = productionFixtures.e6PackageCancelPackageFirst;
  const packageCancelPackageFirstPayload = await preparePackagePayload(packageCancelPackageFirst);
  await orderedRace(
    "E6 package finalization versus cancellation with package first",
    2,
    `reset role; begin;
      select 1 from public.campaigns where id=${quote(packageCancelPackageFirst.campaignId)}::uuid for update;
      ${leaderSignal(2)}
      set local role service_role;
      ${finalizePackageCall(packageCancelPackageFirstPayload)}
      commit;`,
    `select * from public.cancel_campaign(${quote(organizationId)}::uuid,${quote(packageCancelPackageFirst.campaignId)}::uuid,'E6 package wins then cancel');`,
    () => `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(packageCancelPackageFirst.campaignId)}::uuid and status='canceled') then raise exception 'E6 package-first cancellation invariant failed: state'; end if;
      if (select count(*) from public.campaign_production_packages where campaign_id=${quote(packageCancelPackageFirst.campaignId)}::uuid)<>1 then raise exception 'E6 package-first cancellation invariant failed: parent'; end if;
      if (select count(*) from public.campaign_production_package_assets asset join public.campaign_production_packages package on package.id=asset.campaign_production_package_id where package.campaign_id=${quote(packageCancelPackageFirst.campaignId)}::uuid)<>1 then raise exception 'E6 package-first cancellation invariant failed: child'; end if;
      if (select count(*) from public.audit_events where entity_id=${quote(packageCancelPackageFirst.campaignId)}::uuid and event_type='campaign.production_package_created')<>1 then raise exception 'E6 package-first cancellation invariant failed: package audit'; end if;
    end $verify$;`,
    [],
    (results) => {
      if (results.some((result) => !result.ok)) throw new Error("E6 package-first cancellation race: both serialized operations must succeed");
    },
  );

  const packageSubmissionSubmissionFirst = productionFixtures.e6PackageSubmissionSubmissionFirst;
  const packageSubmissionSubmissionFirstPayload = await preparePackagePayload(packageSubmissionSubmissionFirst);
  await orderedRace(
    "E6 package finalization versus submission with missing-package submission first",
    3,
    `reset role; begin;
      select 1 from public.campaigns where id=${quote(packageSubmissionSubmissionFirst.campaignId)}::uuid for update;
      ${leaderSignal(3)}
      set local role authenticated;
      ${printerSubmissionStatement(packageSubmissionSubmissionFirst)}
      commit;`,
    finalizePackageStatement(packageSubmissionSubmissionFirstPayload),
    () => `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(packageSubmissionSubmissionFirst.campaignId)}::uuid and status='ready_for_print') then raise exception 'E6 missing-package submission-first invariant failed: state'; end if;
      if (select count(*) from public.campaign_production_packages where campaign_id=${quote(packageSubmissionSubmissionFirst.campaignId)}::uuid)<>1 then raise exception 'E6 missing-package submission-first invariant failed: package'; end if;
      if exists(select 1 from public.campaign_printer_submissions where campaign_id=${quote(packageSubmissionSubmissionFirst.campaignId)}::uuid) then raise exception 'E6 missing-package submission-first invariant failed: submission residue'; end if;
    end $verify$;`,
    ["CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED"],
    (results) => {
      if (results[0].ok || !results[1].ok) throw new Error("E6 missing-package submission-first race: expected retryable submission denial and package success");
    },
  );
  await must("E6 retry missing-package submission operation", concurrentSql(printerSubmissionStatement(packageSubmissionSubmissionFirst)));
  await must("E6 verify missing-package submission operation reuse", `do $verify$ begin
    if not exists(select 1 from public.campaigns where id=${quote(packageSubmissionSubmissionFirst.campaignId)}::uuid and status='sent_to_printer') then raise exception 'E6 reusable submission operation did not advance'; end if;
    if (select count(*) from public.campaign_printer_submissions where campaign_id=${quote(packageSubmissionSubmissionFirst.campaignId)}::uuid)<>1 then raise exception 'E6 reusable submission operation evidence count'; end if;
  end $verify$;`);

  const packageSubmissionPackageFirst = productionFixtures.e6PackageSubmissionPackageFirst;
  const packageSubmissionPackageFirstPayload = await preparePackagePayload(packageSubmissionPackageFirst);
  await orderedRace(
    "E6 package finalization versus submission with package first",
    4,
    `reset role; begin;
      select 1 from public.campaigns where id=${quote(packageSubmissionPackageFirst.campaignId)}::uuid for update;
      ${leaderSignal(4)}
      set local role service_role;
      ${finalizePackageCall(packageSubmissionPackageFirstPayload)}
      commit;`,
    printerSubmissionStatement(packageSubmissionPackageFirst),
    () => `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(packageSubmissionPackageFirst.campaignId)}::uuid and status='sent_to_printer') then raise exception 'E6 package-first submission invariant failed: state'; end if;
      if (select count(*) from public.campaign_production_packages where campaign_id=${quote(packageSubmissionPackageFirst.campaignId)}::uuid)<>1 or (select count(*) from public.campaign_printer_submissions where campaign_id=${quote(packageSubmissionPackageFirst.campaignId)}::uuid)<>1 then raise exception 'E6 package-first submission invariant failed: evidence'; end if;
      if (select count(*) from public.audit_events where entity_id=${quote(packageSubmissionPackageFirst.campaignId)}::uuid and event_type in ('campaign.production_package_created','campaign.printer_submitted'))<>2 then raise exception 'E6 package-first submission invariant failed: audit'; end if;
    end $verify$;`,
    [],
    (results) => {
      if (results.some((result) => !result.ok)) throw new Error("E6 package-first submission race: both serialized operations must succeed");
    },
  );

  const advertiserRename = productionFixtures.e6AdvertiserRename;
  const advertiserRenamePayload = await preparePackagePayload(advertiserRename);
  await orderedRace(
    "E6 advertiser rename during package finalization",
    5,
    `reset role; begin;
      update public.advertisers set name='E6 Renamed Advertiser' where id=${quote(advertiserRename.advertiserId)}::uuid;
      ${leaderSignal(5)}
      commit;`,
    finalizePackageStatement(advertiserRenamePayload),
    () => `do $verify$ begin
      if not exists(select 1 from public.advertisers where id=${quote(advertiserRename.advertiserId)}::uuid and name='E6 Renamed Advertiser') then raise exception 'E6 advertiser rename invariant failed: rename'; end if;
      if exists(select 1 from public.campaign_production_packages where campaign_id=${quote(advertiserRename.campaignId)}::uuid) or exists(select 1 from public.audit_events where entity_id=${quote(advertiserRename.campaignId)}::uuid and event_type='campaign.production_package_created') then raise exception 'E6 advertiser rename invariant failed: residue'; end if;
    end $verify$;`,
    ["CAMPAIGN_PRODUCTION_PACKAGE_CONCURRENT_STATE_CHANGE"],
    (results) => {
      if (!results[0].ok || results[1].ok) throw new Error("E6 advertiser rename race: expected committed rename and clean finalization denial");
    },
  );
  const advertiserRenameRetryPayload = await preparePackagePayload(advertiserRename, advertiserRename.packageOperationA, false);
  await createPackage("E6 advertiser rename retry", advertiserRenameRetryPayload);

  const artworkMutation = productionFixtures.e6ArtworkMutation;
  const artworkMutationPayload = await preparePackagePayload(artworkMutation);
  await race("E6 protected artwork mutation versus package finalization", [
    finalizePackageStatement(artworkMutationPayload),
    `reset role;
      insert into public.artwork_versions(id,organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id)
      values(${quote(artworkMutation.laterVersionId)}::uuid,${quote(organizationId)}::uuid,${quote(artworkMutation.packageId)}::uuid,2,'designer_created',${quote(membershipId)}::uuid);`,
  ], () => `do $verify$ begin
    if (select count(*) from public.campaign_production_packages where campaign_id=${quote(artworkMutation.campaignId)}::uuid)<>1 then raise exception 'E6 artwork mutation invariant failed: package'; end if;
    if exists(select 1 from public.artwork_versions where id=${quote(artworkMutation.laterVersionId)}::uuid) then raise exception 'E6 artwork mutation invariant failed: protected revision residue'; end if;
    if (select count(*) from public.audit_events where entity_id=${quote(artworkMutation.campaignId)}::uuid and event_type='campaign.production_package_created')<>1 then raise exception 'E6 artwork mutation invariant failed: audit'; end if;
  end $verify$;`, ["CAMPAIGN_PRODUCTION_ARTWORK_IMMUTABLE"], (results) => {
    if (!results[0].ok || results[1].ok) throw new Error("E6 protected artwork mutation race: package must succeed and mutation must fail");
  });

  const storageMutation = productionFixtures.e6StorageMutation;
  const storageMutationPayload = await preparePackagePayload(storageMutation);
  await orderedRace(
    "E6 Storage version mutation after preflight versus package finalization",
    6,
    `reset role; begin;
      update storage.objects set version='e6-mutated-version' where id=${quote(storageMutationPayload.preflight[0].storage_object_id)}::uuid;
      ${leaderSignal(6)}
      commit;`,
    finalizePackageStatement(storageMutationPayload),
    () => `do $verify$ begin
      if exists(select 1 from public.campaign_production_packages where campaign_id=${quote(storageMutation.campaignId)}::uuid) or exists(select 1 from public.audit_events where entity_id=${quote(storageMutation.campaignId)}::uuid and event_type='campaign.production_package_created') then raise exception 'E6 Storage mutation invariant failed: residue'; end if;
    end $verify$;`,
    ["CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH"],
    (results) => {
      if (!results[0].ok || results[1].ok) throw new Error("E6 Storage mutation race: expected committed Storage evidence change and clean finalization denial");
    },
  );
  const storageMutationRetryPayload = await preparePackagePayload(storageMutation, storageMutation.packageOperationA, false);
  await createPackage("E6 Storage mutation retry", storageMutationRetryPayload);

  const submissionDuplicate = productionFixtures.e6SubmissionDuplicate;
  const submissionDuplicatePayload = await preparePackagePayload(submissionDuplicate);
  await createPackage("E6 duplicate submission package setup", submissionDuplicatePayload);
  await race("E6 duplicate printer submission with the same operation", [
    printerSubmissionStatement(submissionDuplicate),
    printerSubmissionStatement(submissionDuplicate),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.campaigns where id=${quote(submissionDuplicate.campaignId)}::uuid and status='sent_to_printer') then raise exception 'E6 duplicate submission invariant failed: state'; end if;
    if (select count(*) from public.campaign_printer_submissions where campaign_id=${quote(submissionDuplicate.campaignId)}::uuid)<>1 then raise exception 'E6 duplicate submission invariant failed: evidence'; end if;
    if (select count(*) from public.audit_events where entity_id=${quote(submissionDuplicate.campaignId)}::uuid and event_type='campaign.printer_submitted')<>1 then raise exception 'E6 duplicate submission invariant failed: printer audit'; end if;
    if exists(select 1 from public.audit_events where entity_id=${quote(submissionDuplicate.campaignId)}::uuid and event_type='campaign.status_changed' and details->>'new_status'='sent_to_printer') then raise exception 'E6 duplicate submission invariant failed: generic audit'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("E6 duplicate submission: both sessions must succeed");
    const replayFlags = results.map((result) => result.stdout.split("|").at(-1)).sort();
    if (replayFlags.join(",") !== "f,t") throw new Error(`E6 duplicate submission: expected first success and replay, found ${replayFlags.join(",")}`);
  });

  const submissionDifferent = productionFixtures.e6SubmissionDifferent;
  const submissionDifferentPayload = await preparePackagePayload(submissionDifferent);
  await createPackage("E6 competing submission package setup", submissionDifferentPayload);
  await race("E6 competing printer submissions with different operations", [
    printerSubmissionStatement(submissionDifferent, submissionDifferent.submissionOperationA),
    printerSubmissionStatement(submissionDifferent, submissionDifferent.submissionOperationB),
  ], () => `do $verify$ begin
    if (select count(*) from public.campaign_printer_submissions where campaign_id=${quote(submissionDifferent.campaignId)}::uuid)<>1 then raise exception 'E6 competing submission invariant failed: evidence'; end if;
    if (select count(*) from public.audit_events where entity_id=${quote(submissionDifferent.campaignId)}::uuid and event_type='campaign.printer_submitted')<>1 then raise exception 'E6 competing submission invariant failed: audit'; end if;
  end $verify$;`, ["CAMPAIGN_ALREADY_SUBMITTED_TO_PRINTER"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("E6 competing submissions: expected one success and one already-submitted denial");
  });

  const submissionOperationReuseA = productionFixtures.e6SubmissionOperationReuseA;
  const submissionOperationReuseB = productionFixtures.e6SubmissionOperationReuseB;
  const submissionOperationReusePayloadA = await preparePackagePayload(submissionOperationReuseA);
  const submissionOperationReusePayloadB = await preparePackagePayload(submissionOperationReuseB);
  await createPackage("E6 submission operation reuse package A", submissionOperationReusePayloadA);
  await createPackage("E6 submission operation reuse package B", submissionOperationReusePayloadB);
  const sharedSubmissionOperation = submissionOperationReuseA.submissionOperationA;
  await race("E6 printer submission operation reuse across Campaigns", [
    printerSubmissionStatement(submissionOperationReuseA, sharedSubmissionOperation),
    printerSubmissionStatement(submissionOperationReuseB, sharedSubmissionOperation),
  ], () => `do $verify$ begin
    if (select count(*) from public.campaign_printer_submissions where campaign_id in (${quote(submissionOperationReuseA.campaignId)}::uuid,${quote(submissionOperationReuseB.campaignId)}::uuid))<>1 then raise exception 'E6 submission operation reuse invariant failed: evidence'; end if;
    if (select count(*) from public.audit_events where entity_id in (${quote(submissionOperationReuseA.campaignId)}::uuid,${quote(submissionOperationReuseB.campaignId)}::uuid) and event_type='campaign.printer_submitted')<>1 then raise exception 'E6 submission operation reuse invariant failed: audit'; end if;
  end $verify$;`, ["CAMPAIGN_PRINTER_SUBMISSION_OPERATION_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("E6 submission operation reuse: expected one success and one conflict");
  });

  const submissionCancelCancellationFirst = productionFixtures.e6SubmissionCancelCancellationFirst;
  const submissionCancelCancellationFirstPayload = await preparePackagePayload(submissionCancelCancellationFirst);
  await createPackage("E6 cancellation-first submission package setup", submissionCancelCancellationFirstPayload);
  await orderedRace(
    "E6 printer submission versus cancellation with cancellation first",
    7,
    `reset role; begin;
      select 1 from public.campaigns where id=${quote(submissionCancelCancellationFirst.campaignId)}::uuid for update;
      ${leaderSignal(7)}
      set local role authenticated;
      select * from public.cancel_campaign(${quote(organizationId)}::uuid,${quote(submissionCancelCancellationFirst.campaignId)}::uuid,'E6 cancellation wins submission race');
      commit;`,
    printerSubmissionStatement(submissionCancelCancellationFirst),
    () => `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(submissionCancelCancellationFirst.campaignId)}::uuid and status='canceled') then raise exception 'E6 cancellation-first submission invariant failed: state'; end if;
      if exists(select 1 from public.campaign_printer_submissions where campaign_id=${quote(submissionCancelCancellationFirst.campaignId)}::uuid) or exists(select 1 from public.audit_events where entity_id=${quote(submissionCancelCancellationFirst.campaignId)}::uuid and event_type='campaign.printer_submitted') then raise exception 'E6 cancellation-first submission invariant failed: residue'; end if;
      if (select count(*) from public.campaign_production_packages where campaign_id=${quote(submissionCancelCancellationFirst.campaignId)}::uuid)<>1 then raise exception 'E6 cancellation-first submission invariant failed: package preservation'; end if;
    end $verify$;`,
    ["CAMPAIGN_PRINTER_SUBMISSION_SOURCE_STATUS_INVALID"],
    (results) => {
      if (!results[0].ok || results[1].ok) throw new Error("E6 cancellation-first submission race: expected cancellation success and submission denial");
    },
  );

  const submissionCancelSubmissionFirst = productionFixtures.e6SubmissionCancelSubmissionFirst;
  const submissionCancelSubmissionFirstPayload = await preparePackagePayload(submissionCancelSubmissionFirst);
  await createPackage("E6 submission-first cancellation package setup", submissionCancelSubmissionFirstPayload);
  await orderedRace(
    "E6 printer submission versus cancellation with submission first",
    8,
    `reset role; begin;
      select 1 from public.campaigns where id=${quote(submissionCancelSubmissionFirst.campaignId)}::uuid for update;
      ${leaderSignal(8)}
      set local role authenticated;
      ${printerSubmissionStatement(submissionCancelSubmissionFirst)}
      commit;`,
    `select * from public.cancel_campaign(${quote(organizationId)}::uuid,${quote(submissionCancelSubmissionFirst.campaignId)}::uuid,'E6 submission wins then cancel');`,
    () => `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(submissionCancelSubmissionFirst.campaignId)}::uuid and status='canceled') then raise exception 'E6 submission-first cancellation invariant failed: state'; end if;
      if (select count(*) from public.campaign_printer_submissions where campaign_id=${quote(submissionCancelSubmissionFirst.campaignId)}::uuid)<>1 then raise exception 'E6 submission-first cancellation invariant failed: evidence'; end if;
      if (select count(*) from public.audit_events where entity_id=${quote(submissionCancelSubmissionFirst.campaignId)}::uuid and event_type='campaign.printer_submitted')<>1 then raise exception 'E6 submission-first cancellation invariant failed: audit'; end if;
    end $verify$;`,
    [],
    (results) => {
      if (results.some((result) => !result.ok)) throw new Error("E6 submission-first cancellation race: both serialized operations must succeed");
    },
  );
  const submissionCancelReplay = await must("E6 submission replay after cancellation", concurrentSql(printerSubmissionStatement(submissionCancelSubmissionFirst)));
  if (submissionCancelReplay.stdout.split("|").slice(-3).join("|") !== "E6 Printer|E6-REFERENCE|t") {
    throw new Error(`E6 submission replay after cancellation returned an unexpected result: ${submissionCancelReplay.stdout}`);
  }

  const submissionGeneric = productionFixtures.e6SubmissionGeneric;
  const submissionGenericPayload = await preparePackagePayload(submissionGeneric);
  await createPackage("E6 generic transition race package setup", submissionGenericPayload);
  await race("E6 dedicated submission versus generic printer transition", [
    printerSubmissionStatement(submissionGeneric),
    `select * from public.transition_campaign_status(${quote(organizationId)}::uuid,${quote(submissionGeneric.campaignId)}::uuid,'sent_to_printer');`,
  ], () => `do $verify$ begin
    if not exists(select 1 from public.campaigns where id=${quote(submissionGeneric.campaignId)}::uuid and status='sent_to_printer') then raise exception 'E6 generic transition race invariant failed: state'; end if;
    if (select count(*) from public.campaign_printer_submissions where campaign_id=${quote(submissionGeneric.campaignId)}::uuid)<>1 then raise exception 'E6 generic transition race invariant failed: evidence'; end if;
    if (select count(*) from public.audit_events where entity_id=${quote(submissionGeneric.campaignId)}::uuid and event_type='campaign.printer_submitted')<>1 or exists(select 1 from public.audit_events where entity_id=${quote(submissionGeneric.campaignId)}::uuid and event_type='campaign.status_changed' and details->>'new_status'='sent_to_printer') then raise exception 'E6 generic transition race invariant failed: audit'; end if;
  end $verify$;`, ["CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED"], (results) => {
    if (!results[0].ok || results[1].ok) throw new Error("E6 generic transition race: dedicated submission must succeed and generic path must fail");
  });

  const submissionDirect = productionFixtures.e6SubmissionDirect;
  const submissionDirectPayload = await preparePackagePayload(submissionDirect);
  await createPackage("E6 direct status race package setup", submissionDirectPayload);
  await orderedRace(
    "E6 direct privileged printer status update versus submission",
    9,
    `reset role; begin;
      select 1 from public.campaigns where id=${quote(submissionDirect.campaignId)}::uuid for update;
      ${leaderSignal(9)}
      update public.campaigns set status='sent_to_printer' where id=${quote(submissionDirect.campaignId)}::uuid;
      commit;`,
    printerSubmissionStatement(submissionDirect),
    () => `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(submissionDirect.campaignId)}::uuid and status='sent_to_printer') then raise exception 'E6 direct status race invariant failed: state'; end if;
      if (select count(*) from public.campaign_printer_submissions where campaign_id=${quote(submissionDirect.campaignId)}::uuid)<>1 then raise exception 'E6 direct status race invariant failed: evidence'; end if;
      if (select count(*) from public.audit_events where entity_id=${quote(submissionDirect.campaignId)}::uuid and event_type='campaign.printer_submitted')<>1 then raise exception 'E6 direct status race invariant failed: audit'; end if;
    end $verify$;`,
    ["CAMPAIGN_PRINTER_SUBMISSION_REQUIRED"],
    (results) => {
      if (results[0].ok || !results[1].ok) throw new Error("E6 direct status race: bypass must fail before dedicated submission succeeds");
    },
  );

  const submissionMailed = productionFixtures.e6SubmissionMailed;
  const submissionMailedPayload = await preparePackagePayload(submissionMailed);
  await createPackage("E6 fulfillment race package setup", submissionMailedPayload);
  await must("E6 fulfillment race submission setup", concurrentSql(printerSubmissionStatement(submissionMailed)));
  const fulfillmentRaceOccurredAt = (await must(
    "E6 fulfillment race committed submission timestamp",
    `select submitted_at from public.campaign_printer_submissions where organization_id=${quote(organizationId)}::uuid and campaign_id=${quote(submissionMailed.campaignId)}::uuid;`,
  )).stdout;
  const fulfillmentRaceOperationId = randomUUID();
  const fulfillmentRaceStatement = fulfillmentStatement(
    submissionMailed, fulfillmentRaceOperationId, fulfillmentRaceOccurredAt,
  );
  await race(
    "E6 duplicate authoritative fulfillment",
    [fulfillmentRaceStatement, fulfillmentRaceStatement],
    () => `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(submissionMailed.campaignId)}::uuid and status='mailed_or_published') then raise exception 'E6 fulfillment race invariant failed: state'; end if;
      if (select count(*) from public.campaign_printer_submissions where campaign_id=${quote(submissionMailed.campaignId)}::uuid)<>1 or (select count(*) from public.campaign_fulfillment_evidence where campaign_id=${quote(submissionMailed.campaignId)}::uuid)<>1 then raise exception 'E6 fulfillment race invariant failed: evidence'; end if;
      if (select count(*) from public.audit_events where entity_id=${quote(submissionMailed.campaignId)}::uuid and event_type='campaign.printer_submitted')<>1 or (select count(*) from public.audit_events where entity_id=${quote(submissionMailed.campaignId)}::uuid and event_type='campaign.fulfillment_recorded')<>1 or exists(select 1 from public.audit_events where entity_id=${quote(submissionMailed.campaignId)}::uuid and event_type='campaign.status_changed' and details->>'new_status'='mailed_or_published') then raise exception 'E6 fulfillment race invariant failed: audit'; end if;
    end $verify$;`,
    [],
    (results) => {
      if (results.some((result) => !result.ok)) throw new Error("E6 duplicate fulfillment: both exact commands must succeed");
      const replayFlags = results.map((result) => result.stdout.split("|").at(-1)).sort();
      if (replayFlags.join(",") !== "f,t") throw new Error(`E6 duplicate fulfillment replay flags invalid: ${replayFlags.join(",")}`);
    },
  );
  const mailedReplay = await must("E6 submission replay after fulfillment", concurrentSql(printerSubmissionStatement(submissionMailed)));
  if (!mailedReplay.stdout.endsWith("|t")) throw new Error(`E6 post-fulfillment submission replay was not historical: ${mailedReplay.stdout}`);

  const lifecycleReplay = productionFixtures.e6LifecycleReplay;
  const lifecycleReplayPayload = await preparePackagePayload(lifecycleReplay);
  await createPackage("E6 lifecycle replay package setup", lifecycleReplayPayload);
  await must("E6 lifecycle replay submission setup", concurrentSql(printerSubmissionStatement(lifecycleReplay)));
  const packageReplayAtSent = await must("E6 package replay at sent_to_printer", concurrentSql(finalizePackageStatement(lifecycleReplayPayload)));
  if (!packageReplayAtSent.stdout.endsWith("|t")) throw new Error("E6 package replay at sent_to_printer was not historical");
  const lifecycleFulfillmentOperationId = randomUUID();
  const lifecycleCloseoutOperationId = randomUUID();
  const lifecycleFulfillmentOccurredAt = (await must(
    "E6 lifecycle replay committed submission timestamp",
    `select submitted_at from public.campaign_printer_submissions where organization_id=${quote(organizationId)}::uuid and campaign_id=${quote(lifecycleReplay.campaignId)}::uuid;`,
  )).stdout;
  const lifecycleFulfillmentStatement = fulfillmentStatement(
    lifecycleReplay, lifecycleFulfillmentOperationId, lifecycleFulfillmentOccurredAt,
  );
  await must("E6 lifecycle replay fulfillment", concurrentSql(lifecycleFulfillmentStatement));
  const packageReplayAtMailed = await must("E6 package replay at mailed_or_published", concurrentSql(finalizePackageStatement(lifecycleReplayPayload)));
  if (!packageReplayAtMailed.stdout.endsWith("|t")) throw new Error("E6 package replay at mailed_or_published was not historical");
  await race(
    "E6 fulfillment replay versus authoritative closeout",
    [lifecycleFulfillmentStatement, closeoutStatement(lifecycleReplay, lifecycleCloseoutOperationId)],
    () => `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(lifecycleReplay.campaignId)}::uuid and status='completed') then raise exception 'E6 fulfillment-closeout race invariant failed: campaign'; end if;
      if not exists(select 1 from public.placements where id=${quote(lifecycleReplay.placementId)}::uuid and status='completed') then raise exception 'E6 fulfillment-closeout race invariant failed: placement'; end if;
      if (select count(*) from public.campaign_fulfillment_evidence where campaign_id=${quote(lifecycleReplay.campaignId)}::uuid)<>1 or (select count(*) from public.campaign_closeout_completions where campaign_id=${quote(lifecycleReplay.campaignId)}::uuid)<>1 then raise exception 'E6 fulfillment-closeout race invariant failed: evidence'; end if;
      if (select count(*) from public.audit_events where entity_id=${quote(lifecycleReplay.campaignId)}::uuid and event_type='campaign.fulfillment_recorded')<>1 or (select count(*) from public.audit_events where entity_id=${quote(lifecycleReplay.campaignId)}::uuid and event_type='campaign.closeout_completed')<>1 or exists(select 1 from public.audit_events where entity_id=${quote(lifecycleReplay.campaignId)}::uuid and event_type='campaign.status_changed' and details->>'new_status' in ('mailed_or_published','completed')) then raise exception 'E6 fulfillment-closeout race invariant failed: audit'; end if;
    end $verify$;`,
    [],
    (results) => {
      if (results.some((result) => !result.ok)) throw new Error("E6 fulfillment-closeout race: replay and closeout must both succeed");
      if (!results[0].stdout.endsWith("|t") || !results[1].stdout.endsWith("|f")) throw new Error("E6 fulfillment-closeout race returned invalid replay flags");
    },
  );
  const closeoutReplay = await must("E6 lifecycle closeout replay", concurrentSql(closeoutStatement(lifecycleReplay, lifecycleCloseoutOperationId)));
  if (!closeoutReplay.stdout.endsWith("|t")) throw new Error("E6 lifecycle closeout replay was not historical");
  await must("E6 mutate Storage after completed package", `update storage.objects set version='e6-post-completion-version' where id=${quote(lifecycleReplayPayload.preflight[0].storage_object_id)}::uuid;`);
  const packageReplayAtCompleted = await must("E6 package replay at completed", concurrentSql(finalizePackageStatement(lifecycleReplayPayload)));
  const sourceReplayAtCompleted = await must("E6 package source replay at completed", `set role service_role; select replayed from public.resolve_campaign_production_package_source(${quote(organizationId)}::uuid,${quote(lifecycleReplay.campaignId)}::uuid,${quote(lifecycleReplay.packageOperationA)}::uuid,${quote(fixtureUserId)}::uuid); reset role;`);
  const submissionReplayAtCompleted = await must("E6 submission replay at completed", concurrentSql(printerSubmissionStatement(lifecycleReplay)));
  if (!packageReplayAtCompleted.stdout.endsWith("|t") || sourceReplayAtCompleted.stdout !== "t" || !submissionReplayAtCompleted.stdout.endsWith("|t")) {
    throw new Error("E6 completed lifecycle replays were not exact historical replays");
  }

  const canceledReplay = productionFixtures.e6CanceledReplay;
  const canceledReplayPayload = await preparePackagePayload(canceledReplay);
  await createPackage("E6 canceled replay package setup", canceledReplayPayload);
  await must("E6 post-package advertiser display rename", `update public.advertisers set name='E6 Post-Package Display Name' where id=${quote(canceledReplay.advertiserId)}::uuid;`);
  await must("E6 package-only cancellation", concurrentSql(`select * from public.cancel_campaign(${quote(organizationId)}::uuid,${quote(canceledReplay.campaignId)}::uuid,'E6 package-only cancellation');`));
  const canceledFinalizerReplay = await must("E6 package finalizer replay after cancellation", concurrentSql(finalizePackageStatement(canceledReplayPayload)));
  const canceledSourceReplay = await must("E6 package source replay after cancellation", `set role service_role; select replayed from public.resolve_campaign_production_package_source(${quote(organizationId)}::uuid,${quote(canceledReplay.campaignId)}::uuid,${quote(canceledReplay.packageOperationA)}::uuid,${quote(fixtureUserId)}::uuid); reset role;`);
  if (!canceledFinalizerReplay.stdout.endsWith("|t") || canceledSourceReplay.stdout !== "t") throw new Error("E6 canceled package replay was not historical");
  await must("E6 canceled manifest read denial", concurrentSql(`do $verify$ begin
    begin
      perform * from public.get_campaign_production_package(${quote(organizationId)}::uuid,${quote(canceledReplay.campaignId)}::uuid);
      raise exception 'E6_CANCELED_MANIFEST_UNEXPECTEDLY_AVAILABLE';
    exception when others then
      if sqlerrm<>'CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE' then raise; end if;
    end;
  end $verify$;`));
  await must("E6 canceled asset resolver denial", `set role service_role; do $verify$ begin
    begin
      perform * from public.resolve_campaign_production_package_asset_access(${quote(organizationId)}::uuid,${quote(canceledReplay.campaignId)}::uuid,1,1,${quote(fixtureUserId)}::uuid);
      raise exception 'E6_CANCELED_ASSET_UNEXPECTEDLY_AVAILABLE';
    exception when others then
      if sqlerrm<>'CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE' then raise; end if;
    end;
  end $verify$; reset role;`);
  await must("E6 terminal lifecycle evidence verification", `do $verify$ begin
    if (select manifest_json->'slots'->0->>'advertiser_name' from public.campaign_production_packages where campaign_id=${quote(canceledReplay.campaignId)}::uuid) is distinct from ${quote(canceledReplayPayload.advertiserName)} then raise exception 'E6 immutable display snapshot changed'; end if;
    if (select count(*) from public.campaign_production_packages where campaign_id=${quote(canceledReplay.campaignId)}::uuid)<>1 or (select count(*) from public.campaign_production_package_assets asset join public.campaign_production_packages package on package.id=asset.campaign_production_package_id where package.campaign_id=${quote(canceledReplay.campaignId)}::uuid)<>1 then raise exception 'E6 cancellation did not preserve package evidence'; end if;
    if (select count(*) from public.audit_events where entity_id=${quote(canceledReplay.campaignId)}::uuid and event_type='campaign.production_package_created')<>1 then raise exception 'E6 cancellation changed package audit count'; end if;
    begin
      update public.campaign_production_packages set asset_count=2 where campaign_id=${quote(lifecycleReplay.campaignId)}::uuid;
      raise exception 'E6_TERMINAL_PACKAGE_UPDATE_UNEXPECTEDLY_ALLOWED';
    exception when others then
      if sqlerrm<>'CAMPAIGN_PRODUCTION_PACKAGE_IMMUTABLE' then raise; end if;
    end;
    begin
      delete from public.campaign_production_package_assets where campaign_production_package_id=(select id from public.campaign_production_packages where campaign_id=${quote(canceledReplay.campaignId)}::uuid);
      raise exception 'E6_CANCELED_PACKAGE_ASSET_DELETE_UNEXPECTEDLY_ALLOWED';
    exception when others then
      if sqlerrm<>'CAMPAIGN_PRODUCTION_PACKAGE_ASSET_IMMUTABLE' then raise; end if;
    end;
    begin
      delete from public.campaign_printer_submissions where campaign_id=${quote(lifecycleReplay.campaignId)}::uuid;
      raise exception 'E6_TERMINAL_SUBMISSION_DELETE_UNEXPECTEDLY_ALLOWED';
    exception when others then
      if sqlerrm<>'CAMPAIGN_PRINTER_SUBMISSION_IMMUTABLE' then raise; end if;
    end;
    begin
      update public.campaign_fulfillment_evidence set evidence_reference='changed' where campaign_id=${quote(lifecycleReplay.campaignId)}::uuid;
      raise exception 'E6_TERMINAL_FULFILLMENT_UPDATE_UNEXPECTEDLY_ALLOWED';
    exception when others then
      if sqlerrm<>'CAMPAIGN_FULFILLMENT_EVIDENCE_IMMUTABLE' then raise; end if;
    end;
    begin
      delete from public.campaign_closeout_completions where campaign_id=${quote(lifecycleReplay.campaignId)}::uuid;
      raise exception 'E6_TERMINAL_CLOSEOUT_DELETE_UNEXPECTEDLY_ALLOWED';
    exception when others then
      if sqlerrm<>'CAMPAIGN_CLOSEOUT_COMPLETION_IMMUTABLE' then raise; end if;
    end;
    if (select count(*) from public.audit_events where entity_id=${quote(lifecycleReplay.campaignId)}::uuid and event_type='campaign.production_package_created')<>1 or (select count(*) from public.audit_events where entity_id=${quote(lifecycleReplay.campaignId)}::uuid and event_type='campaign.printer_submitted')<>1 or (select count(*) from public.audit_events where entity_id=${quote(lifecycleReplay.campaignId)}::uuid and event_type='campaign.fulfillment_recorded')<>1 or (select count(*) from public.audit_events where entity_id=${quote(lifecycleReplay.campaignId)}::uuid and event_type='campaign.closeout_completed')<>1 then raise exception 'E6 replay audit count changed'; end if;
    if exists(select 1 from public.audit_events where entity_id=${quote(lifecycleReplay.campaignId)}::uuid and event_type='campaign.status_changed' and details->>'new_status'='sent_to_printer') then raise exception 'E6 protected transition created generic audit'; end if;
  end $verify$;`);
  console.log("PASS: E6 historical replays, canceled download denial, immutable snapshots, terminal evidence immutability, and audit invariants");

  const clientRpc = (name, args) => `select * from public.${name}(${args.join(",")});`;
  const createClientFixture = async (label, name, ownerMembershipId = null) => {
    const operationId = randomUUID();
    const result = await must(label, concurrentSql(clientRpc("create_client", [
      `${quote(organizationId)}::uuid`, `${quote(operationId)}::uuid`, quote(name),
      ownerMembershipId === null ? "null" : `${quote(ownerMembershipId)}::uuid`,
    ])));
    return { clientId: result.stdout.split("|")[0], operationId };
  };
  const clientIsolation = await must("G1B Client isolation level", "show transaction_isolation;");
  if (clientIsolation.stdout !== "read committed") throw new Error(`G1B Client concurrency requires READ COMMITTED isolation, found ${clientIsolation.stdout}`);

  const duplicateClientName = "G1B Concurrent Duplicate";
  await race("G1B normalized duplicate Client create", [
    clientRpc("create_client", [`${quote(organizationId)}::uuid`, `${quote(randomUUID())}::uuid`, quote(duplicateClientName), "null"]),
    clientRpc("create_client", [`${quote(organizationId)}::uuid`, `${quote(randomUUID())}::uuid`, quote(`  ${duplicateClientName.toUpperCase()}  `), "null"]),
  ], () => `do $verify$ begin
    if (select count(*) from public.clients where organization_id=${quote(organizationId)}::uuid and normalized_name=${quote(duplicateClientName.toLowerCase())})<>1 then raise exception 'G1B duplicate Client invariant failed: identity'; end if;
    if (select count(*) from public.client_events event join public.clients client on client.id=event.client_id where client.organization_id=${quote(organizationId)}::uuid and client.normalized_name=${quote(duplicateClientName.toLowerCase())} and event.event_type='created')<>1 then raise exception 'G1B duplicate Client invariant failed: event'; end if;
    if (select count(*) from public.client_operations operation join public.clients client on client.id=operation.client_id where client.organization_id=${quote(organizationId)}::uuid and client.normalized_name=${quote(duplicateClientName.toLowerCase())})<>1 then raise exception 'G1B duplicate Client invariant failed: operation'; end if;
  end $verify$;`, ["CLIENT_NAME_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G1B duplicate Client create: expected one success and one normalized-name conflict");
  });

  const replayClientOperation = randomUUID();
  await race("G1B exact Client create operation replay", [
    clientRpc("create_client", [`${quote(organizationId)}::uuid`, `${quote(replayClientOperation)}::uuid`, quote("G1B Exact Replay"), "null"]),
    clientRpc("create_client", [`${quote(organizationId)}::uuid`, `${quote(replayClientOperation)}::uuid`, quote("G1B Exact Replay"), "null"]),
  ], () => `do $verify$ begin
    if (select count(*) from public.client_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(replayClientOperation)}::uuid)<>1 then raise exception 'G1B replay invariant failed: operation'; end if;
    if (select count(*) from public.client_events event join public.client_operations operation on operation.client_event_id=event.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(replayClientOperation)}::uuid and event.event_type='created')<>1 then raise exception 'G1B replay invariant failed: event'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G1B exact Client replay: both sessions must succeed");
    const replayFlags = results.map((result) => result.stdout.split("|").at(-1)).sort();
    if (replayFlags.join(",") !== "f,t") throw new Error(`G1B exact Client replay: expected first result and replay, found ${replayFlags.join(",")}`);
  });

  const changedClientOperation = randomUUID();
  await race("G1B changed Client request reusing one operation", [
    clientRpc("create_client", [`${quote(organizationId)}::uuid`, `${quote(changedClientOperation)}::uuid`, quote("G1B Changed Request A"), "null"]),
    clientRpc("create_client", [`${quote(organizationId)}::uuid`, `${quote(changedClientOperation)}::uuid`, quote("G1B Changed Request B"), "null"]),
  ], () => `do $verify$ begin
    if (select count(*) from public.client_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(changedClientOperation)}::uuid)<>1 then raise exception 'G1B changed request invariant failed: operation'; end if;
    if (select count(*) from public.client_events event join public.client_operations operation on operation.client_event_id=event.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(changedClientOperation)}::uuid and event.event_type='created')<>1 then raise exception 'G1B changed request invariant failed: event'; end if;
  end $verify$;`, ["CLIENT_OPERATION_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G1B changed Client request: expected one success and one operation conflict");
  });

  const ownerArchiveClient = await createClientFixture("G1B owner/archive fixture", "G1B Owner Archive");
  await race("G1B account-owner assignment versus archive", [
    clientRpc("set_client_account_owner", [`${quote(organizationId)}::uuid`, `${quote(ownerArchiveClient.clientId)}::uuid`, `${quote(randomUUID())}::uuid`, `${quote(membershipId)}::uuid`]),
    clientRpc("archive_client", [`${quote(organizationId)}::uuid`, `${quote(ownerArchiveClient.clientId)}::uuid`, `${quote(randomUUID())}::uuid`]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.clients where organization_id=${quote(organizationId)}::uuid and id=${quote(ownerArchiveClient.clientId)}::uuid and status='archived' and (primary_account_owner_membership_id is null or primary_account_owner_membership_id=${quote(membershipId)}::uuid)) then raise exception 'G1B owner/archive invariant failed: state'; end if;
    if (select count(*) from public.client_events where organization_id=${quote(organizationId)}::uuid and client_id=${quote(ownerArchiveClient.clientId)}::uuid and event_type='archived')<>1 then raise exception 'G1B owner/archive invariant failed: archive event'; end if;
    if (select count(*) from public.client_events where organization_id=${quote(organizationId)}::uuid and client_id=${quote(ownerArchiveClient.clientId)}::uuid and event_type='account_owner_changed') not in (0,1) then raise exception 'G1B owner/archive invariant failed: owner event'; end if;
  end $verify$;`, ["CLIENT_NOT_FOUND"], (results) => {
    if (!results[1].ok || results.filter((result) => result.ok).length < 1) throw new Error("G1B owner/archive race: archive must succeed and assignment must serialize or cleanly reject");
  });

  const renameFixture = await must("G1B linked rename fixture", concurrentSql(
    `select public.create_advertiser_with_details(${quote(organizationId)}::uuid,${jsonb(advertiserPayload("G1B Linked Rename"))});`,
  ));
  const renameClientId = renameFixture.stdout;
  await race("G1B Client rename versus Advertiser rename", [
    clientRpc("update_client_identity", [`${quote(organizationId)}::uuid`, `${quote(renameClientId)}::uuid`, `${quote(randomUUID())}::uuid`, quote("G1B Client Rename")]),
    `select public.update_advertiser_with_details(${quote(organizationId)}::uuid,${quote(renameClientId)}::uuid,${jsonb(advertiserPayload("G1B Advertiser Rename"))});`,
  ], () => `do $verify$ begin
    if not exists(select 1 from public.clients client join public.advertisers advertiser on advertiser.organization_id=client.organization_id and advertiser.id=client.id where client.organization_id=${quote(organizationId)}::uuid and client.id=${quote(renameClientId)}::uuid and client.name=advertiser.name and client.normalized_name=advertiser.normalized_name and client.name in ('G1B Client Rename','G1B Advertiser Rename')) then raise exception 'G1B linked rename invariant failed: drift'; end if;
    if (select count(*) from public.client_events where organization_id=${quote(organizationId)}::uuid and client_id=${quote(renameClientId)}::uuid and event_type='identity_updated')<>1 then raise exception 'G1B linked rename invariant failed: Client event'; end if;
    if (select count(*) from public.audit_events where organization_id=${quote(organizationId)}::uuid and entity_id=${quote(renameClientId)}::uuid and event_type='advertiser.updated')<>1 then raise exception 'G1B linked rename invariant failed: Advertiser audit'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G1B linked identity rename: both serialized writers must succeed");
  });
  console.log("PASS: G1B Client concurrency completed 5 scenarios with exact state, event, operation, replay, and identity-drift invariants");

  const createContactFixture = async (label, clientId, name, purposes = "array[]::text[]") => {
    const operationId = randomUUID();
    const result = await must(label, concurrentSql(clientRpc("create_client_contact", [
      `${quote(organizationId)}::uuid`, `${quote(clientId)}::uuid`,
      `${quote(operationId)}::uuid`, quote(name), "null", "null", purposes,
    ])));
    return { contactId: result.stdout.split("|")[0], operationId };
  };
  const createLocationFixture = async (label, clientId, address) => {
    const operationId = randomUUID();
    const result = await must(label, concurrentSql(clientRpc("create_client_location", [
      `${quote(organizationId)}::uuid`, `${quote(clientId)}::uuid`,
      `${quote(operationId)}::uuid`, quote(address), "null", quote("Atlas"),
      quote("NY"), quote("10001"), "array[]::text[]",
    ])));
    return { locationId: result.stdout.split("|")[0], operationId };
  };

  const primaryContactClient = await createClientFixture("G1C primary Contact Client", "G1C Primary Contact");
  const primaryContactA = await createContactFixture("G1C primary Contact A", primaryContactClient.clientId, "G1C Contact A");
  const primaryContactB = await createContactFixture("G1C primary Contact B", primaryContactClient.clientId, "G1C Contact B");
  await race("G1C simultaneous primary Contact assignments", [
    clientRpc("set_client_primary_contact", [`${quote(organizationId)}::uuid`, `${quote(primaryContactClient.clientId)}::uuid`, `${quote(primaryContactA.contactId)}::uuid`, `${quote(randomUUID())}::uuid`]),
    clientRpc("set_client_primary_contact", [`${quote(organizationId)}::uuid`, `${quote(primaryContactClient.clientId)}::uuid`, `${quote(primaryContactB.contactId)}::uuid`, `${quote(randomUUID())}::uuid`]),
  ], () => `do $verify$ begin
    if (select count(*) from public.advertiser_contacts where organization_id=${quote(organizationId)}::uuid and client_id=${quote(primaryContactClient.clientId)}::uuid and status='active' and is_primary)<>1 then raise exception 'G1C primary Contact invariant failed: row'; end if;
    if (select count(*) from public.client_contact_purposes where organization_id=${quote(organizationId)}::uuid and client_id=${quote(primaryContactClient.clientId)}::uuid and purpose='primary')<>1 then raise exception 'G1C primary Contact invariant failed: purpose'; end if;
    if (select count(*) from public.client_contact_events where organization_id=${quote(organizationId)}::uuid and client_id=${quote(primaryContactClient.clientId)}::uuid and event_type='primary_changed')<>2 then raise exception 'G1C primary Contact invariant failed: events'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G1C primary Contact race: both explicit transitions must serialize successfully");
  });

  const primaryLocationClient = await createClientFixture("G1C primary Location Client", "G1C Primary Location");
  const primaryLocationA = await createLocationFixture("G1C primary Location A", primaryLocationClient.clientId, "1 G1C Race Way");
  const primaryLocationB = await createLocationFixture("G1C primary Location B", primaryLocationClient.clientId, "2 G1C Race Way");
  await race("G1C simultaneous primary Location assignments", [
    clientRpc("set_client_primary_location", [`${quote(organizationId)}::uuid`, `${quote(primaryLocationClient.clientId)}::uuid`, `${quote(primaryLocationA.locationId)}::uuid`, `${quote(randomUUID())}::uuid`]),
    clientRpc("set_client_primary_location", [`${quote(organizationId)}::uuid`, `${quote(primaryLocationClient.clientId)}::uuid`, `${quote(primaryLocationB.locationId)}::uuid`, `${quote(randomUUID())}::uuid`]),
  ], () => `do $verify$ begin
    if (select count(*) from public.advertiser_locations where organization_id=${quote(organizationId)}::uuid and client_id=${quote(primaryLocationClient.clientId)}::uuid and status='active' and is_primary)<>1 then raise exception 'G1C primary Location invariant failed: row'; end if;
    if (select count(*) from public.client_location_purposes where organization_id=${quote(organizationId)}::uuid and client_id=${quote(primaryLocationClient.clientId)}::uuid and purpose='primary')<>1 then raise exception 'G1C primary Location invariant failed: purpose'; end if;
    if (select count(*) from public.client_location_events where organization_id=${quote(organizationId)}::uuid and client_id=${quote(primaryLocationClient.clientId)}::uuid and event_type='primary_changed')<>2 then raise exception 'G1C primary Location invariant failed: events'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G1C primary Location race: both explicit transitions must serialize successfully");
  });

  const replayContactClient = await createClientFixture("G1C replay Contact Client", "G1C Replay Contact");
  const replayContactOperation = randomUUID();
  const replayContactCall = clientRpc("create_client_contact", [
    `${quote(organizationId)}::uuid`, `${quote(replayContactClient.clientId)}::uuid`,
    `${quote(replayContactOperation)}::uuid`, quote("G1C Exact Replay"), "null", "null",
    "array['service']::text[]",
  ]);
  await race("G1C exact Contact operation replay", [replayContactCall, replayContactCall], () => `do $verify$ begin
    if (select count(*) from public.client_contact_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(replayContactOperation)}::uuid)<>1 then raise exception 'G1C Contact replay invariant failed: operation'; end if;
    if (select count(*) from public.client_contact_events event join public.client_contact_operations operation on operation.contact_event_id=event.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(replayContactOperation)}::uuid and event.event_type='created')<>1 then raise exception 'G1C Contact replay invariant failed: event'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G1C Contact replay: both sessions must succeed");
    const replayFlags = results.map((result) => result.stdout.split("|").at(-1)).sort();
    if (replayFlags.join(",") !== "f,t") throw new Error(`G1C Contact replay flags invalid: ${replayFlags.join(",")}`);
  });

  const changedLocationClient = await createClientFixture("G1C changed Location Client", "G1C Changed Location");
  const changedLocationOperation = randomUUID();
  await race("G1C changed Location request reusing one operation", [
    clientRpc("create_client_location", [`${quote(organizationId)}::uuid`, `${quote(changedLocationClient.clientId)}::uuid`, `${quote(changedLocationOperation)}::uuid`, quote("10 G1C Way"), "null", quote("Atlas"), quote("NY"), quote("10001"), "array[]::text[]"]),
    clientRpc("create_client_location", [`${quote(organizationId)}::uuid`, `${quote(changedLocationClient.clientId)}::uuid`, `${quote(changedLocationOperation)}::uuid`, quote("11 G1C Way"), "null", quote("Atlas"), quote("NY"), quote("10001"), "array[]::text[]"]),
  ], () => `do $verify$ begin
    if (select count(*) from public.client_location_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(changedLocationOperation)}::uuid)<>1 then raise exception 'G1C changed Location invariant failed: operation'; end if;
    if (select count(*) from public.client_location_events event join public.client_location_operations operation on operation.location_event_id=event.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(changedLocationOperation)}::uuid and event.event_type='created')<>1 then raise exception 'G1C changed Location invariant failed: event'; end if;
  end $verify$;`, ["CLIENT_LOCATION_OPERATION_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G1C changed Location request: expected one success and one conflict");
  });

  const contactArchiveClient = await createClientFixture("G1C Contact/archive Client", "G1C Contact Archive");
  const contactArchiveContact = await createContactFixture("G1C Contact/archive Contact", contactArchiveClient.clientId, "G1C Archive Contact");
  await race("G1C Contact mutation versus Client archive", [
    clientRpc("update_client_contact", [`${quote(organizationId)}::uuid`, `${quote(contactArchiveClient.clientId)}::uuid`, `${quote(contactArchiveContact.contactId)}::uuid`, `${quote(randomUUID())}::uuid`, quote("G1C Archive Contact Updated"), "null", "null"]),
    clientRpc("archive_client", [`${quote(organizationId)}::uuid`, `${quote(contactArchiveClient.clientId)}::uuid`, `${quote(randomUUID())}::uuid`]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.clients where organization_id=${quote(organizationId)}::uuid and id=${quote(contactArchiveClient.clientId)}::uuid and status='archived') then raise exception 'G1C Contact/archive invariant failed: Client'; end if;
    if (select count(*) from public.client_contact_events where organization_id=${quote(organizationId)}::uuid and client_id=${quote(contactArchiveClient.clientId)}::uuid and event_type='updated') not in (0,1) then raise exception 'G1C Contact/archive invariant failed: event'; end if;
  end $verify$;`, ["CLIENT_CONTACT_CLIENT_NOT_ACTIVE"], (results) => {
    if (!results[1].ok || results.filter((result) => result.ok).length < 1) throw new Error("G1C Contact/archive: archive must succeed and mutation must serialize or reject");
  });

  const locationArchiveClient = await createClientFixture("G1C Location/archive Client", "G1C Location Archive");
  const locationArchiveLocation = await createLocationFixture("G1C Location/archive Location", locationArchiveClient.clientId, "20 G1C Way");
  await race("G1C Location mutation versus Client archive", [
    clientRpc("update_client_location", [`${quote(organizationId)}::uuid`, `${quote(locationArchiveClient.clientId)}::uuid`, `${quote(locationArchiveLocation.locationId)}::uuid`, `${quote(randomUUID())}::uuid`, quote("21 G1C Way"), "null", quote("Atlas"), quote("NY"), quote("10001")]),
    clientRpc("archive_client", [`${quote(organizationId)}::uuid`, `${quote(locationArchiveClient.clientId)}::uuid`, `${quote(randomUUID())}::uuid`]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.clients where organization_id=${quote(organizationId)}::uuid and id=${quote(locationArchiveClient.clientId)}::uuid and status='archived') then raise exception 'G1C Location/archive invariant failed: Client'; end if;
    if (select count(*) from public.client_location_events where organization_id=${quote(organizationId)}::uuid and client_id=${quote(locationArchiveClient.clientId)}::uuid and event_type='updated') not in (0,1) then raise exception 'G1C Location/archive invariant failed: event'; end if;
  end $verify$;`, ["CLIENT_LOCATION_CLIENT_NOT_ACTIVE"], (results) => {
    if (!results[1].ok || results.filter((result) => result.ok).length < 1) throw new Error("G1C Location/archive: archive must succeed and mutation must serialize or reject");
  });
  console.log("PASS: G1C Client resource concurrency completed 6 scenarios with primary, replay, conflict, and Client archive invariants");

  const createServiceDefinitionFixture = async (label, code, name = label) => {
    const operationId = randomUUID();
    const result = await must(label, concurrentSql(clientRpc("create_service_definition", [
      `${quote(organizationId)}::uuid`, `${quote(operationId)}::uuid`,
      quote(code), quote(name), "null",
    ])));
    return { serviceDefinitionId: result.stdout.split("|")[0], operationId };
  };

  const duplicateServiceCode = `g1d_duplicate_${randomBytes(6).toString("hex")}`;
  await race("G1D simultaneous duplicate Service Definition code", [
    clientRpc("create_service_definition", [`${quote(organizationId)}::uuid`, `${quote(randomUUID())}::uuid`, quote(duplicateServiceCode), quote("G1D Duplicate A"), "null"]),
    clientRpc("create_service_definition", [`${quote(organizationId)}::uuid`, `${quote(randomUUID())}::uuid`, quote(duplicateServiceCode), quote("G1D Duplicate B"), "null"]),
  ], () => `do $verify$ begin
    if (select count(*) from public.service_definitions where organization_id=${quote(organizationId)}::uuid and code=${quote(duplicateServiceCode)})<>1 then raise exception 'G1D duplicate code invariant failed: definition'; end if;
    if (select count(*) from public.service_definition_events event join public.service_definitions definition on definition.id=event.service_definition_id where definition.organization_id=${quote(organizationId)}::uuid and definition.code=${quote(duplicateServiceCode)} and event.event_type='created')<>1 then raise exception 'G1D duplicate code invariant failed: event'; end if;
    if (select count(*) from public.service_definition_operations operation join public.service_definitions definition on definition.id=operation.service_definition_id where definition.organization_id=${quote(organizationId)}::uuid and definition.code=${quote(duplicateServiceCode)})<>1 then raise exception 'G1D duplicate code invariant failed: operation'; end if;
  end $verify$;`, ["SERVICE_DEFINITION_CODE_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G1D duplicate code: expected one success and one stable conflict");
  });

  const replayServiceOperation = randomUUID();
  const replayServiceCode = `g1d_replay_${randomBytes(6).toString("hex")}`;
  const replayServiceCall = clientRpc("create_service_definition", [
    `${quote(organizationId)}::uuid`, `${quote(replayServiceOperation)}::uuid`,
    quote(replayServiceCode), quote("G1D Exact Replay"), quote("Replay details"),
  ]);
  await race("G1D exact Service Definition operation replay", [
    replayServiceCall, replayServiceCall,
  ], () => `do $verify$ begin
    if (select count(*) from public.service_definition_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(replayServiceOperation)}::uuid)<>1 then raise exception 'G1D replay invariant failed: operation'; end if;
    if (select count(*) from public.service_definition_events event join public.service_definition_operations operation on operation.service_definition_event_id=event.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(replayServiceOperation)}::uuid and event.event_type='created')<>1 then raise exception 'G1D replay invariant failed: event'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G1D exact replay: both sessions must succeed");
    const replayFlags = results.map((result) => result.stdout.split("|").at(-1)).sort();
    if (replayFlags.join(",") !== "f,t") throw new Error(`G1D exact replay flags invalid: ${replayFlags.join(",")}`);
  });

  const changedServiceOperation = randomUUID();
  const changedServiceCode = `g1d_changed_${randomBytes(6).toString("hex")}`;
  await race("G1D changed Service Definition request reusing one operation", [
    clientRpc("create_service_definition", [`${quote(organizationId)}::uuid`, `${quote(changedServiceOperation)}::uuid`, quote(changedServiceCode), quote("G1D Changed A"), "null"]),
    clientRpc("create_service_definition", [`${quote(organizationId)}::uuid`, `${quote(changedServiceOperation)}::uuid`, quote(changedServiceCode), quote("G1D Changed B"), "null"]),
  ], () => `do $verify$ begin
    if (select count(*) from public.service_definition_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(changedServiceOperation)}::uuid)<>1 then raise exception 'G1D changed request invariant failed: operation'; end if;
    if (select count(*) from public.service_definition_events event join public.service_definition_operations operation on operation.service_definition_event_id=event.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(changedServiceOperation)}::uuid and event.event_type='created')<>1 then raise exception 'G1D changed request invariant failed: event'; end if;
  end $verify$;`, ["SERVICE_DEFINITION_OPERATION_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G1D changed request: expected one success and one operation conflict");
  });

  const updateRetireService = await createServiceDefinitionFixture(
    "G1D update/retire fixture",
    `g1d_update_retire_${randomBytes(6).toString("hex")}`,
  );
  await race("G1D Service Definition update versus retire", [
    clientRpc("update_service_definition", [`${quote(organizationId)}::uuid`, `${quote(updateRetireService.serviceDefinitionId)}::uuid`, `${quote(randomUUID())}::uuid`, quote("G1D Updated Concurrently"), quote("Concurrent details")]),
    clientRpc("retire_service_definition", [`${quote(organizationId)}::uuid`, `${quote(updateRetireService.serviceDefinitionId)}::uuid`, `${quote(randomUUID())}::uuid`]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.service_definitions where organization_id=${quote(organizationId)}::uuid and id=${quote(updateRetireService.serviceDefinitionId)}::uuid and status='retired') then raise exception 'G1D update/retire invariant failed: terminal state'; end if;
    if (select count(*) from public.service_definition_events where organization_id=${quote(organizationId)}::uuid and service_definition_id=${quote(updateRetireService.serviceDefinitionId)}::uuid and event_type='retired')<>1 then raise exception 'G1D update/retire invariant failed: retire event'; end if;
    if (select count(*) from public.service_definition_events where organization_id=${quote(organizationId)}::uuid and service_definition_id=${quote(updateRetireService.serviceDefinitionId)}::uuid and event_type='details_updated') not in (0,1) then raise exception 'G1D update/retire invariant failed: update event'; end if;
  end $verify$;`, ["SERVICE_DEFINITION_INVALID_STATE"], (results) => {
    if (!results[1].ok || results.filter((result) => result.ok).length < 1) throw new Error("G1D update/retire: retire must succeed and update must serialize or cleanly reject");
  });

  const activateRetireService = await createServiceDefinitionFixture(
    "G1D activate/retire fixture",
    `g1d_activate_retire_${randomBytes(6).toString("hex")}`,
  );
  await race("G1D Service Definition activate versus retire", [
    clientRpc("activate_service_definition", [`${quote(organizationId)}::uuid`, `${quote(activateRetireService.serviceDefinitionId)}::uuid`, `${quote(randomUUID())}::uuid`]),
    clientRpc("retire_service_definition", [`${quote(organizationId)}::uuid`, `${quote(activateRetireService.serviceDefinitionId)}::uuid`, `${quote(randomUUID())}::uuid`]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.service_definitions where organization_id=${quote(organizationId)}::uuid and id=${quote(activateRetireService.serviceDefinitionId)}::uuid and status='retired') then raise exception 'G1D activate/retire invariant failed: terminal state'; end if;
    if (select count(*) from public.service_definition_events where organization_id=${quote(organizationId)}::uuid and service_definition_id=${quote(activateRetireService.serviceDefinitionId)}::uuid and event_type='retired')<>1 then raise exception 'G1D activate/retire invariant failed: retire event'; end if;
    if (select count(*) from public.service_definition_events where organization_id=${quote(organizationId)}::uuid and service_definition_id=${quote(activateRetireService.serviceDefinitionId)}::uuid and event_type='activated') not in (0,1) then raise exception 'G1D activate/retire invariant failed: activation event'; end if;
  end $verify$;`, ["SERVICE_DEFINITION_INVALID_STATE"], (results) => {
    if (!results[1].ok || results.filter((result) => result.ok).length < 1) throw new Error("G1D activate/retire: retire must succeed and activation must serialize or cleanly reject");
  });
  console.log("PASS: G1D Service Definition concurrency completed 5 scenarios with code uniqueness, replay, conflict, update/retire, and activate/retire invariants");

  const createActiveServiceDefinitionFixture = async (label) => {
    const definition = await createServiceDefinitionFixture(
      `${label} definition`,
      `g2_${randomBytes(8).toString("hex")}`,
      label,
    );
    await must(`${label} definition activation`, concurrentSql(clientRpc(
      "activate_service_definition",
      [
        `${quote(organizationId)}::uuid`,
        `${quote(definition.serviceDefinitionId)}::uuid`,
        `${quote(randomUUID())}::uuid`,
      ],
    )));
    return definition;
  };

  const createClientServiceFixture = async (label, targetStatus = "draft") => {
    const client = await createClientFixture(`${label} Client`, label);
    const definition = await createActiveServiceDefinitionFixture(`${label} Service`);
    const createOperationId = randomUUID();
    const result = await must(`${label} engagement`, concurrentSql(clientRpc(
      "create_client_service",
      [
        `${quote(organizationId)}::uuid`,
        `${quote(createOperationId)}::uuid`,
        `${quote(client.clientId)}::uuid`,
        `${quote(definition.serviceDefinitionId)}::uuid`,
      ],
    )));
    const clientServiceId = result.stdout.split("|")[0];
    if (targetStatus !== "draft") {
      await must(`${label} owner`, concurrentSql(clientRpc(
        "set_client_service_owner",
        [
          `${quote(organizationId)}::uuid`,
          `${quote(clientServiceId)}::uuid`,
          `${quote(randomUUID())}::uuid`,
          `${quote(membershipId)}::uuid`,
        ],
      )));
    }
    if (targetStatus === "active" || targetStatus === "paused") {
      await must(`${label} activation`, concurrentSql(clientRpc(
        "activate_client_service",
        [
          `${quote(organizationId)}::uuid`,
          `${quote(clientServiceId)}::uuid`,
          `${quote(randomUUID())}::uuid`,
        ],
      )));
    }
    if (targetStatus === "paused") {
      await must(`${label} pause`, concurrentSql(clientRpc(
        "pause_client_service",
        [
          `${quote(organizationId)}::uuid`,
          `${quote(clientServiceId)}::uuid`,
          `${quote(randomUUID())}::uuid`,
        ],
      )));
    }
    return {
      clientId: client.clientId,
      serviceDefinitionId: definition.serviceDefinitionId,
      clientServiceId,
      createOperationId,
    };
  };

  const duplicateEngagementClient = await createClientFixture(
    "G2 duplicate engagement Client", "G2 Duplicate Engagement",
  );
  const duplicateEngagementDefinition = await createActiveServiceDefinitionFixture(
    "G2 Duplicate Engagement",
  );
  await race("G2 simultaneous duplicate current Client Service create", [
    clientRpc("create_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(randomUUID())}::uuid`,
      `${quote(duplicateEngagementClient.clientId)}::uuid`,
      `${quote(duplicateEngagementDefinition.serviceDefinitionId)}::uuid`,
    ]),
    clientRpc("create_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(randomUUID())}::uuid`,
      `${quote(duplicateEngagementClient.clientId)}::uuid`,
      `${quote(duplicateEngagementDefinition.serviceDefinitionId)}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if (select count(*) from public.client_services where organization_id=${quote(organizationId)}::uuid and client_id=${quote(duplicateEngagementClient.clientId)}::uuid and service_definition_id=${quote(duplicateEngagementDefinition.serviceDefinitionId)}::uuid and status<>'ended')<>1 then raise exception 'G2 duplicate current invariant failed: service'; end if;
    if (select count(*) from public.client_service_events event join public.client_services service on service.id=event.client_service_id where service.organization_id=${quote(organizationId)}::uuid and service.client_id=${quote(duplicateEngagementClient.clientId)}::uuid and service.service_definition_id=${quote(duplicateEngagementDefinition.serviceDefinitionId)}::uuid and event.event_type='created')<>1 then raise exception 'G2 duplicate current invariant failed: event'; end if;
  end $verify$;`, ["CLIENT_SERVICE_ALREADY_CURRENT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G2 duplicate current: expected one success and one stable conflict");
  });

  const replayEngagementClient = await createClientFixture(
    "G2 replay engagement Client", "G2 Replay Engagement",
  );
  const replayEngagementDefinition = await createActiveServiceDefinitionFixture(
    "G2 Replay Engagement",
  );
  const replayEngagementOperation = randomUUID();
  const replayEngagementCall = clientRpc("create_client_service", [
    `${quote(organizationId)}::uuid`,
    `${quote(replayEngagementOperation)}::uuid`,
    `${quote(replayEngagementClient.clientId)}::uuid`,
    `${quote(replayEngagementDefinition.serviceDefinitionId)}::uuid`,
  ]);
  await race("G2 exact Client Service create replay", [
    replayEngagementCall, replayEngagementCall,
  ], () => `do $verify$ begin
    if (select count(*) from public.client_service_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(replayEngagementOperation)}::uuid)<>1 then raise exception 'G2 replay invariant failed: operation'; end if;
    if (select count(*) from public.client_service_events event join public.client_service_operations operation on operation.client_service_event_id=event.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(replayEngagementOperation)}::uuid and event.event_type='created')<>1 then raise exception 'G2 replay invariant failed: event'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G2 exact replay: both sessions must succeed");
    const replayFlags = results.map((result) => result.stdout.split("|").at(-1)).sort();
    if (replayFlags.join(",") !== "f,t") throw new Error(`G2 exact replay flags invalid: ${replayFlags.join(",")}`);
  });

  const changedEngagementClient = await createClientFixture(
    "G2 changed request Client", "G2 Changed Request",
  );
  const changedDefinitionA = await createActiveServiceDefinitionFixture("G2 Changed A");
  const changedDefinitionB = await createActiveServiceDefinitionFixture("G2 Changed B");
  const changedEngagementOperation = randomUUID();
  await race("G2 changed Client Service request reusing one operation", [
    clientRpc("create_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(changedEngagementOperation)}::uuid`,
      `${quote(changedEngagementClient.clientId)}::uuid`,
      `${quote(changedDefinitionA.serviceDefinitionId)}::uuid`,
    ]),
    clientRpc("create_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(changedEngagementOperation)}::uuid`,
      `${quote(changedEngagementClient.clientId)}::uuid`,
      `${quote(changedDefinitionB.serviceDefinitionId)}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if (select count(*) from public.client_service_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(changedEngagementOperation)}::uuid)<>1 then raise exception 'G2 changed request invariant failed: operation'; end if;
    if (select count(*) from public.client_service_events event join public.client_service_operations operation on operation.client_service_event_id=event.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(changedEngagementOperation)}::uuid and event.event_type='created')<>1 then raise exception 'G2 changed request invariant failed: event'; end if;
  end $verify$;`, ["CLIENT_SERVICE_OPERATION_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G2 changed request: expected one success and one operation conflict");
  });

  const ownerActivation = await createClientServiceFixture("G2 Owner Activation");
  await race("G2 owner assignment versus activation", [
    clientRpc("set_client_service_owner", [
      `${quote(organizationId)}::uuid`, `${quote(ownerActivation.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`, `${quote(membershipId)}::uuid`,
    ]),
    clientRpc("activate_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(ownerActivation.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.client_services where id=${quote(ownerActivation.clientServiceId)}::uuid and primary_owner_membership_id=${quote(membershipId)}::uuid and status in ('draft','active')) then raise exception 'G2 owner/activation invariant failed: state'; end if;
    if (select count(*) from public.client_service_events where client_service_id=${quote(ownerActivation.clientServiceId)}::uuid and event_type='owner_changed')<>1 then raise exception 'G2 owner/activation invariant failed: owner event'; end if;
    if (select count(*) from public.client_service_events where client_service_id=${quote(ownerActivation.clientServiceId)}::uuid and event_type='activated') not in (0,1) then raise exception 'G2 owner/activation invariant failed: activation event'; end if;
  end $verify$;`, ["CLIENT_SERVICE_OWNER_REQUIRED"], (results) => {
    if (!results[0].ok || results.filter((result) => result.ok).length < 1) throw new Error("G2 owner/activation: owner assignment must succeed and activation must serialize or reject");
  });

  const activateEnd = await createClientServiceFixture("G2 Activate End");
  await must("G2 Activate End owner", concurrentSql(clientRpc(
    "set_client_service_owner",
    [
      `${quote(organizationId)}::uuid`, `${quote(activateEnd.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`, `${quote(membershipId)}::uuid`,
    ],
  )));
  await race("G2 activate versus end", [
    clientRpc("activate_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(activateEnd.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    clientRpc("end_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(activateEnd.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.client_services where id=${quote(activateEnd.clientServiceId)}::uuid and status='ended' and ended_on is not null and (started_on is null or ended_on>=started_on)) then raise exception 'G2 activate/end invariant failed: terminal state'; end if;
    if (select count(*) from public.client_service_events where client_service_id=${quote(activateEnd.clientServiceId)}::uuid and event_type='ended')<>1 then raise exception 'G2 activate/end invariant failed: end event'; end if;
  end $verify$;`, ["CLIENT_SERVICE_INVALID_STATE"], (results) => {
    if (!results[1].ok || results.filter((result) => result.ok).length < 1) throw new Error("G2 activate/end: end must succeed and activation must serialize or reject");
  });

  const pauseEnd = await createClientServiceFixture("G2 Pause End", "active");
  await race("G2 pause versus end", [
    clientRpc("pause_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(pauseEnd.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    clientRpc("end_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(pauseEnd.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.client_services where id=${quote(pauseEnd.clientServiceId)}::uuid and status='ended') then raise exception 'G2 pause/end invariant failed: terminal state'; end if;
    if (select count(*) from public.client_service_events where client_service_id=${quote(pauseEnd.clientServiceId)}::uuid and event_type='ended')<>1 then raise exception 'G2 pause/end invariant failed: end event'; end if;
  end $verify$;`, ["CLIENT_SERVICE_INVALID_STATE"], (results) => {
    if (!results[1].ok || results.filter((result) => result.ok).length < 1) throw new Error("G2 pause/end: end must succeed and pause must serialize or reject");
  });

  const archiveCreateClient = await createClientFixture(
    "G2 archive create Client", "G2 Archive Create",
  );
  const archiveCreateDefinition = await createActiveServiceDefinitionFixture("G2 Archive Create");
  await race("G2 Client archive versus Client Service create", [
    clientRpc("archive_client", [
      `${quote(organizationId)}::uuid`, `${quote(archiveCreateClient.clientId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    clientRpc("create_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(randomUUID())}::uuid`,
      `${quote(archiveCreateClient.clientId)}::uuid`,
      `${quote(archiveCreateDefinition.serviceDefinitionId)}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if exists(select 1 from public.clients client join public.client_services service on service.organization_id=client.organization_id and service.client_id=client.id where client.id=${quote(archiveCreateClient.clientId)}::uuid and client.status='archived' and service.status<>'ended') then raise exception 'G2 archive/create invariant failed: archived Client has current service'; end if;
  end $verify$;`, ["CLIENT_ACTIVE_SERVICE_BLOCK", "CLIENT_SERVICE_CLIENT_INACTIVE"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G2 archive/create: exactly one serialized winner expected");
  });

  const archiveActivation = await createClientServiceFixture("G2 Archive Activation");
  await must("G2 Archive Activation owner", concurrentSql(clientRpc(
    "set_client_service_owner",
    [
      `${quote(organizationId)}::uuid`, `${quote(archiveActivation.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`, `${quote(membershipId)}::uuid`,
    ],
  )));
  await race("G2 Client archive versus Client Service activation", [
    clientRpc("archive_client", [
      `${quote(organizationId)}::uuid`, `${quote(archiveActivation.clientId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    clientRpc("activate_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(archiveActivation.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.clients client join public.client_services service on service.organization_id=client.organization_id and service.client_id=client.id where client.id=${quote(archiveActivation.clientId)}::uuid and client.status='active' and service.id=${quote(archiveActivation.clientServiceId)}::uuid and service.status='active') then raise exception 'G2 archive/activation invariant failed: state'; end if;
  end $verify$;`, ["CLIENT_ACTIVE_SERVICE_BLOCK"], (results) => {
    if (results[0].ok || !results[1].ok) throw new Error("G2 archive/activation: current draft must block archive while activation succeeds");
  });

  const retireActivation = await createClientServiceFixture("G2 Retire Activation");
  await must("G2 Retire Activation owner", concurrentSql(clientRpc(
    "set_client_service_owner",
    [
      `${quote(organizationId)}::uuid`, `${quote(retireActivation.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`, `${quote(membershipId)}::uuid`,
    ],
  )));
  await race("G2 Service Definition retire versus Client Service activate", [
    clientRpc("retire_service_definition", [
      `${quote(organizationId)}::uuid`, `${quote(retireActivation.serviceDefinitionId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    clientRpc("activate_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(retireActivation.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.service_definitions where id=${quote(retireActivation.serviceDefinitionId)}::uuid and status='retired') then raise exception 'G2 retire/activate invariant failed: definition'; end if;
    if not exists(select 1 from public.client_services where id=${quote(retireActivation.clientServiceId)}::uuid and status in ('draft','active')) then raise exception 'G2 retire/activate invariant failed: engagement'; end if;
  end $verify$;`, ["CLIENT_SERVICE_DEFINITION_INACTIVE"], (results) => {
    if (!results[0].ok || results.filter((result) => result.ok).length < 1) throw new Error("G2 retire/activate: retirement must succeed and activation must serialize or reject");
  });

  const retireResume = await createClientServiceFixture("G2 Retire Resume", "paused");
  await race("G2 Service Definition retire versus Client Service resume", [
    clientRpc("retire_service_definition", [
      `${quote(organizationId)}::uuid`, `${quote(retireResume.serviceDefinitionId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    clientRpc("resume_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(retireResume.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.service_definitions where id=${quote(retireResume.serviceDefinitionId)}::uuid and status='retired') then raise exception 'G2 retire/resume invariant failed: definition'; end if;
    if not exists(select 1 from public.client_services where id=${quote(retireResume.clientServiceId)}::uuid and status in ('paused','active')) then raise exception 'G2 retire/resume invariant failed: engagement'; end if;
  end $verify$;`, ["CLIENT_SERVICE_DEFINITION_INACTIVE"], (results) => {
    if (!results[0].ok || results.filter((result) => result.ok).length < 1) throw new Error("G2 retire/resume: retirement must succeed and resume must serialize or reject");
  });
  console.log("PASS: G2 Client Service concurrency completed 10 scenarios with current uniqueness, replay, conflict, lifecycle, Client archive, and definition retirement invariants");

  const obligationRpc = (name, args) =>
    `select * from public.${name}(${args.join(",")});`;
  const createObligationFixture = async (label, targetStatus = "draft") => {
    const service = await createClientServiceFixture(`${label} Service`, "active");
    const operationId = randomUUID();
    const code = `g3a_${randomBytes(8).toString("hex")}`;
    const result = await must(`${label} obligation`, concurrentSql(obligationRpc(
      "create_service_obligation",
      [
        `${quote(organizationId)}::uuid`, `${quote(operationId)}::uuid`,
        `${quote(service.clientServiceId)}::uuid`, quote(code), quote(label),
        "null", quote("monthly"), quote("2028-01-31") + "::date",
      ],
    )));
    const serviceObligationId = result.stdout.split("|")[0];
    if (targetStatus === "active") {
      await must(`${label} activation`, concurrentSql(obligationRpc(
        "activate_service_obligation",
        [
          `${quote(organizationId)}::uuid`,
          `${quote(serviceObligationId)}::uuid`, `${quote(randomUUID())}::uuid`,
        ],
      )));
    }
    return { ...service, serviceObligationId, code, operationId };
  };
  const obligationIsolation = await must(
    "G3A Service Obligation isolation level", "show transaction_isolation;",
  );
  if (obligationIsolation.stdout !== "read committed") {
    throw new Error(`G3A concurrency requires READ COMMITTED isolation, found ${obligationIsolation.stdout}`);
  }

  const duplicateObligation = await createClientServiceFixture(
    "G3A Duplicate Code Service", "active",
  );
  const duplicateCode = `g3a_${randomBytes(8).toString("hex")}`;
  const duplicateCall = (operationId) => obligationRpc(
    "create_service_obligation",
    [
      `${quote(organizationId)}::uuid`, `${quote(operationId)}::uuid`,
      `${quote(duplicateObligation.clientServiceId)}::uuid`, quote(duplicateCode),
      quote("G3A Duplicate Code"), "null", quote("weekly"),
      quote("2028-01-01") + "::date",
    ],
  );
  await race("G3A simultaneous duplicate Client-Service/code create", [
    duplicateCall(randomUUID()), duplicateCall(randomUUID()),
  ], () => `do $verify$ begin
    if (select count(*) from public.service_obligations where organization_id=${quote(organizationId)}::uuid and client_service_id=${quote(duplicateObligation.clientServiceId)}::uuid and code=${quote(duplicateCode)})<>1 then raise exception 'G3A duplicate code invariant failed: obligation'; end if;
    if (select count(*) from public.service_obligation_events event join public.service_obligations obligation on obligation.id=event.service_obligation_id where obligation.client_service_id=${quote(duplicateObligation.clientServiceId)}::uuid and obligation.code=${quote(duplicateCode)} and event.event_type='created')<>1 then raise exception 'G3A duplicate code invariant failed: event'; end if;
  end $verify$;`, ["SERVICE_OBLIGATION_CODE_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G3A duplicate code: expected one success");
  });

  const replayObligation = await createClientServiceFixture(
    "G3A Replay Service", "active",
  );
  const replayObligationOperation = randomUUID();
  const replayObligationCode = `g3a_${randomBytes(8).toString("hex")}`;
  const replayObligationCall = obligationRpc("create_service_obligation", [
    `${quote(organizationId)}::uuid`, `${quote(replayObligationOperation)}::uuid`,
    `${quote(replayObligation.clientServiceId)}::uuid`, quote(replayObligationCode),
    quote("G3A Exact Replay"), "null", quote("monthly"),
    quote("2028-01-31") + "::date",
  ]);
  await race("G3A exact operation replay", [
    replayObligationCall, replayObligationCall,
  ], () => `do $verify$ begin
    if (select count(*) from public.service_obligation_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(replayObligationOperation)}::uuid)<>1 then raise exception 'G3A replay invariant failed: operation'; end if;
    if (select count(*) from public.service_obligation_events event join public.service_obligation_operations operation on operation.service_obligation_event_id=event.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(replayObligationOperation)}::uuid and event.event_type='created')<>1 then raise exception 'G3A replay invariant failed: event'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok) || results.map((result) => result.stdout.split("|").at(-1)).sort().join(",") !== "f,t") throw new Error("G3A replay must return one first result and one replay");
  });

  const changedObligation = await createClientServiceFixture(
    "G3A Changed Request Service", "active",
  );
  const changedObligationOperation = randomUUID();
  const changedCodeA = `g3a_${randomBytes(8).toString("hex")}`;
  const changedCodeB = `g3a_${randomBytes(8).toString("hex")}`;
  const changedCall = (code, title) => obligationRpc("create_service_obligation", [
    `${quote(organizationId)}::uuid`, `${quote(changedObligationOperation)}::uuid`,
    `${quote(changedObligation.clientServiceId)}::uuid`, quote(code), quote(title),
    "null", quote("one_time"), quote("2028-01-01") + "::date",
  ]);
  await race("G3A changed request operation conflict", [
    changedCall(changedCodeA, "G3A Changed A"),
    changedCall(changedCodeB, "G3A Changed B"),
  ], () => `do $verify$ begin
    if (select count(*) from public.service_obligation_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(changedObligationOperation)}::uuid)<>1 then raise exception 'G3A changed request invariant failed: operation'; end if;
    if (select count(*) from public.service_obligations where client_service_id=${quote(changedObligation.clientServiceId)}::uuid and code in (${quote(changedCodeA)},${quote(changedCodeB)}))<>1 then raise exception 'G3A changed request invariant failed: obligation'; end if;
  end $verify$;`, ["SERVICE_OBLIGATION_OPERATION_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G3A changed request: expected one success");
  });

  const updateActivate = await createObligationFixture("G3A Update Activate");
  await race("G3A details update versus activate", [
    obligationRpc("update_service_obligation", [
      `${quote(organizationId)}::uuid`, `${quote(updateActivate.serviceObligationId)}::uuid`,
      `${quote(randomUUID())}::uuid`, quote("G3A Updated Details"), "null",
      quote("monthly"), quote("2028-01-31") + "::date",
    ]),
    obligationRpc("activate_service_obligation", [
      `${quote(organizationId)}::uuid`, `${quote(updateActivate.serviceObligationId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.service_obligations where id=${quote(updateActivate.serviceObligationId)}::uuid and status='active' and title='G3A Updated Details') then raise exception 'G3A update/activate invariant failed: state'; end if;
    if (select count(*) from public.service_obligation_events where service_obligation_id=${quote(updateActivate.serviceObligationId)}::uuid and event_type in ('details_updated','activated'))<>2 then raise exception 'G3A update/activate invariant failed: events'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G3A details update and activation must both serialize successfully");
  });

  const scheduleActivate = await createObligationFixture("G3A Schedule Activate");
  await race("G3A schedule update versus activate", [
    obligationRpc("update_service_obligation", [
      `${quote(organizationId)}::uuid`, `${quote(scheduleActivate.serviceObligationId)}::uuid`,
      `${quote(randomUUID())}::uuid`, quote("G3A Schedule Changed"), "null",
      quote("weekly"), quote("2028-02-01") + "::date",
    ]),
    obligationRpc("activate_service_obligation", [
      `${quote(organizationId)}::uuid`, `${quote(scheduleActivate.serviceObligationId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.service_obligations where id=${quote(scheduleActivate.serviceObligationId)}::uuid and status='active' and ((schedule_type='monthly' and anchor_on='2028-01-31') or (schedule_type='weekly' and anchor_on='2028-02-01'))) then raise exception 'G3A schedule/activate invariant failed: state'; end if;
    if (select count(*) from public.service_obligation_events where service_obligation_id=${quote(scheduleActivate.serviceObligationId)}::uuid and event_type='activated')<>1 then raise exception 'G3A schedule/activate invariant failed: activation'; end if;
  end $verify$;`, ["SERVICE_OBLIGATION_SCHEDULE_IMMUTABLE"], (results) => {
    if (!results[1].ok || results.filter((result) => result.ok).length < 1) throw new Error("G3A activation must succeed and schedule update must serialize or reject");
  });

  const activateRetireObligation = await createObligationFixture(
    "G3A Activate Retire",
  );
  await race("G3A activate versus retire", [
    obligationRpc("activate_service_obligation", [
      `${quote(organizationId)}::uuid`,
      `${quote(activateRetireObligation.serviceObligationId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    obligationRpc("retire_service_obligation", [
      `${quote(organizationId)}::uuid`,
      `${quote(activateRetireObligation.serviceObligationId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.service_obligations where id=${quote(activateRetireObligation.serviceObligationId)}::uuid and status='retired') then raise exception 'G3A activate/retire invariant failed: state'; end if;
    if (select count(*) from public.service_obligation_events where service_obligation_id=${quote(activateRetireObligation.serviceObligationId)}::uuid and event_type='retired')<>1 then raise exception 'G3A activate/retire invariant failed: retirement'; end if;
  end $verify$;`, ["SERVICE_OBLIGATION_INVALID_STATE"], (results) => {
    if (!results[1].ok || results.filter((result) => result.ok).length < 1) throw new Error("G3A retirement must win terminal state");
  });

  const pauseActivateObligation = await createObligationFixture(
    "G3A Pause Activate",
  );
  await race("G3A parent pause versus obligation activate", [
    clientRpc("pause_client_service", [
      `${quote(organizationId)}::uuid`,
      `${quote(pauseActivateObligation.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    obligationRpc("activate_service_obligation", [
      `${quote(organizationId)}::uuid`,
      `${quote(pauseActivateObligation.serviceObligationId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.client_services where id=${quote(pauseActivateObligation.clientServiceId)}::uuid and status='paused') then raise exception 'G3A pause/activate invariant failed: parent'; end if;
    if not exists(select 1 from public.service_obligations where id=${quote(pauseActivateObligation.serviceObligationId)}::uuid and status in ('draft','active')) then raise exception 'G3A pause/activate invariant failed: obligation'; end if;
  end $verify$;`, ["SERVICE_OBLIGATION_INVALID_STATE"], (results) => {
    if (!results[0].ok || results.filter((result) => result.ok).length < 1) throw new Error("G3A pause must succeed and activation must serialize or reject");
  });

  const endCreateService = await createClientServiceFixture(
    "G3A End Create Service", "active",
  );
  const endCreateCode = `g3a_${randomBytes(8).toString("hex")}`;
  await race("G3A parent end versus obligation create", [
    clientRpc("end_client_service", [
      `${quote(organizationId)}::uuid`, `${quote(endCreateService.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    obligationRpc("create_service_obligation", [
      `${quote(organizationId)}::uuid`, `${quote(randomUUID())}::uuid`,
      `${quote(endCreateService.clientServiceId)}::uuid`, quote(endCreateCode),
      quote("G3A End Create"), "null", quote("one_time"),
      quote("2028-01-01") + "::date",
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.client_services where id=${quote(endCreateService.clientServiceId)}::uuid and status='ended') then raise exception 'G3A end/create invariant failed: parent'; end if;
    if (select count(*) from public.service_obligations where client_service_id=${quote(endCreateService.clientServiceId)}::uuid and code=${quote(endCreateCode)}) not in (0,1) then raise exception 'G3A end/create invariant failed: obligation'; end if;
  end $verify$;`, ["SERVICE_OBLIGATION_PARENT_INVALID_STATE"], (results) => {
    if (!results[0].ok || results.filter((result) => result.ok).length < 1) throw new Error("G3A end must succeed and create must serialize or reject");
  });
  console.log("PASS: G3A Service Obligation concurrency completed 8 scenarios with code uniqueness, replay, changed-request conflict, obligation lifecycle, schedule immutability, and parent pause/end invariants");

  const occurrenceRpc = (name, args) =>
    `select * from public.${name}(${args.join(",")});`;
  const localTodaySql = `(pg_catalog.statement_timestamp() at time zone 'America/New_York')::date`;
  const createDueOccurrenceFixture = async (
    label,
    anchorSql = localTodaySql,
  ) => {
    const service = await createClientServiceFixture(`${label} Service`, "active");
    const operationId = randomUUID();
    const code = `g3b_${randomBytes(8).toString("hex")}`;
    const result = await must(`${label} obligation`, concurrentSql(obligationRpc(
      "create_service_obligation",
      [
        `${quote(organizationId)}::uuid`, `${quote(operationId)}::uuid`,
        `${quote(service.clientServiceId)}::uuid`, quote(code), quote(label),
        "null", quote("one_time"), anchorSql,
      ],
    )));
    const serviceObligationId = result.stdout.split("|")[0];
    await must(`${label} activation`, concurrentSql(obligationRpc(
      "activate_service_obligation",
      [
        `${quote(organizationId)}::uuid`,
        `${quote(serviceObligationId)}::uuid`, `${quote(randomUUID())}::uuid`,
      ],
    )));
    return { ...service, serviceObligationId, code };
  };
  const materializeCall = (fixture, operationId, limit = 100) =>
    occurrenceRpc("materialize_service_obligation_occurrences", [
      `${quote(organizationId)}::uuid`,
      `${quote(fixture.serviceObligationId)}::uuid`,
      `${quote(operationId)}::uuid`, String(limit),
    ]);
  const occurrenceIdFor = async (label, fixture) => {
    const result = await must(label, `select id from public.service_obligation_occurrences where organization_id=${quote(organizationId)}::uuid and service_obligation_id=${quote(fixture.serviceObligationId)}::uuid order by scheduled_on,id limit 1;`);
    return result.stdout;
  };

  const duplicateMaterialization = await createDueOccurrenceFixture(
    "G3B Duplicate Materialization",
  );
  await race("G3B two materializers same Obligation/date", [
    materializeCall(duplicateMaterialization, randomUUID()),
    materializeCall(duplicateMaterialization, randomUUID()),
  ], () => `do $verify$ begin
    if (select count(*) from public.service_obligation_occurrences where organization_id=${quote(organizationId)}::uuid and service_obligation_id=${quote(duplicateMaterialization.serviceObligationId)}::uuid)<>1 then raise exception 'G3B duplicate materialization invariant failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G3B duplicate materializers must both return safely");
    if (results.map((result) => Number(result.stdout.split("|")[1])).sort().join(",") !== "0,1") throw new Error("G3B duplicate materializers must create exactly once");
  });

  const replayMaterialization = await createDueOccurrenceFixture(
    "G3B Materialization Replay",
  );
  const replayMaterializationOperation = randomUUID();
  const replayMaterializationCall = materializeCall(
    replayMaterialization, replayMaterializationOperation,
  );
  await race("G3B exact materialization replay", [
    replayMaterializationCall, replayMaterializationCall,
  ], () => `do $verify$ begin
    if (select count(*) from public.service_occurrence_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(replayMaterializationOperation)}::uuid)<>1 then raise exception 'G3B materialization replay operation invariant failed'; end if;
    if (select count(*) from public.service_occurrence_operation_results where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(replayMaterializationOperation)}::uuid)<>1 then raise exception 'G3B materialization replay result invariant failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok) || results.map((result) => result.stdout.split("|").at(-1)).sort().join(",") !== "f,t") throw new Error("G3B materialization replay must return first/replay results");
  });

  const changedMaterialization = await createDueOccurrenceFixture(
    "G3B Materialization Conflict",
  );
  const changedMaterializationOperation = randomUUID();
  await race("G3B changed materialization operation reuse", [
    materializeCall(changedMaterialization, changedMaterializationOperation, 1),
    materializeCall(changedMaterialization, changedMaterializationOperation, 2),
  ], () => `do $verify$ begin
    if (select count(*) from public.service_occurrence_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(changedMaterializationOperation)}::uuid)<>1 then raise exception 'G3B changed materialization operation invariant failed'; end if;
    if (select count(*) from public.service_obligation_occurrences where organization_id=${quote(organizationId)}::uuid and service_obligation_id=${quote(changedMaterialization.serviceObligationId)}::uuid)<>1 then raise exception 'G3B changed materialization occurrence invariant failed'; end if;
  end $verify$;`, ["SERVICE_OCCURRENCE_OPERATION_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G3B changed materialization reuse needs one winner");
  });

  const satisfyWaive = await createDueOccurrenceFixture("G3B Satisfy Waive");
  await must("G3B Satisfy Waive materialize", concurrentSql(materializeCall(
    satisfyWaive, randomUUID(),
  )));
  const satisfyWaiveOccurrenceId = await occurrenceIdFor(
    "G3B Satisfy Waive occurrence", satisfyWaive,
  );
  await race("G3B satisfy versus waive", [
    occurrenceRpc("satisfy_service_obligation_occurrence", [
      `${quote(organizationId)}::uuid`, `${quote(satisfyWaiveOccurrenceId)}::uuid`,
      `${quote(randomUUID())}::uuid`, quote("Completed concurrently"),
    ]),
    occurrenceRpc("waive_service_obligation_occurrence", [
      `${quote(organizationId)}::uuid`, `${quote(satisfyWaiveOccurrenceId)}::uuid`,
      `${quote(randomUUID())}::uuid`, quote("Waived concurrently"),
    ]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.service_obligation_occurrences where id=${quote(satisfyWaiveOccurrenceId)}::uuid and status in ('satisfied','waived')) then raise exception 'G3B terminal race state invariant failed'; end if;
    if (select count(*) from public.service_occurrence_resolution_evidence where occurrence_id=${quote(satisfyWaiveOccurrenceId)}::uuid)<>1 then raise exception 'G3B terminal race evidence invariant failed'; end if;
  end $verify$;`, ["SERVICE_OCCURRENCE_INVALID_STATE"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G3B satisfy/waive needs one terminal winner");
  });

  const satisfyReplay = await createDueOccurrenceFixture("G3B Satisfy Replay");
  await must("G3B Satisfy Replay materialize", concurrentSql(materializeCall(
    satisfyReplay, randomUUID(),
  )));
  const satisfyReplayOccurrenceId = await occurrenceIdFor(
    "G3B Satisfy Replay occurrence", satisfyReplay,
  );
  const satisfyReplayOperation = randomUUID();
  const satisfyReplayCall = occurrenceRpc(
    "satisfy_service_obligation_occurrence",
    [
      `${quote(organizationId)}::uuid`, `${quote(satisfyReplayOccurrenceId)}::uuid`,
      `${quote(satisfyReplayOperation)}::uuid`, quote("Completed once"),
    ],
  );
  await race("G3B exact satisfy replay", [
    satisfyReplayCall, satisfyReplayCall,
  ], () => `do $verify$ begin
    if (select count(*) from public.service_occurrence_resolution_evidence where occurrence_id=${quote(satisfyReplayOccurrenceId)}::uuid and resolution_type='manual_completion')<>1 then raise exception 'G3B satisfy replay evidence invariant failed'; end if;
    if (select count(*) from public.service_occurrence_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(satisfyReplayOperation)}::uuid)<>1 then raise exception 'G3B satisfy replay operation invariant failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok) || results.map((result) => result.stdout.split("|").at(-1)).sort().join(",") !== "f,t") throw new Error("G3B satisfy replay must return first/replay results");
  });

  const pauseMaterialize = await createDueOccurrenceFixture(
    "G3B Pause Materialize",
  );
  await race("G3B pause occurring while materialization runs", [
    clientRpc("pause_client_service", [
      `${quote(organizationId)}::uuid`,
      `${quote(pauseMaterialize.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    materializeCall(pauseMaterialize, randomUUID()),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.client_services where id=${quote(pauseMaterialize.clientServiceId)}::uuid and status='paused') then raise exception 'G3B pause/materialize parent invariant failed'; end if;
    if (select count(*) from public.service_obligation_occurrences where service_obligation_id=${quote(pauseMaterialize.serviceObligationId)}::uuid)<>1 then raise exception 'G3B pause/materialize active-partial-day invariant failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G3B pause/materialize must serialize without loss");
  });

  const endMaterialize = await createDueOccurrenceFixture(
    "G3B End Materialize",
  );
  await race("G3B end occurring while materialization runs", [
    clientRpc("end_client_service", [
      `${quote(organizationId)}::uuid`,
      `${quote(endMaterialize.clientServiceId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    materializeCall(endMaterialize, randomUUID()),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.client_services where id=${quote(endMaterialize.clientServiceId)}::uuid and status='ended') then raise exception 'G3B end/materialize parent invariant failed'; end if;
    if (select count(*) from public.service_obligation_occurrences where service_obligation_id=${quote(endMaterialize.serviceObligationId)}::uuid)<>1 then raise exception 'G3B end/materialize active-partial-day invariant failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G3B end/materialize must serialize without loss");
  });

  const retireMaterialize = await createDueOccurrenceFixture(
    "G3B Retire Materialize",
  );
  await race("G3B Obligation retirement versus materialization", [
    obligationRpc("retire_service_obligation", [
      `${quote(organizationId)}::uuid`,
      `${quote(retireMaterialize.serviceObligationId)}::uuid`,
      `${quote(randomUUID())}::uuid`,
    ]),
    materializeCall(retireMaterialize, randomUUID()),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.service_obligations where id=${quote(retireMaterialize.serviceObligationId)}::uuid and status='retired') then raise exception 'G3B retire/materialize obligation invariant failed'; end if;
    if (select count(*) from public.service_obligation_occurrences where service_obligation_id=${quote(retireMaterialize.serviceObligationId)}::uuid)<>1 then raise exception 'G3B retire/materialize active-partial-day invariant failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G3B retire/materialize must serialize without loss");
  });

  const recoveryMaterialize = await createDueOccurrenceFixture(
    "G3B Active Period Recovery", `${localTodaySql} - 1`,
  );
  await must("G3B recovery lifecycle fixture", `
    alter table public.service_obligation_events disable trigger service_obligation_events_reject_mutation;
    alter table public.client_service_events disable trigger client_service_events_reject_mutation;
    update public.service_obligation_events set created_at=pg_catalog.statement_timestamp()-interval '2 days' where organization_id=${quote(organizationId)}::uuid and service_obligation_id=${quote(recoveryMaterialize.serviceObligationId)}::uuid and event_type='activated';
    update public.client_service_events set created_at=pg_catalog.statement_timestamp()-interval '3 days' where organization_id=${quote(organizationId)}::uuid and client_service_id=${quote(recoveryMaterialize.clientServiceId)}::uuid and event_type='activated';
    alter table public.service_obligation_events enable trigger service_obligation_events_reject_mutation;
    alter table public.client_service_events enable trigger client_service_events_reject_mutation;
  `);
  await race("G3B materialization recovers prior missed active-period date", [
    materializeCall(recoveryMaterialize, randomUUID()),
    materializeCall(recoveryMaterialize, randomUUID()),
  ], () => `do $verify$ begin
    if (select count(*) from public.service_obligation_occurrences where service_obligation_id=${quote(recoveryMaterialize.serviceObligationId)}::uuid and scheduled_on=${localTodaySql}-1)<>1 then raise exception 'G3B prior active-period recovery invariant failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G3B recovery materializers must return safely");
  });

  const pausedSuppression = await createDueOccurrenceFixture(
    "G3B Paused Window Suppression", `${localTodaySql} - 1`,
  );
  await must("G3B paused-window lifecycle fixture", `
    alter table public.service_obligation_events disable trigger service_obligation_events_reject_mutation;
    alter table public.client_service_events disable trigger client_service_events_reject_mutation;
    update public.service_obligation_events set created_at=pg_catalog.statement_timestamp()-interval '3 days' where organization_id=${quote(organizationId)}::uuid and service_obligation_id=${quote(pausedSuppression.serviceObligationId)}::uuid and event_type='activated';
    update public.client_service_events set created_at=pg_catalog.statement_timestamp()-interval '3 days' where organization_id=${quote(organizationId)}::uuid and client_service_id=${quote(pausedSuppression.clientServiceId)}::uuid and event_type='activated';
    insert into public.client_service_events(organization_id,client_service_id,actor_membership_id,event_type,created_at) values
      (${quote(organizationId)}::uuid,${quote(pausedSuppression.clientServiceId)}::uuid,${quote(membershipId)}::uuid,'paused',pg_catalog.timezone((select timezone from public.organizations where id=${quote(organizationId)}::uuid),(${localTodaySql}-1)::timestamp)),
      (${quote(organizationId)}::uuid,${quote(pausedSuppression.clientServiceId)}::uuid,${quote(membershipId)}::uuid,'resumed',pg_catalog.timezone((select timezone from public.organizations where id=${quote(organizationId)}::uuid),${localTodaySql}::timestamp));
    alter table public.service_obligation_events enable trigger service_obligation_events_reject_mutation;
    alter table public.client_service_events enable trigger client_service_events_reject_mutation;
  `);
  await race("G3B fully paused-window date permanently suppressed", [
    materializeCall(pausedSuppression, randomUUID()),
    materializeCall(pausedSuppression, randomUUID()),
  ], () => `do $verify$ begin
    if exists(select 1 from public.service_obligation_occurrences where service_obligation_id=${quote(pausedSuppression.serviceObligationId)}::uuid) then raise exception 'G3B paused-window suppression invariant failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok) || results.some((result) => Number(result.stdout.split("|")[1]) !== 0)) throw new Error("G3B paused-window materializers must both suppress");
  });
  console.log("PASS: G3B Service Occurrence concurrency completed 10 scenarios with singular materialization, exact replay/conflict, terminal races, lifecycle serialization, active-period recovery, and paused-window suppression invariants");

  const taskRpc = (name, args) => `select * from public.${name}(${args.join(",")});`;
  const newTask = async (label, title = label) => {
    const operationId = randomUUID();
    const result = await must(label, concurrentSql(taskRpc("create_task", [
      `${quote(organizationId)}::uuid`, `${quote(operationId)}::uuid`, quote(title),
    ])));
    return { taskId: result.stdout.split("|")[0], operationId };
  };
  const taskIsolation = await must("F3B Task isolation level", "show transaction_isolation;");
  if (taskIsolation.stdout !== "read committed") throw new Error(`F3B Task concurrency requires READ COMMITTED isolation, found ${taskIsolation.stdout}`);

  const createOccurrenceHandoffFixture = async (label) => {
    const fixture = await createDueOccurrenceFixture(label);
    await must(`${label} materialize`, concurrentSql(materializeCall(
      fixture, randomUUID(),
    )));
    const occurrenceId = await occurrenceIdFor(`${label} occurrence`, fixture);
    return { ...fixture, occurrenceId };
  };
  const handoffCall = (fixture, operationId, title) => taskRpc(
    "create_task_from_service_occurrence",
    [
      `${quote(organizationId)}::uuid`, `${quote(operationId)}::uuid`,
      `${quote(fixture.occurrenceId)}::uuid`, quote(title),
    ],
  );
  const handoffTaskId = async (label, fixture) => {
    const result = await must(label, `select id from public.tasks where organization_id=${quote(organizationId)}::uuid and origin='service_occurrence' and related_entity_id=${quote(fixture.occurrenceId)}::uuid order by created_at desc,id desc limit 1;`);
    return result.stdout;
  };

  const duplicateHandoff = await createOccurrenceHandoffFixture("G3C Duplicate Handoff");
  await race("G3C two operation IDs create one active handoff", [
    handoffCall(duplicateHandoff, randomUUID(), "Duplicate handoff A"),
    handoffCall(duplicateHandoff, randomUUID(), "Duplicate handoff B"),
  ], () => `do $verify$ begin
    if (select count(*) from public.tasks where organization_id=${quote(organizationId)}::uuid and origin='service_occurrence' and related_entity_id=${quote(duplicateHandoff.occurrenceId)}::uuid and status in ('open','in_progress'))<>1 then raise exception 'G3C active handoff uniqueness failed'; end if;
  end $verify$;`, ["TASK_SERVICE_OCCURRENCE_ALREADY_ACTIVE"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G3C duplicate handoff needs one winner");
  });

  const replayHandoff = await createOccurrenceHandoffFixture("G3C Handoff Replay");
  const replayHandoffOperation = randomUUID();
  const replayHandoffCall = handoffCall(replayHandoff, replayHandoffOperation, "Replay handoff");
  await race("G3C exact create-from-occurrence replay", [
    replayHandoffCall, replayHandoffCall,
  ], () => `do $verify$ begin
    if (select count(*) from public.task_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(replayHandoffOperation)}::uuid and operation_type='create_from_service_occurrence')<>1 then raise exception 'G3C replay operation failed'; end if;
    if (select count(*) from public.task_events event join public.task_operations operation on operation.task_event_id=event.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(replayHandoffOperation)}::uuid and event.event_type='created')<>1 then raise exception 'G3C replay event failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok) || results.map((result) => result.stdout.split("|").at(-1)).sort().join(",") !== "f,t") throw new Error("G3C exact replay needs first/replay results");
  });

  const changedHandoff = await createOccurrenceHandoffFixture("G3C Handoff Conflict");
  const changedHandoffOperation = randomUUID();
  await race("G3C changed handoff operation reuse", [
    handoffCall(changedHandoff, changedHandoffOperation, "Changed handoff A"),
    handoffCall(changedHandoff, changedHandoffOperation, "Changed handoff B"),
  ], () => `do $verify$ begin
    if (select count(*) from public.task_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(changedHandoffOperation)}::uuid)<>1 then raise exception 'G3C conflict operation failed'; end if;
  end $verify$;`, ["TASK_OPERATION_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G3C changed reuse needs one winner");
  });

  const satisfyCreate = await createOccurrenceHandoffFixture("G3C Satisfy Create");
  await race("G3C occurrence satisfy versus Task creation", [
    occurrenceRpc("satisfy_service_obligation_occurrence", [
      `${quote(organizationId)}::uuid`, `${quote(satisfyCreate.occurrenceId)}::uuid`,
      `${quote(randomUUID())}::uuid`, quote("Satisfied during handoff"),
    ]),
    handoffCall(satisfyCreate, randomUUID(), "Satisfy race handoff"),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.service_obligation_occurrences where id=${quote(satisfyCreate.occurrenceId)}::uuid and status='satisfied') then raise exception 'G3C satisfy/create occurrence failed'; end if;
    if (select count(*) from public.tasks where origin='service_occurrence' and related_entity_id=${quote(satisfyCreate.occurrenceId)}::uuid) not in (0,1) then raise exception 'G3C satisfy/create Task count failed'; end if;
  end $verify$;`, ["TASK_SERVICE_OCCURRENCE_NOT_OPEN"], (results) => {
    if (!results[0].ok || results.filter((result) => result.ok).length < 1) throw new Error("G3C satisfy/create must preserve terminal occurrence");
  });

  const waiveCreate = await createOccurrenceHandoffFixture("G3C Waive Create");
  await race("G3C occurrence waive versus Task creation", [
    occurrenceRpc("waive_service_obligation_occurrence", [
      `${quote(organizationId)}::uuid`, `${quote(waiveCreate.occurrenceId)}::uuid`,
      `${quote(randomUUID())}::uuid`, quote("Waived during handoff"),
    ]),
    handoffCall(waiveCreate, randomUUID(), "Waive race handoff"),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.service_obligation_occurrences where id=${quote(waiveCreate.occurrenceId)}::uuid and status='waived') then raise exception 'G3C waive/create occurrence failed'; end if;
    if (select count(*) from public.tasks where origin='service_occurrence' and related_entity_id=${quote(waiveCreate.occurrenceId)}::uuid) not in (0,1) then raise exception 'G3C waive/create Task count failed'; end if;
  end $verify$;`, ["TASK_SERVICE_OCCURRENCE_NOT_OPEN"], (results) => {
    if (!results[0].ok || results.filter((result) => result.ok).length < 1) throw new Error("G3C waive/create must preserve terminal occurrence");
  });

  const completeSatisfy = await createOccurrenceHandoffFixture("G3C Complete Satisfy");
  await must("G3C Complete Satisfy handoff", concurrentSql(handoffCall(
    completeSatisfy, randomUUID(), "Complete satisfy handoff",
  )));
  const completeSatisfyTaskId = await handoffTaskId("G3C Complete Satisfy task", completeSatisfy);
  await race("G3C Task complete versus occurrence satisfy", [
    taskRpc("complete_task", [`${quote(organizationId)}::uuid`, `${quote(completeSatisfyTaskId)}::uuid`, `${quote(randomUUID())}::uuid`]),
    occurrenceRpc("satisfy_service_obligation_occurrence", [`${quote(organizationId)}::uuid`, `${quote(completeSatisfy.occurrenceId)}::uuid`, `${quote(randomUUID())}::uuid`, quote("Satisfied independently")]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.tasks where id=${quote(completeSatisfyTaskId)}::uuid and status='completed') then raise exception 'G3C complete/satisfy Task failed'; end if;
    if not exists(select 1 from public.service_obligation_occurrences where id=${quote(completeSatisfy.occurrenceId)}::uuid and status='satisfied') then raise exception 'G3C complete/satisfy occurrence failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G3C complete/satisfy must both succeed independently");
  });

  const cancelWaive = await createOccurrenceHandoffFixture("G3C Cancel Waive");
  await must("G3C Cancel Waive handoff", concurrentSql(handoffCall(
    cancelWaive, randomUUID(), "Cancel waive handoff",
  )));
  const cancelWaiveTaskId = await handoffTaskId("G3C Cancel Waive task", cancelWaive);
  await race("G3C Task cancel versus occurrence waive", [
    taskRpc("cancel_task", [`${quote(organizationId)}::uuid`, `${quote(cancelWaiveTaskId)}::uuid`, `${quote(randomUUID())}::uuid`]),
    occurrenceRpc("waive_service_obligation_occurrence", [`${quote(organizationId)}::uuid`, `${quote(cancelWaive.occurrenceId)}::uuid`, `${quote(randomUUID())}::uuid`, quote("Waived independently")]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.tasks where id=${quote(cancelWaiveTaskId)}::uuid and status='canceled') then raise exception 'G3C cancel/waive Task failed'; end if;
    if not exists(select 1 from public.service_obligation_occurrences where id=${quote(cancelWaive.occurrenceId)}::uuid and status='waived') then raise exception 'G3C cancel/waive occurrence failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G3C cancel/waive must both succeed independently");
  });

  const reassignTerminal = await createOccurrenceHandoffFixture("G3C Reassign Terminal");
  await must("G3C Reassign Terminal handoff", concurrentSql(handoffCall(
    reassignTerminal, randomUUID(), "Reassign terminal handoff",
  )));
  const reassignTerminalTaskId = await handoffTaskId("G3C Reassign Terminal task", reassignTerminal);
  await race("G3C reassignment versus occurrence terminalization", [
    taskRpc("assign_task", [`${quote(organizationId)}::uuid`, `${quote(reassignTerminalTaskId)}::uuid`, `${quote(randomUUID())}::uuid`, `${quote(membershipId)}::uuid`]),
    occurrenceRpc("satisfy_service_obligation_occurrence", [`${quote(organizationId)}::uuid`, `${quote(reassignTerminal.occurrenceId)}::uuid`, `${quote(randomUUID())}::uuid`, quote("Terminalized independently")]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.tasks where id=${quote(reassignTerminalTaskId)}::uuid and status='open' and assignee_membership_id=${quote(membershipId)}::uuid) then raise exception 'G3C reassign/terminal Task failed'; end if;
    if not exists(select 1 from public.service_obligation_occurrences where id=${quote(reassignTerminal.occurrenceId)}::uuid and status='satisfied') then raise exception 'G3C reassign/terminal occurrence failed'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("G3C reassign/terminal must both succeed independently");
  });

  const rehandoff = await createOccurrenceHandoffFixture("G3C Rehandoff");
  await must("G3C Rehandoff first", concurrentSql(handoffCall(
    rehandoff, randomUUID(), "First rehandoff Task",
  )));
  const firstRehandoffTaskId = await handoffTaskId("G3C Rehandoff first task", rehandoff);
  await must("G3C Rehandoff complete first", concurrentSql(taskRpc(
    "complete_task", [`${quote(organizationId)}::uuid`, `${quote(firstRehandoffTaskId)}::uuid`, `${quote(randomUUID())}::uuid`],
  )));
  await race("G3C terminal Task permits one later re-handoff", [
    handoffCall(rehandoff, randomUUID(), "Second rehandoff A"),
    handoffCall(rehandoff, randomUUID(), "Second rehandoff B"),
  ], () => `do $verify$ begin
    if (select count(*) from public.tasks where origin='service_occurrence' and related_entity_id=${quote(rehandoff.occurrenceId)}::uuid and status='completed')<>1 then raise exception 'G3C rehandoff terminal history failed'; end if;
    if (select count(*) from public.tasks where origin='service_occurrence' and related_entity_id=${quote(rehandoff.occurrenceId)}::uuid and status in ('open','in_progress'))<>1 then raise exception 'G3C rehandoff active recurrence failed'; end if;
  end $verify$;`, ["TASK_SERVICE_OCCURRENCE_ALREADY_ACTIVE"], (results) => {
    if (results.filter((result) => result.ok).length !== 1) throw new Error("G3C recurrence needs one new active winner");
  });

  const immutableHandoff = await createOccurrenceHandoffFixture("G3C Immutable Relation");
  await must("G3C Immutable Relation handoff", concurrentSql(handoffCall(
    immutableHandoff, randomUUID(), "Immutable relation handoff",
  )));
  const immutableHandoffTaskId = await handoffTaskId("G3C Immutable Relation task", immutableHandoff);
  const genericTask = await newTask("G3C generic relation mutation");
  await race("G3C generic relation mutation cannot steal occurrence provenance", [
    taskRpc("update_task_relation", [`${quote(organizationId)}::uuid`, `${quote(immutableHandoffTaskId)}::uuid`, `${quote(randomUUID())}::uuid`, "null", "null"]),
    taskRpc("update_task_relation", [`${quote(organizationId)}::uuid`, `${quote(genericTask.taskId)}::uuid`, `${quote(randomUUID())}::uuid`, quote("service_obligation_occurrence"), `${quote(immutableHandoff.occurrenceId)}::uuid`]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.tasks where id=${quote(immutableHandoffTaskId)}::uuid and origin='service_occurrence' and related_entity_id=${quote(immutableHandoff.occurrenceId)}::uuid) then raise exception 'G3C immutable provenance changed'; end if;
    if not exists(select 1 from public.tasks where id=${quote(genericTask.taskId)}::uuid and origin='manual' and related_entity_type is null and related_entity_id is null) then raise exception 'G3C generic Task stole occurrence'; end if;
  end $verify$;`, ["TASK_SERVICE_OCCURRENCE_RELATION_IMMUTABLE", "TASK_RELATION_INVALID"], (results) => {
    if (results.some((result) => result.ok)) throw new Error("G3C provenance mutations must both fail");
  });
  console.log("PASS: G3C Service Task concurrency completed 10 scenarios with handoff uniqueness, replay/conflict, lifecycle independence, reassignment, recurrence, and immutable provenance invariants");
  console.log("PASS: F3B Task probes use READ COMMITTED with 5s lock and 10s statement timeouts; ordered winner cases use advisory synchronization");

  const duplicateCreateOperation = randomUUID();
  await race("F3B manual duplicate with the same operation", [
    taskRpc("create_task", [`${quote(organizationId)}::uuid`, `${quote(duplicateCreateOperation)}::uuid`, quote("Duplicate manual Task")]),
    taskRpc("create_task", [`${quote(organizationId)}::uuid`, `${quote(duplicateCreateOperation)}::uuid`, quote("Duplicate manual Task")]),
  ], () => `do $verify$ begin
    if (select count(*) from public.task_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(duplicateCreateOperation)}::uuid)<>1 then raise exception 'F3B duplicate manual invariant failed: operation'; end if;
    if (select count(*) from public.tasks task join public.task_operations operation on operation.task_id=task.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(duplicateCreateOperation)}::uuid)<>1 then raise exception 'F3B duplicate manual invariant failed: task'; end if;
    if (select count(*) from public.task_events event join public.task_operations operation on operation.task_event_id=event.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(duplicateCreateOperation)}::uuid and event.event_type='created')<>1 then raise exception 'F3B duplicate manual invariant failed: event'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("F3B manual duplicate: both sessions must succeed");
    const replayFlags = results.map((result) => result.stdout.split("|").at(-1)).sort();
    if (replayFlags.join(",") !== "f,t") throw new Error(`F3B manual duplicate: expected first success and exact replay, found ${replayFlags.join(",")}`);
  });

  const changedCreateOperation = randomUUID();
  await race("F3B changed request reusing one operation", [
    taskRpc("create_task", [`${quote(organizationId)}::uuid`, `${quote(changedCreateOperation)}::uuid`, quote("Changed request A")]),
    taskRpc("create_task", [`${quote(organizationId)}::uuid`, `${quote(changedCreateOperation)}::uuid`, quote("Changed request B")]),
  ], () => `do $verify$ begin
    if (select count(*) from public.task_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(changedCreateOperation)}::uuid)<>1 then raise exception 'F3B changed request invariant failed: operation'; end if;
    if (select count(*) from public.tasks task join public.task_operations operation on operation.task_id=task.id where operation.organization_id=${quote(organizationId)}::uuid and operation.operation_id=${quote(changedCreateOperation)}::uuid)<>1 then raise exception 'F3B changed request invariant failed: task'; end if;
  end $verify$;`, ["TASK_OPERATION_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1 || results.filter((result) => !result.ok).length !== 1) throw new Error("F3B changed request reuse: expected one success and one conflict");
  });

  const crossCreationOperation = randomUUID();
  const relationA = productionFixtures.e6PackageDuplicate.campaignId;
  const relationB = productionFixtures.e6PackageDifferent.campaignId;
  await race("F3B one operation across different intended creations", [
    taskRpc("create_task", [`${quote(organizationId)}::uuid`, `${quote(crossCreationOperation)}::uuid`, quote("Cross creation"), "null", quote("normal"), "null", "null", quote("campaign"), `${quote(relationA)}::uuid`]),
    taskRpc("create_task", [`${quote(organizationId)}::uuid`, `${quote(crossCreationOperation)}::uuid`, quote("Cross creation"), "null", quote("normal"), "null", "null", quote("campaign"), `${quote(relationB)}::uuid`]),
  ], () => `do $verify$ begin
    if (select count(*) from public.task_operations where organization_id=${quote(organizationId)}::uuid and operation_id=${quote(crossCreationOperation)}::uuid)<>1 then raise exception 'F3B cross creation invariant failed: operation'; end if;
  end $verify$;`, ["TASK_OPERATION_CONFLICT"], (results) => {
    if (results.filter((result) => result.ok).length !== 1 || results.filter((result) => !result.ok).length !== 1) throw new Error("F3B cross creation reuse: expected one success and one conflict");
  });

  await must("F3B attention fixture", `update public.organizations set timezone='Invalid/F3B' where id=${quote(organizationId)}::uuid;`);
  const attentionLookup = await must("F3B attention lookup", concurrentSql(`select attention_key from public.get_operational_attention(${quote(organizationId)}::uuid,200) where condition_code='organization_timezone_invalid';`));
  const taskAttentionKey = attentionLookup.stdout;
  if (!/^oa1_[0-9a-f]{64}$/u.test(taskAttentionKey)) throw new Error(`F3B attention fixture returned invalid key: ${taskAttentionKey}`);
  const attentionOperationA = randomUUID();
  const attentionOperationB = randomUUID();
  await race("F3B attention duplicate with different operations", [
    taskRpc("create_task_from_attention", [`${quote(organizationId)}::uuid`, `${quote(attentionOperationA)}::uuid`, quote(taskAttentionKey), quote("Attention duplicate")]),
    taskRpc("create_task_from_attention", [`${quote(organizationId)}::uuid`, `${quote(attentionOperationB)}::uuid`, quote(taskAttentionKey), quote("Attention duplicate")]),
  ], () => `do $verify$ begin
    if (select count(*) from public.tasks where organization_id=${quote(organizationId)}::uuid and source_attention_key=${quote(taskAttentionKey)} and status in ('open','in_progress'))<>1 then raise exception 'F3B attention duplicate invariant failed: active task'; end if;
    if (select count(*) from public.task_events event join public.tasks task on task.id=event.task_id where task.organization_id=${quote(organizationId)}::uuid and task.source_attention_key=${quote(taskAttentionKey)} and event.event_type='created')<>1 then raise exception 'F3B attention duplicate invariant failed: event'; end if;
  end $verify$;`, ["TASK_ATTENTION_ALREADY_ACTIVE"], (results) => {
    if (results.filter((result) => result.ok).length !== 1 || results.filter((result) => !result.ok).length !== 1) throw new Error("F3B attention duplicate: expected one success and one active-condition denial");
  });

  const terminalRaceTask = await newTask("F3B complete-cancel setup");
  const completeOperation = randomUUID();
  const cancelOperation = randomUUID();
  await race("F3B complete versus cancel", [
    taskRpc("complete_task", [`${quote(organizationId)}::uuid`, `${quote(terminalRaceTask.taskId)}::uuid`, `${quote(completeOperation)}::uuid`]),
    taskRpc("cancel_task", [`${quote(organizationId)}::uuid`, `${quote(terminalRaceTask.taskId)}::uuid`, `${quote(cancelOperation)}::uuid`]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.tasks where id=${quote(terminalRaceTask.taskId)}::uuid and ((status='completed' and completed_at is not null and canceled_at is null) or (status='canceled' and canceled_at is not null and completed_at is null))) then raise exception 'F3B complete-cancel invariant failed: state'; end if;
    if (select count(*) from public.task_events where task_id=${quote(terminalRaceTask.taskId)}::uuid and event_type in ('completed','canceled'))<>1 then raise exception 'F3B complete-cancel invariant failed: terminal event'; end if;
  end $verify$;`, ["TASK_TERMINAL"], (results) => {
    if (results.filter((result) => result.ok).length !== 1 || results.filter((result) => !result.ok).length !== 1) throw new Error("F3B complete versus cancel: expected exactly one terminal winner");
  });

  const startCompleteTask = await newTask("F3B start-complete setup");
  await race("F3B start versus complete", [
    taskRpc("start_task", [`${quote(organizationId)}::uuid`, `${quote(startCompleteTask.taskId)}::uuid`, `${quote(randomUUID())}::uuid`]),
    taskRpc("complete_task", [`${quote(organizationId)}::uuid`, `${quote(startCompleteTask.taskId)}::uuid`, `${quote(randomUUID())}::uuid`]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.tasks where id=${quote(startCompleteTask.taskId)}::uuid and status='completed' and completed_at is not null and canceled_at is null) then raise exception 'F3B start-complete invariant failed: state'; end if;
    if (select count(*) from public.task_events where task_id=${quote(startCompleteTask.taskId)}::uuid and event_type='completed')<>1 or (select count(*) from public.task_events where task_id=${quote(startCompleteTask.taskId)}::uuid and event_type='started') not in (0,1) then raise exception 'F3B start-complete invariant failed: events'; end if;
  end $verify$;`, ["TASK_TERMINAL"], (results) => {
    if (!results[1].ok) throw new Error("F3B start versus complete: completion must succeed");
  });

  const assignCompleteTask = await newTask("F3B assign-complete setup");
  await race("F3B assign versus complete", [
    taskRpc("assign_task", [`${quote(organizationId)}::uuid`, `${quote(assignCompleteTask.taskId)}::uuid`, `${quote(randomUUID())}::uuid`, `${quote(membershipId)}::uuid`]),
    taskRpc("complete_task", [`${quote(organizationId)}::uuid`, `${quote(assignCompleteTask.taskId)}::uuid`, `${quote(randomUUID())}::uuid`]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.tasks where id=${quote(assignCompleteTask.taskId)}::uuid and status='completed') then raise exception 'F3B assign-complete invariant failed: state'; end if;
    if (select count(*) from public.task_events where task_id=${quote(assignCompleteTask.taskId)}::uuid and event_type='completed')<>1 or (select count(*) from public.task_events where task_id=${quote(assignCompleteTask.taskId)}::uuid and event_type='reassigned') not in (0,1) then raise exception 'F3B assign-complete invariant failed: events'; end if;
  end $verify$;`, ["TASK_TERMINAL"], (results) => {
    if (!results[1].ok) throw new Error("F3B assign versus complete: completion must succeed");
  });

  const dueCancelTask = await newTask("F3B due-cancel setup");
  await race("F3B due date versus cancel", [
    taskRpc("update_task_due_at", [`${quote(organizationId)}::uuid`, `${quote(dueCancelTask.taskId)}::uuid`, `${quote(randomUUID())}::uuid`, quote("2031-01-01T12:00:00Z")]),
    taskRpc("cancel_task", [`${quote(organizationId)}::uuid`, `${quote(dueCancelTask.taskId)}::uuid`, `${quote(randomUUID())}::uuid`]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.tasks where id=${quote(dueCancelTask.taskId)}::uuid and status='canceled') then raise exception 'F3B due-cancel invariant failed: state'; end if;
    if (select count(*) from public.task_events where task_id=${quote(dueCancelTask.taskId)}::uuid and event_type='canceled')<>1 or (select count(*) from public.task_events where task_id=${quote(dueCancelTask.taskId)}::uuid and event_type='due_date_changed') not in (0,1) then raise exception 'F3B due-cancel invariant failed: events'; end if;
  end $verify$;`, ["TASK_TERMINAL"], (results) => {
    if (!results[1].ok) throw new Error("F3B due date versus cancel: cancellation must succeed");
  });

  const editAssignTask = await newTask("F3B edit-reassign setup");
  await race("F3B details edit versus reassignment", [
    taskRpc("update_task_details", [`${quote(organizationId)}::uuid`, `${quote(editAssignTask.taskId)}::uuid`, `${quote(randomUUID())}::uuid`, "true", quote("Edited concurrently"), "false", "null"]),
    taskRpc("assign_task", [`${quote(organizationId)}::uuid`, `${quote(editAssignTask.taskId)}::uuid`, `${quote(randomUUID())}::uuid`, `${quote(membershipId)}::uuid`]),
  ], () => `do $verify$ begin
    if not exists(select 1 from public.tasks where id=${quote(editAssignTask.taskId)}::uuid and title='Edited concurrently' and assignee_membership_id=${quote(membershipId)}::uuid) then raise exception 'F3B edit-reassign invariant failed: state'; end if;
    if (select count(*) from public.task_events where task_id=${quote(editAssignTask.taskId)}::uuid and event_type in ('details_updated','reassigned'))<>2 then raise exception 'F3B edit-reassign invariant failed: events'; end if;
  end $verify$;`, [], (results) => {
    if (results.some((result) => !result.ok)) throw new Error("F3B details edit versus reassignment: both serialized edits must succeed");
  });

  const attentionWinnerTask = await must("F3B attention winner lookup", `select id from public.tasks where organization_id=${quote(organizationId)}::uuid and source_attention_key=${quote(taskAttentionKey)} and status in ('open','in_progress');`);
  await must("F3B terminalize attention winner", concurrentSql(taskRpc("complete_task", [`${quote(organizationId)}::uuid`, `${quote(attentionWinnerTask.stdout)}::uuid`, `${quote(randomUUID())}::uuid`])));
  await orderedRace(
    "F3B attention disappears before authoritative validation",
    20,
    `reset role; begin;
      select 1 from public.organizations where id=${quote(organizationId)}::uuid for update;
      update public.organizations set timezone='America/New_York' where id=${quote(organizationId)}::uuid;
      ${leaderSignal(20)}
      commit;`,
    taskRpc("create_task_from_attention", [`${quote(organizationId)}::uuid`, `${quote(randomUUID())}::uuid`, quote(taskAttentionKey), quote("Stale attention")]),
    () => `do $verify$ begin
      if exists(select 1 from public.tasks where organization_id=${quote(organizationId)}::uuid and source_attention_key=${quote(taskAttentionKey)} and status in ('open','in_progress')) then raise exception 'F3B disappearing attention invariant failed: active task'; end if;
    end $verify$;`,
    ["TASK_ATTENTION_NOT_AVAILABLE"],
    (results) => {
      if (!results[0].ok || results[1].ok) throw new Error("F3B disappearing attention: state change must win and stale create must fail");
    },
  );

  await must("F3B inactive assignee fixture", `begin;
    insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at) values(${quote(taskTargetUserId)}::uuid,${quote(`atlas-task-target-${taskTargetUserId}@local.test`)},'x','{}',now(),now());
    insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values(${quote(taskTargetUserId)}::uuid,'Task Target',${quote(`atlas-task-target-${taskTargetUserId}@local.test`)},${quote(organizationId)}::uuid,'active');
    insert into public.organization_memberships(id,organization_id,user_id,role,status) values(${quote(taskTargetMembershipId)}::uuid,${quote(organizationId)}::uuid,${quote(taskTargetUserId)}::uuid,'designer','active');
    commit;`);
  const inactiveAssignTask = await newTask("F3B inactive-assignee setup");
  await orderedRace(
    "F3B target Profile becomes inactive before assignment validation",
    21,
    `reset role; begin;
      select 1 from public.profiles where id=${quote(taskTargetUserId)}::uuid for update;
      update public.profiles set status='archived' where id=${quote(taskTargetUserId)}::uuid;
      ${leaderSignal(21)}
      commit;`,
    taskRpc("assign_task", [`${quote(organizationId)}::uuid`, `${quote(inactiveAssignTask.taskId)}::uuid`, `${quote(randomUUID())}::uuid`, `${quote(taskTargetMembershipId)}::uuid`]),
    () => `do $verify$ begin
      if exists(select 1 from public.tasks where id=${quote(inactiveAssignTask.taskId)}::uuid and assignee_membership_id is not null) then raise exception 'F3B inactive assignee invariant failed: assignment'; end if;
      if exists(select 1 from public.task_events where task_id=${quote(inactiveAssignTask.taskId)}::uuid and event_type='reassigned') then raise exception 'F3B inactive assignee invariant failed: event'; end if;
    end $verify$;`,
    ["TASK_ASSIGNEE_INVALID"],
    (results) => {
      if (!results[0].ok || results[1].ok) throw new Error("F3B inactive Profile assignee: deactivation must win and assignment must fail");
    },
  );
  console.log("PASS: F3B Task concurrency completed 11 scenarios with exact event/evidence invariants");

  console.log("PASS: local concurrency harness completed");
} catch (error) {
  runError = error;
} finally {
  const cleanupErrors = [];
  if (organizationId && adminClient) {
    const { error } = await adminClient.storage.from("artwork-assets").remove(productionAssetPaths());
    if (error) cleanupErrors.push(`Storage cleanup failed: ${error.message ?? JSON.stringify(error)}`);
  }
  if (organizationId) {
    const cleanup = await psql(`begin;
      alter table public.service_occurrence_operation_results disable trigger service_occurrence_operation_results_reject_mutation;
      alter table public.service_occurrence_resolution_evidence disable trigger service_occurrence_resolution_evidence_reject_mutation;
      alter table public.service_occurrence_operations disable trigger service_occurrence_operations_reject_mutation;
      alter table public.service_obligation_occurrences disable trigger service_obligation_occurrences_validate_mutation;
      alter table public.service_obligation_operations disable trigger service_obligation_operations_reject_mutation;
      alter table public.service_obligation_events disable trigger service_obligation_events_reject_mutation;
      alter table public.service_obligations disable trigger service_obligations_validate_mutation;
      alter table public.client_service_operations disable trigger client_service_operations_reject_mutation;
      alter table public.client_service_events disable trigger client_service_events_reject_mutation;
      alter table public.client_services disable trigger client_services_validate_mutation;
      alter table public.service_definition_operations disable trigger service_definition_operations_reject_mutation;
      alter table public.service_definition_events disable trigger service_definition_events_reject_mutation;
      alter table public.service_definitions disable trigger service_definitions_validate_mutation;
      alter table public.client_operations disable trigger client_operations_reject_mutation;
      alter table public.client_events disable trigger client_events_reject_mutation;
      alter table public.client_contact_operations disable trigger client_contact_operations_reject_mutation;
      alter table public.client_contact_events disable trigger client_contact_events_reject_mutation;
      alter table public.client_location_operations disable trigger client_location_operations_reject_mutation;
      alter table public.client_location_events disable trigger client_location_events_reject_mutation;
      alter table public.task_operations disable trigger task_operations_reject_mutation;
      alter table public.task_events disable trigger task_events_reject_mutation;
      alter table public.campaign_closeout_completions disable trigger campaign_closeout_completions_reject_mutation;
      alter table public.campaign_fulfillment_evidence disable trigger campaign_fulfillment_evidence_reject_mutation;
      alter table public.campaign_printer_submissions disable trigger campaign_printer_submissions_reject_mutation;
      alter table public.campaign_production_package_assets disable trigger campaign_production_package_assets_reject_mutation;
      alter table public.campaign_production_packages disable trigger campaign_production_packages_reject_mutation;
      alter table public.campaign_production_releases disable trigger campaign_production_releases_reject_mutation;
      alter table public.artwork_print_ready_releases disable trigger artwork_print_ready_releases_reject_mutation;
      alter table public.artwork_review_decisions disable trigger artwork_review_decisions_reject_mutation;
      alter table public.artwork_versions disable trigger artwork_versions_reject_mutation;
      alter table public.artwork_assets disable trigger artwork_assets_reject_mutation;
      alter table public.placement_confirmations disable trigger placement_confirmations_reject_mutation;
      alter table public.payment_allocation_reversals disable trigger payment_allocation_reversals_reject_mutation;
      alter table public.payment_allocations disable trigger payment_allocations_reject_mutation;
      alter table public.payment_receipt_clearances disable trigger payment_receipt_clearances_reject_mutation;
      alter table public.placement_payment_waivers disable trigger placement_payment_waivers_reject_mutation;
      alter table public.payment_receipts disable trigger payment_receipts_reject_mutation;
      alter table public.placement_payment_requirements disable trigger placement_payment_requirements_reject_mutation;
      delete from public.task_operations where organization_id=${quote(organizationId)}::uuid;
      delete from public.task_events where organization_id=${quote(organizationId)}::uuid;
      delete from public.tasks where organization_id=${quote(organizationId)}::uuid;
      delete from public.service_occurrence_operation_results where organization_id=${quote(organizationId)}::uuid;
      delete from public.service_occurrence_resolution_evidence where organization_id=${quote(organizationId)}::uuid;
      delete from public.service_occurrence_operations where organization_id=${quote(organizationId)}::uuid;
      delete from public.service_obligation_occurrences where organization_id=${quote(organizationId)}::uuid;
      delete from public.service_obligation_operations where organization_id=${quote(organizationId)}::uuid;
      delete from public.service_obligation_events where organization_id=${quote(organizationId)}::uuid;
      delete from public.service_obligations where organization_id=${quote(organizationId)}::uuid;
      delete from public.client_service_operations where organization_id=${quote(organizationId)}::uuid;
      delete from public.client_service_events where organization_id=${quote(organizationId)}::uuid;
      delete from public.client_services where organization_id=${quote(organizationId)}::uuid;
      delete from public.service_definition_operations where organization_id=${quote(organizationId)}::uuid;
      delete from public.service_definition_events where organization_id=${quote(organizationId)}::uuid;
      delete from public.service_definitions where organization_id=${quote(organizationId)}::uuid;
      delete from public.client_contact_operations where organization_id=${quote(organizationId)}::uuid;
      delete from public.client_contact_events where organization_id=${quote(organizationId)}::uuid;
      delete from public.client_location_operations where organization_id=${quote(organizationId)}::uuid;
      delete from public.client_location_events where organization_id=${quote(organizationId)}::uuid;
      delete from public.client_operations where organization_id=${quote(organizationId)}::uuid;
      delete from public.client_events where organization_id=${quote(organizationId)}::uuid;
      delete from public.campaign_closeout_completions where organization_id=${quote(organizationId)}::uuid;
      delete from public.campaign_fulfillment_evidence where organization_id=${quote(organizationId)}::uuid;
      delete from public.campaign_printer_submissions where organization_id=${quote(organizationId)}::uuid;
      delete from public.campaign_production_package_assets where organization_id=${quote(organizationId)}::uuid;
      delete from public.campaign_production_packages where organization_id=${quote(organizationId)}::uuid;
      delete from public.campaign_production_releases where organization_id=${quote(organizationId)}::uuid;
      delete from public.artwork_print_ready_releases where organization_id=${quote(organizationId)}::uuid;
      delete from public.artwork_review_decisions where organization_id=${quote(organizationId)}::uuid;
      delete from public.artwork_assets where organization_id=${quote(organizationId)}::uuid;
      update public.artwork_packages set current_version_id=null where organization_id=${quote(organizationId)}::uuid;
      delete from public.artwork_versions where organization_id=${quote(organizationId)}::uuid;
      delete from public.artwork_packages where organization_id=${quote(organizationId)}::uuid;
      delete from public.artwork_asset_intakes where organization_id=${quote(organizationId)}::uuid;
      delete from public.placement_confirmations where organization_id=${quote(organizationId)}::uuid;
      delete from public.payment_allocation_reversals where organization_id=${quote(organizationId)}::uuid;
      delete from public.payment_allocations where organization_id=${quote(organizationId)}::uuid;
      delete from public.payment_receipt_clearances where organization_id=${quote(organizationId)}::uuid;
      delete from public.placement_payment_waivers where organization_id=${quote(organizationId)}::uuid;
      delete from public.payment_receipts where organization_id=${quote(organizationId)}::uuid;
      delete from public.placement_payment_requirements where organization_id=${quote(organizationId)}::uuid;
      alter table public.placement_confirmations enable trigger placement_confirmations_reject_mutation;
      alter table public.payment_allocation_reversals enable trigger payment_allocation_reversals_reject_mutation;
      alter table public.payment_allocations enable trigger payment_allocations_reject_mutation;
      alter table public.payment_receipt_clearances enable trigger payment_receipt_clearances_reject_mutation;
      alter table public.placement_payment_waivers enable trigger placement_payment_waivers_reject_mutation;
      alter table public.payment_receipts enable trigger payment_receipts_reject_mutation;
      alter table public.placement_payment_requirements enable trigger placement_payment_requirements_reject_mutation;
      alter table public.artwork_assets enable trigger artwork_assets_reject_mutation;
      alter table public.artwork_versions enable trigger artwork_versions_reject_mutation;
      alter table public.artwork_review_decisions enable trigger artwork_review_decisions_reject_mutation;
      alter table public.artwork_print_ready_releases enable trigger artwork_print_ready_releases_reject_mutation;
      alter table public.campaign_production_releases enable trigger campaign_production_releases_reject_mutation;
      alter table public.campaign_production_packages enable trigger campaign_production_packages_reject_mutation;
      alter table public.campaign_production_package_assets enable trigger campaign_production_package_assets_reject_mutation;
      alter table public.campaign_printer_submissions enable trigger campaign_printer_submissions_reject_mutation;
      alter table public.campaign_fulfillment_evidence enable trigger campaign_fulfillment_evidence_reject_mutation;
      alter table public.campaign_closeout_completions enable trigger campaign_closeout_completions_reject_mutation;
      alter table public.task_events enable trigger task_events_reject_mutation;
      alter table public.task_operations enable trigger task_operations_reject_mutation;
      alter table public.service_obligation_occurrences enable trigger service_obligation_occurrences_validate_mutation;
      alter table public.service_occurrence_operations enable trigger service_occurrence_operations_reject_mutation;
      alter table public.service_occurrence_resolution_evidence enable trigger service_occurrence_resolution_evidence_reject_mutation;
      alter table public.service_occurrence_operation_results enable trigger service_occurrence_operation_results_reject_mutation;
      alter table public.service_obligations enable trigger service_obligations_validate_mutation;
      alter table public.service_obligation_events enable trigger service_obligation_events_reject_mutation;
      alter table public.service_obligation_operations enable trigger service_obligation_operations_reject_mutation;
      alter table public.client_services enable trigger client_services_validate_mutation;
      alter table public.client_service_events enable trigger client_service_events_reject_mutation;
      alter table public.client_service_operations enable trigger client_service_operations_reject_mutation;
      alter table public.service_definitions enable trigger service_definitions_validate_mutation;
      alter table public.service_definition_events enable trigger service_definition_events_reject_mutation;
      alter table public.service_definition_operations enable trigger service_definition_operations_reject_mutation;
      alter table public.client_contact_events enable trigger client_contact_events_reject_mutation;
      alter table public.client_contact_operations enable trigger client_contact_operations_reject_mutation;
      alter table public.client_location_events enable trigger client_location_events_reject_mutation;
      alter table public.client_location_operations enable trigger client_location_operations_reject_mutation;
      alter table public.client_events enable trigger client_events_reject_mutation;
      alter table public.client_operations enable trigger client_operations_reject_mutation;
      delete from public.audit_events where organization_id=${quote(organizationId)}::uuid;
      delete from public.placements where organization_id=${quote(organizationId)}::uuid;
      delete from public.opportunities where organization_id=${quote(organizationId)}::uuid;
      delete from public.campaign_slots where organization_id=${quote(organizationId)}::uuid;
      delete from public.campaigns where organization_id=${quote(organizationId)}::uuid;
      delete from public.client_contact_purposes where organization_id=${quote(organizationId)}::uuid;
      delete from public.client_location_purposes where organization_id=${quote(organizationId)}::uuid;
      delete from public.advertiser_contacts where organization_id=${quote(organizationId)}::uuid;
      delete from public.advertiser_locations where organization_id=${quote(organizationId)}::uuid;
      delete from public.advertisers where organization_id=${quote(organizationId)}::uuid;
      delete from public.clients where organization_id=${quote(organizationId)}::uuid;
      delete from public.organization_memberships where organization_id=${quote(organizationId)}::uuid;
      delete from auth.users where id=${quote(taskTargetUserId)}::uuid;
      delete from public.profiles where id=${quote(fixtureUserId)}::uuid;
      delete from public.organizations where id=${quote(organizationId)}::uuid;
      commit;`);
    if (!cleanup.ok) cleanupErrors.push(`database cleanup failed: ${cleanup.stderr}`);
  }
  if (fixtureUserId && adminClient) {
    const { error } = await adminClient.auth.admin.deleteUser(fixtureUserId);
    if (error) cleanupErrors.push(`Auth cleanup failed: ${error.message}`);
  }
  if (fixtureUserId || organizationId) {
    const verify = await psql(`do $cleanup$ begin if ${fixtureUserId ? `exists(select 1 from auth.users where id=${quote(fixtureUserId)}::uuid) or exists(select 1 from auth.users where id=${quote(taskTargetUserId)}::uuid) or exists(select 1 from public.profiles where id=${quote(fixtureUserId)}::uuid) or` : ""} ${organizationId ? `exists(select 1 from public.organizations where id=${quote(organizationId)}::uuid) or exists(select 1 from public.organization_memberships where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.service_obligation_occurrences where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.service_occurrence_resolution_evidence where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.service_occurrence_operations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.service_occurrence_operation_results where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.service_obligations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.service_obligation_events where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.service_obligation_operations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.client_services where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.client_service_events where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.client_service_operations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.service_definitions where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.service_definition_events where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.service_definition_operations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.tasks where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.task_events where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.task_operations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.client_events where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.client_operations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.client_contact_events where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.client_contact_operations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.client_location_events where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.client_location_operations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.client_contact_purposes where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.client_location_purposes where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.clients where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.advertisers where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.advertiser_contacts where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.advertiser_locations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.campaigns where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.campaign_slots where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.opportunities where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.placements where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_asset_intakes where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_packages where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_versions where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_assets where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_review_decisions where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_print_ready_releases where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.placement_payment_requirements where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.payment_receipts where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.payment_receipt_clearances where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.payment_allocations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.payment_allocation_reversals where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.placement_payment_waivers where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.placement_confirmations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.campaign_production_releases where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.campaign_production_packages where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.campaign_production_package_assets where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.campaign_printer_submissions where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.audit_events where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from storage.objects where bucket_id='artwork-assets' and name like ${quote(`d3b4-concurrency/${organizationId}/`)} || '%')` : "false"} then raise exception 'disposable fixtures remain'; end if; end $cleanup$;`);
    if (!verify.ok) cleanupErrors.push(`cleanup verification failed: ${verify.stderr}`);
    if (organizationId) {
      const closeoutVerify = await psql(`do $cleanup$ begin
        if exists(select 1 from public.campaign_fulfillment_evidence where organization_id=${quote(organizationId)}::uuid)
          or exists(select 1 from public.campaign_closeout_completions where organization_id=${quote(organizationId)}::uuid)
        then raise exception 'closeout evidence fixtures remain'; end if;
      end $cleanup$;`);
      if (!closeoutVerify.ok) cleanupErrors.push(`closeout evidence cleanup verification failed: ${closeoutVerify.stderr}`);
    }
  }
  if (cleanupErrors.length === 0 && (fixtureUserId || organizationId)) console.log("PASS: cleanup verified 0 Auth users and 0 rows across organization, membership, Service Obligation, Client Service, Service Definition, Client, Client/Contact/Location event and operation evidence, Client purposes, Advertiser, Task, campaign, Opportunity, Placement, artwork, financial, production, audit, and Storage fixture families; 0 temporary objects remain");
  if (cleanupErrors.length > 0) {
    const cleanupError = new Error(cleanupErrors.join("; "));
    if (runError) cleanupError.cause = runError;
    throw cleanupError;
  }
}

if (runError) throw runError;
