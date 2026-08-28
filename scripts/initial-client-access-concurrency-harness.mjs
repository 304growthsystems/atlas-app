import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const fixture = {
  issuerId: randomUUID(), inviteeId: randomUUID(), providerId: randomUUID(),
  providerMembershipId: randomUUID(), provisionerId: randomUUID(),
  provisioningOperationId: randomUUID(), issueOperationId: randomUUID(),
  acceptOperationId: randomUUID(),
};
const clientName = `ICA race ${fixture.acceptOperationId}`;
const issuerEmail = `ica-issuer-${fixture.issuerId}@local.test`;
const inviteeEmail = `ica-invitee-${fixture.inviteeId}@local.test`;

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
  throw new Error("concurrent invitation follower never entered a PostgreSQL lock wait");
}

function authenticated(userId, sql, applicationName = null) {
  return `begin; set local lock_timeout='25s'; set local statement_timeout='35s';
    ${applicationName ? `set local application_name=${quote(applicationName)};` : ""}
    set local request.jwt.claim.sub=${quote(userId)};
    set local request.jwt.claim.role='authenticated'; set local role authenticated;
    ${sql} commit;`;
}

const setup = `begin;
  insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
  values
    (${quote(fixture.issuerId)}::uuid,${quote(issuerEmail)},'x','{}',now(),now()),
    (${quote(fixture.inviteeId)}::uuid,${quote(inviteeEmail)},'x','{}',now(),now());
  insert into public.organizations(id,name,timezone,timezone_confirmed,status)
  values (${quote(fixture.providerId)}::uuid,'ICA concurrency provider','America/New_York',true,'active');
  insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
  values (${quote(fixture.issuerId)}::uuid,'ICA Race Issuer',${quote(issuerEmail)},${quote(fixture.providerId)}::uuid,'active');
  insert into public.organization_memberships(id,organization_id,user_id,role,status)
  values (${quote(fixture.providerMembershipId)}::uuid,${quote(fixture.providerId)}::uuid,${quote(fixture.issuerId)}::uuid,'owner','active');
  insert into public.platform_managed_client_provisioners(id,user_id,provider_organization_id,status)
  values (${quote(fixture.provisionerId)}::uuid,${quote(fixture.issuerId)}::uuid,${quote(fixture.providerId)}::uuid,'active');
commit;`;

const cleanup = `begin; set local session_replication_role=replica;
  create temporary table atlas_ica_cleanup_ids on commit drop as
    select provisioning.id provisioning_id, provisioning.client_organization_id,
      provisioning.relationship_id, provisioning.assignment_id,
      invitation.id invitation_id
    from public.managed_client_provisionings provisioning
    left join public.client_access_invitations invitation on invitation.provisioning_id=provisioning.id
    where provisioning.actor_user_id=${quote(fixture.issuerId)}::uuid
      and provisioning.provider_organization_id=${quote(fixture.providerId)}::uuid;
  delete from public.client_access_invitation_accept_operations where invitation_id in (select invitation_id from atlas_ica_cleanup_ids);
  delete from public.client_access_invitation_revoke_operations where invitation_id in (select invitation_id from atlas_ica_cleanup_ids);
  delete from public.client_access_invitation_issue_operations where invitation_id in (select invitation_id from atlas_ica_cleanup_ids);
  delete from public.client_access_invitation_events where invitation_id in (select invitation_id from atlas_ica_cleanup_ids);
  delete from public.client_access_invitations where id in (select invitation_id from atlas_ica_cleanup_ids);
  delete from public.managed_client_provisioning_operations where provisioning_id in (select provisioning_id from atlas_ica_cleanup_ids);
  delete from public.managed_client_provisionings where id in (select provisioning_id from atlas_ica_cleanup_ids);
  delete from public.managed_service_events where relationship_id in (select relationship_id from atlas_ica_cleanup_ids);
  delete from public.managed_service_operator_assignments where id in (select assignment_id from atlas_ica_cleanup_ids);
  delete from public.managed_service_relationships where id in (select relationship_id from atlas_ica_cleanup_ids);
  delete from public.organization_memberships where user_id in (${quote(fixture.issuerId)}::uuid,${quote(fixture.inviteeId)}::uuid)
    and organization_id in (${quote(fixture.providerId)}::uuid,(select client_organization_id from atlas_ica_cleanup_ids));
  delete from public.platform_managed_client_provisioners where id=${quote(fixture.provisionerId)}::uuid;
  delete from public.organization_direct_mail_entitlements where organization_id in (
    ${quote(fixture.providerId)}::uuid,(select client_organization_id from atlas_ica_cleanup_ids));
  delete from public.organization_client_operations_entitlements where organization_id in (
    ${quote(fixture.providerId)}::uuid,(select client_organization_id from atlas_ica_cleanup_ids));
  delete from public.organizations where id in (
    ${quote(fixture.providerId)}::uuid,(select client_organization_id from atlas_ica_cleanup_ids));
  delete from public.profiles where id in (${quote(fixture.issuerId)}::uuid,${quote(fixture.inviteeId)}::uuid);
  delete from auth.users where id in (${quote(fixture.issuerId)}::uuid,${quote(fixture.inviteeId)}::uuid);
commit;`;

let setupComplete = false;
try {
  await must("fixture setup", setup);
  setupComplete = true;
  const operatorKey = await must("operator key", `select public.managed_client_provisioning_key(
    'provider-operator',${quote(fixture.issuerId)}::uuid,${quote(fixture.providerMembershipId)}::uuid,
    ${quote(fixture.provisionerId)}::text);`);
  const clientKey = (await must("managed Client provisioning", authenticated(fixture.issuerId,
    `select client_key from public.provision_managed_client(
      'create',null,${quote(clientName)},'America/New_York',
      array['atlas_core']::public.managed_client_module[],
      array['client_core']::public.managed_service_scope[],${quote(operatorKey)},
      'administrator',array['client_core']::public.managed_service_scope[],
      ${quote(inviteeEmail)},${quote(fixture.provisioningOperationId)}::uuid);`))).trim();
  const issued = (await must("invitation issuance", authenticated(fixture.issuerId,
    `select pg_catalog.concat_ws('|',invitation_key,acceptance_path)
      from public.issue_initial_client_access_invitation(${quote(clientKey)},'owner',
        ${quote(inviteeEmail)},24,${quote(fixture.issueOperationId)}::uuid);`))).split("|");
  if (issued.length !== 2 || !issued[1].startsWith("/invitations/aci1_")) {
    throw new Error("invitation issuance did not return one initial secret");
  }
  const secret = issued[1].slice("/invitations/".length);
  const preview = (await must("invitation preview", authenticated(fixture.inviteeId,
    `select pg_catalog.concat_ws('|',invitation_key,version)
      from public.get_initial_client_access_invitation_preview(${quote(secret)});`))).split("|");
  if (preview.length !== 2) throw new Error("invitation preview did not return expected state");

  const accept = (marker = "") => `select pg_catalog.concat_ws('|',organization_name,accepted_role::text,start_path,replayed::text)
    from public.accept_initial_client_access_invitation(${quote(secret)},${quote(preview[0])},
      ${quote(preview[1])}::bigint,${quote(fixture.acceptOperationId)}::uuid);
    ${marker ? `select ${quote(marker)}; select pg_catalog.pg_sleep(1.5);` : ""}`;
  const leader = startPsql(authenticated(fixture.inviteeId, accept("INVITATION_ACCEPTED")), "INVITATION_ACCEPTED");
  if (!await leader.ready) throw new Error("invitation acceptance leader did not acquire the operation lock");
  const followerName = `ica-race-${fixture.acceptOperationId.slice(0, 12)}`;
  const follower = startPsql(authenticated(fixture.inviteeId, accept(), followerName));
  await requireLockWait(followerName);
  const [leaderResult, followerResult] = await Promise.all([leader.result, follower.result]);
  const expectedWinner = `${clientName}|owner|/client-home|false`;
  const expectedReplay = `${clientName}|owner|/client-home|true`;
  if (!leaderResult.ok || !followerResult.ok
    || !leaderResult.stdout.includes(expectedWinner)
    || !followerResult.stdout.includes(expectedReplay)) {
    throw new Error("concurrent exact acceptance did not produce one winner and one replay");
  }
  const counts = await must("race invariants", `select pg_catalog.concat_ws('|',
    (select count(*) from public.client_access_invitations invitation join public.managed_client_provisionings provisioning on provisioning.id=invitation.provisioning_id where provisioning.actor_user_id=${quote(fixture.issuerId)}::uuid and invitation.status='accepted'),
    (select count(*) from public.client_access_invitation_accept_operations where operation_id=${quote(fixture.acceptOperationId)}::uuid),
    (select count(*) from public.organization_memberships membership join public.organizations organization on organization.id=membership.organization_id where membership.user_id=${quote(fixture.inviteeId)}::uuid and organization.name=${quote(clientName)}),
    (select count(*) from public.profiles where id=${quote(fixture.inviteeId)}::uuid));`);
  if (counts !== "1|1|1|1") throw new Error("concurrent acceptance left duplicate or partial evidence");
  process.stdout.write("Initial Client access concurrency: 1 scenario passed.\n");
} finally {
  if (setupComplete) {
    await must("fixture cleanup", cleanup);
    const residue = await must("cleanup verification", `select pg_catalog.concat_ws('|',
      (select count(*) from auth.users where id in (${quote(fixture.issuerId)}::uuid,${quote(fixture.inviteeId)}::uuid)),
      (select count(*) from public.organizations where id=${quote(fixture.providerId)}::uuid or name=${quote(clientName)}),
      (select count(*) from public.client_access_invitation_accept_operations where operation_id=${quote(fixture.acceptOperationId)}::uuid),
      (select count(*) from public.client_access_invitation_issue_operations where operation_id=${quote(fixture.issueOperationId)}::uuid));`);
    if (residue !== "0|0|0|0") throw new Error("initial Client access cleanup left fixture residue");
    process.stdout.write("PASS: initial Client access fixture cleanup verified.\n");
  }
}
