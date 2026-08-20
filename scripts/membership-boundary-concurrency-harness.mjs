import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const fixture = {
  userId: randomUUID(),
  primaryOrganizationId: randomUUID(),
  targetOrganizationId: randomUUID(),
  primaryMembershipId: randomUUID(),
  targetMembershipId: randomUUID(),
};

const startPsql = (sql, readinessMarker) => {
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
};

const psql = (sql) => startPsql(sql).result;

const must = async (name, sql) => {
  const result = await psql(sql);
  if (!result.ok) throw new Error(`${name}: ${result.stderr || result.stdout}`);
  return result.stdout;
};

const authenticatedSwitch = (organizationKey) => `
  begin;
  set local lock_timeout='5s';
  set local statement_timeout='10s';
  set local request.jwt.claim.sub=${quote(fixture.userId)};
  set local role authenticated;
  select public.set_active_organization_by_key(${quote(organizationKey)});
  commit;
`;

const resetAuthority = `
  update public.organizations
  set status='active'
  where id=${quote(fixture.targetOrganizationId)}::uuid;
  update public.organization_memberships
  set status='active'
  where id=${quote(fixture.targetMembershipId)}::uuid;
  update public.profiles
  set active_organization_id=${quote(fixture.primaryOrganizationId)}::uuid
  where id=${quote(fixture.userId)}::uuid;
`;

const verifyRejectedSwitch = async (name, switchResult) => {
  if (switchResult.ok || !switchResult.stderr.includes("INVALID_ACTIVE_ORGANIZATION")) {
    throw new Error(`${name}: switch did not fail closed: ${switchResult.stderr}`);
  }
  const selected = await must(`${name} selected-state verification`, `
    select active_organization_id
    from public.profiles
    where id=${quote(fixture.userId)}::uuid;
  `);
  if (selected !== fixture.primaryOrganizationId) {
    throw new Error(`${name}: rejected switch changed selected Organization`);
  }
  console.log(`PASS: ${name}`);
};

const waitForSwitchLock = async (name) => {
  for (let attempt = 0; attempt < 30; attempt += 1) {
    const waiting = await must(`${name} lock observation`, `
      select count(*)
      from pg_catalog.pg_stat_activity
      where datname=current_database()
        and wait_event_type='Lock'
        and query like '%set_active_organization_by_key%';
    `);
    if (Number(waiting) >= 1) return;
    await new Promise((resolve) => setTimeout(resolve, 50));
  }
  throw new Error(`${name}: switch never waited on the archived authority row lock`);
};

const setup = `
  begin;
  insert into auth.users(
    id, instance_id, aud, role, email, encrypted_password,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
  ) values (
    ${quote(fixture.userId)}::uuid,
    '00000000-0000-0000-0000-000000000000'::uuid,
    'authenticated', 'authenticated',
    ${quote(`membership-concurrency-${fixture.userId}@local.test`)}, 'x',
    '{}'::jsonb, '{}'::jsonb, now(), now()
  );
  insert into public.organizations(id, name)
  values
    (${quote(fixture.primaryOrganizationId)}::uuid, 'Membership race primary'),
    (${quote(fixture.targetOrganizationId)}::uuid, 'Membership race target');
  insert into public.profiles(
    id, display_name, normalized_email, active_organization_id
  ) values (
    ${quote(fixture.userId)}::uuid, 'Membership Race Owner',
    ${quote(`membership-concurrency-${fixture.userId}@local.test`)},
    ${quote(fixture.primaryOrganizationId)}::uuid
  );
  insert into public.organization_memberships(
    id, organization_id, user_id, role
  ) values
    (${quote(fixture.primaryMembershipId)}::uuid,
      ${quote(fixture.primaryOrganizationId)}::uuid,
      ${quote(fixture.userId)}::uuid, 'owner'),
    (${quote(fixture.targetMembershipId)}::uuid,
      ${quote(fixture.targetOrganizationId)}::uuid,
      ${quote(fixture.userId)}::uuid, 'administrator');
  commit;
  select public.organization_choice_key(
    ${quote(fixture.userId)}::uuid,
    ${quote(fixture.targetOrganizationId)}::uuid
  );
`;

const cleanup = `
  begin;
  delete from public.profiles where id=${quote(fixture.userId)}::uuid;
  delete from public.organization_memberships
  where user_id=${quote(fixture.userId)}::uuid;
  delete from public.organizations
  where id in (
    ${quote(fixture.primaryOrganizationId)}::uuid,
    ${quote(fixture.targetOrganizationId)}::uuid
  );
  delete from auth.users where id=${quote(fixture.userId)}::uuid;
  commit;
`;

let setupComplete = false;
try {
  const organizationKey = await must("membership race setup", setup);
  setupComplete = true;

  const membershipArchive = startPsql(`
    begin;
    update public.organization_memberships
    set status='archived'
    where id=${quote(fixture.targetMembershipId)}::uuid;
    select 'MEMBERSHIP_ARCHIVE_LOCKED';
    select pg_sleep(2);
    commit;
  `, "MEMBERSHIP_ARCHIVE_LOCKED");
  if (!await membershipArchive.ready) {
    const result = await membershipArchive.result;
    throw new Error(`Membership archive did not acquire its lock: ${result.stderr}`);
  }
  const membershipSwitch = psql(authenticatedSwitch(organizationKey));
  await waitForSwitchLock("switch racing Membership archive");
  const membershipRace = await Promise.all([
    membershipArchive.result,
    membershipSwitch,
  ]);
  if (!membershipRace[0].ok) throw new Error(`Membership archive failed: ${membershipRace[0].stderr}`);
  await verifyRejectedSwitch("switch racing Membership archive", membershipRace[1]);

  await must("Organization race reset", resetAuthority);
  const organizationArchive = startPsql(`
    begin;
    update public.organizations
    set status='archived'
    where id=${quote(fixture.targetOrganizationId)}::uuid;
    select 'ORGANIZATION_ARCHIVE_LOCKED';
    select pg_sleep(2);
    commit;
  `, "ORGANIZATION_ARCHIVE_LOCKED");
  if (!await organizationArchive.ready) {
    const result = await organizationArchive.result;
    throw new Error(`Organization archive did not acquire its lock: ${result.stderr}`);
  }
  const organizationSwitch = psql(authenticatedSwitch(organizationKey));
  await waitForSwitchLock("switch racing Organization archive");
  const organizationRace = await Promise.all([
    organizationArchive.result,
    organizationSwitch,
  ]);
  if (!organizationRace[0].ok) throw new Error(`Organization archive failed: ${organizationRace[0].stderr}`);
  await verifyRejectedSwitch("switch racing Organization archive", organizationRace[1]);
} finally {
  if (setupComplete) await must("membership race cleanup", cleanup);
}
