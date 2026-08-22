import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const uuidSql = (values) => values.map((value) => `${quote(value)}::uuid`).join(",");
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const safeErrorTokens = [
  "INVALID_ACTIVE_ORGANIZATION",
  "MANAGED_SERVICE_OPERATION_CONFLICT",
  "MANAGED_SERVICE_STALE_VERSION",
  "NOT_AUTHORIZED",
];

const fixture = {
  providerOrganizationId: randomUUID(),
  replayClientOrganizationId: randomUUID(),
  duplicateClientOrganizationId: randomUUID(),
  selectionClientOrganizationId: randomUUID(),
  mutationClientOrganizationId: randomUUID(),
  deniedMutationClientOrganizationId: randomUUID(),
  providerOwnerUserId: randomUUID(),
  duplicateOperatorUserId: randomUUID(),
  selectionOperatorUserId: randomUUID(),
  mutationOperatorUserId: randomUUID(),
  deniedMutationOperatorUserId: randomUUID(),
  clientOwnerUserId: randomUUID(),
  providerOwnerMembershipId: randomUUID(),
  duplicateOperatorMembershipId: randomUUID(),
  selectionOperatorMembershipId: randomUUID(),
  mutationOperatorMembershipId: randomUUID(),
  deniedMutationOperatorMembershipId: randomUUID(),
  replayOperationId: randomUUID(),
  duplicateProvisionOperationId: randomUUID(),
  selectionProvisionOperationId: randomUUID(),
  mutationProvisionOperationId: randomUUID(),
  deniedMutationProvisionOperationId: randomUUID(),
  duplicateWinnerOperationId: randomUUID(),
  duplicateLoserOperationId: randomUUID(),
  selectionAssignmentOperationId: randomUUID(),
  selectionRevocationOperationId: randomUUID(),
  mutationAssignmentOperationId: randomUUID(),
  mutationClientOperationId: randomUUID(),
  mutationRevocationOperationId: randomUUID(),
  deniedMutationAssignmentOperationId: randomUUID(),
  deniedMutationClientOperationId: randomUUID(),
  deniedMutationRevocationOperationId: randomUUID(),
};

const organizationIds = [
  fixture.providerOrganizationId,
  fixture.replayClientOrganizationId,
  fixture.duplicateClientOrganizationId,
  fixture.selectionClientOrganizationId,
  fixture.mutationClientOrganizationId,
  fixture.deniedMutationClientOrganizationId,
];
const userIds = [
  fixture.providerOwnerUserId,
  fixture.duplicateOperatorUserId,
  fixture.selectionOperatorUserId,
  fixture.mutationOperatorUserId,
  fixture.deniedMutationOperatorUserId,
  fixture.clientOwnerUserId,
];
const operationIds = [
  fixture.replayOperationId,
  fixture.duplicateProvisionOperationId,
  fixture.selectionProvisionOperationId,
  fixture.mutationProvisionOperationId,
  fixture.deniedMutationProvisionOperationId,
  fixture.duplicateWinnerOperationId,
  fixture.duplicateLoserOperationId,
  fixture.selectionAssignmentOperationId,
  fixture.selectionRevocationOperationId,
  fixture.mutationAssignmentOperationId,
  fixture.mutationClientOperationId,
  fixture.mutationRevocationOperationId,
  fixture.deniedMutationAssignmentOperationId,
  fixture.deniedMutationClientOperationId,
  fixture.deniedMutationRevocationOperationId,
];

function safeFailureToken(result) {
  return safeErrorTokens.find((token) => result.stderr.includes(token))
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
      resolve({
        ok: code === 0,
        stdout: stdout.trim(),
        stderr: stderr.trim(),
      });
    });
  });
  child.stdin.end(`\\set VERBOSITY terse\n${sql}`);
  return { ready, result };
}

const psql = (sql) => startPsql(sql).result;

async function must(name, sql) {
  const result = await psql(sql);
  if (!result.ok) {
    throw new Error(`${name}: ${safeFailureToken(result)}`);
  }
  return result.stdout;
}

function expectSafeFailure(name, result, token) {
  if (result.ok || safeFailureToken(result) !== token) {
    throw new Error(`${name}: unexpected database outcome`);
  }
}

async function requireReady(session, name) {
  if (!await session.ready) {
    await session.result;
    throw new Error(`${name}: leader did not reach its readiness marker`);
  }
}

async function requireLockWait(applicationName, name) {
  const deadline = Date.now() + 12000;
  while (Date.now() < deadline) {
    const state = await must(`${name} wait-state probe`, `
      select coalesce((
        select activity.wait_event_type || '|' || activity.wait_event
        from pg_catalog.pg_stat_activity as activity
        where activity.application_name=${quote(applicationName)}
      ), 'missing');
    `);
    if (state.startsWith("Lock|")) return;
    await sleep(50);
  }
  throw new Error(`${name}: follower did not enter a PostgreSQL lock wait`);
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

function serviceRole(sql, applicationName) {
  return `
    begin;
    set local lock_timeout='25s';
    set local statement_timeout='35s';
    ${applicationName ? `set local application_name=${quote(applicationName)};` : ""}
    set local request.jwt.claim.role='service_role';
    set local role service_role;
    ${sql}
    commit;
  `;
}

const provisionCall = (clientOrganizationId, operationId, scopes) => `
  select relationship_status::text || '|' || relationship_version::text
  from public.provision_managed_service_relationship(
    ${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(clientOrganizationId)}::uuid,
    array[${scopes.map((scope) => quote(scope)).join(",")}]
      ::public.managed_service_scope[],
    ${quote(operationId)}::uuid
  );
`;

const assignCall = (
  relationshipKey,
  operatorKey,
  operationId,
  expectedVersion = 1,
) => `
  select assignment_status::text || '|' || assignment_version::text
  from public.assign_managed_service_operator(
    ${quote(relationshipKey)}, ${quote(operatorKey)}, 'administrator',
    array['client_core']::public.managed_service_scope[],
    ${quote(operationId)}::uuid, ${expectedVersion}
  );
`;

const revokeCall = (relationshipKey, operationId, expectedVersion = 2) => `
  select relationship_status::text || '|' || relationship_version::text
  from public.revoke_managed_service_relationship(
    ${quote(relationshipKey)}, ${quote(operationId)}::uuid, ${expectedVersion}
  );
`;

const setup = `
  begin;
  insert into auth.users(
    id, instance_id, aud, role, email, encrypted_password,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
  ) values
    (${quote(fixture.providerOwnerUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`msp-race-provider-${fixture.providerOwnerUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now()),
    (${quote(fixture.duplicateOperatorUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`msp-race-duplicate-${fixture.duplicateOperatorUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now()),
    (${quote(fixture.selectionOperatorUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`msp-race-selection-${fixture.selectionOperatorUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now()),
    (${quote(fixture.mutationOperatorUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`msp-race-mutation-${fixture.mutationOperatorUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now()),
    (${quote(fixture.deniedMutationOperatorUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`msp-race-denied-${fixture.deniedMutationOperatorUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now()),
    (${quote(fixture.clientOwnerUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`msp-race-client-${fixture.clientOwnerUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now());

  insert into public.organizations(id,name) values
    (${quote(fixture.providerOrganizationId)}::uuid,'MSP race provider'),
    (${quote(fixture.replayClientOrganizationId)}::uuid,'MSP replay client'),
    (${quote(fixture.duplicateClientOrganizationId)}::uuid,'MSP duplicate client'),
    (${quote(fixture.selectionClientOrganizationId)}::uuid,'MSP selection client'),
    (${quote(fixture.mutationClientOrganizationId)}::uuid,'MSP mutation client'),
    (${quote(fixture.deniedMutationClientOrganizationId)}::uuid,'MSP denied client');

  insert into public.organization_memberships(
    id,organization_id,user_id,role,status
  ) values
    (${quote(fixture.providerOwnerMembershipId)}::uuid,
      ${quote(fixture.providerOrganizationId)}::uuid,
      ${quote(fixture.providerOwnerUserId)}::uuid,'owner','active'),
    (${quote(fixture.duplicateOperatorMembershipId)}::uuid,
      ${quote(fixture.providerOrganizationId)}::uuid,
      ${quote(fixture.duplicateOperatorUserId)}::uuid,'administrator','active'),
    (${quote(fixture.selectionOperatorMembershipId)}::uuid,
      ${quote(fixture.providerOrganizationId)}::uuid,
      ${quote(fixture.selectionOperatorUserId)}::uuid,'administrator','active'),
    (${quote(fixture.mutationOperatorMembershipId)}::uuid,
      ${quote(fixture.providerOrganizationId)}::uuid,
      ${quote(fixture.mutationOperatorUserId)}::uuid,'administrator','active'),
    (${quote(fixture.deniedMutationOperatorMembershipId)}::uuid,
      ${quote(fixture.providerOrganizationId)}::uuid,
      ${quote(fixture.deniedMutationOperatorUserId)}::uuid,'administrator','active'),
    (pg_catalog.gen_random_uuid(),${quote(fixture.selectionClientOrganizationId)}::uuid,
      ${quote(fixture.clientOwnerUserId)}::uuid,'owner','active'),
    (pg_catalog.gen_random_uuid(),${quote(fixture.mutationClientOrganizationId)}::uuid,
      ${quote(fixture.clientOwnerUserId)}::uuid,'owner','active'),
    (pg_catalog.gen_random_uuid(),${quote(fixture.deniedMutationClientOrganizationId)}::uuid,
      ${quote(fixture.clientOwnerUserId)}::uuid,'owner','active');

  insert into public.profiles(
    id,display_name,normalized_email,active_organization_id,status
  ) values
    (${quote(fixture.providerOwnerUserId)}::uuid,'MSP Provider Owner',
      ${quote(`msp-race-provider-${fixture.providerOwnerUserId}@local.test`)},
      ${quote(fixture.providerOrganizationId)}::uuid,'active'),
    (${quote(fixture.duplicateOperatorUserId)}::uuid,'MSP Duplicate Operator',
      ${quote(`msp-race-duplicate-${fixture.duplicateOperatorUserId}@local.test`)},
      ${quote(fixture.providerOrganizationId)}::uuid,'active'),
    (${quote(fixture.selectionOperatorUserId)}::uuid,'MSP Selection Operator',
      ${quote(`msp-race-selection-${fixture.selectionOperatorUserId}@local.test`)},
      ${quote(fixture.providerOrganizationId)}::uuid,'active'),
    (${quote(fixture.mutationOperatorUserId)}::uuid,'MSP Mutation Operator',
      ${quote(`msp-race-mutation-${fixture.mutationOperatorUserId}@local.test`)},
      ${quote(fixture.providerOrganizationId)}::uuid,'active'),
    (${quote(fixture.deniedMutationOperatorUserId)}::uuid,'MSP Denied Operator',
      ${quote(`msp-race-denied-${fixture.deniedMutationOperatorUserId}@local.test`)},
      ${quote(fixture.providerOrganizationId)}::uuid,'active'),
    (${quote(fixture.clientOwnerUserId)}::uuid,'MSP Client Owner',
      ${quote(`msp-race-client-${fixture.clientOwnerUserId}@local.test`)},
      ${quote(fixture.selectionClientOrganizationId)}::uuid,'active');
  commit;
`;

const cleanup = `
  begin;
  set local session_replication_role=replica;
  delete from public.profiles where id in (${uuidSql(userIds)});
  delete from public.client_operations where organization_id in (${uuidSql(organizationIds)});
  delete from public.client_events where organization_id in (${uuidSql(organizationIds)});
  delete from public.clients where organization_id in (${uuidSql(organizationIds)});
  delete from public.managed_service_control_operations
  where operation_id in (${uuidSql(operationIds)});
  delete from public.managed_service_events
  where provider_organization_id=${quote(fixture.providerOrganizationId)}::uuid;
  delete from public.managed_service_operator_assignments
  where provider_organization_id=${quote(fixture.providerOrganizationId)}::uuid;
  delete from public.managed_service_relationships
  where provider_organization_id=${quote(fixture.providerOrganizationId)}::uuid;
  delete from public.organization_memberships
  where user_id in (${uuidSql(userIds)});
  delete from public.organization_direct_mail_entitlements
  where organization_id in (${uuidSql(organizationIds)});
  delete from public.organization_client_operations_entitlements
  where organization_id in (${uuidSql(organizationIds)});
  delete from public.organizations where id in (${uuidSql(organizationIds)});
  delete from auth.users where id in (${uuidSql(userIds)});
  commit;
`;

async function providerRelationshipKey(clientName) {
  return must("provider relationship locator", authenticated(
    fixture.providerOwnerUserId,
    `select relationship_key from public.get_provider_managed_relationships()
     where client_name=${quote(clientName)};`,
  ));
}

async function providerOperatorKey(relationshipKey, operatorName) {
  return must("provider operator locator", authenticated(
    fixture.providerOwnerUserId,
    `select operator_key
     from public.get_provider_managed_operator_candidates(${quote(relationshipKey)})
     where operator_name=${quote(operatorName)};`,
  ));
}

async function clientRelationshipKey(clientOrganizationId) {
  await must("select client owner context", `
    update public.profiles
    set active_organization_id=${quote(clientOrganizationId)}::uuid,
        active_managed_service_assignment_id=null
    where id=${quote(fixture.clientOwnerUserId)}::uuid;
  `);
  return must("client relationship locator", authenticated(
    fixture.clientOwnerUserId,
    "select relationship_key from public.get_client_managed_relationships();",
  ));
}

async function assignmentSelectionKey(operatorUserId, clientName) {
  return must("managed selection locator", authenticated(
    operatorUserId,
    `select organization_key from public.get_my_organization_choices()
     where organization_name=${quote(clientName)};`,
  ));
}

async function provisionFixtureRelationship(clientOrganizationId, operationId) {
  const result = await must("fixture relationship provisioning", serviceRole(
    provisionCall(clientOrganizationId, operationId, ["client_core"]),
  ));
  if (result !== "active|1") {
    throw new Error("fixture relationship provisioning: unexpected result");
  }
}

async function assignFixtureOperator(clientName, operatorName, operationId) {
  const relationshipKey = await providerRelationshipKey(clientName);
  const operatorKey = await providerOperatorKey(relationshipKey, operatorName);
  const result = await must("fixture operator assignment", authenticated(
    fixture.providerOwnerUserId,
    assignCall(relationshipKey, operatorKey, operationId),
  ));
  if (result !== "active|1") {
    throw new Error("fixture operator assignment: unexpected result");
  }
  return relationshipKey;
}

async function verifyDeniedClientCore(userId, organizationId, name) {
  const result = await psql(authenticated(userId, `
    select count(*) from public.get_clients(
      ${quote(organizationId)}::uuid,'active',100
    );
  `));
  expectSafeFailure(name, result, "NOT_AUTHORIZED");
}

let setupComplete = false;
try {
  await must("Managed Service concurrency setup", setup);
  setupComplete = true;

  const replayLeader = startPsql(`
    begin;
    set local lock_timeout='5s';
    set local statement_timeout='35s';
    select pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(${quote(fixture.replayOperationId)},0)
    );
    select 'MSP_REPLAY_LOCKED';
    select pg_catalog.pg_sleep(4);
    set local request.jwt.claim.role='service_role';
    set local role service_role;
    ${provisionCall(
      fixture.replayClientOrganizationId,
      fixture.replayOperationId,
      ["client_core"],
    )}
    commit;
  `, "MSP_REPLAY_LOCKED");
  await requireReady(replayLeader, "concurrent exact replay");
  const replayFollower = startPsql(serviceRole(
    `select 'MSP_REPLAY_READY';
     ${provisionCall(
       fixture.replayClientOrganizationId,
       fixture.replayOperationId,
       ["client_core"],
     )}`,
    "atlas_msp_replay_follower",
  ), "MSP_REPLAY_READY");
  await requireReady(replayFollower, "concurrent exact replay follower");
  await requireLockWait("atlas_msp_replay_follower", "concurrent exact replay");
  const replayRace = await Promise.all([replayLeader.result, replayFollower.result]);
  if (replayRace.some((result) => !result.ok)
    || replayRace.some((result) => !result.stdout.endsWith("active|1"))) {
    throw new Error("concurrent exact replay: unexpected database outcome");
  }
  const replayEvidence = await must("concurrent exact replay evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.managed_service_relationships
       where client_organization_id=${quote(fixture.replayClientOrganizationId)}::uuid),
      (select count(*) from public.managed_service_control_operations as operation
       join public.managed_service_relationships as relationship
         on relationship.id=operation.relationship_id
       where relationship.client_organization_id=${quote(fixture.replayClientOrganizationId)}::uuid),
      (select count(*) from public.managed_service_events
       where client_organization_id=${quote(fixture.replayClientOrganizationId)}::uuid)
    );
  `);
  if (replayEvidence !== "1|1|1") {
    throw new Error("concurrent exact replay: evidence cardinality mismatch");
  }
  console.log("PASS: concurrent exact replay preserves one relationship, operation, and event");

  const changedReplay = await psql(serviceRole(provisionCall(
    fixture.replayClientOrganizationId,
    fixture.replayOperationId,
    ["client_core", "reporting"],
  )));
  expectSafeFailure(
    "changed operation payload",
    changedReplay,
    "MANAGED_SERVICE_OPERATION_CONFLICT",
  );
  if (await must("changed replay residue", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.managed_service_control_operations
       where operation_id=${quote(fixture.replayOperationId)}::uuid),
      (select count(*) from public.managed_service_events
       where client_organization_id=${quote(fixture.replayClientOrganizationId)}::uuid)
    );
  `) !== "1|1") {
    throw new Error("changed operation payload: evidence residue mismatch");
  }
  console.log("PASS: changed operation payload conflicts without evidence residue");

  await provisionFixtureRelationship(
    fixture.duplicateClientOrganizationId,
    fixture.duplicateProvisionOperationId,
  );
  const duplicateRelationshipKey = await providerRelationshipKey("MSP duplicate client");
  const duplicateOperatorKey = await providerOperatorKey(
    duplicateRelationshipKey,
    "MSP Duplicate Operator",
  );
  const duplicateLeader = startPsql(`
    begin;
    set local lock_timeout='5s';
    set local statement_timeout='35s';
    select 1 from public.managed_service_relationships
    where client_organization_id=${quote(fixture.duplicateClientOrganizationId)}::uuid
    for update;
    select 'MSP_DUPLICATE_LOCKED';
    select pg_catalog.pg_sleep(4);
    set local request.jwt.claim.sub=${quote(fixture.providerOwnerUserId)};
    set local request.jwt.claim.role='authenticated';
    set local role authenticated;
    ${assignCall(
      duplicateRelationshipKey,
      duplicateOperatorKey,
      fixture.duplicateWinnerOperationId,
    )}
    commit;
  `, "MSP_DUPLICATE_LOCKED");
  await requireReady(duplicateLeader, "duplicate assignment leader");
  const duplicateFollower = startPsql(authenticated(
    fixture.providerOwnerUserId,
    `select 'MSP_DUPLICATE_READY';
     ${assignCall(
       duplicateRelationshipKey,
       duplicateOperatorKey,
       fixture.duplicateLoserOperationId,
     )}`,
    "atlas_msp_duplicate_follower",
  ), "MSP_DUPLICATE_READY");
  await requireReady(duplicateFollower, "duplicate assignment follower");
  await requireLockWait(
    "atlas_msp_duplicate_follower",
    "concurrent duplicate assignment",
  );
  const duplicateRace = await Promise.all([
    duplicateLeader.result,
    duplicateFollower.result,
  ]);
  if (!duplicateRace[0].ok || !duplicateRace[0].stdout.endsWith("active|1")) {
    throw new Error("concurrent duplicate assignment: winner failed");
  }
  expectSafeFailure(
    "concurrent duplicate assignment loser",
    duplicateRace[1],
    "MANAGED_SERVICE_STALE_VERSION",
  );
  const duplicateEvidence = await must("duplicate assignment evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.managed_service_operator_assignments
       where client_organization_id=${quote(fixture.duplicateClientOrganizationId)}::uuid),
      (select count(*) from public.managed_service_control_operations as operation
       join public.managed_service_relationships as relationship
         on relationship.id=operation.relationship_id
       where relationship.client_organization_id=${quote(fixture.duplicateClientOrganizationId)}::uuid
         and operation.command_type='assign_operator'),
      (select count(*) from public.managed_service_events
       where client_organization_id=${quote(fixture.duplicateClientOrganizationId)}::uuid
         and action='operator_assigned'),
      (select count(*) from public.managed_service_control_operations
       where operation_id=${quote(fixture.duplicateLoserOperationId)}::uuid),
      (select count(*) from public.organization_memberships
       where organization_id=${quote(fixture.duplicateClientOrganizationId)}::uuid
         and user_id=${quote(fixture.duplicateOperatorUserId)}::uuid
         and status='archived')
    );
  `);
  if (duplicateEvidence !== "1|1|1|0|1") {
    throw new Error("concurrent duplicate assignment: evidence residue mismatch");
  }
  console.log("PASS: concurrent duplicate assignment has one winner and zero loser residue");

  await provisionFixtureRelationship(
    fixture.selectionClientOrganizationId,
    fixture.selectionProvisionOperationId,
  );
  await assignFixtureOperator(
    "MSP selection client",
    "MSP Selection Operator",
    fixture.selectionAssignmentOperationId,
  );
  const selectionKey = await assignmentSelectionKey(
    fixture.selectionOperatorUserId,
    "MSP selection client",
  );
  const selectionRelationshipKey = await clientRelationshipKey(
    fixture.selectionClientOrganizationId,
  );
  const selectionLeader = startPsql(authenticated(
    fixture.selectionOperatorUserId,
    `select public.set_active_managed_organization_by_key(${quote(selectionKey)});
     select 'MSP_SELECTION_LOCKED';
     select pg_catalog.pg_sleep(4);`,
  ), "MSP_SELECTION_LOCKED");
  await requireReady(selectionLeader, "managed selection leader");
  const selectionRevocation = startPsql(authenticated(
    fixture.clientOwnerUserId,
    `select 'MSP_SELECTION_REVOKE_READY';
     ${revokeCall(
       selectionRelationshipKey,
       fixture.selectionRevocationOperationId,
     )}`,
    "atlas_msp_selection_revoke",
  ), "MSP_SELECTION_REVOKE_READY");
  await requireReady(selectionRevocation, "managed selection revocation follower");
  await requireLockWait(
    "atlas_msp_selection_revoke",
    "managed selection versus relationship revocation",
  );
  const selectionRace = await Promise.all([
    selectionLeader.result,
    selectionRevocation.result,
  ]);
  if (selectionRace.some((result) => !result.ok)
    || !selectionRace[1].stdout.endsWith("revoked|3")) {
    throw new Error("managed selection versus relationship revocation: invalid serialization");
  }
  const selectionDeniedContext = await must("revoked selection context", authenticated(
    fixture.selectionOperatorUserId,
    "select count(*) from public.get_current_managed_service_context();",
  ));
  if (selectionDeniedContext !== "0") {
    throw new Error("managed selection revocation: stale context remained authoritative");
  }
  await verifyDeniedClientCore(
    fixture.selectionOperatorUserId,
    fixture.selectionClientOrganizationId,
    "managed selection post-revocation Client Core denial",
  );
  if (await must("selection revocation evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.managed_service_control_operations as operation
       join public.managed_service_relationships as relationship
         on relationship.id=operation.relationship_id
       where relationship.client_organization_id=${quote(fixture.selectionClientOrganizationId)}::uuid),
      (select count(*) from public.managed_service_events
       where client_organization_id=${quote(fixture.selectionClientOrganizationId)}::uuid),
      (select count(*) from public.managed_service_operator_assignments
       where client_organization_id=${quote(fixture.selectionClientOrganizationId)}::uuid
         and status='revoked')
    );
  `) !== "3|3|1") {
    throw new Error("managed selection revocation: evidence cardinality mismatch");
  }
  console.log("PASS: managed selection serializes before revocation and is denied immediately afterward");

  await provisionFixtureRelationship(
    fixture.mutationClientOrganizationId,
    fixture.mutationProvisionOperationId,
  );
  await assignFixtureOperator(
    "MSP mutation client",
    "MSP Mutation Operator",
    fixture.mutationAssignmentOperationId,
  );
  const mutationSelectionKey = await assignmentSelectionKey(
    fixture.mutationOperatorUserId,
    "MSP mutation client",
  );
  await must("enter mutation managed context", authenticated(
    fixture.mutationOperatorUserId,
    `select public.set_active_managed_organization_by_key(${quote(mutationSelectionKey)});`,
  ));
  const mutationRelationshipKey = await clientRelationshipKey(
    fixture.mutationClientOrganizationId,
  );
  const mutationLeader = startPsql(`
    begin;
    set local lock_timeout='5s';
    set local statement_timeout='35s';
    select 1 from public.managed_service_relationships
    where client_organization_id=${quote(fixture.mutationClientOrganizationId)}::uuid
    for update;
    set local request.jwt.claim.sub=${quote(fixture.mutationOperatorUserId)};
    set local request.jwt.claim.role='authenticated';
    set local role authenticated;
    select 'MSP_MUTATION_ACCEPTED'
    from public.create_client(
      ${quote(fixture.mutationClientOrganizationId)}::uuid,
      ${quote(fixture.mutationClientOperationId)}::uuid,
      'MSP committed race client',null
    );
    select 'MSP_MUTATION_LOCKED';
    select pg_catalog.pg_sleep(4);
    commit;
  `, "MSP_MUTATION_LOCKED");
  await requireReady(mutationLeader, "delegated mutation leader");
  const mutationRevocation = startPsql(authenticated(
    fixture.clientOwnerUserId,
    `select 'MSP_MUTATION_REVOKE_READY';
     ${revokeCall(
       mutationRelationshipKey,
       fixture.mutationRevocationOperationId,
     )}`,
    "atlas_msp_mutation_revoke",
  ), "MSP_MUTATION_REVOKE_READY");
  await requireReady(mutationRevocation, "delegated mutation revocation follower");
  await requireLockWait(
    "atlas_msp_mutation_revoke",
    "delegated mutation versus relationship revocation",
  );
  const mutationRace = await Promise.all([
    mutationLeader.result,
    mutationRevocation.result,
  ]);
  if (mutationRace.some((result) => !result.ok)
    || !mutationRace[1].stdout.endsWith("revoked|3")) {
    throw new Error("delegated mutation versus relationship revocation: invalid serialization");
  }
  await verifyDeniedClientCore(
    fixture.mutationOperatorUserId,
    fixture.mutationClientOrganizationId,
    "delegated mutation post-revocation denial",
  );
  if (await must("mutation-first evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.clients
       where organization_id=${quote(fixture.mutationClientOrganizationId)}::uuid),
      (select count(*) from public.client_operations
       where organization_id=${quote(fixture.mutationClientOrganizationId)}::uuid),
      (select count(*) from public.client_events
       where organization_id=${quote(fixture.mutationClientOrganizationId)}::uuid),
      (select count(*) from public.managed_service_events
       where client_organization_id=${quote(fixture.mutationClientOrganizationId)}::uuid
         and event_kind='delegated_mutation'),
      (select count(*) from public.managed_service_events
       where client_organization_id=${quote(fixture.mutationClientOrganizationId)}::uuid
         and event_kind='control')
    );
  `) !== "1|1|1|1|3") {
    throw new Error("mutation-first serialization: immutable evidence mismatch");
  }
  console.log("PASS: delegated Client Core mutation commits before revocation with one evidence chain");

  await provisionFixtureRelationship(
    fixture.deniedMutationClientOrganizationId,
    fixture.deniedMutationProvisionOperationId,
  );
  await assignFixtureOperator(
    "MSP denied client",
    "MSP Denied Operator",
    fixture.deniedMutationAssignmentOperationId,
  );
  const deniedMutationSelectionKey = await assignmentSelectionKey(
    fixture.deniedMutationOperatorUserId,
    "MSP denied client",
  );
  await must("enter denied mutation managed context", authenticated(
    fixture.deniedMutationOperatorUserId,
    `select public.set_active_managed_organization_by_key(${quote(deniedMutationSelectionKey)});`,
  ));
  const deniedMutationRelationshipKey = await clientRelationshipKey(
    fixture.deniedMutationClientOrganizationId,
  );
  const revocationLeader = startPsql(authenticated(
    fixture.clientOwnerUserId,
    `${revokeCall(
      deniedMutationRelationshipKey,
      fixture.deniedMutationRevocationOperationId,
    )}
     select 'MSP_REVOCATION_LOCKED';
     select pg_catalog.pg_sleep(4);`,
  ), "MSP_REVOCATION_LOCKED");
  await requireReady(revocationLeader, "relationship revocation leader");
  const deniedMutation = startPsql(authenticated(
    fixture.deniedMutationOperatorUserId,
    `select 'MSP_DENIED_MUTATION_READY';
     select 'MSP_DENIED_MUTATION_ACCEPTED'
     from public.create_client(
       ${quote(fixture.deniedMutationClientOrganizationId)}::uuid,
       ${quote(fixture.deniedMutationClientOperationId)}::uuid,
       'MSP rejected race client',null
     );`,
    "atlas_msp_denied_mutation",
  ), "MSP_DENIED_MUTATION_READY");
  await requireReady(deniedMutation, "denied delegated mutation follower");
  await requireLockWait(
    "atlas_msp_denied_mutation",
    "relationship revocation versus delegated mutation",
  );
  const deniedMutationRace = await Promise.all([
    revocationLeader.result,
    deniedMutation.result,
  ]);
  if (!deniedMutationRace[0].ok
    || !deniedMutationRace[0].stdout.includes("revoked|3")) {
    throw new Error("revocation-first delegated mutation race: revocation failed");
  }
  expectSafeFailure(
    "revocation-first delegated mutation loser",
    deniedMutationRace[1],
    "NOT_AUTHORIZED",
  );
  await verifyDeniedClientCore(
    fixture.deniedMutationOperatorUserId,
    fixture.deniedMutationClientOrganizationId,
    "revocation-first post-revocation denial",
  );
  if (await must("revocation-first residue", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.clients
       where organization_id=${quote(fixture.deniedMutationClientOrganizationId)}::uuid),
      (select count(*) from public.client_operations
       where operation_id=${quote(fixture.deniedMutationClientOperationId)}::uuid),
      (select count(*) from public.client_events
       where organization_id=${quote(fixture.deniedMutationClientOrganizationId)}::uuid),
      (select count(*) from public.managed_service_events
       where client_organization_id=${quote(fixture.deniedMutationClientOrganizationId)}::uuid
         and event_kind='delegated_mutation'),
      (select count(*) from public.managed_service_control_operations
       where operation_id=${quote(fixture.deniedMutationClientOperationId)}::uuid),
      (select count(*) from public.managed_service_events
       where client_organization_id=${quote(fixture.deniedMutationClientOrganizationId)}::uuid
         and event_kind='control')
    );
  `) !== "0|0|0|0|0|3") {
    throw new Error("revocation-first serialization: loser left evidence residue");
  }
  console.log("PASS: revocation-first delegated Client Core mutation is denied with zero loser residue");
} finally {
  if (setupComplete) {
    await must("Managed Service concurrency cleanup", cleanup);
    const residue = await must("Managed Service concurrency residue", `
      select pg_catalog.concat_ws('|',
        (select count(*) from auth.users where id in (${uuidSql(userIds)})),
        (select count(*) from public.profiles where id in (${uuidSql(userIds)})),
        (select count(*) from public.organizations where id in (${uuidSql(organizationIds)})),
        (select count(*) from public.organization_memberships
         where user_id in (${uuidSql(userIds)})),
        (select count(*) from public.organization_client_operations_entitlements
         where organization_id in (${uuidSql(organizationIds)})),
        (select count(*) from public.organization_direct_mail_entitlements
         where organization_id in (${uuidSql(organizationIds)})),
        (select count(*) from public.managed_service_relationships
         where provider_organization_id=${quote(fixture.providerOrganizationId)}::uuid),
        (select count(*) from public.managed_service_operator_assignments
         where provider_organization_id=${quote(fixture.providerOrganizationId)}::uuid),
        (select count(*) from public.managed_service_events
         where provider_organization_id=${quote(fixture.providerOrganizationId)}::uuid),
        (select count(*) from public.managed_service_control_operations
         where operation_id in (${uuidSql(operationIds)})),
        (select count(*) from public.clients
         where organization_id in (${uuidSql(organizationIds)})),
        (select count(*) from public.client_events
         where organization_id in (${uuidSql(organizationIds)})),
        (select count(*) from public.client_operations
         where organization_id in (${uuidSql(organizationIds)}))
      );
    `);
    if (residue !== "0|0|0|0|0|0|0|0|0|0|0|0|0") {
      throw new Error("Managed Service concurrency cleanup left fixture residue");
    }
    console.log("PASS: Managed Service concurrency fixture cleanup verified");
  }
}
