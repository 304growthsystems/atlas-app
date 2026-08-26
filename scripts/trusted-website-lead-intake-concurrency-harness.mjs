import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const occurredAt = new Date().toISOString();
const fixture = {
  providerOrganizationId: randomUUID(),
  clientOrganizationId: randomUUID(),
  userId: randomUUID(),
  providerMembershipId: randomUUID(),
  executionMembershipId: randomUUID(),
  relationshipId: randomUUID(),
  assignmentId: randomUUID(),
  sourceId: randomUUID(),
  sourceKey: `wli1_${randomUUID().replaceAll("-", "")}${randomUUID().replaceAll("-", "")}`,
  submissionId: `concurrency-${randomUUID()}`,
};

function safeFailure(result) {
  if (result.stderr.includes("duplicate key")) return "FIXTURE_DUPLICATE";
  if (result.stderr.includes("violates foreign key")) return "FIXTURE_LINEAGE_INVALID";
  if (result.stderr.includes("violates check constraint")) return "FIXTURE_CONSTRAINT_INVALID";
  if (result.stderr.includes("value too long")) return "FIXTURE_VALUE_TOO_LONG";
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
  let signaled = false;
  const ready = marker ? new Promise((resolve) => { resolveReady = resolve; }) : Promise.resolve(true);
  const signal = (value) => {
    if (!marker || signaled) return;
    signaled = true;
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

async function must(name, sql) {
  const result = await startPsql(sql).result;
  if (!result.ok) throw new Error(`${name}: ${safeFailure(result)}`);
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
  throw new Error("concurrent intake follower never entered a PostgreSQL lock wait");
}

const setup = `begin;
  insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
  values (${quote(fixture.userId)}::uuid,${quote(`trusted-intake-${fixture.userId}@local.test`)},'x','{}',now(),now());
  insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
    (${quote(fixture.providerOrganizationId)}::uuid,'Trusted intake race provider','America/New_York',true,'active'),
    (${quote(fixture.clientOrganizationId)}::uuid,'Trusted intake race client','America/New_York',true,'active');
  insert into public.organization_memberships(id,organization_id,user_id,role,status) values
    (${quote(fixture.providerMembershipId)}::uuid,${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.userId)}::uuid,'owner','active'),
    (${quote(fixture.executionMembershipId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid,${quote(fixture.userId)}::uuid,'administrator','archived');
  insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
  values (${quote(fixture.userId)}::uuid,'Trusted Intake Race Owner',
    ${quote(`trusted-intake-${fixture.userId}@local.test`)},${quote(fixture.clientOrganizationId)}::uuid,'active');
  insert into public.managed_service_relationships(
    id,provider_organization_id,client_organization_id,scopes,status
  ) values (${quote(fixture.relationshipId)}::uuid,${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,array['sales']::public.managed_service_scope[],'active');
  insert into public.managed_service_operator_assignments(
    id,relationship_id,provider_organization_id,client_organization_id,
    operator_user_id,provider_membership_id,execution_membership_id,effective_role,scopes,status
  ) values (${quote(fixture.assignmentId)}::uuid,${quote(fixture.relationshipId)}::uuid,
    ${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid,
    ${quote(fixture.userId)}::uuid,${quote(fixture.providerMembershipId)}::uuid,
    ${quote(fixture.executionMembershipId)}::uuid,'administrator',
    array['sales']::public.managed_service_scope[],'active');
  insert into public.trusted_website_lead_sources(
    id,source_key,organization_id,provider_organization_id,managed_relationship_id,
    routing_assignment_id,external_system_reference,external_site_reference,source_label,
    verification_public_key,status
  ) values (${quote(fixture.sourceId)}::uuid,${quote(fixture.sourceKey)},
    ${quote(fixture.clientOrganizationId)}::uuid,${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.relationshipId)}::uuid,${quote(fixture.assignmentId)}::uuid,
    'atlas-sites-studio','race-site','Website inquiry',decode(repeat('44',32),'hex'),'active');
commit;`;

function intakeCall(marker = "") {
  return `select pg_catalog.concat_ws('|',lead_id::text,receipt_key,lead_stage::text,replayed::text)
    from public.ingest_trusted_website_lead(
      ${quote(fixture.sourceKey)},encode(digest(decode(repeat('44',32),'hex'),'sha256'),'hex'),
      'atlas.website-lead.v1',${quote(fixture.submissionId)},${quote(occurredAt)}::timestamptz,
      'race-site',null,'Concurrency Customer','Concurrency Studio','race@example.com',null,
      'Please follow up on this fictional website inquiry.',null,array[]::text[],
      'email','race-consent','{}'::jsonb,${quote(occurredAt)}::timestamptz);
    ${marker ? `select ${quote(marker)}; select pg_catalog.pg_sleep(1.5);` : ""}`;
}

function serviceRole(sql, applicationName = null) {
  return `begin; set local lock_timeout='25s'; set local statement_timeout='35s';
    ${applicationName ? `set local application_name=${quote(applicationName)};` : ""}
    set local role service_role; ${sql} commit;`;
}

const cleanup = `begin; set local session_replication_role=replica;
  delete from public.trusted_website_lead_intake_events where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.trusted_website_lead_intakes where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.trusted_website_lead_sources where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.managed_leads where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.managed_service_operator_assignments where id=${quote(fixture.assignmentId)}::uuid;
  delete from public.managed_service_relationships where id=${quote(fixture.relationshipId)}::uuid;
  delete from public.organization_client_operations_entitlements where organization_id in (
    ${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid);
  delete from public.profiles where id=${quote(fixture.userId)}::uuid;
  delete from public.organization_memberships where organization_id in (
    ${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid);
  delete from public.organizations where id in (
    ${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid);
  delete from auth.users where id=${quote(fixture.userId)}::uuid;
commit;`;

let setupComplete = false;
try {
  await must("fixture setup", setup);
  setupComplete = true;
  const leader = startPsql(serviceRole(intakeCall("INTAKE_LOCKED")), "INTAKE_LOCKED");
  if (!await leader.ready) throw new Error("intake leader did not acquire the source submission lock");
  const followerName = `trusted-intake-${fixture.sourceId}`;
  const follower = startPsql(serviceRole(intakeCall(), followerName));
  await requireLockWait(followerName);
  const [leaderResult, followerResult] = await Promise.all([leader.result, follower.result]);
  if (!leaderResult.ok || !followerResult.ok
    || !leaderResult.stdout.includes("|new|false")
    || !followerResult.stdout.includes("|new|true")) {
    throw new Error("concurrent exact intake did not produce one winner and one replay");
  }
  const leaderLead = leaderResult.stdout.split("|")[0];
  const followerLead = followerResult.stdout.split("|")[0];
  if (leaderLead !== followerLead) throw new Error("concurrent replay returned a different Lead");
  const counts = await must("race invariants", `select pg_catalog.concat_ws('|',
    (select count(*) from public.managed_leads where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
    (select count(*) from public.trusted_website_lead_intakes where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
    (select count(*) from public.trusted_website_lead_intake_events where organization_id=${quote(fixture.clientOrganizationId)}::uuid));`);
  if (counts !== "1|1|1") throw new Error("concurrent exact intake left duplicate residue");
  process.stdout.write("Trusted website Lead intake concurrency: 1 scenario passed.\n");
} finally {
  if (setupComplete) {
    await must("fixture cleanup", cleanup);
    const residue = await must("cleanup verification", `select pg_catalog.concat_ws('|',
      (select count(*) from public.organizations where id in (${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid)),
      (select count(*) from auth.users where id=${quote(fixture.userId)}::uuid),
      (select count(*) from public.trusted_website_lead_sources where id=${quote(fixture.sourceId)}::uuid),
      (select count(*) from public.managed_leads where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.organization_client_operations_entitlements where organization_id in (
        ${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid)));`);
    if (residue !== "0|0|0|0|0") throw new Error("trusted intake cleanup left fixture residue");
    process.stdout.write("PASS: trusted website Lead intake fixture cleanup verified.\n");
  }
}
