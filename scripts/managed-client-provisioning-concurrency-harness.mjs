import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const fixture = {
  userId: randomUUID(), providerId: randomUUID(), membershipId: randomUUID(),
  provisionerId: randomUUID(), operationId: randomUUID(),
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
  throw new Error("concurrent provisioning follower never entered a PostgreSQL lock wait");
}

const email = `managed-client-race-${fixture.userId}@local.test`;
const setup = `begin;
  insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
  values (${quote(fixture.userId)}::uuid,${quote(email)},'x','{}',now(),now());
  insert into public.organizations(id,name,timezone,timezone_confirmed,status)
  values (${quote(fixture.providerId)}::uuid,'Provisioning race provider','America/New_York',true,'active');
  insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
  values (${quote(fixture.userId)}::uuid,'Provisioning Race Operator',${quote(email)},${quote(fixture.providerId)}::uuid,'active');
  insert into public.organization_memberships(id,organization_id,user_id,role,status)
  values (${quote(fixture.membershipId)}::uuid,${quote(fixture.providerId)}::uuid,${quote(fixture.userId)}::uuid,'owner','active');
  insert into public.platform_managed_client_provisioners(id,user_id,provider_organization_id,status)
  values (${quote(fixture.provisionerId)}::uuid,${quote(fixture.userId)}::uuid,${quote(fixture.providerId)}::uuid,'active');
commit;`;

function authenticated(sql, applicationName = null) {
  return `begin; set local lock_timeout='25s'; set local statement_timeout='35s';
    ${applicationName ? `set local application_name=${quote(applicationName)};` : ""}
    set local request.jwt.claim.sub=${quote(fixture.userId)};
    set local request.jwt.claim.role='authenticated'; set local role authenticated;
    ${sql} commit;`;
}

function provision(operatorKey, marker = "") {
  return `select pg_catalog.concat_ws('|',client_name,relationship_status::text,replayed::text)
    from public.provision_managed_client(
      'create',null,'Concurrency Fictional Client','America/New_York',
      array['atlas_core','sales']::public.managed_client_module[],
      array['client_core','sales']::public.managed_service_scope[],
      ${quote(operatorKey)},'administrator',array['client_core','sales']::public.managed_service_scope[],
      'owner@concurrency-fictional.example',${quote(fixture.operationId)}::uuid);
    ${marker ? `select ${quote(marker)}; select pg_catalog.pg_sleep(1.5);` : ""}`;
}

const cleanup = `begin; set local session_replication_role=replica;
  create temporary table atlas_mcp_cleanup_ids on commit drop as
    select provisioning.client_organization_id, provisioning.relationship_id,
      provisioning.assignment_id, operation.provisioning_id
    from public.managed_client_provisioning_operations operation
    join public.managed_client_provisionings provisioning on provisioning.id=operation.provisioning_id
    where operation.operation_id=${quote(fixture.operationId)}::uuid
      and operation.actor_user_id=${quote(fixture.userId)}::uuid
      and provisioning.provider_organization_id=${quote(fixture.providerId)}::uuid;
  delete from public.managed_client_provisioning_operations
    where operation_id=${quote(fixture.operationId)}::uuid and actor_user_id=${quote(fixture.userId)}::uuid;
  delete from public.managed_client_provisionings where id in (select provisioning_id from atlas_mcp_cleanup_ids);
  delete from public.managed_service_events where relationship_id in (select relationship_id from atlas_mcp_cleanup_ids);
  delete from public.managed_service_operator_assignments where id in (select assignment_id from atlas_mcp_cleanup_ids);
  delete from public.managed_service_relationships where id in (select relationship_id from atlas_mcp_cleanup_ids);
  delete from public.platform_managed_client_provisioners
    where id=${quote(fixture.provisionerId)}::uuid and user_id=${quote(fixture.userId)}::uuid;
  delete from public.organization_memberships where user_id=${quote(fixture.userId)}::uuid
    and organization_id in (${quote(fixture.providerId)}::uuid,
      (select client_organization_id from atlas_mcp_cleanup_ids));
  delete from public.organization_direct_mail_entitlements where organization_id in (
    ${quote(fixture.providerId)}::uuid,(select client_organization_id from atlas_mcp_cleanup_ids));
  delete from public.organization_client_operations_entitlements where organization_id in (
    ${quote(fixture.providerId)}::uuid,(select client_organization_id from atlas_mcp_cleanup_ids));
  delete from public.organizations where id in (
    ${quote(fixture.providerId)}::uuid,(select client_organization_id from atlas_mcp_cleanup_ids));
  delete from public.profiles where id=${quote(fixture.userId)}::uuid;
  delete from auth.users where id=${quote(fixture.userId)}::uuid;
commit;`;

let setupComplete = false;
try {
  await must("fixture setup", setup);
  setupComplete = true;
  const operatorKey = await must("operator key", `select public.managed_client_provisioning_key(
    'provider-operator',${quote(fixture.userId)}::uuid,${quote(fixture.membershipId)}::uuid,
    ${quote(fixture.provisionerId)}::text);`);
  const leader = startPsql(authenticated(provision(operatorKey, "PROVISIONING_LOCKED")), "PROVISIONING_LOCKED");
  if (!await leader.ready) throw new Error("provisioning leader did not acquire the operation lock");
  const followerName = `mcp-race-${fixture.operationId.slice(0, 12)}`;
  const follower = startPsql(authenticated(provision(operatorKey), followerName));
  await requireLockWait(followerName);
  const [leaderResult, followerResult] = await Promise.all([leader.result, follower.result]);
  if (!leaderResult.ok || !followerResult.ok
    || !leaderResult.stdout.includes("Concurrency Fictional Client|active|false")
    || !followerResult.stdout.includes("Concurrency Fictional Client|active|true")) {
    throw new Error("concurrent exact provisioning did not produce one winner and one replay");
  }
  const counts = await must("race invariants", `select pg_catalog.concat_ws('|',
    (select count(*) from public.managed_client_provisionings where actor_user_id=${quote(fixture.userId)}::uuid),
    (select count(*) from public.managed_service_relationships where provider_organization_id=${quote(fixture.providerId)}::uuid),
    (select count(*) from public.managed_service_operator_assignments where provider_organization_id=${quote(fixture.providerId)}::uuid),
    (select count(*) from public.managed_client_provisioning_operations where operation_id=${quote(fixture.operationId)}::uuid));`);
  if (counts !== "1|1|1|1") throw new Error("concurrent provisioning left duplicate evidence");
  process.stdout.write("Managed Client provisioning concurrency: 1 scenario passed.\n");
} finally {
  if (setupComplete) {
    await must("fixture cleanup", cleanup);
    const residue = await must("cleanup verification", `select pg_catalog.concat_ws('|',
      (select count(*) from auth.users where id=${quote(fixture.userId)}::uuid),
      (select count(*) from public.organizations where id=${quote(fixture.providerId)}::uuid),
      (select count(*) from public.platform_managed_client_provisioners where id=${quote(fixture.provisionerId)}::uuid),
      (select count(*) from public.managed_client_provisioning_operations where operation_id=${quote(fixture.operationId)}::uuid));`);
    if (residue !== "0|0|0|0") throw new Error("managed Client provisioning cleanup left fixture residue");
    process.stdout.write("PASS: managed Client provisioning fixture cleanup verified.\n");
  }
}
