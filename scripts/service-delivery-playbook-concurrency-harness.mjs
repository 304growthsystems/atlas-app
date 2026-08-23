import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const uuidSql = (values) => values.map((value) => `${quote(value)}::uuid`).join(",");
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const safeTokens = [
  "SERVICE_PLAYBOOK_STALE_VERSION",
  "SERVICE_PLAYBOOK_ALREADY_APPLIED",
  "SERVICE_PLAYBOOK_OPERATION_CONFLICT",
  "CLIENT_SERVICE_ALREADY_CURRENT",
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
  serviceDefinitionId: randomUUID(),
  clientId: randomUUID(),
  relationshipId: randomUUID(),
  assignmentId: randomUUID(),
  createDraftOperationId: randomUUID(),
  replaceDraftOperationId: randomUUID(),
  activationWinnerOperationId: randomUUID(),
  activationLoserOperationId: randomUUID(),
  applicationWinnerOperationId: randomUUID(),
  applicationLoserOperationId: randomUUID(),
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

const obligationTemplates = `[
  {"family_code":"monthly_review","title":"Monthly Review",
   "instructions":"Record the completed monthly review.","schedule_type":"monthly",
   "first_due_offset_days":0,"completion_evidence_required":true,
   "responsible_role":"owner","display_order":1}
]`;
const requestTemplates = `[
  {"family_code":"approve_content","kind":"approval",
   "title":"Approve monthly content","instructions":"Review and approve the monthly content.",
   "channel":"email","sensitivity":"standard","first_due_offset_days":2,
   "responsible_role":"owner","display_order":1}
]`;

const setup = `
  begin;
  insert into auth.users(
    id,instance_id,aud,role,email,encrypted_password,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values
    (${quote(fixture.providerUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`playbook-race-provider-${fixture.providerUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now()),
    (${quote(fixture.clientOwnerUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`playbook-race-owner-${fixture.clientOwnerUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now());
  insert into public.organizations(id,name,timezone,status,timezone_confirmed) values
    (${quote(fixture.providerOrganizationId)}::uuid,'Playbook Race Provider',
      'America/New_York','active',true),
    (${quote(fixture.clientOrganizationId)}::uuid,'Playbook Race Client',
      'America/New_York','active',true);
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
  insert into public.profiles(
    id,display_name,normalized_email,active_organization_id,status
  ) values
    (${quote(fixture.providerUserId)}::uuid,'Playbook Race Provider',
      ${quote(`playbook-race-provider-${fixture.providerUserId}@local.test`)},
      ${quote(fixture.clientOrganizationId)}::uuid,'active'),
    (${quote(fixture.clientOwnerUserId)}::uuid,'Playbook Race Owner',
      ${quote(`playbook-race-owner-${fixture.clientOwnerUserId}@local.test`)},
      ${quote(fixture.clientOrganizationId)}::uuid,'active');
  insert into public.organization_client_operations_entitlements(organization_id,enabled)
  values (${quote(fixture.clientOrganizationId)}::uuid,true)
  on conflict (organization_id) do update set enabled=excluded.enabled;
  insert into public.service_definitions(id,organization_id,code,name,status)
  values (${quote(fixture.serviceDefinitionId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    'race_delivery','Race Delivery','active');
  insert into public.clients(
    id,organization_id,name,normalized_name,status,primary_account_owner_membership_id
  ) values (${quote(fixture.clientId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    'Playbook Race Account','playbook race account','active',
    ${quote(fixture.clientOwnerMembershipId)}::uuid);
  insert into public.managed_service_relationships(
    id,provider_organization_id,client_organization_id,scopes,status
  ) values (${quote(fixture.relationshipId)}::uuid,
    ${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    array['client_requests','service_delivery']::public.managed_service_scope[],'active');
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
    array['client_requests','service_delivery']::public.managed_service_scope[],'active');
  update public.profiles
  set active_managed_service_assignment_id=${quote(fixture.assignmentId)}::uuid
  where id=${quote(fixture.providerUserId)}::uuid;
  commit;
`;

const cleanup = `
  begin;
  set local session_replication_role=replica;
  delete from public.service_delivery_playbook_application_requests
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_delivery_playbook_application_obligations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_delivery_playbook_operations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_delivery_playbook_events
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_delivery_playbook_applications
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_request_operations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_request_events
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_requests
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_occurrence_operation_results
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_occurrence_operations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_occurrence_resolution_evidence
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_obligation_occurrences
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_obligation_operations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_obligation_events
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_delivery_playbook_request_templates
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_delivery_playbook_obligation_templates
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_obligations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_service_operations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_service_events
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_services
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_delivery_playbook_versions
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_delivery_playbooks
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.managed_service_control_operations
    where relationship_id=${quote(fixture.relationshipId)}::uuid;
  delete from public.managed_service_events
    where relationship_id=${quote(fixture.relationshipId)}::uuid;
  delete from public.profiles where id in (${uuidSql(userIds)});
  delete from public.managed_service_operator_assignments
    where id=${quote(fixture.assignmentId)}::uuid;
  delete from public.managed_service_relationships
    where id=${quote(fixture.relationshipId)}::uuid;
  delete from public.clients where id=${quote(fixture.clientId)}::uuid;
  delete from public.service_definition_operations
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_definition_events
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.service_definitions where id=${quote(fixture.serviceDefinitionId)}::uuid;
  delete from public.organization_memberships where user_id in (${uuidSql(userIds)});
  delete from public.organization_direct_mail_entitlements
    where organization_id in (${uuidSql(organizationIds)});
  delete from public.organization_client_operations_entitlements
    where organization_id in (${uuidSql(organizationIds)});
  delete from public.organizations where id in (${uuidSql(organizationIds)});
  delete from auth.users where id in (${uuidSql(userIds)});
  commit;
`;

function activateCall(playbookKey, operationId, expectedRevision) {
  return `
    select playbook_state::text || '|' || playbook_revision::text || '|' || replayed::text
    from public.activate_service_delivery_playbook_version(
      ${quote(fixture.clientOrganizationId)}::uuid,'race_delivery',
      ${quote(playbookKey)},${expectedRevision},${quote(operationId)}::uuid
    );
  `;
}

function applyCall(playbookKey, clientKey, ownerKey, firstDueOn, operationId) {
  return `
    select client_service_status || '|' || obligation_count::text || '|' ||
      request_count::text || '|' || replayed::text
    from public.apply_service_delivery_playbook(
      ${quote(fixture.clientOrganizationId)}::uuid,'race_delivery',
      ${quote(playbookKey)},3,${quote(clientKey)},${quote(ownerKey)},
      ${quote(firstDueOn)}::date,${quote(operationId)}::uuid
    );
  `;
}

let setupComplete = false;
try {
  await must("Playbook concurrency setup", setup);
  setupComplete = true;

  const draftOutput = await must("create draft", authenticated(
    fixture.clientOwnerUserId,
    `select playbook_key || '|' || playbook_revision::text
     from public.create_service_delivery_playbook_draft(
       ${quote(fixture.clientOrganizationId)}::uuid,'race_delivery',
       ${quote(fixture.createDraftOperationId)}::uuid,
       'Race Delivery Playbook','Concurrency fixture Playbook.');`,
  ));
  const [ownerDraftKey] = draftOutput.split("|");
  const replaceOutput = await must("replace draft", authenticated(
    fixture.clientOwnerUserId,
    `select playbook_revision::text
     from public.replace_service_delivery_playbook_draft(
       ${quote(fixture.clientOrganizationId)}::uuid,'race_delivery',
       ${quote(ownerDraftKey)},1,${quote(fixture.replaceDraftOperationId)}::uuid,
       'Race Delivery Playbook','Concurrency fixture Playbook.',
       ${quote(obligationTemplates)}::jsonb,${quote(requestTemplates)}::jsonb);`,
  ));
  if (replaceOutput !== "2") throw new Error("replace draft: unexpected revision");

  const versionId = await must("version locator", `
    select version.id from public.service_delivery_playbook_versions as version
    join public.service_delivery_playbooks as playbook on playbook.id=version.playbook_id
    where playbook.service_definition_id=${quote(fixture.serviceDefinitionId)}::uuid
      and version.state='draft';
  `);
  const activationMarker = "PLAYBOOK_ACTIVATION_LEADER_LOCKED";
  const activationLeader = startPsql(`
    begin;
    set local lock_timeout='25s'; set local statement_timeout='35s';
    select 1 from public.service_delivery_playbook_versions
      where id=${quote(versionId)}::uuid for update;
    select ${quote(activationMarker)};
    select pg_catalog.pg_sleep(3);
    set local request.jwt.claim.sub=${quote(fixture.clientOwnerUserId)};
    set local request.jwt.claim.role='authenticated'; set local role authenticated;
    ${activateCall(ownerDraftKey, fixture.activationWinnerOperationId, 2)}
    commit;
  `, activationMarker);
  await requireReady(activationLeader, "activation leader");
  const activationFollower = startPsql(authenticated(
    fixture.clientOwnerUserId,
    `select 'PLAYBOOK_ACTIVATION_FOLLOWER_READY';
     ${activateCall(ownerDraftKey, fixture.activationLoserOperationId, 2)}`,
    "atlas_playbook_activation_follower",
  ), "PLAYBOOK_ACTIVATION_FOLLOWER_READY");
  await requireReady(activationFollower, "activation follower");
  await requireLockWait("atlas_playbook_activation_follower", "concurrent activation");
  const [activationWinner, activationLoser] = await Promise.all([
    activationLeader.result, activationFollower.result,
  ]);
  if (!activationWinner.ok || !activationWinner.stdout.includes("active|3|false")) {
    throw new Error("concurrent activation: winner outcome mismatch");
  }
  expectFailure("concurrent activation loser", activationLoser, ["SERVICE_PLAYBOOK_STALE_VERSION"]);
  const activationEvidence = await must("activation evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.service_delivery_playbook_operations
       where operation_id=${quote(fixture.activationWinnerOperationId)}::uuid),
      (select count(*) from public.service_delivery_playbook_operations
       where operation_id=${quote(fixture.activationLoserOperationId)}::uuid),
      (select count(*) from public.service_delivery_playbook_events
       where event_type='activated' and playbook_version_id=${quote(versionId)}::uuid));
  `);
  if (activationEvidence !== "1|0|1") {
    throw new Error(`concurrent activation: evidence mismatch ${activationEvidence}`);
  }
  const activationReplay = await must("activation exact replay", authenticated(
    fixture.clientOwnerUserId,
    activateCall(ownerDraftKey, fixture.activationWinnerOperationId, 2),
  ));
  if (activationReplay !== "active|3|true") throw new Error("activation replay mismatch");
  const activationChanged = await psql(authenticated(
    fixture.clientOwnerUserId,
    activateCall(ownerDraftKey, fixture.activationWinnerOperationId, 3),
  ));
  expectFailure("activation changed replay", activationChanged, ["SERVICE_PLAYBOOK_OPERATION_CONFLICT"]);
  console.log("PASS: concurrent activation has one winner, exact replay, and zero loser evidence");

  const providerPlaybookKey = await must("provider Playbook key", authenticated(
    fixture.providerUserId,
    `select playbook_key from public.get_service_delivery_playbooks(
       ${quote(fixture.clientOrganizationId)}::uuid,'race_delivery'
     ) where playbook_state='active';`,
  ));
  const optionOutput = await must("application options", authenticated(
    fixture.providerUserId,
    `select (client.value->>'client_key') || '|' || (owner.value->>'owner_key')
     from public.get_service_delivery_playbook_application_options(
       ${quote(fixture.clientOrganizationId)}::uuid,'race_delivery',
       ${quote(providerPlaybookKey)},100
     ) as options
     cross join lateral pg_catalog.jsonb_array_elements(options.eligible_clients) client(value)
     cross join lateral pg_catalog.jsonb_array_elements(options.eligible_owners) owner(value)
     where client.value->>'name'='Playbook Race Account'
       and owner.value->>'display_name'='Playbook Race Owner';`,
  ));
  const [clientKey, ownerKey] = optionOutput.split("|");
  const firstDueOn = await must("Organization-local date", `
    select public.client_service_effective_date(
      ${quote(fixture.clientOrganizationId)}::uuid,pg_catalog.statement_timestamp()
    );
  `);

  const applicationMarker = "PLAYBOOK_APPLICATION_LEADER_LOCKED";
  const applicationLeader = startPsql(`
    begin;
    set local lock_timeout='25s'; set local statement_timeout='40s';
    select 1 from public.service_delivery_playbook_versions
      where id=${quote(versionId)}::uuid for update;
    select ${quote(applicationMarker)};
    select pg_catalog.pg_sleep(3);
    set local request.jwt.claim.sub=${quote(fixture.providerUserId)};
    set local request.jwt.claim.role='authenticated'; set local role authenticated;
    ${applyCall(
      providerPlaybookKey, clientKey, ownerKey, firstDueOn,
      fixture.applicationWinnerOperationId,
    )}
    commit;
  `, applicationMarker);
  await requireReady(applicationLeader, "application leader");
  const applicationFollower = startPsql(authenticated(
    fixture.providerUserId,
    `select 'PLAYBOOK_APPLICATION_FOLLOWER_READY';
     ${applyCall(
       providerPlaybookKey, clientKey, ownerKey, firstDueOn,
       fixture.applicationLoserOperationId,
     )}`,
    "atlas_playbook_application_follower",
  ), "PLAYBOOK_APPLICATION_FOLLOWER_READY");
  await requireReady(applicationFollower, "application follower");
  await requireLockWait("atlas_playbook_application_follower", "concurrent application");
  const [applicationWinner, applicationLoser] = await Promise.all([
    applicationLeader.result, applicationFollower.result,
  ]);
  if (!applicationWinner.ok || !applicationWinner.stdout.includes("active|1|1|false")) {
    throw new Error("concurrent application: winner outcome mismatch");
  }
  expectFailure("concurrent application loser", applicationLoser, [
    "SERVICE_PLAYBOOK_ALREADY_APPLIED", "CLIENT_SERVICE_ALREADY_CURRENT",
  ]);
  const applicationEvidence = await must("application evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.client_services where client_id=${quote(fixture.clientId)}::uuid),
      (select count(*) from public.service_delivery_playbook_applications
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.service_obligations
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.client_requests
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid
         and source_system='atlas.playbook'),
      (select count(*) from public.service_delivery_playbook_application_obligations
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.service_delivery_playbook_application_requests
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.service_delivery_playbook_operations
       where operation_id=${quote(fixture.applicationWinnerOperationId)}::uuid),
      (select count(*) from public.service_delivery_playbook_operations
       where operation_id=${quote(fixture.applicationLoserOperationId)}::uuid));
  `);
  if (applicationEvidence !== "1|1|1|1|1|1|1|0") {
    throw new Error(`concurrent application: residue mismatch ${applicationEvidence}`);
  }
  const applicationReplay = await must("application exact replay", authenticated(
    fixture.providerUserId,
    applyCall(
      providerPlaybookKey, clientKey, ownerKey, firstDueOn,
      fixture.applicationWinnerOperationId,
    ),
  ));
  if (applicationReplay !== "active|1|1|true") throw new Error("application replay mismatch");
  const applicationChanged = await psql(authenticated(
    fixture.providerUserId,
    applyCall(
      providerPlaybookKey, clientKey, ownerKey,
      new Date(`${firstDueOn}T12:00:00Z`).toISOString().slice(0, 10),
      fixture.applicationWinnerOperationId,
    ).replace(`${quote(firstDueOn)}::date`, `(${quote(firstDueOn)}::date + 1)`),
  ));
  expectFailure("application changed replay", applicationChanged, ["SERVICE_PLAYBOOK_OPERATION_CONFLICT"]);
  console.log("PASS: concurrent application has one winner, exact replay, and zero loser residue");
} finally {
  if (setupComplete) {
    await must("Playbook concurrency cleanup", cleanup);
    const residue = await must("Playbook concurrency cleanup verification", `
      select pg_catalog.concat_ws('|',
        (select count(*) from auth.users where id in (${uuidSql(userIds)})),
        (select count(*) from public.profiles where id in (${uuidSql(userIds)})),
        (select count(*) from public.organizations where id in (${uuidSql(organizationIds)})),
        (select count(*) from public.organization_memberships where user_id in (${uuidSql(userIds)})),
        (select count(*) from public.service_delivery_playbooks
         where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.service_delivery_playbook_applications
         where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.client_services where client_id=${quote(fixture.clientId)}::uuid),
        (select count(*) from public.service_obligations
         where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.client_requests
         where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.managed_service_relationships
         where id=${quote(fixture.relationshipId)}::uuid));
    `);
    if (residue !== "0|0|0|0|0|0|0|0|0|0") {
      throw new Error(`Playbook concurrency cleanup left fixture residue: ${residue}`);
    }
    console.log("PASS: Service Delivery Playbook concurrency fixture cleanup verified");
  }
}
