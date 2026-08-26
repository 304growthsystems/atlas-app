import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const safeTokens = [
  "WON_SALE_ONBOARDING_ALREADY_DECIDED",
  "WON_SALE_SERVICE_HANDOFF_ALREADY_COMPLETE",
  "WON_SALE_ONBOARDING_OPERATION_CONFLICT",
  "WON_SALE_ONBOARDING_STALE_VERSION",
];

const fixture = {
  organizationId: randomUUID(),
  userId: randomUUID(),
  membershipId: randomUUID(),
  clientId: randomUUID(),
  serviceDefinitionId: randomUUID(),
  opportunityDecisionRaceId: randomUUID(),
  opportunityHandoffRaceId: randomUUID(),
  playbookId: randomUUID(),
  playbookVersionId: randomUUID(),
  obligationTemplateId: randomUUID(),
  winDecisionOperationId: randomUUID(),
  winHandoffOperationId: randomUUID(),
  decisionWinnerOperationId: randomUUID(),
  decisionLoserOperationId: randomUUID(),
  handoffDecisionOperationId: randomUUID(),
  handoffWinnerOperationId: randomUUID(),
  handoffLoserOperationId: randomUUID(),
};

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
  if (!result.ok) throw new Error(`${name}: ${token(result)}\n${result.stderr}`);
  return result.stdout;
}

function expectFailure(name, result, expectedTokens) {
  const actual = token(result);
  if (result.ok || !expectedTokens.includes(actual)) {
    throw new Error(`${name}: expected ${expectedTokens.join(" or ")}, received ${actual}`);
  }
}

async function requireReady(session, name) {
  if (!await session.ready) {
    await session.result;
    throw new Error(`${name}: leader did not reach readiness marker`);
  }
}

async function requireLockWait(applicationName, name) {
  const deadline = Date.now() + 12000;
  while (Date.now() < deadline) {
    const state = await must(`${name} lock probe`, `
      select coalesce((select wait_event_type || '|' || wait_event
        from pg_catalog.pg_stat_activity
        where application_name=${quote(applicationName)}),'missing');
    `);
    if (state.startsWith("Lock|")) return;
    await sleep(50);
  }
  throw new Error(`${name}: follower did not enter a PostgreSQL lock wait`);
}

function authenticated(sql, applicationName) {
  return `
    begin;
    set local lock_timeout='25s';
    set local statement_timeout='40s';
    ${applicationName ? `set local application_name=${quote(applicationName)};` : ""}
    set local request.jwt.claim.sub=${quote(fixture.userId)};
    set local request.jwt.claim.role='authenticated';
    set local role authenticated;
    ${sql}
    commit;
  `;
}

const setup = `
  begin;
  insert into auth.users(
    id,instance_id,aud,role,email,encrypted_password,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values (
    ${quote(fixture.userId)}::uuid,
    '00000000-0000-0000-0000-000000000000'::uuid,
    'authenticated','authenticated',
    ${quote(`won-handoff-race-${fixture.userId}@local.test`)},'x',
    '{}'::jsonb,'{}'::jsonb,now(),now()
  );
  insert into public.organizations(
    id,name,timezone,status,timezone_confirmed
  ) values (
    ${quote(fixture.organizationId)}::uuid,
    'Won Handoff Race Fixture','America/New_York','active',true
  );
  insert into public.organization_memberships(
    id,organization_id,user_id,role,status
  ) values (
    ${quote(fixture.membershipId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.userId)}::uuid,'owner','active'
  );
  insert into public.profiles(
    id,display_name,normalized_email,active_organization_id,status
  ) values (
    ${quote(fixture.userId)}::uuid,'Won Handoff Race Owner',
    ${quote(`won-handoff-race-${fixture.userId}@local.test`)},
    ${quote(fixture.organizationId)}::uuid,'active'
  );
  insert into public.clients(
    id,organization_id,name,normalized_name,status
  ) values (
    ${quote(fixture.clientId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    'Won Handoff Race Account','won handoff race account','active'
  );
  insert into public.service_definitions(
    id,organization_id,code,name,status
  ) values (
    ${quote(fixture.serviceDefinitionId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    'race_handoff','Race Handoff','active'
  );
  insert into public.general_sales_opportunities(
    id,organization_id,title,source_type,client_id,prospect_name,
    owner_membership_id,created_by_membership_id,
    stage,next_action,next_action_due_at
  ) values
    (${quote(fixture.opportunityDecisionRaceId)}::uuid,
      ${quote(fixture.organizationId)}::uuid,'Decision Race Sale','manual',
      ${quote(fixture.clientId)}::uuid,null,
      ${quote(fixture.membershipId)}::uuid,${quote(fixture.membershipId)}::uuid,
      'decision','Choose customer',now()),
    (${quote(fixture.opportunityHandoffRaceId)}::uuid,
      ${quote(fixture.organizationId)}::uuid,'Handoff Race Sale','manual',
      ${quote(fixture.clientId)}::uuid,null,
      ${quote(fixture.membershipId)}::uuid,${quote(fixture.membershipId)}::uuid,
      'decision','Choose customer',now());
  insert into public.general_sales_opportunity_service_interests(
    organization_id,opportunity_id,service_definition_id,is_primary
  ) values
    (${quote(fixture.organizationId)}::uuid,
      ${quote(fixture.opportunityDecisionRaceId)}::uuid,
      ${quote(fixture.serviceDefinitionId)}::uuid,true),
    (${quote(fixture.organizationId)}::uuid,
      ${quote(fixture.opportunityHandoffRaceId)}::uuid,
      ${quote(fixture.serviceDefinitionId)}::uuid,true);
  insert into public.service_delivery_playbooks(
    id,organization_id,service_definition_id,created_by_membership_id
  ) values (
    ${quote(fixture.playbookId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.serviceDefinitionId)}::uuid,
    ${quote(fixture.membershipId)}::uuid
  );
  insert into public.service_delivery_playbook_versions(
    id,organization_id,playbook_id,version_number,state,revision,name,
    created_by_membership_id
  ) values (
    ${quote(fixture.playbookVersionId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.playbookId)}::uuid,1,'draft',2,
    'Race Handoff Playbook',${quote(fixture.membershipId)}::uuid
  );
  select pg_catalog.set_config('atlas.service_playbook_mutation','allowed',true);
  insert into public.service_delivery_playbook_obligation_templates(
    id,organization_id,playbook_version_id,family_code,title,instructions,
    schedule_type,first_due_offset_days,completion_evidence_required,
    responsible_role,display_order
  ) values (
    ${quote(fixture.obligationTemplateId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.playbookVersionId)}::uuid,
    'kickoff','Complete kickoff',null,'one_time',0,true,'owner',1
  );
  update public.service_delivery_playbook_versions
  set state='active',revision=3,
    activated_by_membership_id=${quote(fixture.membershipId)}::uuid,
    activated_at=pg_catalog.clock_timestamp(),
    updated_at=pg_catalog.clock_timestamp()+interval '1 second'
  where id=${quote(fixture.playbookVersionId)}::uuid;
  select pg_catalog.set_config('atlas.service_playbook_mutation','',true);
  commit;
`;

const cleanup = `
  begin;
  set local session_replication_role=replica;
  do $cleanup$
  declare item record;
  begin
    for item in
      select table_schema,table_name
      from information_schema.columns
      where table_schema='public' and column_name='organization_id'
    loop
      execute pg_catalog.format(
        'delete from %I.%I where organization_id=$1',
        item.table_schema,item.table_name
      ) using ${quote(fixture.organizationId)}::uuid;
    end loop;
  end
  $cleanup$;
  delete from public.organizations
    where id=${quote(fixture.organizationId)}::uuid;
  delete from public.profiles where id=${quote(fixture.userId)}::uuid;
  delete from auth.users where id=${quote(fixture.userId)}::uuid;
  do $verify$
  declare item record; remaining bigint;
  begin
    for item in
      select table_schema,table_name
      from information_schema.columns
      where table_schema='public' and column_name='organization_id'
    loop
      execute pg_catalog.format(
        'select count(*) from %I.%I where organization_id=$1',
        item.table_schema,item.table_name
      ) into remaining using ${quote(fixture.organizationId)}::uuid;
      if remaining <> 0 then
        raise exception 'fixture residue in %.%',item.table_schema,item.table_name;
      end if;
    end loop;
  end
  $verify$;
  commit;
`;

function decisionCall(opportunityKey, operationId) {
  return `
    select outcome::text || '|' || sold_service_count::text || '|' || replayed::text
    from public.record_won_sale_onboarding_decision(
      ${quote(fixture.organizationId)}::uuid,${quote(opportunityKey)},
      ${quote(operationId)}::uuid,2,'services_confirmed',array[${quote(serviceKey)}]
    );
  `;
}

function handoffCall(operationId, firstDueOn, dueOffset = 0) {
  return `
    select service_code || '|' || client_service_status || '|' ||
      obligation_count::text || '|' || request_count::text || '|' || replayed::text
    from public.complete_won_sale_service_handoff(
      ${quote(fixture.organizationId)}::uuid,${quote(handoffOpportunityKey)},
      ${quote(serviceKey)},${quote(operationId)}::uuid,2,
      ${quote(playbookKey)},3,${quote(ownerKey)},
      ${quote(firstDueOn)}::date+${dueOffset}
    );
  `;
}

let decisionOpportunityKey;
let handoffOpportunityKey;
let serviceKey;
let playbookKey;
let ownerKey;
let setupComplete = false;

try {
  await must("Won handoff concurrency setup", setup);
  setupComplete = true;

  const locators = await must("fixture locators", `
    select pg_catalog.concat_ws('|',
      public.general_sales_opportunity_key(
        ${quote(fixture.userId)}::uuid,
        ${quote(fixture.opportunityDecisionRaceId)}::uuid,
        ${quote(fixture.organizationId)}::uuid),
      public.general_sales_opportunity_key(
        ${quote(fixture.userId)}::uuid,
        ${quote(fixture.opportunityHandoffRaceId)}::uuid,
        ${quote(fixture.organizationId)}::uuid),
      public.general_sales_service_key(
        ${quote(fixture.userId)}::uuid,
        ${quote(fixture.serviceDefinitionId)}::uuid,
        ${quote(fixture.organizationId)}::uuid),
      public.general_sales_client_key(
        ${quote(fixture.userId)}::uuid,
        ${quote(fixture.clientId)}::uuid,
        ${quote(fixture.organizationId)}::uuid),
      public.service_delivery_playbook_key(
        ${quote(fixture.userId)}::uuid,
        ${quote(fixture.playbookVersionId)}::uuid,
        ${quote(fixture.organizationId)}::uuid),
      public.service_delivery_playbook_owner_key(
        ${quote(fixture.userId)}::uuid,
        ${quote(fixture.membershipId)}::uuid,
        ${quote(fixture.organizationId)}::uuid));
  `);
  let clientKey;
  [decisionOpportunityKey, handoffOpportunityKey, serviceKey,
    clientKey, playbookKey, ownerKey] = locators.split("|");

  await must("win decision-race Opportunity", authenticated(`
    select * from public.win_general_sales_opportunity(
      ${quote(fixture.organizationId)}::uuid,${quote(decisionOpportunityKey)},
      ${quote(fixture.winDecisionOperationId)}::uuid,1,'existing_client',
      ${quote(clientKey)},null,false);
  `));
  await must("win handoff-race Opportunity", authenticated(`
    select * from public.win_general_sales_opportunity(
      ${quote(fixture.organizationId)}::uuid,${quote(handoffOpportunityKey)},
      ${quote(fixture.winHandoffOperationId)}::uuid,1,'existing_client',
      ${quote(clientKey)},null,false);
  `));

  const decisionMarker = "WON_DECISION_LEADER_LOCKED";
  const decisionLeader = startPsql(`
    begin;
    set local lock_timeout='25s'; set local statement_timeout='40s';
    select 1 from public.general_sales_opportunities
      where id=${quote(fixture.opportunityDecisionRaceId)}::uuid for update;
    select ${quote(decisionMarker)};
    select pg_catalog.pg_sleep(3);
    set local request.jwt.claim.sub=${quote(fixture.userId)};
    set local request.jwt.claim.role='authenticated'; set local role authenticated;
    ${decisionCall(decisionOpportunityKey, fixture.decisionWinnerOperationId)}
    commit;
  `, decisionMarker);
  await requireReady(decisionLeader, "decision leader");
  const decisionFollower = startPsql(authenticated(
    `select 'WON_DECISION_FOLLOWER_READY';
     ${decisionCall(decisionOpportunityKey, fixture.decisionLoserOperationId)}`,
    "atlas_won_decision_follower",
  ), "WON_DECISION_FOLLOWER_READY");
  await requireReady(decisionFollower, "decision follower");
  await requireLockWait("atlas_won_decision_follower", "decision race");
  const [decisionWinner, decisionLoser] = await Promise.all([
    decisionLeader.result, decisionFollower.result,
  ]);
  if (!decisionWinner.ok || !decisionWinner.stdout.includes("services_confirmed|1|false")) {
    throw new Error(`decision race: winner outcome mismatch\n${decisionWinner.stdout}\n${decisionWinner.stderr}`);
  }
  expectFailure("decision race loser", decisionLoser, [
    "WON_SALE_ONBOARDING_ALREADY_DECIDED",
  ]);
  const decisionEvidence = await must("decision race evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.won_sale_onboarding_decisions
       where opportunity_id=${quote(fixture.opportunityDecisionRaceId)}::uuid),
      (select count(*) from public.won_sale_onboarding_events
       where opportunity_id=${quote(fixture.opportunityDecisionRaceId)}::uuid),
      (select count(*) from public.won_sale_onboarding_operations
       where operation_id=${quote(fixture.decisionWinnerOperationId)}::uuid),
      (select count(*) from public.won_sale_onboarding_operations
       where operation_id=${quote(fixture.decisionLoserOperationId)}::uuid));
  `);
  if (decisionEvidence !== "1|1|1|0") {
    throw new Error(`decision race: evidence mismatch ${decisionEvidence}`);
  }
  const decisionReplay = await must("decision exact replay", authenticated(
    decisionCall(decisionOpportunityKey, fixture.decisionWinnerOperationId),
  ));
  if (decisionReplay !== "services_confirmed|1|true") {
    throw new Error("decision race: exact replay mismatch");
  }
  const changedDecision = await psql(authenticated(
    decisionCall(decisionOpportunityKey, fixture.decisionWinnerOperationId)
      .replace("'services_confirmed'", "'no_onboarding'")
      .replace(`array[${quote(serviceKey)}]`, "array[]::text[]"),
  ));
  expectFailure("decision changed replay", changedDecision, [
    "WON_SALE_ONBOARDING_OPERATION_CONFLICT",
  ]);
  console.log("PASS: decision race has one winner, exact replay, and zero loser evidence");

  await must("record handoff-race decision", authenticated(
    decisionCall(handoffOpportunityKey, fixture.handoffDecisionOperationId),
  ));
  const firstDueOn = await must("Organization-local first due date", `
    select public.client_service_effective_date(
      ${quote(fixture.organizationId)}::uuid,pg_catalog.statement_timestamp()
    );
  `);

  const handoffMarker = "WON_HANDOFF_LEADER_LOCKED";
  const handoffLeader = startPsql(`
    begin;
    set local lock_timeout='25s'; set local statement_timeout='45s';
    select 1 from public.general_sales_opportunities
      where id=${quote(fixture.opportunityHandoffRaceId)}::uuid for update;
    select ${quote(handoffMarker)};
    select pg_catalog.pg_sleep(3);
    set local request.jwt.claim.sub=${quote(fixture.userId)};
    set local request.jwt.claim.role='authenticated'; set local role authenticated;
    ${handoffCall(fixture.handoffWinnerOperationId, firstDueOn)}
    commit;
  `, handoffMarker);
  await requireReady(handoffLeader, "handoff leader");
  const handoffFollower = startPsql(authenticated(
    `select 'WON_HANDOFF_FOLLOWER_READY';
     ${handoffCall(fixture.handoffLoserOperationId, firstDueOn)}`,
    "atlas_won_handoff_follower",
  ), "WON_HANDOFF_FOLLOWER_READY");
  await requireReady(handoffFollower, "handoff follower");
  await requireLockWait("atlas_won_handoff_follower", "handoff race");
  const [handoffWinner, handoffLoser] = await Promise.all([
    handoffLeader.result, handoffFollower.result,
  ]);
  if (!handoffWinner.ok || !handoffWinner.stdout.includes("race_handoff|active|1|0|false")) {
    throw new Error(`handoff race: winner outcome mismatch\n${handoffWinner.stdout}\n${handoffWinner.stderr}`);
  }
  expectFailure("handoff race loser", handoffLoser, [
    "WON_SALE_SERVICE_HANDOFF_ALREADY_COMPLETE",
  ]);
  const handoffEvidence = await must("handoff race evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.won_sale_service_handoffs
       where opportunity_id=${quote(fixture.opportunityHandoffRaceId)}::uuid),
      (select count(*) from public.service_delivery_playbook_applications
       where organization_id=${quote(fixture.organizationId)}::uuid),
      (select count(*) from public.client_services
       where organization_id=${quote(fixture.organizationId)}::uuid),
      (select count(*) from public.service_obligations
       where organization_id=${quote(fixture.organizationId)}::uuid),
      (select count(*) from public.won_sale_onboarding_operations
       where operation_id=${quote(fixture.handoffWinnerOperationId)}::uuid),
      (select count(*) from public.won_sale_onboarding_operations
       where operation_id=${quote(fixture.handoffLoserOperationId)}::uuid));
  `);
  if (handoffEvidence !== "1|1|1|1|1|0") {
    throw new Error(`handoff race: residue mismatch ${handoffEvidence}`);
  }
  const handoffReplay = await must("handoff exact replay", authenticated(
    handoffCall(fixture.handoffWinnerOperationId, firstDueOn),
  ));
  if (handoffReplay !== "race_handoff|active|1|0|true") {
    throw new Error("handoff race: exact replay mismatch");
  }
  const changedHandoff = await psql(authenticated(
    handoffCall(fixture.handoffWinnerOperationId, firstDueOn, 1),
  ));
  expectFailure("handoff changed replay", changedHandoff, [
    "WON_SALE_ONBOARDING_OPERATION_CONFLICT",
  ]);
  console.log("PASS: handoff race has one winner, exact replay, and zero loser residue");
} finally {
  if (setupComplete) {
    await must("Won handoff concurrency cleanup", cleanup);
    const residue = await must("Won handoff cleanup verification", `
      select pg_catalog.concat_ws('|',
        (select count(*) from auth.users where id=${quote(fixture.userId)}::uuid),
        (select count(*) from public.profiles where id=${quote(fixture.userId)}::uuid),
        (select count(*) from public.organizations
         where id=${quote(fixture.organizationId)}::uuid),
        (select coalesce(pg_catalog.sum(item.row_count),0) from (
          select 0::bigint as row_count
        ) item));
    `);
    if (residue !== "0|0|0|0") {
      throw new Error(`Won handoff cleanup left fixture residue: ${residue}`);
    }
    console.log("PASS: Won handoff concurrency fixture cleanup verified");
  }
}
