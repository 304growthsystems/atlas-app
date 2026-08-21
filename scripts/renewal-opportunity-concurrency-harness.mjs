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
  targetCampaignId: randomUUID(),
  targetSlotIds: [randomUUID(), randomUUID(), randomUUID()],
  sourceOpportunityId: randomUUID(),
  placementId: randomUUID(),
  operationIds: [randomUUID(), randomUUID()],
  reservationOperationIds: [randomUUID(), randomUUID()],
  triggerPlacementIds: [randomUUID(), randomUUID()],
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
  ), (
    ${quote(fixture.targetCampaignId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    'Renewal Reservation Target', 'Test', 'Postcard', 'USD',
    '2027-08-10', '2027-08-01', '2027-08-02', '2027-08-03',
    '2027-08-04', 1000, 0, 0, 3, 10000, 'selling'
  );
  insert into public.campaign_slots(
    id, organization_id, campaign_id, identifier, side_or_section,
    status, standard_price_cents, currency
  ) values (
    ${quote(fixture.slotId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.campaignId)}::uuid,
    'Slot 1', 'Front', 'sold', 10000, 'USD'
  ), (
    ${quote(fixture.targetSlotIds[0])}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.targetCampaignId)}::uuid,
    'Target 1', 'Front', 'available', 10000, 'USD'
  ), (
    ${quote(fixture.targetSlotIds[1])}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.targetCampaignId)}::uuid,
    'Target 2', 'Back', 'available', 10000, 'USD'
  ), (
    ${quote(fixture.targetSlotIds[2])}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.targetCampaignId)}::uuid,
    'Target 3', 'Back', 'available', 10000, 'USD'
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
  delete from public.reservation_opportunity_operations where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.renewal_opportunity_operations where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.placements where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.opportunities where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.campaign_slots where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.campaigns where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.advertisers where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.clients where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.organization_memberships where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.profiles where id = ${quote(fixture.userId)}::uuid;
  delete from public.organization_direct_mail_entitlements where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.organization_client_operations_entitlements where organization_id = ${quote(fixture.organizationId)}::uuid;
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
  const [results, generalReservationResult] = await Promise.all([
    Promise.all(
      statements.map((statement) => psql(authenticatedSql(statement, true))),
    ),
    psql(authenticatedSql(`
      select * from public.reserve_campaign_slot(
        ${quote(fixture.organizationId)}::uuid,
        ${quote(fixture.targetSlotIds[0])}::uuid,
        ${quote(fixture.advertiserId)}::uuid,
        10000
      );
    `, true)),
  ]);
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
  if (!generalReservationResult.ok
    && !generalReservationResult.stderr.includes("RESERVATION_OPPORTUNITY_REQUIRED")) {
    throw new Error(`creation versus general reservation race failed: ${JSON.stringify(generalReservationResult)}`);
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

  const renewalOpportunityId = await must("renewal Opportunity identity lookup", `
    select id from public.opportunities
    where organization_id=${quote(fixture.organizationId)}::uuid
      and renewal_source_placement_id=${quote(fixture.placementId)}::uuid;
  `);
  const triggerRaceStatements = fixture.triggerPlacementIds.map((placementId, index) => `
    begin;
    set local lock_timeout = '5s';
    set local statement_timeout = '15s';
    select pg_sleep(0.15);
    insert into public.placements(
      id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
      opportunity_id, assigned_membership_id, status, sale_price_cents,
      currency, category
    ) values (
      ${quote(placementId)}::uuid,
      ${quote(fixture.organizationId)}::uuid,
      ${quote(fixture.targetCampaignId)}::uuid,
      ${quote(fixture.targetSlotIds[index + 1])}::uuid,
      ${quote(fixture.advertiserId)}::uuid,
      ${quote(renewalOpportunityId)}::uuid,
      ${quote(fixture.membershipId)}::uuid,
      'reserved', 12500, 'USD', 'Test'
    );
    commit;
  `);
  const triggerRaceResults = await Promise.all(
    triggerRaceStatements.map((statement) => psql(statement)),
  );
  const triggerRaceWinners = triggerRaceResults.filter((result) => result.ok);
  const triggerRaceFailures = triggerRaceResults.filter((result) => !result.ok);
  if (triggerRaceWinners.length !== 1 || triggerRaceFailures.length !== 1
    || !triggerRaceFailures[0].stderr.includes("RENEWAL_PLACEMENT_ALREADY_ACTIVE")) {
    throw new Error(`renewal Placement trigger race failed: ${JSON.stringify(triggerRaceResults)}`);
  }
  await must("renewal Placement trigger race verification and cleanup", `
    do $verify$
    begin
      if (select count(*) from public.placements
          where organization_id=${quote(fixture.organizationId)}::uuid
            and opportunity_id=${quote(renewalOpportunityId)}::uuid
            and status in ('held','reserved','confirmed')) <> 1
      then raise exception 'renewal Placement trigger race left invalid state'; end if;
    end
    $verify$;
    delete from public.placements
    where organization_id=${quote(fixture.organizationId)}::uuid
      and id in (
        ${quote(fixture.triggerPlacementIds[0])}::uuid,
        ${quote(fixture.triggerPlacementIds[1])}::uuid
      );
  `);

  const opportunityReference = await must(
    "renewal reservation Opportunity lookup",
    authenticatedSql(`
      select opportunity_key, advertiser_key
      from public.get_campaign_reservation_opportunities(
        ${quote(fixture.organizationId)}::uuid,
        ${quote(fixture.targetCampaignId)}::uuid
      );
    `),
  );
  const [opportunityKey, advertiserKey] = opportunityReference.split("|");
  if (!/^cc1_[0-9a-f]{64}$/.test(opportunityKey)
    || !/^cc1_[0-9a-f]{64}$/.test(advertiserKey)) {
    throw new Error("reservation lookup did not return opaque Opportunity and Advertiser keys");
  }

  const reservationSlotIds = fixture.targetSlotIds.slice(1);
  const reservationStatements = reservationSlotIds.map((slotId, index) => `
    select * from public.reserve_campaign_slot(
      ${quote(fixture.organizationId)}::uuid,
      ${quote(slotId)}::uuid,
      ${quote(advertiserKey)},
      12500,
      ${quote(opportunityKey)},
      ${quote(fixture.reservationOperationIds[index])}::uuid
    );
  `);
  const reservationResults = await Promise.all(
    reservationStatements.map((statement) => psql(authenticatedSql(statement, true))),
  );
  const reservationWinnerIndexes = reservationResults
    .map((result, index) => result.ok ? index : -1)
    .filter((index) => index >= 0);
  const reservationFailures = reservationResults.filter((result) => !result.ok);
  if (reservationWinnerIndexes.length !== 1 || reservationFailures.length !== 1
    || !/RESERVATION_(?:OPPORTUNITY_STALE|CONCURRENT_STATE_CHANGE)/.test(
      reservationFailures[0].stderr,
    )) {
    throw new Error(`competing reservation race failed: ${JSON.stringify(reservationResults)}`);
  }
  if (reservationResults.some((result) => /deadlock detected|lock timeout/i.test(result.stderr))) {
    throw new Error(`competing reservation race hit a lock-order failure: ${JSON.stringify(reservationResults)}`);
  }

  await must("renewal reservation committed-state verification", `
    do $verify$
    begin
      if (select count(*) from public.placements
          where organization_id=${quote(fixture.organizationId)}::uuid
            and campaign_id=${quote(fixture.targetCampaignId)}::uuid
            and opportunity_id in (select opportunity_id
              from public.reservation_opportunity_operations
              where organization_id=${quote(fixture.organizationId)}::uuid)) <> 1
      then raise exception 'reservation invariant failed: Placement count'; end if;
      if (select count(*) from public.campaign_slots
          where organization_id=${quote(fixture.organizationId)}::uuid
            and campaign_id=${quote(fixture.targetCampaignId)}::uuid
            and status='reserved') <> ${generalReservationResult.ok ? 2 : 1}
        or (select count(*) from public.campaign_slots
          where organization_id=${quote(fixture.organizationId)}::uuid
            and campaign_id=${quote(fixture.targetCampaignId)}::uuid
            and status='available') <> ${generalReservationResult.ok ? 1 : 2}
      then raise exception 'reservation invariant failed: slot state'; end if;
      if (select count(*) from public.reservation_opportunity_operations
          where organization_id=${quote(fixture.organizationId)}::uuid) <> 1
      then raise exception 'reservation invariant failed: operation count'; end if;
      if not exists(select 1 from public.opportunities
          where organization_id=${quote(fixture.organizationId)}::uuid
            and renewal_source_campaign_id=${quote(fixture.campaignId)}::uuid
            and campaign_id=${quote(fixture.targetCampaignId)}::uuid
            and stage='reserved' and estimated_value_cents=12500)
      then raise exception 'reservation invariant failed: Opportunity state'; end if;
      if (select count(*) from public.audit_events
          where organization_id=${quote(fixture.organizationId)}::uuid
            and event_type='opportunity.status_changed') <> 1
      then raise exception 'reservation invariant failed: audit count'; end if;
      if not exists(select 1 from public.campaigns
          where id=${quote(fixture.campaignId)}::uuid and status='completed')
        or not exists(select 1 from public.placements
          where id=${quote(fixture.placementId)}::uuid and status='completed')
      then raise exception 'reservation invariant failed: source history changed'; end if;
    end
    $verify$;
  `);

  const reservationWinnerIndex = reservationWinnerIndexes[0];
  const reservationReplay = await psql(authenticatedSql(
    reservationStatements[reservationWinnerIndex],
  ));
  if (!reservationReplay.ok || reservationReplay.stdout.split("|").at(-1) !== "t") {
    throw new Error(`reservation exact replay failed: ${JSON.stringify(reservationReplay)}`);
  }
  const changedReservationReplay = await psql(authenticatedSql(`
    select * from public.reserve_campaign_slot(
      ${quote(fixture.organizationId)}::uuid,
      ${quote(reservationSlotIds[reservationWinnerIndex])}::uuid,
      ${quote(advertiserKey)},
      12501,
      ${quote(opportunityKey)},
      ${quote(fixture.reservationOperationIds[reservationWinnerIndex])}::uuid
    );
  `));
  if (changedReservationReplay.ok
    || !changedReservationReplay.stderr.includes("RESERVATION_OPERATION_CONFLICT")) {
    throw new Error(`reservation changed replay was not rejected: ${JSON.stringify(changedReservationReplay)}`);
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
  console.log("PASS: renewal creation and general reservation serialize without deadlock");
  console.log("PASS: exact replay is stable and changed reuse conflicts");
  console.log("PASS: direct competing renewal Placements permit one active row");
  console.log("PASS: source history and financial isolation remain intact");
  console.log("PASS: competing renewal reservation links one Placement and preserves one available slot");
  console.log("PASS: renewal reservation exact replay is stable and changed reuse conflicts");
} catch (error) {
  runError = error;
} finally {
  if (setupCommitted) {
    try {
      await must("renewal concurrency fixture cleanup", cleanupSql);
      await must("renewal concurrency fixture cleanup verification", `
        do $verify$ begin
          if exists(select 1 from public.clients where organization_id=${quote(fixture.organizationId)}::uuid)
            or exists(select 1 from public.organization_direct_mail_entitlements where organization_id=${quote(fixture.organizationId)}::uuid)
            or exists(select 1 from public.organization_client_operations_entitlements where organization_id=${quote(fixture.organizationId)}::uuid)
          then raise exception 'renewal concurrency cleanup left fixture residue'; end if;
        end $verify$;
      `);
    } catch (cleanupError) {
      runError = runError
        ? new Error(`${runError.message}; cleanup failed: ${cleanupError.message}`)
        : cleanupError;
    }
  }
}

if (runError) throw runError;
