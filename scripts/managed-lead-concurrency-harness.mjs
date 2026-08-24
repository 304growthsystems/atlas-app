import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const safeTokens = ["MANAGED_LEAD_STALE_VERSION", "MANAGED_LEAD_OPERATION_CONFLICT", "NOT_AUTHORIZED"];

const fixture = {
  providerOrganizationId: randomUUID(),
  clientOrganizationId: randomUUID(),
  providerUserId: randomUUID(),
  salespersonUserId: randomUUID(),
  providerMembershipId: randomUUID(),
  salespersonProviderMembershipId: randomUUID(),
  executionMembershipId: randomUUID(),
  salespersonExecutionMembershipId: randomUUID(),
  relationshipId: randomUUID(),
  providerAssignmentId: randomUUID(),
  salespersonAssignmentId: randomUUID(),
  createOperationId: randomUUID(),
  attemptLeaderOperationId: randomUUID(),
  attemptLoserOperationId: randomUUID(),
};

const userIds = [fixture.providerUserId, fixture.salespersonUserId];
const organizationIds = [fixture.providerOrganizationId, fixture.clientOrganizationId];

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

function authenticated(userId, sql, applicationName = null) {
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

const setup = `
  begin;
  insert into auth.users(
    id,email,encrypted_password,raw_user_meta_data,created_at,updated_at
  ) values
    (${quote(fixture.providerUserId)}::uuid,
      ${quote(`lead-provider-${fixture.providerUserId}@local.test`)},'x','{}',now(),now()),
    (${quote(fixture.salespersonUserId)}::uuid,
      ${quote(`lead-sales-${fixture.salespersonUserId}@local.test`)},'x','{}',now(),now());
  insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
    (${quote(fixture.providerOrganizationId)}::uuid,'Lead race provider','America/New_York',true,'active'),
    (${quote(fixture.clientOrganizationId)}::uuid,'Lead race client','America/New_York',true,'active');
  insert into public.organization_memberships(id,organization_id,user_id,role,status) values
    (${quote(fixture.providerMembershipId)}::uuid,${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.providerUserId)}::uuid,'owner','active'),
    (${quote(fixture.salespersonProviderMembershipId)}::uuid,${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.salespersonUserId)}::uuid,'salesperson','active'),
    (${quote(fixture.executionMembershipId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid,${quote(fixture.providerUserId)}::uuid,'administrator','archived'),
    (${quote(fixture.salespersonExecutionMembershipId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid,${quote(fixture.salespersonUserId)}::uuid,'salesperson','archived');
  insert into public.profiles(
    id,display_name,normalized_email,active_organization_id,status
  ) values
    (${quote(fixture.providerUserId)}::uuid,'Lead Race Administrator',${quote(`lead-provider-${fixture.providerUserId}@local.test`)},${quote(fixture.clientOrganizationId)}::uuid,'active'),
    (${quote(fixture.salespersonUserId)}::uuid,'Lead Race Salesperson',${quote(`lead-sales-${fixture.salespersonUserId}@local.test`)},${quote(fixture.clientOrganizationId)}::uuid,'active');
  insert into public.managed_service_relationships(
    id,provider_organization_id,client_organization_id,scopes,status
  ) values (${quote(fixture.relationshipId)}::uuid,${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,array['sales']::public.managed_service_scope[],'active');
  insert into public.managed_service_operator_assignments(
    id,relationship_id,provider_organization_id,client_organization_id,
    operator_user_id,provider_membership_id,execution_membership_id,
    effective_role,scopes,status
  ) values
    (${quote(fixture.providerAssignmentId)}::uuid,${quote(fixture.relationshipId)}::uuid,
      ${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid,
      ${quote(fixture.providerUserId)}::uuid,${quote(fixture.providerMembershipId)}::uuid,
      ${quote(fixture.executionMembershipId)}::uuid,'administrator',array['sales']::public.managed_service_scope[],'active'),
    (${quote(fixture.salespersonAssignmentId)}::uuid,${quote(fixture.relationshipId)}::uuid,
      ${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid,
      ${quote(fixture.salespersonUserId)}::uuid,${quote(fixture.salespersonProviderMembershipId)}::uuid,
      ${quote(fixture.salespersonExecutionMembershipId)}::uuid,'salesperson',array['sales']::public.managed_service_scope[],'active');
  update public.profiles set active_managed_service_assignment_id = case id
    when ${quote(fixture.providerUserId)}::uuid then ${quote(fixture.providerAssignmentId)}::uuid
    else ${quote(fixture.salespersonAssignmentId)}::uuid end
  where id in (${quote(fixture.providerUserId)}::uuid,${quote(fixture.salespersonUserId)}::uuid);
  commit;
`;

function createCall(assigneeKey, marker = "") {
  return `
    select pg_catalog.concat_ws('|',lead_key,lead_stage::text,lead_version::text,replayed::text)
    from public.create_managed_lead(
      ${quote(fixture.clientOrganizationId)}::uuid,
      ${quote(assigneeKey)},
      'Concurrency Dental','Casey Morgan','casey@example.com',null,
      'Referral','Requested managed website support.',current_date + 1,
      ${quote(fixture.createOperationId)}::uuid
    );
    ${marker ? `select ${quote(marker)}; select pg_catalog.pg_sleep(1.5);` : ""}
  `;
}

function attemptCall(leadKey, operationId, marker = "") {
  return `
    select pg_catalog.concat_ws('|',lead_key,lead_stage::text,lead_version::text,replayed::text)
    from public.record_managed_lead_contact_attempt(
      ${quote(fixture.clientOrganizationId)}::uuid,${quote(leadKey)},
      'phone','connected','Discussed the next managed service step.',
      'follow_up',current_date + 2,${quote(operationId)}::uuid,1
    );
    ${marker ? `select ${quote(marker)}; select pg_catalog.pg_sleep(1.5);` : ""}
  `;
}

const cleanup = `
  begin;
  set local session_replication_role=replica;
  delete from public.managed_service_events where actor_user_id in (
    ${quote(fixture.providerUserId)}::uuid,${quote(fixture.salespersonUserId)}::uuid);
  delete from public.managed_lead_operations where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.managed_lead_contact_attempts where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.managed_leads where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  update public.profiles set active_managed_service_assignment_id=null
    where id in (${quote(fixture.providerUserId)}::uuid,${quote(fixture.salespersonUserId)}::uuid);
  delete from public.managed_service_operator_assignments where relationship_id=${quote(fixture.relationshipId)}::uuid;
  delete from public.managed_service_relationships where id=${quote(fixture.relationshipId)}::uuid;
  delete from public.profiles where id in (${quote(fixture.providerUserId)}::uuid,${quote(fixture.salespersonUserId)}::uuid);
  delete from public.organization_memberships where organization_id in (
    ${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid);
  delete from public.organizations where id in (
    ${quote(fixture.providerOrganizationId)}::uuid,${quote(fixture.clientOrganizationId)}::uuid);
  delete from auth.users where id in (${quote(fixture.providerUserId)}::uuid,${quote(fixture.salespersonUserId)}::uuid);
  commit;
`;

let setupComplete = false;
try {
  await must("fixture setup", setup);
  setupComplete = true;
  const adminAssigneeKey = await must("administrator assignee key", `
    select public.managed_lead_assignee_key(
      ${quote(fixture.providerUserId)}::uuid,
      ${quote(fixture.salespersonAssignmentId)}::uuid,
      ${quote(fixture.relationshipId)}::uuid);
  `);

  const createLeader = startPsql(
    authenticated(fixture.providerUserId, createCall(adminAssigneeKey, "CREATE_LOCKED")),
    "CREATE_LOCKED",
  );
  await requireReady(createLeader, "create replay race");
  const createFollowerName = `managed-lead-create-${fixture.createOperationId}`;
  const createFollower = startPsql(authenticated(
    fixture.providerUserId, createCall(adminAssigneeKey), createFollowerName,
  ));
  await requireLockWait(createFollowerName, "create replay race");
  const [leaderCreate, followerCreate] = await Promise.all([
    createLeader.result, createFollower.result,
  ]);
  if (!leaderCreate.ok || !followerCreate.ok
    || !leaderCreate.stdout.includes("|new|1|false")
    || !followerCreate.stdout.includes("|new|1|true")) {
    throw new Error("create replay race: unexpected database outcome");
  }
  const leadKey = followerCreate.stdout.split("\n").find((line) => line.includes("|new|1|true"))?.split("|")[0];
  if (!leadKey || !/^msp1_[0-9a-f]{64}$/.test(leadKey)) {
    throw new Error("create replay race: no safe lead key returned");
  }
  const createdCounts = await must("create replay invariants", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.managed_leads where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.managed_lead_operations where organization_id=${quote(fixture.clientOrganizationId)}::uuid));
  `);
  if (createdCounts !== "1|1") throw new Error("create replay race: duplicate residue detected");

  const salespersonLeadKey = await must("salesperson lead key", `
    select public.managed_lead_key(${quote(fixture.salespersonUserId)}::uuid,id,organization_id)
    from public.managed_leads where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  `);
  const attemptLeader = startPsql(authenticated(
    fixture.salespersonUserId,
    attemptCall(salespersonLeadKey, fixture.attemptLeaderOperationId, "ATTEMPT_LOCKED"),
  ), "ATTEMPT_LOCKED");
  await requireReady(attemptLeader, "attempt version race");
  const attemptFollowerName = `managed-lead-attempt-${fixture.attemptLoserOperationId}`;
  const attemptFollower = startPsql(authenticated(
    fixture.salespersonUserId,
    attemptCall(salespersonLeadKey, fixture.attemptLoserOperationId),
    attemptFollowerName,
  ));
  await requireLockWait(attemptFollowerName, "attempt version race");
  const [leaderAttempt, loserAttempt] = await Promise.all([
    attemptLeader.result, attemptFollower.result,
  ]);
  if (!leaderAttempt.ok || !leaderAttempt.stdout.includes("|follow_up|2|false")
    || loserAttempt.ok || safeFailure(loserAttempt) !== "MANAGED_LEAD_STALE_VERSION") {
    throw new Error("attempt version race: unexpected database outcome");
  }
  const attemptCounts = await must("attempt race invariants", `
    select pg_catalog.concat_ws('|',
      (select version from public.managed_leads where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.managed_lead_contact_attempts where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.managed_lead_operations where organization_id=${quote(fixture.clientOrganizationId)}::uuid));
  `);
  if (attemptCounts !== "2|1|2") throw new Error("attempt version race: loser residue detected");

  process.stdout.write("Managed lead concurrency: 2 scenarios passed.\n");
} finally {
  if (setupComplete) await must("fixture cleanup", cleanup);
}
