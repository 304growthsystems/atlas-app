import { randomBytes, randomUUID } from "node:crypto";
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
const productionProbeNames = [
  "duplicateRelease",
  "genericTransition",
  "controlledCancellation",
  "paymentReversal",
  "artworkRevision",
  "slotMutation",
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
  requirementId: randomUUID(),
  receiptId: randomUUID(),
  clearanceId: randomUUID(),
  allocationId: randomUUID(),
  releaseOperationId: randomUUID(),
  reversalOperationId: randomUUID(),
  laterVersionId: randomUUID(),
}]));
const cli = process.platform === "win32" ? "npx.cmd" : "npx";

const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const jsonb = (value) => `${quote(JSON.stringify(value))}::jsonb`;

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

const race = async (name, statements, verify, acceptableFailures, assertOutcome) => {
  const results = await Promise.all(statements.map((statement) => psql(`
    set default_transaction_isolation='read committed';
    set lock_timeout='5s';
    set statement_timeout='10s';
    set request.jwt.claim.sub=${quote(fixtureUserId)};
    set role authenticated;
    ${statement}
  `)));
  for (const result of results.filter((item) => !item.ok)) {
    if (result.stderr.includes("deadlock detected") || result.stderr.includes("lock timeout")) throw new Error(`${name}: lock-order failure: ${result.stderr}`);
    if (!acceptableFailures.some((message) => result.stderr.includes(message))) throw new Error(`${name}: unsafe failure: ${result.stderr}`);
  }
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
    insert into storage.objects(bucket_id,name,metadata)
      values('artwork-assets',${quote(assetPath)},jsonb_build_object('size','100','mimetype','image/png'));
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
  await race("campaign transition racing reservation", [
    `select * from public.transition_campaign_status(${quote(organizationId)},${quote(campaignId)},'artwork_collection');`,
    `select * from public.reserve_campaign_slot(${quote(organizationId)},${quote(slotB)},${quote(advertiserB)},10000);`,
  ], (results) => {
    const reserved = results[1].ok ? 1 : 0;
    return `do $verify$ begin
      if not exists(select 1 from public.campaigns where id=${quote(campaignId)}::uuid and status='artwork_collection') then raise exception 'transition invariant failed: final campaign status'; end if;
      if (select count(*) from public.placements where campaign_slot_id=${quote(slotB)}::uuid and status in ('held','reserved','confirmed'))<>${reserved} then raise exception 'transition invariant failed: reservation committed state'; end if;
      if (select count(*) from public.audit_events where event_type='campaign.status_changed' and entity_id=${quote(campaignId)}::uuid and details->>'new_status'='artwork_collection')<>1 then raise exception 'transition invariant failed: transition audit count'; end if;
      if (select count(*) from public.audit_events where event_type='slot.reserved' and entity_id=${quote(slotB)}::uuid)<>${reserved} then raise exception 'transition invariant failed: reservation audit count'; end if;
    end $verify$;`;
  }, ["RESERVATION_UNAVAILABLE"], (results) => { if (!results[0].ok) throw new Error("campaign transition racing reservation: transition did not commit"); });

  await must("slot reduction race reset", `begin; delete from public.audit_events where organization_id=${quote(organizationId)}::uuid and event_type<>'organization.created'; delete from public.placements where campaign_slot_id=${quote(slotB)}::uuid; delete from public.opportunities where campaign_id=${quote(campaignId)}::uuid and advertiser_id=${quote(advertiserB)}::uuid; update public.campaign_slots set status='available' where id=${quote(slotB)}::uuid; update public.campaigns set status='selling',configured_slot_count=2 where id=${quote(campaignId)}::uuid; commit;`);
  await preflight("slot reduction racing reservation", campaignRecords, [
    `select public.update_campaign_with_slots(${quote(organizationId)},${quote(campaignId)},${jsonb(campaignPayload(1))});`,
    `select * from public.reserve_campaign_slot(${quote(organizationId)},${quote(slotB)},${quote(advertiserB)},10000);`,
  ]);
  await race("slot reduction racing reservation", [
    `select public.update_campaign_with_slots(${quote(organizationId)},${quote(campaignId)},${jsonb(campaignPayload(1))});`,
    `select * from public.reserve_campaign_slot(${quote(organizationId)},${quote(slotB)},${quote(advertiserB)},10000);`,
  ], (results) => results[0].ok
    ? `do $verify$ begin if not exists(select 1 from public.campaigns where id=${quote(campaignId)}::uuid and configured_slot_count=1) or (select count(*) from public.campaign_slots where campaign_id=${quote(campaignId)}::uuid)<>1 or exists(select 1 from public.placements where campaign_slot_id=${quote(slotB)}::uuid) then raise exception 'resize invariant failed: committed reduction'; end if; if (select count(*) from public.audit_events where event_type='campaign.updated' and entity_id=${quote(campaignId)}::uuid)<>1 or exists(select 1 from public.audit_events where event_type='slot.reserved' and entity_id=${quote(slotB)}::uuid) then raise exception 'resize invariant failed: committed audits'; end if; end $verify$;`
    : `do $verify$ begin if not exists(select 1 from public.campaigns where id=${quote(campaignId)}::uuid and configured_slot_count=2) or not exists(select 1 from public.campaign_slots where id=${quote(slotB)}::uuid and status='reserved') or (select count(*) from public.placements where campaign_slot_id=${quote(slotB)}::uuid and status in ('held','reserved','confirmed'))<>1 then raise exception 'resize invariant failed: committed reservation'; end if; if exists(select 1 from public.audit_events where event_type='campaign.updated' and entity_id=${quote(campaignId)}::uuid) or (select count(*) from public.audit_events where event_type='slot.reserved' and entity_id=${quote(slotB)}::uuid)<>1 then raise exception 'resize invariant failed: committed audits'; end if; end $verify$;`,
  ["INVALID_RESERVATION", "RESERVATION_UNAVAILABLE", "SLOT_COUNT_BELOW_OCCUPIED"], (results) => { if (results.filter((result) => result.ok).length !== 1) throw new Error("slot reduction racing reservation: expected exactly one committed operation"); });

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
      delete from public.audit_events where organization_id=${quote(organizationId)}::uuid;
      delete from public.placements where organization_id=${quote(organizationId)}::uuid;
      delete from public.opportunities where organization_id=${quote(organizationId)}::uuid;
      delete from public.campaign_slots where organization_id=${quote(organizationId)}::uuid;
      delete from public.campaigns where organization_id=${quote(organizationId)}::uuid;
      delete from public.advertiser_contacts where organization_id=${quote(organizationId)}::uuid;
      delete from public.advertiser_locations where organization_id=${quote(organizationId)}::uuid;
      delete from public.advertisers where organization_id=${quote(organizationId)}::uuid;
      delete from public.organization_memberships where organization_id=${quote(organizationId)}::uuid;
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
    const verify = await psql(`do $cleanup$ begin if ${fixtureUserId ? `exists(select 1 from auth.users where id=${quote(fixtureUserId)}::uuid) or exists(select 1 from public.profiles where id=${quote(fixtureUserId)}::uuid) or` : ""} ${organizationId ? `exists(select 1 from public.organizations where id=${quote(organizationId)}::uuid) or exists(select 1 from public.organization_memberships where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.advertisers where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.advertiser_contacts where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.advertiser_locations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.campaigns where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.campaign_slots where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.opportunities where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.placements where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_asset_intakes where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_packages where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_versions where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_assets where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_review_decisions where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.artwork_print_ready_releases where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.placement_payment_requirements where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.payment_receipts where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.payment_receipt_clearances where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.payment_allocations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.payment_allocation_reversals where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.placement_payment_waivers where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.placement_confirmations where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.campaign_production_releases where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from public.audit_events where organization_id=${quote(organizationId)}::uuid) or exists(select 1 from storage.objects where bucket_id='artwork-assets' and name like ${quote(`d3b4-concurrency/${organizationId}/`)} || '%')` : "false"} then raise exception 'disposable fixtures remain'; end if; end $cleanup$;`);
    if (!verify.ok) cleanupErrors.push(`cleanup verification failed: ${verify.stderr}`);
  }
  if (cleanupErrors.length === 0 && (fixtureUserId || organizationId)) console.log("PASS: cleanup verified 0 Auth users and 0 rows across organization, membership, campaign, slot, Opportunity, Placement, confirmation, artwork, financial, production-release, audit, and Storage fixture families; 0 temporary objects remain");
  if (cleanupErrors.length > 0) {
    const cleanupError = new Error(cleanupErrors.join("; "));
    if (runError) cleanupError.cause = runError;
    throw cleanupError;
  }
}

if (runError) throw runError;
