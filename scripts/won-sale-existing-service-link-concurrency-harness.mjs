import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const fixture = {
  organizationId: randomUUID(), userId: randomUUID(), membershipId: randomUUID(),
  clientId: randomUUID(), serviceId: randomUUID(), clientServiceId: randomUUID(),
  obligationId: randomUUID(), opportunityId: randomUUID(), opportunityEventId: randomUUID(),
  linkageId: randomUUID(), decisionId: randomUUID(), operationId: randomUUID(),
};
let opportunityKey = "";
let serviceKey = "";
let clientServiceKey = "";

function startPsql(sql, marker) {
  const child = spawn("docker", ["exec", "-i", container, "psql", "-U", "postgres",
    "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq"],
  { stdio: ["pipe", "pipe", "pipe"], windowsHide: true });
  let stdout = "";
  let stderr = "";
  let resolveReady;
  const ready = marker ? new Promise((resolve) => { resolveReady = resolve; }) : Promise.resolve(true);
  let settled = false;
  const signal = (value) => { if (!settled && marker) { settled = true; resolveReady(value); } };
  child.stdout.on("data", (chunk) => {
    stdout += chunk;
    if (marker && stdout.includes(marker)) signal(true);
  });
  child.stderr.on("data", (chunk) => { stderr += chunk; });
  const result = new Promise((resolve) => {
    child.on("error", () => { signal(false); resolve({ ok: false, stdout: "", stderr: "" }); });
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
  if (!result.ok) throw new Error(`${name}: ${result.stderr}`);
  return result.stdout;
}

function authenticated(sql, applicationName = "") {
  return `begin;
    set local lock_timeout='25s'; set local statement_timeout='40s';
    ${applicationName ? `set local application_name=${quote(applicationName)};` : ""}
    set local request.jwt.claim.sub=${quote(fixture.userId)};
    set local request.jwt.claim.role='authenticated'; set local role authenticated;
    ${sql}
    commit;`;
}

const setup = `begin;
  insert into auth.users(id,instance_id,aud,role,email,encrypted_password,raw_app_meta_data,
    raw_user_meta_data,created_at,updated_at) values (${quote(fixture.userId)}::uuid,
    '00000000-0000-0000-0000-000000000000'::uuid,'authenticated','authenticated',
    ${quote(`won-existing-link-${fixture.userId}@local.test`)},'x','{}','{}',now(),now());
  insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
    (${quote(fixture.organizationId)}::uuid,'Won Existing Service Link Race','America/New_York',true,'active');
  insert into public.organization_memberships(id,organization_id,user_id,role,status) values
    (${quote(fixture.membershipId)}::uuid,${quote(fixture.organizationId)}::uuid,
     ${quote(fixture.userId)}::uuid,'owner','active');
  insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
    (${quote(fixture.userId)}::uuid,'Won Existing Link Owner',
     ${quote(`won-existing-link-${fixture.userId}@local.test`)},${quote(fixture.organizationId)}::uuid,'active');
  insert into public.clients(id,organization_id,name,normalized_name,status,
    primary_account_owner_membership_id) values (${quote(fixture.clientId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,'Fictional Existing Link Client',
    'fictional existing link client','active',${quote(fixture.membershipId)}::uuid);
  insert into public.service_definitions(id,organization_id,code,name,status) values
    (${quote(fixture.serviceId)}::uuid,${quote(fixture.organizationId)}::uuid,
     'existing_link_race','Existing Link Race Service','active');
  insert into public.client_services(id,organization_id,client_id,service_definition_id,status,
    primary_owner_membership_id,started_on) values (${quote(fixture.clientServiceId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,${quote(fixture.clientId)}::uuid,
    ${quote(fixture.serviceId)}::uuid,'active',${quote(fixture.membershipId)}::uuid,current_date-30);
  insert into public.service_obligations(id,organization_id,client_service_id,code,title,status,
    schedule_type,anchor_on) values (${quote(fixture.obligationId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,${quote(fixture.clientServiceId)}::uuid,
    'existing_link_review','Existing Link Review','active','weekly',current_date-7);
  insert into public.general_sales_opportunities(id,organization_id,title,source_type,client_id,
    owner_membership_id,created_by_membership_id,stage,version) values
    (${quote(fixture.opportunityId)}::uuid,${quote(fixture.organizationId)}::uuid,
     'Fictional Existing Service Expansion','manual',${quote(fixture.clientId)}::uuid,
     ${quote(fixture.membershipId)}::uuid,${quote(fixture.membershipId)}::uuid,'won',1);
  insert into public.general_sales_opportunity_events(id,organization_id,opportunity_id,
    actor_user_id,actor_membership_id,event_type,resulting_stage,resulting_owner_name,
    opportunity_version) values (${quote(fixture.opportunityEventId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,${quote(fixture.opportunityId)}::uuid,
    ${quote(fixture.userId)}::uuid,${quote(fixture.membershipId)}::uuid,'updated','won',
    'Won Existing Link Owner',1);
  insert into public.general_sales_won_client_linkages(id,organization_id,opportunity_id,client_id,
    actor_user_id,actor_membership_id,resolution,duplicate_candidate_count,
    create_separate_confirmed,client_created,opportunity_event_id) values
    (${quote(fixture.linkageId)}::uuid,${quote(fixture.organizationId)}::uuid,
     ${quote(fixture.opportunityId)}::uuid,${quote(fixture.clientId)}::uuid,
     ${quote(fixture.userId)}::uuid,${quote(fixture.membershipId)}::uuid,
     'existing_client',0,false,false,${quote(fixture.opportunityEventId)}::uuid);
  insert into public.won_sale_onboarding_decisions(id,organization_id,opportunity_id,
    won_client_linkage_id,client_id,outcome,sold_service_count,won_opportunity_version,
    actor_user_id,actor_membership_id) values (${quote(fixture.decisionId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,${quote(fixture.opportunityId)}::uuid,
    ${quote(fixture.linkageId)}::uuid,${quote(fixture.clientId)}::uuid,
    'services_confirmed',1,1,${quote(fixture.userId)}::uuid,${quote(fixture.membershipId)}::uuid);
  insert into public.won_sale_onboarding_decision_services(organization_id,decision_id,
    opportunity_id,client_id,service_definition_id,service_code_snapshot,
    service_name_snapshot,was_suggested) values (${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.decisionId)}::uuid,${quote(fixture.opportunityId)}::uuid,
    ${quote(fixture.clientId)}::uuid,${quote(fixture.serviceId)}::uuid,
    'existing_link_race','Existing Link Race Service',true);
  commit;`;

const cleanup = `begin; set local session_replication_role=replica;
  do $cleanup$ declare item record; begin for item in
    select table_schema,table_name from information_schema.columns
    where table_schema='public' and column_name='organization_id'
  loop execute pg_catalog.format('delete from %I.%I where organization_id=$1',
    item.table_schema,item.table_name) using ${quote(fixture.organizationId)}::uuid; end loop; end $cleanup$;
  delete from public.organizations where id=${quote(fixture.organizationId)}::uuid;
  delete from auth.users where id=${quote(fixture.userId)}::uuid; commit;
  do $verify$ declare item record; residue bigint; begin for item in
    select table_schema,table_name from information_schema.columns
    where table_schema='public' and column_name='organization_id'
  loop execute pg_catalog.format('select count(*) from %I.%I where organization_id=$1',
    item.table_schema,item.table_name) into residue using ${quote(fixture.organizationId)}::uuid;
    if residue<>0 then raise exception 'fixture residue in %.%',item.table_schema,item.table_name; end if;
  end loop; if exists(select 1 from public.organizations where id=${quote(fixture.organizationId)}::uuid)
    then raise exception 'fixture organization residue'; end if;
  if exists(select 1 from auth.users where id=${quote(fixture.userId)}::uuid)
    then raise exception 'fixture auth residue'; end if; end $verify$;`;

function linkCall(operationId = fixture.operationId, expectedVersion = 1) {
  return `select opportunity_key||'|'||service_code||'|'||client_service_status||'|'||replayed
    from public.link_won_sale_to_existing_client_service(
      ${quote(fixture.organizationId)}::uuid,
      ${quote(opportunityKey)},${quote(serviceKey)},${quote(clientServiceKey)},
      ${quote(operationId)}::uuid,${expectedVersion});`;
}

try {
  await must("setup", setup);
  [opportunityKey, serviceKey, clientServiceKey] = (await must("opaque fixture keys", `select
    public.general_sales_opportunity_key(${quote(fixture.userId)}::uuid,
      ${quote(fixture.opportunityId)}::uuid,${quote(fixture.organizationId)}::uuid)||'|'||
    public.general_sales_service_key(${quote(fixture.userId)}::uuid,
      ${quote(fixture.serviceId)}::uuid,${quote(fixture.organizationId)}::uuid)||'|'||
    public.won_sale_existing_client_service_key(${quote(fixture.userId)}::uuid,
      ${quote(fixture.clientServiceId)}::uuid,${quote(fixture.organizationId)}::uuid);`)).split("|");
  if (![opportunityKey, serviceKey, clientServiceKey].every((key) => /^msp1_[0-9a-f]{64}$/.test(key))) {
    throw new Error("opaque fixture keys were not established");
  }
  const before = await must("delivery snapshot before", `select
    (select row_to_json(s)::text from public.client_services s where id=${quote(fixture.clientServiceId)}::uuid)||'|'||
    (select row_to_json(o)::text from public.service_obligations o where id=${quote(fixture.obligationId)}::uuid);`);

  const leader = startPsql(authenticated(`select pg_catalog.pg_sleep(0.2); ${linkCall()}`));
  const followerName = `won-existing-follower-${fixture.operationId}`;
  const follower = startPsql(authenticated(`select pg_catalog.pg_sleep(0.2); ${linkCall()}`, followerName));
  const [leaderResult, followerResult] = await Promise.all([leader.result, follower.result]);
  const successful = [leaderResult, followerResult].filter((result) => result.ok);
  const safelyResolved = [leaderResult, followerResult].filter((result) =>
    !result.ok && result.stderr.includes("WON_SALE_SERVICE_ALREADY_RESOLVED"));
  if (successful.length < 1 || successful.length + safelyResolved.length !== 2) {
    throw new Error(`race result mismatch\nleader=${leaderResult.stderr}\nfollower=${followerResult.stderr}`);
  }

  const replay = await must("exact replay", authenticated(linkCall()));
  if (!replay.endsWith("|existing_link_race|active|true")) {
    throw new Error(`exact replay was not established: ${replay}`);
  }
  const changed = await psql(authenticated(linkCall(fixture.operationId, 2)));
  if (changed.ok || !changed.stderr.includes("WON_SALE_ONBOARDING_OPERATION_CONFLICT")) {
    throw new Error(`changed replay did not conflict safely: ${changed.stderr}`);
  }

  const evidence = await must("evidence", `select
    (select count(*) from public.won_sale_existing_service_links where organization_id=${quote(fixture.organizationId)}::uuid)||'|'||
    (select count(*) from public.won_sale_onboarding_events where organization_id=${quote(fixture.organizationId)}::uuid and event_type='existing_service_linked')||'|'||
    (select count(*) from public.won_sale_onboarding_operations where organization_id=${quote(fixture.organizationId)}::uuid and operation_type='link_existing_service');`);
  if (evidence !== "1|1|1") throw new Error(`immutable evidence mismatch: ${evidence}`);
  const after = await must("delivery snapshot after", `select
    (select row_to_json(s)::text from public.client_services s where id=${quote(fixture.clientServiceId)}::uuid)||'|'||
    (select row_to_json(o)::text from public.service_obligations o where id=${quote(fixture.obligationId)}::uuid);`);
  if (after !== before) throw new Error("existing-Service linkage mutated delivery state");
  console.log("PASS: concurrent existing-Service linkage records one immutable link/event/operation");
  console.log("PASS: exact replay succeeds, changed replay conflicts, and delivery state is unchanged");
} finally {
  await must("cleanup", cleanup);
  console.log("PASS: existing-Service linkage fixture cleanup verified");
}
