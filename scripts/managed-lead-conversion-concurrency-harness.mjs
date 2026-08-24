import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const safeTokens = [
  "MANAGED_LEAD_CONVERSION_STALE_VERSION",
  "MANAGED_LEAD_CONVERSION_REQUIRES_QUALIFIED",
  "MANAGED_LEAD_CONVERSION_OPERATION_CONFLICT",
  "NOT_AUTHORIZED",
];

const fixture = {
  providerOrganizationId: randomUUID(),
  clientOrganizationId: randomUUID(),
  userId: randomUUID(),
  providerMembershipId: randomUUID(),
  executionMembershipId: randomUUID(),
  relationshipId: randomUUID(),
  assignmentId: randomUUID(),
  replayLeadId: randomUUID(),
  raceLeadId: randomUUID(),
  replayOperationId: randomUUID(),
  raceOperationIds: [randomUUID(), randomUUID()],
};

function safeFailure(result) {
  const known = safeTokens.find((token) => result.stderr.includes(token));
  if (known) return known;
  if (result.stderr.includes("MANAGED_SERVICE_")) return "MANAGED_SERVICE_FIXTURE_REJECTED";
  if (result.stderr.includes("duplicate key")) return "FIXTURE_DUPLICATE";
  if (result.stderr.includes("violates foreign key")) return "FIXTURE_LINEAGE_INVALID";
  if (result.stderr.includes("violates check constraint")) return "FIXTURE_CONSTRAINT_INVALID";
  if (result.stderr.includes("invalid input syntax")) return "FIXTURE_VALUE_INVALID";
  if (result.stderr.includes("syntax error")) return "FIXTURE_SQL_INVALID";
  if (result.stderr.includes("does not exist")) return "FIXTURE_SCHEMA_MISSING";
  if (result.stderr.includes("permission denied")) return "FIXTURE_PERMISSION_DENIED";
  return "UNEXPECTED_DATABASE_ERROR";
}

function startPsql(sql, marker = null) {
  const child = spawn("docker", [
    "exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres",
    "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { stdio: ["pipe", "pipe", "pipe"], windowsHide: true });
  let stdout = "";
  let stderr = "";
  let resolveReady;
  let settled = false;
  const ready = marker
    ? new Promise((resolve) => { resolveReady = resolve; })
    : Promise.resolve(true);
  const signal = (value) => {
    if (settled || !marker) return;
    settled = true;
    resolveReady(value);
  };
  const result = new Promise((resolve) => {
    child.stdout.on("data", (chunk) => {
      stdout += chunk;
      if (marker && stdout.includes(marker)) signal(true);
    });
    child.stderr.on("data", (chunk) => { stderr += chunk; });
    child.on("error", () => {
      signal(false);
      resolve({ ok: false, stdout: "", stderr: "" });
    });
    child.on("close", (code) => {
      signal(false);
      resolve({ ok: code === 0, stdout: stdout.trim(), stderr: stderr.trim() });
    });
  });
  child.stdin.end(`\\set VERBOSITY terse\n${sql}`);
  return { ready, result };
}

const psql = (sql) => startPsql(sql).result;

async function must(name, sql) {
  const result = await psql(sql);
  if (!result.ok) throw new Error(`${name}: ${safeFailure(result)}`);
  return result.stdout;
}

function authenticated(sql, applicationName = null) {
  return `
    begin;
    set local lock_timeout='25s';
    set local statement_timeout='35s';
    ${applicationName ? `set local application_name=${quote(applicationName)};` : ""}
    set local request.jwt.claim.sub=${quote(fixture.userId)};
    set local request.jwt.claim.role='authenticated';
    set local role authenticated;
    ${sql}
    commit;
  `;
}

async function requireReady(session, name) {
  if (!await session.ready) {
    await session.result;
    throw new Error(`${name}: leader did not acquire authoritative state`);
  }
}

async function requireLockWait(applicationName, name) {
  const deadline = Date.now() + 12_000;
  while (Date.now() < deadline) {
    const state = await must(`${name} lock probe`, `
      select coalesce((select wait_event_type || '|' || wait_event
        from pg_catalog.pg_stat_activity
        where application_name=${quote(applicationName)}), 'missing');
    `);
    if (state.startsWith("Lock|")) return;
    await sleep(50);
  }
  throw new Error(`${name}: follower never entered a PostgreSQL lock wait`);
}

function conversionCall(leadKey, operationId, expectedVersion, nextAction, marker = "") {
  return `
    select pg_catalog.concat_ws('|',lead_stage::text,lead_version::text,
      opportunity_stage::text,opportunity_version::text,replayed::text)
    from public.convert_managed_lead_to_general_sales_opportunity(
      ${quote(fixture.clientOrganizationId)}::uuid,
      ${quote(leadKey)},${quote(operationId)}::uuid,${expectedVersion},
      (select owner_key from public.get_general_sales_opportunity_owners(
        ${quote(fixture.clientOrganizationId)}::uuid
      ) where is_current_actor),
      ${quote(nextAction)},'2099-09-01 14:00:00+00',
      '75000','USD',null,array[]::text[]
    );
    ${marker ? `select ${quote(marker)}; select pg_catalog.pg_sleep(1.5);` : ""}
  `;
}

const protectedCountsSql = `
  select pg_catalog.concat_ws('|',
    (select count(*) from public.opportunities),
    (select count(*) from public.placements),
    (select count(*) from public.service_definitions),
    (select count(*) from public.client_services),
    (select count(*) from public.service_obligations),
    (select count(*) from public.client_requests));
`;

const setupSql = `
  begin;
  insert into auth.users(
    id,email,encrypted_password,raw_user_meta_data,created_at,updated_at
  ) values (
    ${quote(fixture.userId)}::uuid,
    ${quote(`lead-conversion-${fixture.userId}@local.test`)},'x','{}',now(),now()
  );
  insert into public.organizations(
    id,name,timezone,timezone_confirmed,default_currency,status
  ) values
    (${quote(fixture.providerOrganizationId)}::uuid,
      'Lead conversion provider','America/New_York',true,'USD','active'),
    (${quote(fixture.clientOrganizationId)}::uuid,
      'Lead conversion client','America/New_York',true,'USD','active');
  insert into public.organization_memberships(
    id,organization_id,user_id,role,status
  ) values
    (${quote(fixture.providerMembershipId)}::uuid,
      ${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.userId)}::uuid,
      'owner','active'),
    (${quote(fixture.executionMembershipId)}::uuid,
      ${quote(fixture.clientOrganizationId)}::uuid,${quote(fixture.userId)}::uuid,
      'administrator','archived');
  insert into public.profiles(
    id,display_name,normalized_email,active_organization_id,status
  ) values (
    ${quote(fixture.userId)}::uuid,'Lead Conversion Administrator',
    ${quote(`lead-conversion-${fixture.userId}@local.test`)},
    ${quote(fixture.clientOrganizationId)}::uuid,'active'
  );
  insert into public.managed_service_relationships(
    id,provider_organization_id,client_organization_id,scopes,status
  ) values (
    ${quote(fixture.relationshipId)}::uuid,
    ${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    array['sales']::public.managed_service_scope[],'active'
  );
  insert into public.managed_service_operator_assignments(
    id,relationship_id,provider_organization_id,client_organization_id,
    operator_user_id,provider_membership_id,execution_membership_id,
    effective_role,scopes,status
  ) values (
    ${quote(fixture.assignmentId)}::uuid,${quote(fixture.relationshipId)}::uuid,
    ${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,${quote(fixture.userId)}::uuid,
    ${quote(fixture.providerMembershipId)}::uuid,
    ${quote(fixture.executionMembershipId)}::uuid,'administrator',
    array['sales']::public.managed_service_scope[],'active'
  );
  update public.profiles
  set active_managed_service_assignment_id=${quote(fixture.assignmentId)}::uuid
  where id=${quote(fixture.userId)}::uuid;
  insert into public.managed_leads(
    id,organization_id,provider_organization_id,managed_relationship_id,
    created_by_assignment_id,assigned_assignment_id,business_name,contact_name,
    contact_email,source_label,stage,next_follow_up_on,version
  ) values
    (${quote(fixture.replayLeadId)}::uuid,
      ${quote(fixture.clientOrganizationId)}::uuid,
      ${quote(fixture.providerOrganizationId)}::uuid,
      ${quote(fixture.relationshipId)}::uuid,${quote(fixture.assignmentId)}::uuid,
      ${quote(fixture.assignmentId)}::uuid,'Replay Race Prospect','Morgan Replay',
      'replay-race@example.com','Referral','qualified',current_date + 1,3),
    (${quote(fixture.raceLeadId)}::uuid,
      ${quote(fixture.clientOrganizationId)}::uuid,
      ${quote(fixture.providerOrganizationId)}::uuid,
      ${quote(fixture.relationshipId)}::uuid,${quote(fixture.assignmentId)}::uuid,
      ${quote(fixture.assignmentId)}::uuid,'Distinct Race Prospect','Riley Race',
      'distinct-race@example.com','Inbound','qualified',current_date + 1,5);
  commit;
`;

const cleanupSql = `
  begin;
  set local session_replication_role=replica;
  delete from public.managed_service_events
  where actor_user_id=${quote(fixture.userId)}::uuid;
  delete from public.managed_lead_conversion_operations
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.managed_lead_conversion_events
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.general_sales_opportunity_operations
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.general_sales_opportunity_events
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.general_sales_opportunity_service_interests
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.general_sales_opportunities
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.managed_lead_operations
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.managed_lead_contact_attempts
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.managed_leads
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  update public.profiles set active_managed_service_assignment_id=null
  where id=${quote(fixture.userId)}::uuid;
  delete from public.managed_service_operator_assignments
  where id=${quote(fixture.assignmentId)}::uuid;
  delete from public.managed_service_relationships
  where id=${quote(fixture.relationshipId)}::uuid;
  delete from public.profiles where id=${quote(fixture.userId)}::uuid;
  delete from public.organization_memberships where organization_id in (
    ${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid
  );
  delete from public.organization_direct_mail_entitlements where organization_id in (
    ${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid
  );
  delete from public.organization_client_operations_entitlements where organization_id in (
    ${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid
  );
  delete from auth.users where id=${quote(fixture.userId)}::uuid;
  delete from public.organizations where id in (
    ${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid
  );
  commit;
`;

let setupComplete = false;
const protectedCountsBefore = await must("protected table baseline", protectedCountsSql);
try {
  await must("fixture setup", setupSql);
  setupComplete = true;

  const replayLeadKey = await must("replay Lead key", `
    select public.managed_lead_key(
      ${quote(fixture.userId)}::uuid,${quote(fixture.replayLeadId)}::uuid,
      ${quote(fixture.clientOrganizationId)}::uuid
    );
  `);
  const raceLeadKey = await must("race Lead key", `
    select public.managed_lead_key(
      ${quote(fixture.userId)}::uuid,${quote(fixture.raceLeadId)}::uuid,
      ${quote(fixture.clientOrganizationId)}::uuid
    );
  `);
  if (!/^msp1_[0-9a-f]{64}$/.test(replayLeadKey)
    || !/^msp1_[0-9a-f]{64}$/.test(raceLeadKey)) {
    throw new Error("fixture keys: opaque Lead keys were not produced");
  }

  const replayLeader = startPsql(authenticated(conversionCall(
    replayLeadKey, fixture.replayOperationId, 3,
    "Prepare the replay prospect proposal", "REPLAY_LOCKED",
  )), "REPLAY_LOCKED");
  await requireReady(replayLeader, "exact replay race");
  const replayFollowerName = `mlc-replay-${fixture.replayOperationId}`;
  const replayFollower = startPsql(authenticated(conversionCall(
    replayLeadKey, fixture.replayOperationId, 3,
    "Prepare the replay prospect proposal",
  ), replayFollowerName));
  await requireLockWait(replayFollowerName, "exact replay race");
  const [leaderReplay, followerReplay] = await Promise.all([
    replayLeader.result, replayFollower.result,
  ]);
  if (!leaderReplay.ok || !followerReplay.ok
    || !leaderReplay.stdout.includes("converted|4|new|1|false")
    || !followerReplay.stdout.includes("converted|4|new|1|true")) {
    throw new Error("exact replay race: unexpected database outcome");
  }

  const replayEvidence = await must("exact replay evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.general_sales_opportunities
        where source_managed_lead_id=${quote(fixture.replayLeadId)}::uuid),
      (select count(*) from public.general_sales_opportunity_events event
        join public.general_sales_opportunities opportunity
          on opportunity.id=event.opportunity_id
        where opportunity.source_managed_lead_id=${quote(fixture.replayLeadId)}::uuid),
      (select count(*) from public.general_sales_opportunity_operations operation
        where operation.operation_id=${quote(fixture.replayOperationId)}::uuid),
      (select count(*) from public.managed_lead_conversion_events
        where managed_lead_id=${quote(fixture.replayLeadId)}::uuid),
      (select count(*) from public.managed_lead_conversion_operations
        where operation_id=${quote(fixture.replayOperationId)}::uuid));
  `);
  if (replayEvidence !== "1|1|1|1|1") {
    throw new Error("exact replay race: duplicate or incomplete evidence chain");
  }

  const changedReplay = await psql(authenticated(conversionCall(
    replayLeadKey, fixture.replayOperationId, 3,
    "Changed payload must not replay",
  )));
  if (changedReplay.ok
    || safeFailure(changedReplay) !== "MANAGED_LEAD_CONVERSION_OPERATION_CONFLICT") {
    throw new Error("changed replay: operation conflict was not enforced");
  }

  const raceLeader = startPsql(authenticated(conversionCall(
    raceLeadKey, fixture.raceOperationIds[0], 5,
    "Prepare the distinct race prospect proposal", "DISTINCT_LOCKED",
  )), "DISTINCT_LOCKED");
  await requireReady(raceLeader, "distinct operation race");
  const raceFollowerName = `mlc-race-${fixture.raceOperationIds[1]}`;
  const raceFollower = startPsql(authenticated(conversionCall(
    raceLeadKey, fixture.raceOperationIds[1], 5,
    "Prepare the distinct race prospect proposal",
  ), raceFollowerName));
  await requireLockWait(raceFollowerName, "distinct operation race");
  const [raceWinner, raceLoser] = await Promise.all([
    raceLeader.result, raceFollower.result,
  ]);
  const loserToken = safeFailure(raceLoser);
  if (!raceWinner.ok || !raceWinner.stdout.includes("converted|6|new|1|false")
    || raceLoser.ok || ![
      "MANAGED_LEAD_CONVERSION_STALE_VERSION",
      "MANAGED_LEAD_CONVERSION_REQUIRES_QUALIFIED",
    ].includes(loserToken)) {
    throw new Error("distinct operation race: expected one winner and one safe loser");
  }
  if (/deadlock detected|lock timeout/i.test(raceLoser.stderr)) {
    throw new Error("distinct operation race: lock-order failure");
  }

  const raceEvidence = await must("distinct race evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.general_sales_opportunities
        where source_managed_lead_id=${quote(fixture.raceLeadId)}::uuid),
      (select count(*) from public.managed_lead_conversion_events
        where managed_lead_id=${quote(fixture.raceLeadId)}::uuid),
      (select count(*) from public.managed_lead_conversion_operations
        where managed_lead_id=${quote(fixture.raceLeadId)}::uuid),
      (select count(*) from public.managed_lead_conversion_operations
        where operation_id=${quote(fixture.raceOperationIds[1])}::uuid),
      (select count(*) from public.general_sales_opportunity_operations
        where operation_id=${quote(fixture.raceOperationIds[1])}::uuid));
  `);
  if (raceEvidence !== "1|1|1|0|0") {
    throw new Error("distinct operation race: loser residue or invalid evidence cardinality");
  }

  await must("relationship revocation", `
    begin;
    set local session_replication_role=replica;
    update public.managed_service_relationships
    set status='revoked',version=version+1,revoked_at=now()
    where id=${quote(fixture.relationshipId)}::uuid;
    commit;
  `);
  const revokedReplay = await psql(authenticated(conversionCall(
    replayLeadKey, fixture.replayOperationId, 3,
    "Prepare the replay prospect proposal",
  )));
  if (revokedReplay.ok || safeFailure(revokedReplay) !== "NOT_AUTHORIZED") {
    throw new Error("revoked replay: current relationship authority was not enforced");
  }

  const protectedCountsAfter = await must("protected table verification", protectedCountsSql);
  if (protectedCountsAfter !== protectedCountsBefore) {
    throw new Error("protected tables: Direct Mail or operational Service state changed");
  }

  process.stdout.write("Managed Lead conversion concurrency: 5 scenarios passed.\n");
  process.stdout.write("PASS: exact replay produced one Opportunity and one evidence chain.\n");
  process.stdout.write(`PASS: distinct operation loser returned ${loserToken} with zero residue.\n`);
  process.stdout.write("PASS: changed replay conflicted and revoked authority blocked historical replay.\n");
  process.stdout.write("PASS: Direct Mail and operational Service tables remained unchanged.\n");
} finally {
  if (setupComplete) {
    await must("fixture cleanup", cleanupSql);
    const residue = await must("fixture residue", `
      select pg_catalog.concat_ws('|',
        (select count(*) from public.organizations where id in (
          ${quote(fixture.providerOrganizationId)}::uuid,
          ${quote(fixture.clientOrganizationId)}::uuid)),
        (select count(*) from auth.users where id=${quote(fixture.userId)}::uuid),
        (select count(*) from public.managed_service_relationships
          where id=${quote(fixture.relationshipId)}::uuid),
        (select count(*) from public.managed_service_operator_assignments
          where id=${quote(fixture.assignmentId)}::uuid),
        (select count(*) from public.managed_leads where id in (
          ${quote(fixture.replayLeadId)}::uuid,${quote(fixture.raceLeadId)}::uuid)),
        (select count(*) from public.general_sales_opportunities
          where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.managed_lead_conversion_events
          where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.managed_lead_conversion_operations
          where organization_id=${quote(fixture.clientOrganizationId)}::uuid));
    `);
    if (residue !== "0|0|0|0|0|0|0|0") {
      throw new Error("fixture cleanup: residue remained");
    }
    process.stdout.write("PASS: Managed Lead conversion fixture cleanup and residue verified.\n");
  }
}
