import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const uuidSql = (values) => values.map((value) => `${quote(value)}::uuid`).join(",");
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const safeErrorTokens = [
  "CLIENT_REQUEST_STALE_VERSION",
  "CLIENT_REQUEST_INVALID_TRANSITION",
  "CLIENT_REQUEST_OPERATION_CONFLICT",
  "CLIENT_ACTION_NOTIFICATION_STALE_VERSION",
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
  clientId: randomUUID(),
  relationshipId: randomUUID(),
  assignmentId: randomUUID(),
  replayCreateOperationId: randomUUID(),
  responseRaceCreateOperationId: randomUUID(),
  responseWinnerOperationId: randomUUID(),
  responseLoserOperationId: randomUUID(),
  responseCancelCreateOperationId: randomUUID(),
  responseCancelWinnerOperationId: randomUUID(),
  responseCancelLoserOperationId: randomUUID(),
  resolveCancelCreateOperationId: randomUUID(),
  resolveCancelResponseOperationId: randomUUID(),
  resolveWinnerOperationId: randomUUID(),
  resolveLoserOperationId: randomUUID(),
  revokedCreateOperationId: randomUUID(),
  revocationOperationId: randomUUID(),
  notificationReadOperationId: randomUUID(),
  notificationDismissOperationId: randomUUID(),
};

const userIds = [fixture.providerUserId, fixture.clientOwnerUserId];
const organizationIds = [fixture.providerOrganizationId, fixture.clientOrganizationId];
const operationIds = [
  fixture.replayCreateOperationId,
  fixture.responseRaceCreateOperationId,
  fixture.responseWinnerOperationId,
  fixture.responseLoserOperationId,
  fixture.responseCancelCreateOperationId,
  fixture.responseCancelWinnerOperationId,
  fixture.responseCancelLoserOperationId,
  fixture.resolveCancelCreateOperationId,
  fixture.resolveCancelResponseOperationId,
  fixture.resolveWinnerOperationId,
  fixture.resolveLoserOperationId,
  fixture.revokedCreateOperationId,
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
  if (!result.ok) throw new Error(`${name}: ${safeFailureToken(result)}`);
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
  const observedStates = new Set();
  while (Date.now() < deadline) {
    const state = await must(`${name} wait-state probe`, `
      select coalesce((
        select activity.wait_event_type || '|' || activity.wait_event
        from pg_catalog.pg_stat_activity as activity
        where activity.application_name=${quote(applicationName)}
      ), 'missing');
    `);
    observedStates.add(state);
    if (state.startsWith("Lock|")) return;
    await sleep(50);
  }
  throw new Error(
    `${name}: follower did not enter a PostgreSQL lock wait (${[...observedStates].join(",")})`,
  );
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

function createCall(title, operationId) {
  return `
    select pg_catalog.concat_ws('|', request_key, request_state::text,
      request_version::text, replayed::text)
    from public.create_client_request(
      ${quote(fixture.clientOrganizationId)}::uuid,
      ${quote(fixture.clientId)}::uuid,
      'approval', ${quote(title)}, 'Review and respond in the agreed channel.',
      ${quote(fixture.executionMembershipId)}::uuid, null, 'email',
      current_date + 7, 'standard', null, null, null,
      ${quote(operationId)}::uuid
    );
  `;
}

function transitionCall(
  requestKey,
  action,
  operationId,
  expectedVersion,
  outcome = null,
  note = null,
) {
  return `
    select pg_catalog.concat_ws('|', request_key, request_state::text,
      request_version::text, replayed::text)
    from public.transition_client_request(
      ${quote(fixture.clientOrganizationId)}::uuid, ${quote(requestKey)},
      ${quote(action)}, ${outcome === null ? "null" : quote(outcome)},
      ${note === null ? "null" : quote(note)}, ${quote(operationId)}::uuid,
      ${expectedVersion}
    );
  `;
}

function notificationTransitionCall(notificationKey, action, operationId, expectedVersion) {
  return `
    select pg_catalog.concat_ws('|', notification_key, notification_state,
      notification_version::text, replayed::text)
    from public.transition_client_action_notification(
      ${quote(fixture.clientOrganizationId)}::uuid, ${quote(notificationKey)},
      ${quote(action)}, ${quote(operationId)}::uuid, ${expectedVersion}
    );
  `;
}

const setup = `
  begin;
  insert into auth.users(
    id, instance_id, aud, role, email, encrypted_password,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
  ) values
    (${quote(fixture.providerUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`request-race-provider-${fixture.providerUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now()),
    (${quote(fixture.clientOwnerUserId)}::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated',
      ${quote(`request-race-client-${fixture.clientOwnerUserId}@local.test`)},'x',
      '{}'::jsonb,'{}'::jsonb,now(),now());

  insert into public.organizations(id,name,timezone,status) values
    (${quote(fixture.providerOrganizationId)}::uuid,
      'Client Request race provider','America/New_York','active'),
    (${quote(fixture.clientOrganizationId)}::uuid,
      'Client Request race client','America/New_York','active');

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
    (${quote(fixture.providerUserId)}::uuid,'Client Request Race Provider',
      ${quote(`request-race-provider-${fixture.providerUserId}@local.test`)},
      ${quote(fixture.clientOrganizationId)}::uuid,'active'),
    (${quote(fixture.clientOwnerUserId)}::uuid,'Client Request Race Client',
      ${quote(`request-race-client-${fixture.clientOwnerUserId}@local.test`)},
      ${quote(fixture.clientOrganizationId)}::uuid,'active');

  insert into public.clients(id,organization_id,name,normalized_name,status)
  values (${quote(fixture.clientId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    'Concurrency Client','concurrency client','active');

  insert into public.managed_service_relationships(
    id,provider_organization_id,client_organization_id,scopes,status
  ) values (${quote(fixture.relationshipId)}::uuid,
    ${quote(fixture.providerOrganizationId)}::uuid,
    ${quote(fixture.clientOrganizationId)}::uuid,
    array['client_requests']::public.managed_service_scope[],'active');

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
    array['client_requests']::public.managed_service_scope[],'active');

  update public.profiles
  set active_managed_service_assignment_id=${quote(fixture.assignmentId)}::uuid
  where id=${quote(fixture.providerUserId)}::uuid;
  commit;
`;

const cleanup = `
  begin;
  set local session_replication_role=replica;
  delete from public.client_action_notification_operations
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_action_notification_receipt_events
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_action_notification_receipts
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_request_operations
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_request_events
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.client_requests
  where organization_id=${quote(fixture.clientOrganizationId)}::uuid;
  delete from public.managed_service_control_operations
  where operation_id=${quote(fixture.revocationOperationId)}::uuid;
  delete from public.managed_service_events
  where provider_organization_id=${quote(fixture.providerOrganizationId)}::uuid;
  delete from public.profiles where id in (${uuidSql(userIds)});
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

async function createRequest(title, operationId) {
  const output = await must(`${title} setup`, authenticated(
    fixture.providerUserId,
    createCall(title, operationId),
  ));
  const [requestKey, state, version, replayed] = output.split("|");
  if (!requestKey?.startsWith("msp1_") || state !== "requested"
    || version !== "1" || replayed !== "false") {
    throw new Error(`${title} setup: unexpected result`);
  }
  return requestKey;
}

async function requestId(title) {
  return must(`${title} request locator`, `
    select id from public.client_requests
    where organization_id=${quote(fixture.clientOrganizationId)}::uuid
      and title=${quote(title)};
  `);
}

async function assertRequestEvidence(name, title, expected) {
  const evidence = await must(`${name} evidence`, `
    select pg_catalog.concat_ws('|', request.state::text, request.version::text,
      (select count(*) from public.client_request_events as event
       where event.client_request_id=request.id),
      (select count(*) from public.client_request_operations as operation
       where operation.client_request_id=request.id))
    from public.client_requests as request
    where request.organization_id=${quote(fixture.clientOrganizationId)}::uuid
      and request.title=${quote(title)};
  `);
  if (evidence !== expected) throw new Error(`${name}: evidence cardinality mismatch`);
}

async function raceTransition({
  name,
  title,
  requestKey,
  leaderAction,
  leaderOperationId,
  leaderVersion,
  leaderOutcome = null,
  leaderNote = null,
  followerAction,
  followerOperationId,
  followerVersion,
  followerOutcome = null,
  followerNote = null,
  expectedLeaderSuffix,
  expectedEvidence,
}) {
  const rawRequestId = await requestId(title);
  const marker = `CLIENT_REQUEST_${name.toUpperCase().replaceAll(" ", "_")}_LOCKED`;
  const applicationName = `atlas_client_request_${name.replaceAll(" ", "_")}_follower`;
  const leader = startPsql(`
    begin;
    set local lock_timeout='5s';
    set local statement_timeout='35s';
    select 1 from public.client_requests
    where id=${quote(rawRequestId)}::uuid for update;
    select ${quote(marker)};
    select pg_catalog.pg_sleep(4);
    set local request.jwt.claim.sub=${quote(fixture.providerUserId)};
    set local request.jwt.claim.role='authenticated';
    set local role authenticated;
    ${transitionCall(
      requestKey,
      leaderAction,
      leaderOperationId,
      leaderVersion,
      leaderOutcome,
      leaderNote,
    )}
    commit;
  `, marker);
  await requireReady(leader, `${name} leader`);
  const follower = startPsql(authenticated(
    fixture.providerUserId,
    `select ${quote(`${marker}_FOLLOWER`)};
     ${transitionCall(
       requestKey,
       followerAction,
       followerOperationId,
       followerVersion,
       followerOutcome,
       followerNote,
     )}`,
    applicationName,
  ), `${marker}_FOLLOWER`);
  await requireReady(follower, `${name} follower`);
  await requireLockWait(applicationName, name);
  const [leaderResult, followerResult] = await Promise.all([
    leader.result,
    follower.result,
  ]);
  if (!leaderResult.ok || !leaderResult.stdout.endsWith(expectedLeaderSuffix)) {
    throw new Error(`${name}: winner failed`);
  }
  expectSafeFailure(`${name} loser`, followerResult, "CLIENT_REQUEST_STALE_VERSION");
  if (await must(`${name} loser residue`, `
    select count(*) from public.client_request_operations
    where operation_id=${quote(followerOperationId)}::uuid;
  `) !== "0") {
    throw new Error(`${name}: loser left operation residue`);
  }
  await assertRequestEvidence(name, title, expectedEvidence);
}

let setupComplete = false;
try {
  await must("Client Request concurrency setup", setup);
  setupComplete = true;

  const replayTitle = "Concurrent exact create replay";
  const replayMarker = "CLIENT_REQUEST_CREATE_REPLAY_LOCKED";
  const replayLeader = startPsql(`
    begin;
    set local lock_timeout='5s';
    set local statement_timeout='35s';
    select pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(${quote(fixture.replayCreateOperationId)},0)
    );
    select ${quote(replayMarker)};
    select pg_catalog.pg_sleep(4);
    set local request.jwt.claim.sub=${quote(fixture.providerUserId)};
    set local request.jwt.claim.role='authenticated';
    set local role authenticated;
    ${createCall(replayTitle, fixture.replayCreateOperationId)}
    commit;
  `, replayMarker);
  await requireReady(replayLeader, "exact create replay leader");
  const replayFollower = startPsql(authenticated(
    fixture.providerUserId,
    `select 'CLIENT_REQUEST_CREATE_REPLAY_FOLLOWER';
     ${createCall(replayTitle, fixture.replayCreateOperationId)}`,
    "atlas_client_request_create_replay_follower",
  ), "CLIENT_REQUEST_CREATE_REPLAY_FOLLOWER");
  await requireReady(replayFollower, "exact create replay follower");
  await requireLockWait(
    "atlas_client_request_create_replay_follower",
    "exact create replay",
  );
  const replayResults = await Promise.all([replayLeader.result, replayFollower.result]);
  if (replayResults.some((result) => !result.ok)
    || !replayResults[0].stdout.endsWith("|requested|1|false")
    || !replayResults[1].stdout.endsWith("|requested|1|true")) {
    throw new Error("exact create replay: unexpected database outcome");
  }
  await assertRequestEvidence("exact create replay", replayTitle, "requested|1|1|1");
  console.log("PASS: concurrent exact create replay preserves one aggregate and evidence chain");

  const responseRaceTitle = "Competing response race";
  const responseRaceKey = await createRequest(
    responseRaceTitle,
    fixture.responseRaceCreateOperationId,
  );
  await raceTransition({
    name: "competing response",
    title: responseRaceTitle,
    requestKey: responseRaceKey,
    leaderAction: "record_response",
    leaderOperationId: fixture.responseWinnerOperationId,
    leaderVersion: 1,
    leaderOutcome: "approved",
    leaderNote: "First response wins.",
    followerAction: "record_response",
    followerOperationId: fixture.responseLoserOperationId,
    followerVersion: 1,
    followerOutcome: "declined",
    followerNote: "This response must leave no residue.",
    expectedLeaderSuffix: "|received|2|false",
    expectedEvidence: "received|2|2|2",
  });
  console.log("PASS: competing responses serialize to one winner with zero loser residue");

  const responseCancelTitle = "Response versus cancel race";
  const responseCancelKey = await createRequest(
    responseCancelTitle,
    fixture.responseCancelCreateOperationId,
  );
  await raceTransition({
    name: "response versus cancel",
    title: responseCancelTitle,
    requestKey: responseCancelKey,
    leaderAction: "record_response",
    leaderOperationId: fixture.responseCancelWinnerOperationId,
    leaderVersion: 1,
    leaderOutcome: "approved",
    leaderNote: "Response committed before cancellation.",
    followerAction: "cancel_request",
    followerOperationId: fixture.responseCancelLoserOperationId,
    followerVersion: 1,
    expectedLeaderSuffix: "|received|2|false",
    expectedEvidence: "received|2|2|2",
  });
  console.log("PASS: response versus cancel serializes with zero cancellation residue");

  const resolveCancelTitle = "Resolve versus cancel race";
  const resolveCancelKey = await createRequest(
    resolveCancelTitle,
    fixture.resolveCancelCreateOperationId,
  );
  const responseOutput = await must("resolve race response setup", authenticated(
    fixture.providerUserId,
    transitionCall(
      resolveCancelKey,
      "record_response",
      fixture.resolveCancelResponseOperationId,
      1,
      "approved",
      "Ready for provider review.",
    ),
  ));
  if (!responseOutput.endsWith("|received|2|false")) {
    throw new Error("resolve race response setup: unexpected result");
  }
  await raceTransition({
    name: "resolve versus cancel",
    title: resolveCancelTitle,
    requestKey: resolveCancelKey,
    leaderAction: "resolve_request",
    leaderOperationId: fixture.resolveWinnerOperationId,
    leaderVersion: 2,
    followerAction: "cancel_request",
    followerOperationId: fixture.resolveLoserOperationId,
    followerVersion: 2,
    expectedLeaderSuffix: "|resolved|3|false",
    expectedEvidence: "resolved|3|3|3",
  });
  console.log("PASS: resolve versus cancel serializes with zero cancellation residue");

  const notificationKey = await must("notification race locator", authenticated(
    fixture.clientOwnerUserId,
    `select notification_key
     from public.get_client_action_notifications(
       ${quote(fixture.clientOrganizationId)}::uuid, 100
     ) where notification_key is not null
     order by notification_key limit 1;`,
  ));
  if (!notificationKey.startsWith("msp1_")) {
    throw new Error("notification race locator: no opaque notification available");
  }
  const notificationMarker = "CLIENT_ACTION_NOTIFICATION_LOCKED";
  const notificationLeader = startPsql(authenticated(
    fixture.clientOwnerUserId,
    `${notificationTransitionCall(
      notificationKey, "read", fixture.notificationReadOperationId, 1,
    )}
     select ${quote(notificationMarker)};
     select pg_catalog.pg_sleep(4);`,
  ), notificationMarker);
  await requireReady(notificationLeader, "notification race leader");
  const notificationFollower = startPsql(authenticated(
    fixture.clientOwnerUserId,
    `${notificationTransitionCall(
      notificationKey, "dismiss", fixture.notificationDismissOperationId, 1,
    )}`,
    "atlas_client_action_notification_follower",
  ));
  await requireLockWait(
    "atlas_client_action_notification_follower",
    "notification read versus dismiss",
  );
  const [notificationLeaderResult, notificationFollowerResult] = await Promise.all([
    notificationLeader.result,
    notificationFollower.result,
  ]);
  if (!notificationLeaderResult.ok
    || !notificationLeaderResult.stdout.includes("|read|2|false")) {
    throw new Error("notification read versus dismiss: leader failed");
  }
  expectSafeFailure(
    "notification read versus dismiss loser",
    notificationFollowerResult,
    "CLIENT_ACTION_NOTIFICATION_STALE_VERSION",
  );
  const notificationReplay = await must("notification exact replay", authenticated(
    fixture.clientOwnerUserId,
    notificationTransitionCall(
      notificationKey, "read", fixture.notificationReadOperationId, 1,
    ),
  ));
  if (!notificationReplay.endsWith("|read|2|true")) {
    throw new Error("notification exact replay: established result was not returned");
  }
  const notificationEvidence = await must("notification race evidence", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.client_action_notification_receipts
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.client_action_notification_receipt_events
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
      (select count(*) from public.client_action_notification_operations
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid)
    );
  `);
  if (notificationEvidence !== "1|1|1") {
    throw new Error("notification read versus dismiss: loser left receipt evidence");
  }
  console.log("PASS: notification read versus dismiss has one winner, exact replay, and zero loser residue");

  const relationshipKey = await must("client relationship key", authenticated(
    fixture.clientOwnerUserId,
    "select relationship_key from public.get_client_managed_relationships();",
  ));
  const revocationMarker = "CLIENT_REQUEST_REVOCATION_LOCKED";
  const revocationLeader = startPsql(authenticated(
    fixture.clientOwnerUserId,
    `select relationship_status::text || '|' || relationship_version::text
     from public.revoke_managed_service_relationship(
       ${quote(relationshipKey)}, ${quote(fixture.revocationOperationId)}::uuid, 1
     );
     select ${quote(revocationMarker)};
     select pg_catalog.pg_sleep(4);`,
  ), revocationMarker);
  await requireReady(revocationLeader, "revocation ordering leader");
  const revokedCreateTitle = "Revoked concurrent create";
  const revokedCreate = startPsql(authenticated(
    fixture.providerUserId,
    `select 'CLIENT_REQUEST_REVOKED_CREATE_READY';
     ${createCall(revokedCreateTitle, fixture.revokedCreateOperationId)}`,
    "atlas_client_request_revoked_create",
  ), "CLIENT_REQUEST_REVOKED_CREATE_READY");
  await requireReady(revokedCreate, "revoked create follower");
  await requireLockWait(
    "atlas_client_request_revoked_create",
    "revocation versus create",
  );
  const [revocationResult, revokedCreateResult] = await Promise.all([
    revocationLeader.result,
    revokedCreate.result,
  ]);
  if (!revocationResult.ok || !revocationResult.stdout.includes("revoked|2")) {
    throw new Error("revocation versus create: revocation failed");
  }
  expectSafeFailure(
    "revocation versus create loser",
    revokedCreateResult,
    "NOT_AUTHORIZED",
  );
  const revocationResidue = await must("revocation ordering residue", `
    select pg_catalog.concat_ws('|',
      (select count(*) from public.client_requests
       where organization_id=${quote(fixture.clientOrganizationId)}::uuid
         and title=${quote(revokedCreateTitle)}),
      (select count(*) from public.client_request_operations
       where operation_id=${quote(fixture.revokedCreateOperationId)}::uuid),
      (select count(*) from public.managed_service_events
       where provider_organization_id=${quote(fixture.providerOrganizationId)}::uuid
         and action='create_request'
         and occurred_at >= (select occurred_at from public.managed_service_events
           where action='relationship_revoked'
             and relationship_id=${quote(fixture.relationshipId)}::uuid))
    );
  `);
  if (revocationResidue !== "0|0|0") {
    throw new Error("revocation versus create: loser left aggregate or evidence residue");
  }
  const revokedReplay = await psql(authenticated(
    fixture.providerUserId,
    createCall(replayTitle, fixture.replayCreateOperationId),
  ));
  expectSafeFailure("revoked historical replay", revokedReplay, "NOT_AUTHORIZED");
  console.log("PASS: revocation wins authority race and blocks new and replayed commands without residue");
} finally {
  if (setupComplete) {
    await must("Client Request concurrency cleanup", cleanup);
    const residue = await must("Client Request concurrency residue", `
      select pg_catalog.concat_ws('|',
        (select count(*) from auth.users where id in (${uuidSql(userIds)})),
        (select count(*) from public.profiles where id in (${uuidSql(userIds)})),
        (select count(*) from public.organizations where id in (${uuidSql(organizationIds)})),
        (select count(*) from public.organization_memberships
         where user_id in (${uuidSql(userIds)})),
        (select count(*) from public.clients where id=${quote(fixture.clientId)}::uuid),
        (select count(*) from public.managed_service_relationships
         where id=${quote(fixture.relationshipId)}::uuid),
        (select count(*) from public.managed_service_operator_assignments
         where id=${quote(fixture.assignmentId)}::uuid),
        (select count(*) from public.managed_service_events
         where provider_organization_id=${quote(fixture.providerOrganizationId)}::uuid),
        (select count(*) from public.managed_service_control_operations
         where operation_id=${quote(fixture.revocationOperationId)}::uuid),
        (select count(*) from public.client_requests
         where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.client_request_events
         where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.client_request_operations
         where operation_id in (${uuidSql(operationIds)})),
        (select count(*) from public.client_action_notification_receipts
         where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.client_action_notification_receipt_events
         where organization_id=${quote(fixture.clientOrganizationId)}::uuid),
        (select count(*) from public.client_action_notification_operations
         where organization_id=${quote(fixture.clientOrganizationId)}::uuid)
      );
    `);
    if (residue !== "0|0|0|0|0|0|0|0|0|0|0|0|0|0|0") {
      throw new Error("Client Request concurrency cleanup left fixture residue");
    }
    console.log("PASS: Client Request concurrency fixture cleanup verified");
  }
}
