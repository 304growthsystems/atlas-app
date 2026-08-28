import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const fixture = {
  userId: randomUUID(), providerId: randomUUID(), clientId: randomUUID(),
  providerMembershipId: randomUUID(), executionMembershipId: randomUUID(),
  provisionerId: randomUUID(), relationshipId: randomUUID(), assignmentId: randomUUID(),
  provisioningId: randomUUID(), operationId: randomUUID(),
};

function startPsql(sql, marker = null) {
  const child = spawn("docker", [
    "exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres",
    "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { stdio: ["pipe", "pipe", "pipe"], windowsHide: true });
  let stdout = "";
  let stderr = "";
  let readyResolve;
  let signaled = false;
  const ready = marker ? new Promise((resolve) => { readyResolve = resolve; }) : Promise.resolve(true);
  const signal = (value) => {
    if (!marker || signaled) return;
    signaled = true;
    readyResolve(value);
  };
  const result = new Promise((resolve) => {
    child.stdout.on("data", (chunk) => {
      stdout += chunk;
      if (marker && stdout.includes(marker)) signal(true);
    });
    child.stderr.on("data", (chunk) => { stderr += chunk; });
    child.on("error", () => { signal(false); resolve({ ok: false, stdout: "", stderr: "" }); });
    child.on("close", (code) => {
      signal(false);
      resolve({ ok: code === 0, stdout: stdout.trim(), stderr: stderr.trim() });
    });
  });
  child.stdin.end(`\\set VERBOSITY terse\n${sql}`);
  return { ready, result };
}

async function must(label, sql) {
  const result = await startPsql(sql).result;
  if (!result.ok) throw new Error(`${label}: local database command failed safely`);
  return result.stdout;
}

async function requireLockWait(applicationName) {
  const deadline = Date.now() + 12_000;
  while (Date.now() < deadline) {
    const state = await must("lock probe", `select coalesce((select wait_event_type||'|'||wait_event
      from pg_catalog.pg_stat_activity where application_name=${quote(applicationName)}),'missing');`);
    if (state.startsWith("Lock|")) return;
    await sleep(50);
  }
  throw new Error("concurrent trusted-source follower never entered a PostgreSQL lock wait");
}

const email = `trusted-source-race-${fixture.userId}@local.test`;
const setup = `begin;
  insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
  values (${quote(fixture.userId)}::uuid,${quote(email)},'x','{}',now(),now());
  insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
    (${quote(fixture.providerId)}::uuid,'Trusted source race provider','America/New_York',true,'active'),
    (${quote(fixture.clientId)}::uuid,'Trusted source race client','America/New_York',true,'active');
  insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
  values (${quote(fixture.userId)}::uuid,'Trusted Source Race Operator',${quote(email)},${quote(fixture.providerId)}::uuid,'active');
  insert into public.organization_memberships(id,organization_id,user_id,role,status) values
    (${quote(fixture.providerMembershipId)}::uuid,${quote(fixture.providerId)}::uuid,${quote(fixture.userId)}::uuid,'owner','active'),
    (${quote(fixture.executionMembershipId)}::uuid,${quote(fixture.clientId)}::uuid,${quote(fixture.userId)}::uuid,'administrator','archived');
  insert into public.platform_managed_client_provisioners(id,user_id,provider_organization_id,status)
  values (${quote(fixture.provisionerId)}::uuid,${quote(fixture.userId)}::uuid,${quote(fixture.providerId)}::uuid,'active');
  insert into public.managed_service_relationships(id,provider_organization_id,client_organization_id,scopes,status)
  values (${quote(fixture.relationshipId)}::uuid,${quote(fixture.providerId)}::uuid,${quote(fixture.clientId)}::uuid,
    array['sales']::public.managed_service_scope[],'active');
  insert into public.managed_service_operator_assignments(
    id,relationship_id,provider_organization_id,client_organization_id,operator_user_id,
    provider_membership_id,execution_membership_id,effective_role,scopes,status
  ) values (${quote(fixture.assignmentId)}::uuid,${quote(fixture.relationshipId)}::uuid,
    ${quote(fixture.providerId)}::uuid,${quote(fixture.clientId)}::uuid,${quote(fixture.userId)}::uuid,
    ${quote(fixture.providerMembershipId)}::uuid,${quote(fixture.executionMembershipId)}::uuid,
    'administrator',array['sales']::public.managed_service_scope[],'active');
  insert into public.managed_client_provisionings(
    id,actor_user_id,provisioner_id,provider_organization_id,client_organization_id,
    relationship_id,assignment_id,organization_was_created,modules,initial_owner_normalized_email
  ) values (${quote(fixture.provisioningId)}::uuid,${quote(fixture.userId)}::uuid,
    ${quote(fixture.provisionerId)}::uuid,${quote(fixture.providerId)}::uuid,
    ${quote(fixture.clientId)}::uuid,${quote(fixture.relationshipId)}::uuid,
    ${quote(fixture.assignmentId)}::uuid,true,
    array['atlas_core','sales']::public.managed_client_module[],'owner@source-race.example');
commit;`;

function authenticated(sql, applicationName = null) {
  return `begin; set local lock_timeout='25s'; set local statement_timeout='35s';
    ${applicationName ? `set local application_name=${quote(applicationName)};` : ""}
    set local request.jwt.claim.sub=${quote(fixture.userId)};
    set local request.jwt.claim.role='authenticated'; set local role authenticated;
    ${sql} commit;`;
}

function configure(targetKey, marker = "") {
  return `select pg_catalog.concat_ws('|',coalesce(source_key,'hidden'),source_label,
      source_status,source_version::text,replayed::text)
    from public.configure_trusted_website_lead_source(
      'create',null,null,${quote(targetKey)},null,'atlas-sites-studio','race-site',null,
      'Concurrency contact','atlas.website-lead.v1',
      encode(decode(repeat('55',32),'hex'),'base64'),'active',300,16384,1::smallint,
      ${quote(fixture.operationId)}::uuid);
    ${marker ? `select ${quote(marker)}; select pg_catalog.pg_sleep(1.5);` : ""}`;
}

const cleanup = `begin; set local session_replication_role=replica;
  delete from public.trusted_website_lead_source_health where source_id in (
    select id from public.trusted_website_lead_sources where organization_id=${quote(fixture.clientId)}::uuid);
  delete from public.trusted_website_lead_source_events where organization_id=${quote(fixture.clientId)}::uuid;
  delete from public.trusted_website_lead_source_operations where actor_user_id=${quote(fixture.userId)}::uuid;
  delete from public.trusted_website_lead_sources where organization_id=${quote(fixture.clientId)}::uuid;
  delete from public.managed_client_provisionings where id=${quote(fixture.provisioningId)}::uuid;
  delete from public.managed_service_operator_assignments where id=${quote(fixture.assignmentId)}::uuid;
  delete from public.managed_service_relationships where id=${quote(fixture.relationshipId)}::uuid;
  delete from public.platform_managed_client_provisioners where id=${quote(fixture.provisionerId)}::uuid;
  delete from public.organization_memberships where user_id=${quote(fixture.userId)}::uuid;
  delete from public.organization_client_operations_entitlements where organization_id in (
    ${quote(fixture.providerId)}::uuid,${quote(fixture.clientId)}::uuid);
  delete from public.organization_direct_mail_entitlements where organization_id in (
    ${quote(fixture.providerId)}::uuid,${quote(fixture.clientId)}::uuid);
  delete from public.organizations where id in (${quote(fixture.providerId)}::uuid,${quote(fixture.clientId)}::uuid);
  delete from public.profiles where id=${quote(fixture.userId)}::uuid;
  delete from auth.users where id=${quote(fixture.userId)}::uuid;
commit;`;

let setupComplete = false;
try {
  await must("fixture setup", setup);
  setupComplete = true;
  const targetKey = await must("target key", `select public.trusted_website_source_control_key(
    'target',${quote(fixture.userId)}::uuid,${quote(fixture.assignmentId)}::uuid,
    pg_catalog.jsonb_build_array(1,1,'active','active')::text);`);
  const leader = startPsql(authenticated(configure(targetKey, "SOURCE_LOCKED")), "SOURCE_LOCKED");
  if (!await leader.ready) throw new Error("trusted-source leader did not acquire the operation lock");
  const followerName = `source-race-${fixture.operationId.slice(0, 12)}`;
  const follower = startPsql(authenticated(configure(targetKey), followerName));
  await requireLockWait(followerName);
  const [leaderResult, followerResult] = await Promise.all([leader.result, follower.result]);
  if (!leaderResult.ok || !followerResult.ok
    || !leaderResult.stdout.includes("|Concurrency contact|active|1|false")
    || !followerResult.stdout.includes("hidden|Concurrency contact|active|1|true")) {
    throw new Error("concurrent exact source configuration did not produce one winner and one replay");
  }
  const counts = await must("race invariants", `select pg_catalog.concat_ws('|',
    (select count(*) from public.trusted_website_lead_sources where organization_id=${quote(fixture.clientId)}::uuid),
    (select count(*) from public.trusted_website_lead_source_events where organization_id=${quote(fixture.clientId)}::uuid),
    (select count(*) from public.trusted_website_lead_source_operations where operation_id=${quote(fixture.operationId)}::uuid));`);
  if (counts !== "1|1|1") throw new Error("concurrent source configuration left duplicate evidence");
  process.stdout.write("Trusted Website source provisioning concurrency: 1 scenario passed.\n");
} finally {
  if (setupComplete) {
    await must("fixture cleanup", cleanup);
    const residue = await must("cleanup verification", `select pg_catalog.concat_ws('|',
      (select count(*) from auth.users where id=${quote(fixture.userId)}::uuid),
      (select count(*) from public.organizations where id in (${quote(fixture.providerId)}::uuid,${quote(fixture.clientId)}::uuid)),
      (select count(*) from public.trusted_website_lead_sources where organization_id=${quote(fixture.clientId)}::uuid),
      (select count(*) from public.trusted_website_lead_source_operations where operation_id=${quote(fixture.operationId)}::uuid));`);
    if (residue !== "0|0|0|0") throw new Error("trusted source provisioning cleanup left fixture residue");
    process.stdout.write("PASS: trusted Website source provisioning fixture cleanup verified.\n");
  }
}
