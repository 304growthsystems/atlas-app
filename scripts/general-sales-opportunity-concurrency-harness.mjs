import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const fixture = {
  organizationId: randomUUID(),
  userId: randomUUID(),
  membershipId: randomUUID(),
  clientId: randomUUID(),
  createOperationId: randomUUID(),
  detailCreateOperationId: randomUUID(),
  detailRaceOperationIds: [randomUUID(), randomUUID()],
  advanceOperationIds: [randomUUID(), randomUUID(), randomUUID()],
  terminalOperationIds: [randomUUID(), randomUUID()],
  newClientCreateOperationId: randomUUID(),
  newClientAdvanceOperationIds: [randomUUID(), randomUUID(), randomUUID()],
  newClientWinOperationId: randomUUID(),
};

function psql(sql) {
  return new Promise((resolve) => {
    const child = spawn("docker", [
      "exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres",
      "-v", "ON_ERROR_STOP=1", "-Atq",
    ], { stdio: ["pipe", "pipe", "pipe"], windowsHide: true });
    let stdout = "";
    let stderr = "";
    child.stdout.on("data", (chunk) => { stdout += chunk; });
    child.stderr.on("data", (chunk) => { stderr += chunk; });
    child.on("error", (error) => resolve({ ok: false, stdout: "", stderr: error.message }));
    child.on("close", (code) => resolve({
      ok: code === 0,
      stdout: stdout.trim(),
      stderr: stderr.trim(),
    }));
    child.stdin.end(sql);
  });
}

async function must(name, sql) {
  const result = await psql(sql);
  if (!result.ok) throw new Error(`${name}: ${result.stderr || result.stdout}`);
  return result.stdout;
}

function authenticated(statement, delay = false) {
  return `
    begin;
    set local lock_timeout='5s';
    set local statement_timeout='20s';
    set local request.jwt.claim.sub=${quote(fixture.userId)};
    set local request.jwt.claim.role='authenticated';
    set local role authenticated;
    ${delay ? "select pg_sleep(0.2);" : ""}
    ${statement}
    commit;
  `;
}

function updateCall(opportunityKey, operationId, expectedVersion, stage, ownerKey) {
  const terminal = stage === "won" || stage === "lost";
  return `
    select pg_catalog.concat_ws('|', opportunity_stage::text,
      opportunity_version::text, replayed::text)
    from public.update_general_sales_opportunity(
      ${quote(fixture.organizationId)}::uuid, ${quote(opportunityKey)},
      ${quote(operationId)}::uuid, ${expectedVersion}, ${quote(stage)},
      ${terminal ? "null, null" : `${quote(`Next action for ${stage}`)}, '2099-09-01 14:00:00+00'`},
      ${quote(ownerKey)}
    );
  `;
}

function detailCall(opportunityKey, operationId, ownerKey) {
  return `
    select pg_catalog.concat_ws('|', opportunity_stage::text,
      opportunity_version::text, replayed::text)
    from public.update_general_sales_opportunity_detail(
      ${quote(fixture.organizationId)}::uuid, ${quote(opportunityKey)},
      ${quote(operationId)}::uuid, 1, ${quote(ownerKey)},
      'Detail race action', '2099-09-02 14:00:00+00',
      null, array[]::text[], '75000', 'USD'
    );
  `;
}

function winCall(opportunityKey, operationId, expectedVersion, clientKey) {
  return `
    select pg_catalog.concat_ws('|', opportunity_stage::text,
      opportunity_version::text, replayed::text)
    from public.win_general_sales_opportunity(
      ${quote(fixture.organizationId)}::uuid, ${quote(opportunityKey)},
      ${quote(operationId)}::uuid, ${expectedVersion},
      ${clientKey === null ? "'new_client', null, 'Concurrent Created Client', false" : `'existing_client', ${quote(clientKey)}, null, false`}
    );
  `;
}

const setupSql = `
  begin;
  insert into auth.users(
    id,instance_id,aud,role,email,encrypted_password,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values (
    ${quote(fixture.userId)}::uuid,
    '00000000-0000-0000-0000-000000000000'::uuid,
    'authenticated','authenticated',
    ${quote(`general-sales-race-${fixture.userId}@local.test`)},'x',
    '{}'::jsonb,'{}'::jsonb,now(),now()
  );
  insert into public.organizations(id,name,timezone,timezone_confirmed,status)
  values (${quote(fixture.organizationId)}::uuid,
    'General Sales concurrency Organization','America/New_York',true,'active');
  insert into public.profiles(
    id,display_name,normalized_email,active_organization_id,status
  ) values (${quote(fixture.userId)}::uuid,'General Sales Race Owner',
    ${quote(`general-sales-race-${fixture.userId}@local.test`)},
    ${quote(fixture.organizationId)}::uuid,'active');
  insert into public.organization_memberships(
    id,organization_id,user_id,role,status
  ) values (${quote(fixture.membershipId)}::uuid,
    ${quote(fixture.organizationId)}::uuid,${quote(fixture.userId)}::uuid,
    'owner','active');
  insert into public.clients(id,organization_id,name,normalized_name,status)
  values (${quote(fixture.clientId)}::uuid,${quote(fixture.organizationId)}::uuid,
    'General Sales Race Client','general sales race client','active');
  commit;
`;

const cleanupSql = `
  begin;
  set local session_replication_role=replica;
  delete from public.general_sales_won_client_linkages
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.general_sales_opportunity_operations
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.general_sales_opportunity_events
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.general_sales_opportunity_service_interests
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.general_sales_opportunities
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.client_contact_operations
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.client_contact_events
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.advertiser_contacts
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.client_operations
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.client_events
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.clients where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.organization_memberships
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.profiles where id=${quote(fixture.userId)}::uuid;
  delete from public.organization_direct_mail_entitlements
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from public.organization_client_operations_entitlements
  where organization_id=${quote(fixture.organizationId)}::uuid;
  delete from auth.users where id=${quote(fixture.userId)}::uuid;
  delete from public.organizations where id=${quote(fixture.organizationId)}::uuid;
  commit;
`;

let setupComplete = false;
try {
  await must("General Sales concurrency setup", setupSql);
  setupComplete = true;
  const [ownerKey, clientKey] = (await must("opaque fixture keys", authenticated(`
    select owner.owner_key || '|' || client.client_key
    from public.get_general_sales_opportunity_owners(
      ${quote(fixture.organizationId)}::uuid
    ) owner
    cross join public.get_general_sales_opportunity_clients(
      ${quote(fixture.organizationId)}::uuid
    ) client
    where owner.is_current_actor and client.client_name='General Sales Race Client';
  `))).split("|");
  if (!/^msp1_[0-9a-f]{64}$/.test(ownerKey) || !/^msp1_[0-9a-f]{64}$/.test(clientKey)) {
    throw new Error("General Sales fixture did not produce opaque command keys");
  }

  const createOutput = await must("Opportunity creation", authenticated(`
    select opportunity_key || '|' || opportunity_stage::text || '|' ||
      opportunity_version::text || '|' || replayed::text
    from public.create_general_sales_opportunity(
      ${quote(fixture.organizationId)}::uuid,
      ${quote(fixture.createOperationId)}::uuid,
      'Concurrent terminal decision','manual',${quote(clientKey)},null,
      ${quote(ownerKey)},'Qualify the Opportunity','2099-08-31 14:00:00+00',
      '50000','USD',null,array[]::text[]
    );
  `));
  const [opportunityKey, stage, version, replayed] = createOutput.split("|");
  if (!/^msp1_[0-9a-f]{64}$/.test(opportunityKey)
    || stage !== "new" || version !== "1" || replayed !== "false") {
    throw new Error(`Opportunity creation returned an unexpected result: ${createOutput}`);
  }

  const detailCreateOutput = await must("detail race Opportunity creation", authenticated(`
    select opportunity_key || '|' || opportunity_stage::text || '|' ||
      opportunity_version::text || '|' || replayed::text
    from public.create_general_sales_opportunity(
      ${quote(fixture.organizationId)}::uuid,
      ${quote(fixture.detailCreateOperationId)}::uuid,
      'Concurrent detail decision','manual',${quote(clientKey)},null,
      ${quote(ownerKey)},'Initial detail action','2099-08-31 14:00:00+00',
      '50000','USD',null,array[]::text[]
    );
  `));
  const [detailOpportunityKey, detailStage, detailVersion, detailReplayed]
    = detailCreateOutput.split("|");
  if (!/^msp1_[0-9a-f]{64}$/.test(detailOpportunityKey)
    || detailStage !== "new" || detailVersion !== "1" || detailReplayed !== "false") {
    throw new Error(`detail race creation returned an unexpected result: ${detailCreateOutput}`);
  }
  const detailRaceResults = await Promise.all([
    psql(authenticated(detailCall(
      detailOpportunityKey, fixture.detailRaceOperationIds[0], ownerKey,
    ), true)),
    psql(authenticated(updateCall(
      detailOpportunityKey, fixture.detailRaceOperationIds[1], 1, "qualified", ownerKey,
    ), true)),
  ]);
  const detailWinners = detailRaceResults.filter((result) => result.ok);
  const detailFailures = detailRaceResults.filter((result) => !result.ok);
  if (detailWinners.length !== 1 || detailFailures.length !== 1
    || !detailFailures[0].stderr.includes("GENERAL_SALES_STALE_VERSION")
    || detailRaceResults.some((result) => /deadlock detected|lock timeout/i.test(result.stderr))) {
    throw new Error(`detail/stage race did not serialize: ${JSON.stringify(detailRaceResults)}`);
  }
  const detailRaceEvidence = await must("detail race evidence", `
    select opportunity.version::text || '|' ||
      (select count(*) from public.general_sales_opportunity_events event
       where event.opportunity_id=opportunity.id) || '|' ||
      (select count(*) from public.general_sales_opportunity_operations operation
       where operation.opportunity_id=opportunity.id)
    from public.general_sales_opportunities opportunity
    where opportunity.organization_id=${quote(fixture.organizationId)}::uuid
      and public.general_sales_opportunity_key(
        ${quote(fixture.userId)}::uuid, opportunity.id,
        ${quote(fixture.organizationId)}::uuid
      )=${quote(detailOpportunityKey)};
  `);
  if (detailRaceEvidence !== "2|2|2") {
    throw new Error(`detail/stage race left invalid evidence: ${detailRaceEvidence}`);
  }
  const detailLosingOperation = fixture.detailRaceOperationIds[
    detailRaceResults[0].ok ? 1 : 0
  ];
  const detailLoserResidue = await must("detail race loser residue", `
    select count(*) from public.general_sales_opportunity_operations
    where operation_id=${quote(detailLosingOperation)}::uuid;
  `);
  if (detailLoserResidue !== "0") throw new Error("detail race loser left operation residue");
  console.log("PASS: detail update and stage transition serialized with zero loser residue");

  for (const [index, targetStage] of ["qualified", "proposal", "decision"].entries()) {
    const output = await must(`${targetStage} transition`, authenticated(updateCall(
      opportunityKey, fixture.advanceOperationIds[index], index + 1, targetStage, ownerKey,
    )));
    if (output !== `${targetStage}|${index + 2}|false`) {
      throw new Error(`${targetStage} transition returned an unexpected result: ${output}`);
    }
  }

  const raceStages = ["won", "lost"];
  const raceResults = await Promise.all([
    psql(authenticated(winCall(
      opportunityKey, fixture.terminalOperationIds[0], 4, clientKey,
    ), true)),
    psql(authenticated(updateCall(
      opportunityKey, fixture.terminalOperationIds[1], 4, "lost", ownerKey,
    ), true)),
  ]);
  const winnerIndex = raceResults.findIndex((result) => result.ok);
  const failures = raceResults.filter((result) => !result.ok);
  if (winnerIndex < 0 || raceResults.filter((result) => result.ok).length !== 1
    || failures.length !== 1
    || !/GENERAL_SALES_(?:WON_LINKAGE_)?STALE_VERSION/u.test(failures[0].stderr)) {
    throw new Error(`terminal race did not serialize to one winner: ${JSON.stringify(raceResults)}`);
  }
  if (raceResults.some((result) => /deadlock detected|lock timeout/i.test(result.stderr))) {
    throw new Error(`terminal race hit a lock-order failure: ${JSON.stringify(raceResults)}`);
  }

  const winningStage = raceStages[winnerIndex];
  const winningOperationId = fixture.terminalOperationIds[winnerIndex];
  const replayOutput = await must("terminal exact replay", authenticated(
    winningStage === "won"
      ? winCall(opportunityKey, winningOperationId, 4, clientKey)
      : updateCall(opportunityKey, winningOperationId, 4, winningStage, ownerKey),
  ));
  if (replayOutput !== `${winningStage}|5|true`) {
    throw new Error(`terminal exact replay returned an unexpected result: ${replayOutput}`);
  }

  const evidence = await must("committed evidence", `
    select opportunity.stage::text || '|' || opportunity.version::text || '|' ||
      (select count(*) from public.general_sales_opportunity_events event
       where event.opportunity_id=opportunity.id) || '|' ||
      (select count(*) from public.general_sales_opportunity_operations operation
       where operation.opportunity_id=opportunity.id)
    from public.general_sales_opportunities opportunity
    where opportunity.organization_id=${quote(fixture.organizationId)}::uuid
      and public.general_sales_opportunity_key(
        ${quote(fixture.userId)}::uuid, opportunity.id,
        ${quote(fixture.organizationId)}::uuid
      )=${quote(opportunityKey)};
  `);
  if (evidence !== `${winningStage}|5|5|5`) {
    throw new Error(`terminal race left invalid evidence cardinality: ${evidence}`);
  }
  const losingResidue = await must("losing operation residue", `
    select count(*) from public.general_sales_opportunity_operations
    where operation_id=${quote(fixture.terminalOperationIds[1 - winnerIndex])}::uuid;
  `);
  if (losingResidue !== "0") throw new Error("terminal race loser left operation residue");
  console.log(`PASS: ${winningStage} won the terminal race; stale loser left no evidence residue`);
  console.log("PASS: exact terminal replay preserved one aggregate and immutable evidence chain");

  const newClientCreateOutput = await must("new Client race Opportunity creation", authenticated(`
    select opportunity_key || '|' || opportunity_stage::text
    from public.create_general_sales_opportunity(
      ${quote(fixture.organizationId)}::uuid,
      ${quote(fixture.newClientCreateOperationId)}::uuid,
      'Concurrent new Client decision','manual',null,'Concurrent Prospect',
      ${quote(ownerKey)},'Qualify the Opportunity','2099-08-31 14:00:00+00',
      null,null,null,array[]::text[]
    );
  `));
  const [newClientOpportunityKey] = newClientCreateOutput.split("|");
  for (const [index, targetStage] of ["qualified", "proposal", "decision"].entries()) {
    await must(`new Client ${targetStage} transition`, authenticated(updateCall(
      newClientOpportunityKey, fixture.newClientAdvanceOperationIds[index],
      index + 1, targetStage, ownerKey,
    )));
  }
  const duplicateWinResults = await Promise.all([
    psql(authenticated(winCall(
      newClientOpportunityKey, fixture.newClientWinOperationId, 4, null,
    ), true)),
    psql(authenticated(winCall(
      newClientOpportunityKey, fixture.newClientWinOperationId, 4, null,
    ), true)),
  ]);
  if (duplicateWinResults.some((result) => !result.ok)
    || !duplicateWinResults.some((result) => result.stdout === "won|5|false")
    || !duplicateWinResults.some((result) => result.stdout === "won|5|true")) {
    throw new Error(`duplicate new-Client Won race was not replay-safe: ${JSON.stringify(duplicateWinResults)}`);
  }
  const newClientEvidence = await must("new Client race evidence", `
    select (select count(*) from public.clients
      where organization_id=${quote(fixture.organizationId)}::uuid
        and name='Concurrent Created Client') || '|' ||
      (select count(*) from public.general_sales_won_client_linkages linkage
       where linkage.organization_id=${quote(fixture.organizationId)}::uuid
         and linkage.opportunity_id=opportunity.id) || '|' ||
      (select count(*) from public.general_sales_opportunity_operations operation
       where operation.organization_id=${quote(fixture.organizationId)}::uuid
         and operation.opportunity_id=opportunity.id
         and operation.operation_type='win_client_linkage')
    from public.general_sales_opportunities opportunity
    where opportunity.organization_id=${quote(fixture.organizationId)}::uuid
      and public.general_sales_opportunity_key(
        ${quote(fixture.userId)}::uuid, opportunity.id,
        ${quote(fixture.organizationId)}::uuid
      )=${quote(newClientOpportunityKey)};
  `);
  if (newClientEvidence !== "1|1|1") {
    throw new Error(`duplicate new-Client Won race left invalid evidence: ${newClientEvidence}`);
  }
  console.log("PASS: concurrent exact new-Client Won requests created one Client and one linkage");
} finally {
  if (setupComplete) {
    await must("General Sales concurrency cleanup", cleanupSql);
    const residue = await must("General Sales concurrency residue", `
      select count(*) from public.organizations
      where id=${quote(fixture.organizationId)}::uuid;
    `);
    if (residue !== "0") throw new Error("General Sales concurrency cleanup left residue");
    console.log("PASS: General Sales concurrency fixture cleanup verified");
  }
}
