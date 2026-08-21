import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const fixture = {
  userId: randomUUID(),
  organizationId: randomUUID(),
  membershipId: randomUUID(),
  raceDefinitionId: randomUUID(),
  replayDefinitionId: randomUUID(),
  updateOperationId: randomUUID(),
  retireOperationId: randomUUID(),
  replayOperationId: randomUUID(),
};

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
    child.on("error", (error) => {
      signalReady(false);
      resolve({ ok: false, stdout: "", stderr: error.message });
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
  child.stdin.end(sql);
  return { ready, result };
}

const psql = (sql) => startPsql(sql).result;

async function must(name, sql) {
  const result = await psql(sql);
  if (!result.ok) throw new Error(`${name}: ${result.stderr || result.stdout}`);
  return result.stdout;
}

async function requireLockWait(applicationName, label) {
  const deadline = Date.now() + 12000;
  while (Date.now() < deadline) {
    const state = await must(`${label} wait-state probe`, `
      select coalesce((
        select activity.wait_event_type || '|' || activity.wait_event
        from pg_catalog.pg_stat_activity as activity
        where activity.application_name=${quote(applicationName)}
      ), 'missing');
    `);
    if (state.startsWith("Lock|")) return;
    await new Promise((resolve) => setTimeout(resolve, 50));
  }
  throw new Error(`${label} did not enter a PostgreSQL lock wait`);
}

function authenticated(sql) {
  return `
    begin;
    set local lock_timeout='5s';
    set local statement_timeout='10s';
    set local request.jwt.claim.sub=${quote(fixture.userId)};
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
  ) values(
    ${quote(fixture.userId)}::uuid,
    '00000000-0000-0000-0000-000000000000'::uuid,
    'authenticated','authenticated',
    ${quote(`service-catalog-race-${fixture.userId}@local.test`)},'x',
    '{}'::jsonb,'{}'::jsonb,now(),now()
  );
  insert into public.organizations(id,name)
  values(${quote(fixture.organizationId)}::uuid,'Service Catalog race');
  insert into public.organization_memberships(
    id,organization_id,user_id,role,status
  ) values(
    ${quote(fixture.membershipId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.userId)}::uuid,'owner','active'
  );
  insert into public.profiles(
    id,display_name,normalized_email,active_organization_id,status
  ) values(
    ${quote(fixture.userId)}::uuid,'Service Catalog Race Owner',
    ${quote(`service-catalog-race-${fixture.userId}@local.test`)},
    ${quote(fixture.organizationId)}::uuid,'active'
  );
  insert into public.service_definitions(
    id,organization_id,code,name,status,created_at,updated_at
  ) values
    (${quote(fixture.raceDefinitionId)}::uuid,
      ${quote(fixture.organizationId)}::uuid,'catalog_race','Catalog Race',
      'draft','2028-01-01','2028-01-01'),
    (${quote(fixture.replayDefinitionId)}::uuid,
      ${quote(fixture.organizationId)}::uuid,'catalog_replay','Catalog Replay',
      'draft','2028-01-01','2028-01-01');
  commit;
`;

const cleanup = `
  begin;
  set local session_replication_role=replica;
  delete from public.service_definition_events
  where service_definition_id in (
    ${quote(fixture.raceDefinitionId)}::uuid,
    ${quote(fixture.replayDefinitionId)}::uuid
  );
  delete from public.service_definition_operations
  where service_definition_id in (
    ${quote(fixture.raceDefinitionId)}::uuid,
    ${quote(fixture.replayDefinitionId)}::uuid
  );
  delete from public.service_definitions
  where id in (
    ${quote(fixture.raceDefinitionId)}::uuid,
    ${quote(fixture.replayDefinitionId)}::uuid
  );
  delete from public.profiles where id=${quote(fixture.userId)}::uuid;
  delete from public.organization_memberships
  where user_id=${quote(fixture.userId)}::uuid;
  delete from public.organization_direct_mail_entitlements
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.organization_client_operations_entitlements
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.organizations where id=${quote(fixture.organizationId)}::uuid;
  delete from auth.users where id=${quote(fixture.userId)}::uuid;
  commit;
`;

let setupComplete = false;
try {
  await must("Service Catalog concurrency setup", setup);
  setupComplete = true;

  const updateSql = `
    begin;
    set local lock_timeout='5s';
    set local statement_timeout='30s';
    select id from public.service_definitions
    where id=${quote(fixture.raceDefinitionId)}::uuid
    for update;
    select 'CATALOG_UPDATE_LOCKED';
    select pg_sleep(15);
    set local request.jwt.claim.sub=${quote(fixture.userId)};
    set local role authenticated;
    select 'update|' || name || '|' || status || '|' || replayed::text
    from public.update_service_catalog_entry(
      ${quote(fixture.organizationId)}::uuid,'catalog_race','2028-01-01',
      ${quote(fixture.updateOperationId)}::uuid,'Catalog Race Updated',null
    );
    commit;
  `;
  const retireSql = authenticated(`
    set local application_name='atlas_catalog_retire_follower';
    set local lock_timeout='25s';
    set local statement_timeout='30s';
    select 'CATALOG_RETIRE_READY';
    select 'retire|' || name || '|' || status || '|' || replayed::text
    from public.retire_service_catalog_entry(
      ${quote(fixture.organizationId)}::uuid,'catalog_race','2028-01-01',
      ${quote(fixture.retireOperationId)}::uuid
    );
  `);
  const updateLeader = startPsql(updateSql, "CATALOG_UPDATE_LOCKED");
  if (!await updateLeader.ready) {
    const result = await updateLeader.result;
    throw new Error(`update leader did not acquire the row lock: ${result.stderr}`);
  }
  const retireFollower = startPsql(retireSql, "CATALOG_RETIRE_READY");
  if (!await retireFollower.ready) {
    const [result] = await Promise.all([
      retireFollower.result,
      updateLeader.result,
    ]);
    throw new Error(`retire follower did not start: ${result.stderr}`);
  }
  let retireWaitError;
  try {
    await requireLockWait(
      "atlas_catalog_retire_follower",
      "update/retire follower",
    );
  } catch (error) {
    retireWaitError = error;
  }
  const race = await Promise.all([updateLeader.result, retireFollower.result]);
  if (retireWaitError) throw retireWaitError;
  const winners = race.filter((result) => result.ok);
  const losers = race.filter((result) => !result.ok);
  if (winners.length !== 1
    || losers.length !== 1
    || !losers[0].stderr.includes("SERVICE_DEFINITION_STALE")) {
    throw new Error(`update/retire race was not one winner and one stale loser: ${JSON.stringify(race)}`);
  }
  const winnerKind = winners[0].stdout.includes("update|") ? "update" : "retire";
  const state = await must("update/retire state verification", `
    select pg_catalog.concat_ws('|',name,status,
      (select count(*) from public.service_definition_operations
       where service_definition_id=${quote(fixture.raceDefinitionId)}::uuid),
      (select count(*) from public.service_definition_events
       where service_definition_id=${quote(fixture.raceDefinitionId)}::uuid)
    )
    from public.service_definitions
    where id=${quote(fixture.raceDefinitionId)}::uuid;
  `);
  const expectedState = winnerKind === "update"
    ? "Catalog Race Updated|draft|1|1"
    : "Catalog Race|retired|1|1";
  if (state !== expectedState) {
    throw new Error(`update/retire race left unexpected state: ${state}`);
  }
  const loserOperationId = winnerKind === "update"
    ? fixture.retireOperationId : fixture.updateOperationId;
  if (await must("stale loser residue verification", `
    select count(*) from public.service_definition_operations
    where operation_id=${quote(loserOperationId)}::uuid;
  `) !== "0") {
    throw new Error("stale loser consumed operation evidence");
  }
  const replaySql = authenticated(`
    select 'update|' || name || '|' || status || '|' || replayed::text
    from public.update_service_catalog_entry(
      ${quote(fixture.organizationId)}::uuid,'catalog_race','2028-01-01',
      ${quote(fixture.updateOperationId)}::uuid,'Catalog Race Updated',null
    );
  `);
  const replay = await psql(replaySql);
  if (!replay.ok || !replay.stdout.endsWith("|true")) {
    throw new Error(`winning operation did not replay exactly: ${replay.stderr || replay.stdout}`);
  }
  console.log("PASS: Service Catalog update versus retire produces one winner and one stale loser");

  const exactReplayCall = `
    select name || '|' || replayed::text
    from public.update_service_catalog_entry(
      ${quote(fixture.organizationId)}::uuid,'catalog_replay','2028-01-01',
      ${quote(fixture.replayOperationId)}::uuid,'Catalog Replay Updated',null
    );
  `;
  const exactReplayLeader = startPsql(`
    begin;
    set local lock_timeout='5s';
    set local statement_timeout='30s';
    select pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
      'atlas_service_definition_operation:' || ${quote(fixture.organizationId)}
        || ':' || ${quote(fixture.replayOperationId)}, 0
    ));
    select 'CATALOG_OPERATION_LOCKED';
    select pg_sleep(15);
    set local request.jwt.claim.sub=${quote(fixture.userId)};
    set local role authenticated;
    ${exactReplayCall}
    commit;
  `, "CATALOG_OPERATION_LOCKED");
  if (!await exactReplayLeader.ready) {
    const result = await exactReplayLeader.result;
    throw new Error(`exact replay leader did not acquire the operation lock: ${result.stderr}`);
  }
  const exactReplayFollower = startPsql(authenticated(`
    set local application_name='atlas_catalog_replay_follower';
    set local lock_timeout='25s';
    set local statement_timeout='30s';
    select 'CATALOG_REPLAY_READY';
    ${exactReplayCall}
  `), "CATALOG_REPLAY_READY");
  if (!await exactReplayFollower.ready) {
    const [result] = await Promise.all([
      exactReplayFollower.result,
      exactReplayLeader.result,
    ]);
    throw new Error(`exact-replay follower did not start: ${result.stderr}`);
  }
  let replayWaitError;
  try {
    await requireLockWait(
      "atlas_catalog_replay_follower",
      "exact-replay follower",
    );
  } catch (error) {
    replayWaitError = error;
  }
  const exactRace = await Promise.all([
    exactReplayLeader.result,
    exactReplayFollower.result,
  ]);
  if (replayWaitError) throw replayWaitError;
  if (exactRace.some((result) => !result.ok)
    || exactRace.filter((result) => result.stdout.endsWith("|false")).length !== 1
    || exactRace.filter((result) => result.stdout.endsWith("|true")).length !== 1) {
    throw new Error(`concurrent exact replay was not one first result and one replay: ${JSON.stringify(exactRace)}`);
  }
  const exactEvidence = await must("concurrent exact replay evidence", `
    select pg_catalog.concat_ws('|',name,
      (select count(*) from public.service_definition_operations
       where service_definition_id=${quote(fixture.replayDefinitionId)}::uuid),
      (select count(*) from public.service_definition_events
       where service_definition_id=${quote(fixture.replayDefinitionId)}::uuid)
    )
    from public.service_definitions
    where id=${quote(fixture.replayDefinitionId)}::uuid;
  `);
  if (exactEvidence !== "Catalog Replay Updated|1|1") {
    throw new Error(`concurrent exact replay duplicated evidence: ${exactEvidence}`);
  }
  console.log("PASS: Service Catalog concurrent exact replay preserves one event and operation");
} finally {
  if (setupComplete) {
    await must("Service Catalog concurrency cleanup", cleanup);
    const residue = await must("Service Catalog concurrency residue", `
      select pg_catalog.concat_ws('|',
        (select count(*) from auth.users where id=${quote(fixture.userId)}::uuid),
        (select count(*) from public.organizations where id=${quote(fixture.organizationId)}::uuid),
        (select count(*) from public.service_definitions where organization_id=${quote(fixture.organizationId)}::uuid),
        (select count(*) from public.service_definition_operations where organization_id=${quote(fixture.organizationId)}::uuid),
        (select count(*) from public.service_definition_events where organization_id=${quote(fixture.organizationId)}::uuid),
        (select count(*) from public.organization_direct_mail_entitlements where organization_id=${quote(fixture.organizationId)}::uuid),
        (select count(*) from public.organization_client_operations_entitlements where organization_id=${quote(fixture.organizationId)}::uuid)
      );
    `);
    if (residue !== "0|0|0|0|0|0|0") {
      throw new Error(`Service Catalog concurrency cleanup left residue: ${residue}`);
    }
    console.log("PASS: Service Catalog concurrency fixture cleanup verified");
  }
}
