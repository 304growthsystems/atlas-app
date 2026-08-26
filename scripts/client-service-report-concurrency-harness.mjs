import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const uuidSql = (values) => values.map((value) => `${quote(value)}::uuid`).join(",");
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const safeTokens = [
  "CLIENT_SERVICE_REPORT_STALE_REVISION",
  "CLIENT_SERVICE_REPORT_OPERATION_CONFLICT",
  "CLIENT_SERVICE_REPORT_INCOMPLETE",
  "NOT_AUTHORIZED",
];

const fixture = {
  providerOrganizationId: randomUUID(),
  clientOrganizationId: randomUUID(),
  providerUserId: randomUUID(),
  clientOwnerUserId: randomUUID(),
  providerMembershipId: randomUUID(),
  clientOwnerMembershipId: randomUUID(),
  executionMembershipId: randomUUID(),
  relationshipId: randomUUID(),
  assignmentId: randomUUID(),
  serviceDefinitionId: randomUUID(),
  clientId: randomUUID(),
  clientServiceId: randomUUID(),
  clientServiceEventId: randomUUID(),
  obligationId: randomUUID(),
  obligationEventId: randomUUID(),
  occurrenceId: randomUUID(),
  resolutionId: randomUUID(),
  winnerOperationId: randomUUID(),
  loserOperationId: randomUUID(),
};

const userIds = [fixture.providerUserId, fixture.clientOwnerUserId];
const organizationIds = [fixture.providerOrganizationId, fixture.clientOrganizationId];

function token(result) {
  return safeTokens.find((candidate) => result.stderr.includes(candidate))
    ?? "UNEXPECTED_DATABASE_ERROR";
}

function startPsql(sql, readinessMarker) {
  const child = spawn("docker", [
    "exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres",
    "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { stdio: ["pipe", "pipe", "pipe"], windowsHide: true });
  let stdout = "";
  let stderr = "";
  let resolveReady;
  let readySettled = false;
  const ready = readinessMarker
    ? new Promise((resolve) => { resolveReady = resolve; })
    : Promise.resolve(true);
  const signalReady = (value) => {
    if (readySettled || !readinessMarker) return;
    readySettled = true;
    resolveReady(value);
  };
  const result = new Promise((resolve) => {
    child.stdout.on("data", (chunk) => {
      stdout += chunk;
      if (readinessMarker && stdout.includes(readinessMarker)) signalReady(true);
    });
    child.stderr.on("data", (chunk) => { stderr += chunk; });
    child.on("error", () => {
      signalReady(false);
      resolve({ ok: false, stdout: "", stderr: "" });
    });
    child.on("close", (code) => {
      signalReady(false);
      resolve({ ok: code === 0, stdout: stdout.trim(), stderr: stderr.trim() });
    });
  });
  child.stdin.end(`\\set VERBOSITY terse\n${sql}`);
  return { ready, result };
}

const psql = (sql) => startPsql(sql).result;

async function must(name, sql) {
  const result = await psql(sql);
  if (!result.ok) throw new Error(`${name}: ${token(result)}`);
  return result.stdout;
}

function authenticated(userId, sql, applicationName) {
  return `
    begin;
    set local lock_timeout='25s';
    set local statement_timeout='35s';
    ${applicationName ? `set local application_name=${quote(applicationName)};` : ""}
    set local request.jwt.claim.sub=${quote(userId)};
    set local request.jwt.claim.role='authenticated';
    set local role authenticated;
    ${sql}
    commit;
  `;
}

async function requireReady(session, name) {
  if (!await session.ready) {
    await session.result;
    throw new Error(`${name}: session did not reach its readiness marker`);
  }
}

async function requireLockWait(applicationName) {
  const deadline = Date.now() + 12000;
  while (Date.now() < deadline) {
    const state = await must("finalization lock probe", `
      select coalesce((select wait_event_type || '|' || wait_event
        from pg_catalog.pg_stat_activity
        where application_name=${quote(applicationName)}),'missing');
    `);
    if (state.startsWith("Lock|")) return;
    await sleep(50);
  }
  throw new Error("concurrent finalization: follower did not enter a lock wait");
}

function expectFailure(name, result, expected) {
  const actual = token(result);
  if (result.ok || actual !== expected) {
    throw new Error(`${name}: expected ${expected}, received ${actual}`);
  }
}

const setup = `
  begin;
  insert into auth.users(
    id,instance_id,aud,role,email,encrypted_password,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values
    (${quote(fixture.providerUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`report-race-provider-${fixture.providerUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now()),
    (${quote(fixture.clientOwnerUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`report-race-owner-${fixture.clientOwnerUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now());
  insert into public.organizations(id,name,timezone,status,timezone_confirmed) values
    (${quote(fixture.providerOrganizationId)}::uuid,'Report Race Provider',
      'America/New_York','active',true),
    (${quote(fixture.clientOrganizationId)}::uuid,'Report Race Client',
      'America/New_York','active',true);
  insert into public.profiles(
    id,display_name,normalized_email,active_organization_id,status
  ) values
    (${quote(fixture.providerUserId)}::uuid,'Report Race Provider',
      ${quote(`report-race-provider-${fixture.providerUserId}@local.test`)},
      ${quote(fixture.clientOrganizationId)}::uuid,'active'),
    (${quote(fixture.clientOwnerUserId)}::uuid,'Report Race Owner',
      ${quote(`report-race-owner-${fixture.clientOwnerUserId}@local.test`)},
      ${quote(fixture.clientOrganizationId)}::uuid,'active');
  insert into public.organization_memberships(
    id,organization_id,user_id,role,status
  ) values
    (${quote(fixture.providerMembershipId)}::uuid,
      ${quote(fixture.providerOrganizationId)}::uuid,
      ${quote(fixture.providerUserId)}::uuid,'owner','active'),
    (${quote(fixture.clientOwnerMembershipId)}::uuid,
      ${quote(fixture.clientOrganizationId)}::uuid,
      ${quote(fixture.clientOwnerUserId)}::uuid,'owner','active'),
    (${quote(fixture.executionMembershipId)}::uuid,
      ${quote(fixture.clientOrganizationId)}::uuid,
      ${quote(fixture.providerUserId)}::uuid,'administrator','archived');
  insert into public.organization_client_operations_entitlements(organization_id,enabled)
  values (${quote(fixture.clientOrganizationId)}::uuid,true)
  on conflict (organization_id) do update set enabled=excluded.enabled;
  insert into public.managed_service_relationships(
    id,provider_organization_id,client_organization_id,scopes,status
  ) values (${quote(fixture.relationshipId)}::uuid,
    ${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    array['client_core','client_requests','reporting','service_delivery']
      ::public.managed_service_scope[],'active');
  insert into public.managed_service_operator_assignments(
    id,relationship_id,provider_organization_id,client_organization_id,
    operator_user_id,provider_membership_id,execution_membership_id,
    effective_role,scopes,status
  ) values (${quote(fixture.assignmentId)}::uuid,
    ${quote(fixture.relationshipId)}::uuid,
    ${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    ${quote(fixture.providerUserId)}::uuid,
    ${quote(fixture.providerMembershipId)}::uuid,
    ${quote(fixture.executionMembershipId)}::uuid,'administrator',
    array['client_core','client_requests','reporting','service_delivery']
      ::public.managed_service_scope[],'active');
  update public.profiles
  set active_managed_service_assignment_id=${quote(fixture.assignmentId)}::uuid
  where id=${quote(fixture.providerUserId)}::uuid;
  insert into public.service_definitions(id,organization_id,code,name,status)
  values (${quote(fixture.serviceDefinitionId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    'report_race','Report Race Service','active');
  insert into public.clients(
    id,organization_id,name,normalized_name,status,primary_account_owner_membership_id
  ) values (${quote(fixture.clientId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    'Report Race Account','report race account','active',
    ${quote(fixture.clientOwnerMembershipId)}::uuid);
  insert into public.client_services(
    id,organization_id,client_id,service_definition_id,status,
    primary_owner_membership_id,started_on
  ) values (${quote(fixture.clientServiceId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,${quote(fixture.clientId)}::uuid,
    ${quote(fixture.serviceDefinitionId)}::uuid,'active',
    ${quote(fixture.clientOwnerMembershipId)}::uuid,
    pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date-30);
  insert into public.client_service_events(
    id,organization_id,client_service_id,actor_membership_id,
    event_type,new_values,created_at
  ) values (${quote(fixture.clientServiceEventId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    ${quote(fixture.clientServiceId)}::uuid,
    ${quote(fixture.clientOwnerMembershipId)}::uuid,'activated','{"status":"active"}',
    (pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date-20)
      ::timestamp at time zone 'America/New_York');
  insert into public.service_obligations(
    id,organization_id,client_service_id,code,title,status,schedule_type,anchor_on
  ) values (${quote(fixture.obligationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    ${quote(fixture.clientServiceId)}::uuid,'report_once','Report Once',
    'active','one_time',
    pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date-2);
  insert into public.service_obligation_events(
    id,organization_id,service_obligation_id,actor_membership_id,
    event_type,new_values,created_at
  ) values (${quote(fixture.obligationEventId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,${quote(fixture.obligationId)}::uuid,
    ${quote(fixture.clientOwnerMembershipId)}::uuid,'activated','{"status":"active"}',
    (pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date-10)
      ::timestamp at time zone 'America/New_York');
  insert into public.service_obligation_occurrences(
    id,organization_id,service_obligation_id,client_service_id,scheduled_on,status,
    obligation_code_snapshot,obligation_title_snapshot,schedule_type_snapshot,
    anchor_on_snapshot,satisfied_at
  ) values (${quote(fixture.occurrenceId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,${quote(fixture.obligationId)}::uuid,
    ${quote(fixture.clientServiceId)}::uuid,
    pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date-2,
    'satisfied','report_once','Report Once','one_time',
    pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date-2,
    (pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date-2)
      ::timestamp at time zone 'America/New_York');
  insert into public.service_occurrence_resolution_evidence(
    id,organization_id,occurrence_id,actor_membership_id,
    resolution_type,summary,created_at
  ) values (${quote(fixture.resolutionId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,${quote(fixture.occurrenceId)}::uuid,
    ${quote(fixture.clientOwnerMembershipId)}::uuid,'manual_completion',
    'Completed for the report race.',
    pg_catalog.transaction_timestamp());
  commit;
`;

const cleanup = `
  begin;
  set local session_replication_role=replica;
  delete from public.client_service_report_operations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_service_report_events
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_service_report_snapshots
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_service_reports
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_occurrence_resolution_evidence
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_occurrence_operation_results
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_occurrence_operations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_obligation_occurrences
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_obligation_operations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_obligation_events
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_obligations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_service_operations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_service_events
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_services
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_definition_operations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_definition_events
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_definitions where id=${quote(fixture.serviceDefinitionId)}::uuid;
  delete from public.profiles where id in (${uuidSql(userIds)});
  delete from public.managed_service_control_operations
    where relationship_id=${quote(fixture.relationshipId)}::uuid;
  delete from public.managed_service_events
    where relationship_id=${quote(fixture.relationshipId)}::uuid;
  delete from public.managed_service_operator_assignments
    where id=${quote(fixture.assignmentId)}::uuid;
  delete from public.managed_service_relationships
    where id=${quote(fixture.relationshipId)}::uuid;
  delete from public.clients where id=${quote(fixture.clientId)}::uuid;
  delete from public.organization_memberships where user_id in (${uuidSql(userIds)});
  delete from public.organization_direct_mail_entitlements
    where organization_id in (${uuidSql(organizationIds)});
  delete from public.organization_client_operations_entitlements
    where organization_id in (${uuidSql(organizationIds)});
  delete from public.organizations where id in (${uuidSql(organizationIds)});
  delete from auth.users where id in (${uuidSql(userIds)});
  commit;
`;

function finalizeCall(serviceKey, operationId, expectedRevision, summary = "Delivery reviewed.") {
  return `
    select report_revision::text || '|' || operator_summary_text || '|' ||
      operator_priorities_text || '|' || replayed::text
    from public.finalize_client_service_report(
      ${quote(fixture.clientOrganizationId)}::uuid,${quote(serviceKey)},
      pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date-7,
      pg_catalog.timezone('America/New_York',pg_catalog.statement_timestamp())::date,
      100,${quote(summary)},'Continue routine monitoring.',${expectedRevision},
      ${quote(operationId)}::uuid
    );
  `;
}

let setupComplete = false;
try {
  await must("report concurrency setup", setup);
  setupComplete = true;
  const serviceKey = await must("report target key", authenticated(
    fixture.providerUserId,
    `select client_service_key from public.get_client_service_reporting_options(
       ${quote(fixture.clientOrganizationId)}::uuid,100
     ) where service_code='report_race';`,
  ));

  const leaderMarker = "REPORT_FINALIZATION_LEADER_LOCKED";
  const leader = startPsql(`
    begin;
    set local lock_timeout='25s'; set local statement_timeout='35s';
    select pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
      'atlas_client_service_report:' || ${quote(fixture.clientOrganizationId)} || ':' ||
      ${quote(fixture.clientServiceId)},0
    ));
    select ${quote(leaderMarker)};
    select pg_catalog.pg_sleep(3);
    set local request.jwt.claim.sub=${quote(fixture.providerUserId)};
    set local request.jwt.claim.role='authenticated'; set local role authenticated;
    ${finalizeCall(serviceKey, fixture.winnerOperationId, 0)}
    commit;
  `, leaderMarker);
  await requireReady(leader, "finalization leader");

  const followerMarker = "REPORT_FINALIZATION_FOLLOWER_READY";
  const follower = startPsql(authenticated(
    fixture.providerUserId,
    `select ${quote(followerMarker)};
     ${finalizeCall(serviceKey, fixture.loserOperationId, 0)}`,
    "atlas_report_finalization_follower",
  ), followerMarker);
  await requireReady(follower, "finalization follower");
  await requireLockWait("atlas_report_finalization_follower");

  const [winner, loser] = await Promise.all([leader.result, follower.result]);
  if (!winner.ok || !winner.stdout.includes(
    "1|Delivery reviewed.|Continue routine monitoring.|false"
  )) {
    throw new Error("concurrent finalization: winner outcome mismatch");
  }
  expectFailure(
    "concurrent finalization loser", loser, "CLIENT_SERVICE_REPORT_STALE_REVISION",
  );

  const evidence = await must("finalization evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.client_service_reports
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.client_service_report_snapshots
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.client_service_report_events
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.client_service_report_operations
       where operation_id=${quote(fixture.winnerOperationId)}::uuid),
      (select count(*) from public.client_service_report_operations
       where operation_id=${quote(fixture.loserOperationId)}::uuid),
      (select sales_source_applicable::text
       from public.client_service_report_snapshots
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select sales_source_complete::text
       from public.client_service_report_snapshots
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select onboarding_source_applicable::text
       from public.client_service_report_snapshots
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select onboarding_source_complete::text
       from public.client_service_report_snapshots
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select sold_service_confirmed_count::text
       from public.client_service_report_snapshots
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid));
  `);
  if (evidence !== "1|1|1|1|0|false|true|true|true|0") {
    throw new Error(`concurrent finalization: evidence mismatch ${evidence}`);
  }

  const replay = await must("exact finalization replay", authenticated(
    fixture.providerUserId,
    finalizeCall(serviceKey, fixture.winnerOperationId, 0),
  ));
  if (replay !== "1|Delivery reviewed.|Continue routine monitoring.|true") {
    throw new Error("concurrent finalization: exact replay mismatch");
  }
  const changedReplay = await psql(authenticated(
    fixture.providerUserId,
    finalizeCall(serviceKey, fixture.winnerOperationId, 0, "Changed review."),
  ));
  expectFailure(
    "changed finalization replay", changedReplay,
    "CLIENT_SERVICE_REPORT_OPERATION_CONFLICT",
  );
  console.log(
    "PASS: concurrent report finalization has one winner, stale loser, exact replay, and zero loser residue",
  );
} finally {
  if (setupComplete) {
    await must("report concurrency cleanup", cleanup);
    const residue = await must("report concurrency cleanup verification", `
      select pg_catalog.concat_ws('|',
        (select count(*) from auth.users where id in (${uuidSql(userIds)})),
        (select count(*) from public.profiles where id in (${uuidSql(userIds)})),
        (select count(*) from public.organizations where id in (${uuidSql(organizationIds)})),
        (select count(*) from public.organization_memberships where user_id in (${uuidSql(userIds)})),
        (select count(*) from public.client_service_reports
         where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.client_service_report_snapshots
         where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.client_services where id=${quote(fixture.clientServiceId)}::uuid),
        (select count(*) from public.service_obligations where id=${quote(fixture.obligationId)}::uuid),
        (select count(*) from public.managed_service_relationships
         where id=${quote(fixture.relationshipId)}::uuid));
    `);
    if (residue !== "0|0|0|0|0|0|0|0|0") {
      throw new Error(`report concurrency cleanup left fixture residue: ${residue}`);
    }
    console.log("PASS: Client Service Reporting concurrency fixture cleanup verified");
  }
}
