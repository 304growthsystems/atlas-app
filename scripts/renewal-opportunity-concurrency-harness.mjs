import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const fixture = {
  organizationId: randomUUID(),
  userId: randomUUID(),
  membershipId: randomUUID(),
  advertiserId: randomUUID(),
  campaignId: randomUUID(),
  slotId: randomUUID(),
  sourceOpportunityId: randomUUID(),
  placementId: randomUUID(),
  operationIds: [randomUUID(), randomUUID()],
};

const psql = (sql) => new Promise((resolve) => {
  const child = spawn("docker", [
    "exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres",
    "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { stdio: ["pipe", "pipe", "pipe"], windowsHide: true });
  let stdout = "";
  let stderr = "";
  let settled = false;
  const finish = (result) => {
    if (settled) return;
    settled = true;
    resolve(result);
  };
  child.stdout.on("data", (chunk) => { stdout += chunk; });
  child.stderr.on("data", (chunk) => { stderr += chunk; });
  child.on("error", (error) => finish({ ok: false, stdout: "", stderr: error.message }));
  child.on("close", (code) => finish({
    ok: code === 0,
    stdout: stdout.trim(),
    stderr: stderr.trim(),
  }));
  child.stdin.end(sql);
});

const must = async (name, sql) => {
  const result = await psql(sql);
  if (!result.ok) throw new Error(`${name}: ${result.stderr || result.stdout}`);
  return result.stdout;
};

const authenticatedSql = (statement, delay = false) => `
  begin;
  set local lock_timeout = '5s';
  set local statement_timeout = '15s';
  set local request.jwt.claim.sub = ${quote(fixture.userId)};
  set local role authenticated;
  ${delay ? "select pg_sleep(0.15);" : ""}
  ${statement}
  commit;
`;

const setupSql = `
  begin;
  insert into auth.users(
    id, instance_id, aud, role, email, encrypted_password,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
  ) values (
    ${quote(fixture.userId)}::uuid,
    '00000000-0000-0000-0000-000000000000'::uuid,
    'authenticated', 'authenticated',
    ${quote(`renewal-concurrency-${fixture.userId}@local.test`)}, 'x',
    '{}'::jsonb, '{}'::jsonb, now(), now()
  );
  insert into public.organizations(id, name, timezone)
  values (${quote(fixture.organizationId)}::uuid, 'Renewal concurrency organization', 'America/New_York');
  insert into public.profiles(id, display_name, normalized_email, active_organization_id)
  values (
    ${quote(fixture.userId)}::uuid, 'Renewal Concurrency Owner',
    ${quote(`renewal-concurrency-${fixture.userId}@local.test`)},
    ${quote(fixture.organizationId)}::uuid
  );
  insert into public.organization_memberships(id, organization_id, user_id, role)
  values (
    ${quote(fixture.membershipId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.userId)}::uuid,
    'owner'
  );
  insert into public.advertisers(id, organization_id, name, normalized_name, category)
  values (
    ${quote(fixture.advertiserId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    'Renewal Concurrency Advertiser',
    ${quote(`renewal concurrency ${fixture.advertiserId}`)},
    'Test'
  );
  insert into public.campaigns(
    id, organization_id, name, territory, product_type, currency,
    publication_date, sales_deadline, artwork_deadline, proof_deadline,
    print_deadline, mailing_quantity, estimated_printing_cost_cents,
    estimated_postage_cost_cents, configured_slot_count,
    standard_slot_price_cents, status
  ) values (
    ${quote(fixture.campaignId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    'Renewal Concurrency Campaign', 'Test', 'Postcard', 'USD',
    '2026-08-10', '2026-08-01', '2026-08-02', '2026-08-03',
    '2026-08-04', 1000, 0, 0, 1, 10000, 'completed'
  );
  insert into public.campaign_slots(
    id, organization_id, campaign_id, identifier, side_or_section,
    status, standard_price_cents, currency
  ) values (
    ${quote(fixture.slotId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.campaignId)}::uuid,
    'Slot 1', 'Front', 'sold', 10000, 'USD'
  );
  insert into public.opportunities(
    id, organization_id, advertiser_id, campaign_id,
    assigned_membership_id, stage, estimated_value_cents
  ) values (
    ${quote(fixture.sourceOpportunityId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.advertiserId)}::uuid,
    ${quote(fixture.campaignId)}::uuid,
    ${quote(fixture.membershipId)}::uuid,
    'won', 10000
  );
  insert into public.placements(
    id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
    opportunity_id, assigned_membership_id, status, sale_price_cents,
    currency, category
  ) values (
    ${quote(fixture.placementId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.campaignId)}::uuid,
    ${quote(fixture.slotId)}::uuid,
    ${quote(fixture.advertiserId)}::uuid,
    ${quote(fixture.sourceOpportunityId)}::uuid,
    ${quote(fixture.membershipId)}::uuid,
    'completed', 10000, 'USD', 'Test'
  );
  commit;
`;

const cleanupSql = `
  begin;
  set local session_replication_role = replica;
  delete from public.audit_events where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.renewal_opportunity_operations where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.placements where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.opportunities where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.campaign_slots where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.campaigns where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.advertisers where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.clients where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.organization_memberships where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.profiles where id = ${quote(fixture.userId)}::uuid;
  delete from auth.users where id = ${quote(fixture.userId)}::uuid;
  delete from public.organizations where id = ${quote(fixture.organizationId)}::uuid;
  commit;
`;

let setupCommitted = false;
let runError;

try {
  await must("renewal concurrency fixture setup", setupSql);
  setupCommitted = true;
  const candidateKey = await must(
    "renewal candidate lookup",
    authenticatedSql(`
      select candidate_key
      from public.get_campaign_renewal_candidates(
        ${quote(fixture.organizationId)}::uuid, 100
      );
    `),
  );
  if (!/^ccn1_[0-9a-f]{64}$/.test(candidateKey)) {
    throw new Error("candidate lookup did not return one opaque key");
  }

  const statements = fixture.operationIds.map((operationId) => `
    select * from public.create_campaign_renewal_opportunity(
      ${quote(fixture.organizationId)}::uuid,
      ${quote(candidateKey)},
      ${quote(operationId)}::uuid,
      current_date + 7
    );
  `);
  const results = await Promise.all(
    statements.map((statement) => psql(authenticatedSql(statement, true))),
  );
  const successfulIndexes = results
    .map((result, index) => result.ok ? index : -1)
    .filter((index) => index >= 0);
  const failures = results.filter((result) => !result.ok);
  if (successfulIndexes.length !== 1 || failures.length !== 1
    || !failures[0].stderr.includes("RENEWAL_ALREADY_ACTIVE")) {
    throw new Error(`competing creation race failed: ${JSON.stringify(results)}`);
  }
  if (results.some((result) => /deadlock detected|lock timeout/i.test(result.stderr))) {
    throw new Error(`competing creation race hit a lock-order failure: ${JSON.stringify(results)}`);
  }

  await must("renewal committed-state verification", `
    do $verify$
    begin
      if (select count(*) from public.opportunities
          where organization_id=${quote(fixture.organizationId)}::uuid
            and renewal_source_campaign_id=${quote(fixture.campaignId)}::uuid) <> 1
      then raise exception 'renewal invariant failed: opportunity count'; end if;
      if not exists(
        select 1 from public.opportunities
        where organization_id=${quote(fixture.organizationId)}::uuid
          and renewal_source_campaign_id=${quote(fixture.campaignId)}::uuid
          and renewal_source_placement_id=${quote(fixture.placementId)}::uuid
          and campaign_id is null
          and estimated_value_cents is null
          and stage='renewal_due'
          and next_follow_up_on=current_date+7
      ) then raise exception 'renewal invariant failed: isolated opportunity'; end if;
      if (select count(*) from public.renewal_opportunity_operations
          where organization_id=${quote(fixture.organizationId)}::uuid) <> 1
      then raise exception 'renewal invariant failed: operation count'; end if;
      if (select count(*) from public.audit_events
          where organization_id=${quote(fixture.organizationId)}::uuid
            and event_type='opportunity.renewal_created') <> 1
      then raise exception 'renewal invariant failed: audit count'; end if;
      if not exists(select 1 from public.campaigns
          where id=${quote(fixture.campaignId)}::uuid and status='completed')
        or not exists(select 1 from public.placements
          where id=${quote(fixture.placementId)}::uuid and status='completed')
      then raise exception 'renewal invariant failed: source history changed'; end if;
    end
    $verify$;
  `);

  const winningOperationId = fixture.operationIds[successfulIndexes[0]];
  const replay = await psql(authenticatedSql(`
    select * from public.create_campaign_renewal_opportunity(
      ${quote(fixture.organizationId)}::uuid,
      ${quote(candidateKey)},
      ${quote(winningOperationId)}::uuid,
      current_date + 7
    );
  `));
  if (!replay.ok || replay.stdout.split("|").at(-1) !== "t") {
    throw new Error(`exact replay failed: ${JSON.stringify(replay)}`);
  }

  const changedReplay = await psql(authenticatedSql(`
    select * from public.create_campaign_renewal_opportunity(
      ${quote(fixture.organizationId)}::uuid,
      ${quote(candidateKey)},
      ${quote(winningOperationId)}::uuid,
      current_date + 8
    );
  `));
  if (changedReplay.ok || !changedReplay.stderr.includes("RENEWAL_OPERATION_CONFLICT")) {
    throw new Error(`changed replay was not rejected: ${JSON.stringify(changedReplay)}`);
  }

  await must("renewal replay residue verification", `
    do $verify$
    begin
      if (select count(*) from public.opportunities
          where organization_id=${quote(fixture.organizationId)}::uuid
            and renewal_source_campaign_id=${quote(fixture.campaignId)}::uuid) <> 1
        or (select count(*) from public.renewal_opportunity_operations
          where organization_id=${quote(fixture.organizationId)}::uuid) <> 1
        or (select count(*) from public.audit_events
          where organization_id=${quote(fixture.organizationId)}::uuid
            and event_type='opportunity.renewal_created') <> 1
      then raise exception 'renewal replay invariant failed: duplicate residue'; end if;
    end
    $verify$;
  `);
  console.log("PASS: competing renewal creation permits one active Opportunity");
  console.log("PASS: exact replay is stable and changed reuse conflicts");
  console.log("PASS: source history and financial isolation remain intact");
} catch (error) {
  runError = error;
} finally {
  if (setupCommitted) {
    try {
      await must("renewal concurrency fixture cleanup", cleanupSql);
    } catch (cleanupError) {
      runError = runError
        ? new Error(`${runError.message}; cleanup failed: ${cleanupError.message}`)
        : cleanupError;
    }
  }
}

if (runError) throw runError;
