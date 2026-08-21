import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";

const container = process.env.ATLAS_DB_CONTAINER ?? "supabase_db_atlas-app";
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;

const fixture = {
  organizationId: randomUUID(),
  foreignOrganizationId: randomUUID(),
  userId: randomUUID(),
  foreignUserId: randomUUID(),
  membershipId: randomUUID(),
  foreignPrimaryMembershipId: randomUUID(),
  foreignMembershipId: randomUUID(),
  advertiserId: randomUUID(),
  campaignId: randomUUID(),
  opportunityId: randomUUID(),
};

const placementNames = [
  "duplicateRequest",
  "exactConsumption",
  "opposingReview",
  "duplicateRelease",
  "staleVersion",
  "crossOrganization",
];
fixture.placements = Object.fromEntries(
  placementNames.map((name) => [name, randomUUID()]),
);
fixture.slots = Object.fromEntries(
  placementNames.map((name) => [name, randomUUID()]),
);
fixture.intakes = {
  exactConsumption: randomUUID(),
  opposingReview: randomUUID(),
  duplicateRelease: randomUUID(),
  staleVersionOne: randomUUID(),
  staleVersionTwo: randomUUID(),
};

const storagePrefix = `organizations/${fixture.organizationId}/artwork-intakes/`;
const storagePath = (intakeId) => `${storagePrefix}${intakeId}`;

const psql = (sql) => new Promise((resolve) => {
  const child = spawn(
    "docker",
    [
      "exec",
      "-i",
      container,
      "psql",
      "-U",
      "postgres",
      "-d",
      "postgres",
      "-v",
      "ON_ERROR_STOP=1",
      "-Atq",
    ],
    { stdio: ["pipe", "pipe", "pipe"], windowsHide: true },
  );
  let stdout = "";
  let stderr = "";
  let settled = false;
  const finish = (result) => {
    if (!settled) {
      settled = true;
      resolve(result);
    }
  };
  child.stdout.on("data", (chunk) => { stdout += chunk; });
  child.stderr.on("data", (chunk) => { stderr += chunk; });
  child.on("error", (error) => finish({ ok: false, stdout: "", stderr: error.message }));
  child.on("close", (code) => finish({
    ok: code === 0,
    stdout: stdout.trim(),
    stderr: stderr.trim(),
  }));
  child.stdin.end(sql);
});

const must = async (name, sql) => {
  const result = await psql(sql);
  if (!result.ok) throw new Error(`${name}: ${result.stderr || result.stdout}`);
  return result.stdout;
};

const authenticatedSql = (statement, actorUserId = fixture.userId, delay = false) => `
  begin;
  set local lock_timeout = '5s';
  set local statement_timeout = '15s';
  set local request.jwt.claim.sub = ${quote(actorUserId)};
  set local role authenticated;
  ${delay ? "select pg_sleep(0.15);" : ""}
  ${statement}
  commit;
`;

const call = (name, statement, actorUserId) => must(
  name,
  authenticatedSql(statement, actorUserId),
);

const rejectUnsafeFailures = (name, results, acceptableFailures) => {
  for (const result of results.filter((item) => !item.ok)) {
    if (result.stderr.includes("deadlock detected") || result.stderr.includes("lock timeout")) {
      throw new Error(`${name}: lock-order failure: ${result.stderr}`);
    }
    if (!acceptableFailures.some((message) => result.stderr.includes(message))) {
      throw new Error(`${name}: unexpected failure: ${result.stderr}`);
    }
  }
};

const race = async ({
  name,
  statements,
  actorUserIds = statements.map(() => fixture.userId),
  acceptableFailures = [],
  assertResults,
  verify,
}) => {
  const results = await Promise.all(statements.map((statement, index) => (
    psql(authenticatedSql(statement, actorUserIds[index], true))
  )));
  rejectUnsafeFailures(name, results, acceptableFailures);
  assertResults(results);
  await must(`${name} committed-state verification`, verify);
  console.log(`PASS: ${name}`);
};

const expectCounts = (name, results, successes, failures) => {
  const actualSuccesses = results.filter((result) => result.ok).length;
  const actualFailures = results.length - actualSuccesses;
  if (actualSuccesses !== successes || actualFailures !== failures) {
    throw new Error(
      `${name}: expected ${successes} success(es) and ${failures} failure(s), `
      + `received ${actualSuccesses} and ${actualFailures}`,
    );
  }
};

const expectReplayPair = (name, results) => {
  expectCounts(name, results, 2, 0);
  const replayFlags = results.map((result) => result.stdout.split("|").at(-1)).sort();
  if (replayFlags.join(",") !== "f,t") {
    throw new Error(`${name}: expected one committed result and one exact replay`);
  }
};

const requestStatement = (placementId, summary = "Artwork concurrency acceptance") => `
  select * from public.request_placement_artwork(
    ${quote(fixture.organizationId)}::uuid,
    ${quote(placementId)}::uuid,
    ${quote(summary)},
    1,
    '2090-01-03 12:00:00+00'::timestamptz
  );
`;

const consumeStatement = (placementId, intakeId, notes) => `
  select * from public.consume_artwork_asset_intakes_into_version(
    ${quote(fixture.organizationId)}::uuid,
    ${quote(placementId)}::uuid,
    array[${quote(intakeId)}::uuid],
    'staff_entered',
    ${quote(notes)}
  );
`;

const reviewStatement = (placementId, versionId, decision, notes = null) => `
  select * from public.review_current_artwork_version(
    ${quote(fixture.organizationId)}::uuid,
    ${quote(placementId)}::uuid,
    ${quote(versionId)}::uuid,
    ${quote(decision)},
    ${notes === null ? "null" : quote(notes)}
  );
`;

const releaseStatement = (placementId, versionId) => `
  select * from public.release_current_artwork_version_for_print(
    ${quote(fixture.organizationId)}::uuid,
    ${quote(placementId)}::uuid,
    ${quote(versionId)}::uuid
  );
`;

const setupSql = () => {
  const slotValues = placementNames.map((name, index) => `(
    ${quote(fixture.slots[name])}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.campaignId)}::uuid,
    ${quote(`Artwork concurrency slot ${index + 1}`)},
    'front', 'sold', 10000, 'USD'
  )`).join(",\n");
  const placementValues = placementNames.map((name) => `(
    ${quote(fixture.placements[name])}::uuid,
    ${quote(fixture.organizationId)}::uuid,
    ${quote(fixture.campaignId)}::uuid,
    ${quote(fixture.slots[name])}::uuid,
    ${quote(fixture.advertiserId)}::uuid,
    ${quote(fixture.opportunityId)}::uuid,
    ${quote(fixture.membershipId)}::uuid,
    'confirmed', 10000, 'USD', 'Test', 'not_requested'
  )`).join(",\n");

  return `
    begin;
    do $preflight$
    begin
      if to_regprocedure('public.request_placement_artwork(uuid,uuid,text,integer,timestamp with time zone)') is null
        or to_regprocedure('public.consume_artwork_asset_intakes_into_version(uuid,uuid,uuid[],text,text)') is null
        or to_regprocedure('public.review_current_artwork_version(uuid,uuid,uuid,text,text)') is null
        or to_regprocedure('public.release_current_artwork_version_for_print(uuid,uuid,uuid)') is null
      then
        raise exception 'fixture prerequisite failed: authoritative Artwork RPCs are missing';
      end if;
      if not exists(select 1 from storage.buckets where id = 'artwork-assets') then
        raise exception 'fixture prerequisite failed: artwork-assets bucket is missing';
      end if;
    end
    $preflight$;

    insert into auth.users(id, email, encrypted_password, raw_user_meta_data, created_at, updated_at)
    values
      (${quote(fixture.userId)}::uuid, ${quote(`artwork-concurrency-${fixture.userId}@local.test`)}, 'x', '{}'::jsonb, now(), now()),
      (${quote(fixture.foreignUserId)}::uuid, ${quote(`artwork-concurrency-${fixture.foreignUserId}@local.test`)}, 'x', '{}'::jsonb, now(), now());

    insert into public.organizations(id, name, status)
    values
      (${quote(fixture.organizationId)}::uuid, 'Artwork concurrency organization', 'active'),
      (${quote(fixture.foreignOrganizationId)}::uuid, 'Artwork concurrency foreign organization', 'active');

    insert into public.organization_memberships(id, organization_id, user_id, role, status)
    values
      (${quote(fixture.membershipId)}::uuid, ${quote(fixture.organizationId)}::uuid, ${quote(fixture.userId)}::uuid, 'owner', 'active'),
      (${quote(fixture.foreignPrimaryMembershipId)}::uuid, ${quote(fixture.organizationId)}::uuid, ${quote(fixture.foreignUserId)}::uuid, 'owner', 'active'),
      (${quote(fixture.foreignMembershipId)}::uuid, ${quote(fixture.foreignOrganizationId)}::uuid, ${quote(fixture.foreignUserId)}::uuid, 'owner', 'active');

    insert into public.profiles(id, normalized_email, active_organization_id, status)
    values
      (${quote(fixture.userId)}::uuid, ${quote(`artwork-concurrency-${fixture.userId}@local.test`)}, ${quote(fixture.organizationId)}::uuid, 'active'),
      (${quote(fixture.foreignUserId)}::uuid, ${quote(`artwork-concurrency-${fixture.foreignUserId}@local.test`)}, ${quote(fixture.foreignOrganizationId)}::uuid, 'active');

    insert into public.advertisers(id, organization_id, name, normalized_name, category)
    values (${quote(fixture.advertiserId)}::uuid, ${quote(fixture.organizationId)}::uuid, 'Artwork concurrency advertiser', ${quote(`artwork concurrency ${fixture.advertiserId}`)}, 'Test');

    insert into public.campaigns(
      id, organization_id, name, territory, product_type, currency,
      publication_date, sales_deadline, artwork_deadline, proof_deadline,
      print_deadline, mailing_quantity, estimated_printing_cost_cents,
      estimated_postage_cost_cents, configured_slot_count,
      standard_slot_price_cents, category_exclusivity_enabled, status
    ) values (
      ${quote(fixture.campaignId)}::uuid, ${quote(fixture.organizationId)}::uuid,
      'Artwork concurrency campaign', 'Test', 'Postcard', 'USD',
      '2090-01-06', '2090-01-01', '2090-01-02', '2090-01-04',
      '2090-01-05', 100, 0, 0, ${placementNames.length}, 10000, false, 'selling'
    );

    insert into public.campaign_slots(
      id, organization_id, campaign_id, identifier, side_or_section,
      status, standard_price_cents, currency
    ) values ${slotValues};

    insert into public.opportunities(
      id, organization_id, advertiser_id, campaign_id,
      assigned_membership_id, stage
    ) values (
      ${quote(fixture.opportunityId)}::uuid, ${quote(fixture.organizationId)}::uuid,
      ${quote(fixture.advertiserId)}::uuid, ${quote(fixture.campaignId)}::uuid,
      ${quote(fixture.membershipId)}::uuid, 'won'
    );

    insert into public.placements(
      id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
      opportunity_id, assigned_membership_id, status, sale_price_cents,
      currency, category, artwork_status
    ) values ${placementValues};
    commit;
  `;
};

const insertUploadedIntake = async (name, placementId, intakeId, assetRole) => {
  await must(name, `
    begin;
    insert into public.artwork_asset_intakes(
      id, organization_id, placement_id, artwork_package_id,
      created_by_membership_id, status, asset_role, original_filename,
      expected_mime_type, expected_byte_size, metadata, storage_object_path,
      uploaded_mime_type, uploaded_byte_size, uploaded_at, expires_at
    )
    select
      ${quote(intakeId)}::uuid, ${quote(fixture.organizationId)}::uuid,
      ${quote(placementId)}::uuid, package.id, ${quote(fixture.membershipId)}::uuid,
      'uploaded', ${quote(assetRole)}, ${quote(`${assetRole}.png`)},
      'image/png', 1024, '{"width_px":1200,"height_px":800}'::jsonb,
      ${quote(storagePath(intakeId))}, 'image/png', 1024, now(), now() + interval '24 hours'
    from public.artwork_packages as package
    where package.organization_id = ${quote(fixture.organizationId)}::uuid
      and package.placement_id = ${quote(placementId)}::uuid;

    insert into storage.objects(bucket_id, name, metadata)
    values ('artwork-assets', ${quote(storagePath(intakeId))}, '{"size":1024,"mimetype":"image/png"}'::jsonb);
    commit;
  `);
};

const currentVersionId = (name, placementId) => must(name, `
  select package.current_version_id
  from public.artwork_packages as package
  where package.organization_id = ${quote(fixture.organizationId)}::uuid
    and package.placement_id = ${quote(placementId)}::uuid;
`);

const cleanupSql = () => `
  begin;
  set local session_replication_role = replica;
  delete from storage.objects
  where bucket_id = 'artwork-assets' and name like ${quote(`${storagePrefix}%`)};
  delete from public.audit_events
  where organization_id in (${quote(fixture.organizationId)}::uuid, ${quote(fixture.foreignOrganizationId)}::uuid);
  delete from public.artwork_print_ready_releases where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.artwork_review_decisions where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.artwork_asset_intakes where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.artwork_assets where organization_id = ${quote(fixture.organizationId)}::uuid;
  update public.artwork_packages set current_version_id = null where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.artwork_versions where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.artwork_packages where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.placements where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.opportunities where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.campaign_slots where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.campaigns where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.advertisers where organization_id = ${quote(fixture.organizationId)}::uuid;
  delete from public.clients
  where organization_id in (${quote(fixture.organizationId)}::uuid, ${quote(fixture.foreignOrganizationId)}::uuid);
  delete from public.profiles where id in (${quote(fixture.userId)}::uuid, ${quote(fixture.foreignUserId)}::uuid);
  delete from public.organization_memberships
  where organization_id in (${quote(fixture.organizationId)}::uuid, ${quote(fixture.foreignOrganizationId)}::uuid);
  delete from public.organization_direct_mail_entitlements
  where organization_id in (${quote(fixture.organizationId)}::uuid, ${quote(fixture.foreignOrganizationId)}::uuid);
  delete from public.organization_client_operations_entitlements
  where organization_id in (${quote(fixture.organizationId)}::uuid, ${quote(fixture.foreignOrganizationId)}::uuid);
  delete from auth.users where id in (${quote(fixture.userId)}::uuid, ${quote(fixture.foreignUserId)}::uuid);
  delete from public.organizations
  where id in (${quote(fixture.organizationId)}::uuid, ${quote(fixture.foreignOrganizationId)}::uuid);
  commit;
`;

let setupCommitted = false;
let runError;

try {
  await must("Artwork concurrency fixture setup", setupSql());
  setupCommitted = true;
  await must("post-confirmation fixture preflight", `do $preflight$ begin
    if not exists(
      select 1
      from public.organization_memberships as membership
      join public.profiles as profile on profile.id=membership.user_id
      where membership.id=${quote(fixture.foreignPrimaryMembershipId)}::uuid
        and membership.organization_id=${quote(fixture.organizationId)}::uuid
        and membership.user_id=${quote(fixture.foreignUserId)}::uuid
        and membership.role='owner'
        and membership.status='active'
        and profile.status='active'
        and profile.active_organization_id=${quote(fixture.foreignOrganizationId)}::uuid
    ) then
      raise exception 'fixture prerequisite failed: foreign actor must be an active primary-org owner with the foreign organization selected';
    end if;
    if (select count(*) from public.campaign_slots where organization_id=${quote(fixture.organizationId)}::uuid and campaign_id=${quote(fixture.campaignId)}::uuid and status='sold') <> ${placementNames.length} then
      raise exception 'fixture prerequisite failed: expected sold Artwork slots';
    end if;
    if not exists(
      select 1 from public.opportunities
      where id=${quote(fixture.opportunityId)}::uuid
        and organization_id=${quote(fixture.organizationId)}::uuid
        and advertiser_id=${quote(fixture.advertiserId)}::uuid
        and campaign_id=${quote(fixture.campaignId)}::uuid
        and assigned_membership_id=${quote(fixture.membershipId)}::uuid
        and stage='won'
    ) then
      raise exception 'fixture prerequisite failed: expected won Artwork opportunity';
    end if;
    if (
      select count(*)
      from public.placements as placement
      join public.campaign_slots as slot
        on slot.organization_id=placement.organization_id
        and slot.campaign_id=placement.campaign_id
        and slot.id=placement.campaign_slot_id
      join public.opportunities as opportunity
        on opportunity.organization_id=placement.organization_id
        and opportunity.id=placement.opportunity_id
        and opportunity.campaign_id=placement.campaign_id
        and opportunity.advertiser_id=placement.advertiser_id
      where placement.organization_id=${quote(fixture.organizationId)}::uuid
        and placement.campaign_id=${quote(fixture.campaignId)}::uuid
        and placement.advertiser_id=${quote(fixture.advertiserId)}::uuid
        and placement.assigned_membership_id=${quote(fixture.membershipId)}::uuid
        and placement.status='confirmed'
        and placement.artwork_status='not_requested'
        and slot.status='sold'
        and opportunity.stage='won'
    ) <> ${placementNames.length} then
      raise exception 'fixture prerequisite failed: confirmed placements are not related to the sold slots and won opportunity';
    end if;
  end $preflight$;`);

  const duplicateRequestName = "duplicate artwork requests";
  await race({
    name: duplicateRequestName,
    statements: [
      requestStatement(fixture.placements.duplicateRequest),
      requestStatement(fixture.placements.duplicateRequest),
    ],
    acceptableFailures: ["ARTWORK_PACKAGE_ALREADY_EXISTS"],
    assertResults: (results) => expectCounts(duplicateRequestName, results, 1, 1),
    verify: `do $verify$ begin
      if (select count(*) from public.artwork_packages where organization_id=${quote(fixture.organizationId)}::uuid and placement_id=${quote(fixture.placements.duplicateRequest)}::uuid) <> 1 then raise exception 'duplicate request invariant failed: package count'; end if;
      if not exists(select 1 from public.placements where id=${quote(fixture.placements.duplicateRequest)}::uuid and artwork_status='requested') then raise exception 'duplicate request invariant failed: state'; end if;
      if (select count(*) from public.audit_events where organization_id=${quote(fixture.organizationId)}::uuid and event_type='artwork.request_created' and details->>'placement_id'=${quote(fixture.placements.duplicateRequest)}) <> 1 then raise exception 'duplicate request invariant failed: audit count'; end if;
    end $verify$;`,
  });

  for (const name of ["exactConsumption", "opposingReview", "duplicateRelease", "staleVersion"]) {
    await call(`request setup for ${name}`, requestStatement(fixture.placements[name], `Concurrency ${name}`));
  }

  await insertUploadedIntake(
    "exact consumption intake setup",
    fixture.placements.exactConsumption,
    fixture.intakes.exactConsumption,
    "front",
  );
  const exactConsumptionName = "exact intake consumption concurrency";
  await race({
    name: exactConsumptionName,
    statements: [
      consumeStatement(fixture.placements.exactConsumption, fixture.intakes.exactConsumption, "Exact replay"),
      consumeStatement(fixture.placements.exactConsumption, fixture.intakes.exactConsumption, "Exact replay"),
    ],
    assertResults: (results) => expectReplayPair(exactConsumptionName, results),
    verify: `do $verify$ declare v_version_id uuid; begin
      select current_version_id into v_version_id from public.artwork_packages where organization_id=${quote(fixture.organizationId)}::uuid and placement_id=${quote(fixture.placements.exactConsumption)}::uuid;
      if v_version_id is null or (select count(*) from public.artwork_versions where artwork_package_id=(select id from public.artwork_packages where placement_id=${quote(fixture.placements.exactConsumption)}::uuid)) <> 1 then raise exception 'exact consumption invariant failed: version count'; end if;
      if (select count(*) from public.artwork_assets where artwork_version_id=v_version_id) <> 1 then raise exception 'exact consumption invariant failed: asset count'; end if;
      if not exists(select 1 from public.artwork_asset_intakes where id=${quote(fixture.intakes.exactConsumption)}::uuid and status='consumed' and consumed_by_version_id=v_version_id) then raise exception 'exact consumption invariant failed: intake link'; end if;
      if (select count(*) from public.audit_events where event_type='artwork.version_recorded' and details->>'placement_id'=${quote(fixture.placements.exactConsumption)}) <> 1 then raise exception 'exact consumption invariant failed: audit count'; end if;
    end $verify$;`,
  });

  await insertUploadedIntake("opposing review intake setup", fixture.placements.opposingReview, fixture.intakes.opposingReview, "front");
  await call("opposing review version setup", consumeStatement(fixture.placements.opposingReview, fixture.intakes.opposingReview, "Review race"));
  const reviewVersionId = await currentVersionId("opposing review current version", fixture.placements.opposingReview);
  const opposingReviewName = "opposing review decisions";
  await race({
    name: opposingReviewName,
    statements: [
      reviewStatement(fixture.placements.opposingReview, reviewVersionId, "approve"),
      reviewStatement(fixture.placements.opposingReview, reviewVersionId, "request_revision", "Please revise"),
    ],
    acceptableFailures: ["ARTWORK_REVIEW_STATE_CONFLICT"],
    assertResults: (results) => expectCounts(opposingReviewName, results, 1, 1),
    verify: `do $verify$ declare v_decision text; v_status text; begin
      select decision into v_decision from public.artwork_review_decisions where artwork_version_id=${quote(reviewVersionId)}::uuid;
      select artwork_status::text into v_status from public.placements where id=${quote(fixture.placements.opposingReview)}::uuid;
      if v_decision is null or v_status <> (case v_decision when 'approve' then 'approved' else 'revision_required' end) then raise exception 'opposing review invariant failed: decision/state mismatch'; end if;
      if (select count(*) from public.artwork_review_decisions where artwork_version_id=${quote(reviewVersionId)}::uuid) <> 1 then raise exception 'opposing review invariant failed: decision count'; end if;
      if (select count(*) from public.audit_events where event_type='artwork.review_decision_recorded' and details->>'artwork_version_id'=${quote(reviewVersionId)}) <> 1 then raise exception 'opposing review invariant failed: audit count'; end if;
    end $verify$;`,
  });

  await insertUploadedIntake("duplicate release intake setup", fixture.placements.duplicateRelease, fixture.intakes.duplicateRelease, "front");
  await call("duplicate release version setup", consumeStatement(fixture.placements.duplicateRelease, fixture.intakes.duplicateRelease, "Release race"));
  const releaseVersionId = await currentVersionId("duplicate release current version", fixture.placements.duplicateRelease);
  await call("duplicate release approval setup", reviewStatement(fixture.placements.duplicateRelease, releaseVersionId, "approve"));
  const duplicateReleaseName = "duplicate print release";
  await race({
    name: duplicateReleaseName,
    statements: [
      releaseStatement(fixture.placements.duplicateRelease, releaseVersionId),
      releaseStatement(fixture.placements.duplicateRelease, releaseVersionId),
    ],
    assertResults: (results) => expectReplayPair(duplicateReleaseName, results),
    verify: `do $verify$ begin
      if (select count(*) from public.artwork_print_ready_releases where artwork_version_id=${quote(releaseVersionId)}::uuid) <> 1 then raise exception 'duplicate release invariant failed: release count'; end if;
      if not exists(select 1 from public.placements where id=${quote(fixture.placements.duplicateRelease)}::uuid and artwork_status='print_ready') then raise exception 'duplicate release invariant failed: state'; end if;
      if (select count(*) from public.audit_events where event_type='artwork.print_ready_release_recorded' and details->>'artwork_version_id'=${quote(releaseVersionId)}) <> 1 then raise exception 'duplicate release invariant failed: audit count'; end if;
    end $verify$;`,
  });

  await insertUploadedIntake("stale version one intake setup", fixture.placements.staleVersion, fixture.intakes.staleVersionOne, "front");
  await call("stale version one consumption", consumeStatement(fixture.placements.staleVersion, fixture.intakes.staleVersionOne, "Stale version one"));
  const staleVersionOneId = await currentVersionId("stale version one lookup", fixture.placements.staleVersion);
  await call("stale version revision setup", reviewStatement(fixture.placements.staleVersion, staleVersionOneId, "request_revision", "Create version two"));
  await insertUploadedIntake("stale version two intake setup", fixture.placements.staleVersion, fixture.intakes.staleVersionTwo, "revision");
  await call("stale version two consumption", consumeStatement(fixture.placements.staleVersion, fixture.intakes.staleVersionTwo, "Stale version two"));
  const staleVersionTwoId = await currentVersionId("stale version two lookup", fixture.placements.staleVersion);
  const staleVersionName = "stale version rejection";
  await race({
    name: staleVersionName,
    statements: [
      reviewStatement(fixture.placements.staleVersion, staleVersionOneId, "approve"),
      releaseStatement(fixture.placements.staleVersion, staleVersionOneId),
    ],
    acceptableFailures: ["ARTWORK_REVIEW_STATE_CONFLICT", "ARTWORK_PRINT_READY_STATE_CONFLICT"],
    assertResults: (results) => {
      expectCounts(staleVersionName, results, 0, 2);
      if (!results[0].stderr.includes("ARTWORK_REVIEW_STATE_CONFLICT") || !results[1].stderr.includes("ARTWORK_PRINT_READY_STATE_CONFLICT")) {
        throw new Error(`${staleVersionName}: expected both authoritative stale-version barriers`);
      }
    },
    verify: `do $verify$ begin
      if not exists(select 1 from public.artwork_packages where placement_id=${quote(fixture.placements.staleVersion)}::uuid and current_version_id=${quote(staleVersionTwoId)}::uuid) then raise exception 'stale version invariant failed: current pointer'; end if;
      if not exists(select 1 from public.placements where id=${quote(fixture.placements.staleVersion)}::uuid and artwork_status='received') then raise exception 'stale version invariant failed: state changed'; end if;
      if exists(select 1 from public.artwork_review_decisions where artwork_version_id=${quote(staleVersionTwoId)}::uuid) or exists(select 1 from public.artwork_print_ready_releases where artwork_version_id=${quote(staleVersionTwoId)}::uuid) then raise exception 'stale version invariant failed: residue'; end if;
      if exists(select 1 from public.audit_events where event_type in ('artwork.review_decision_recorded','artwork.print_ready_release_recorded') and details->>'artwork_version_id'=${quote(staleVersionTwoId)}) then raise exception 'stale version invariant failed: audit residue'; end if;
    end $verify$;`,
  });

  const crossOrganizationName = "cross-org rejection with foreign selected organization";
  await race({
    name: crossOrganizationName,
    statements: [
      requestStatement(fixture.placements.crossOrganization, "Foreign request"),
      consumeStatement(fixture.placements.exactConsumption, fixture.intakes.exactConsumption, "Exact replay"),
      reviewStatement(fixture.placements.opposingReview, reviewVersionId, "approve"),
      releaseStatement(fixture.placements.duplicateRelease, releaseVersionId),
    ],
    actorUserIds: Array(4).fill(fixture.foreignUserId),
    acceptableFailures: ["NOT_AUTHORIZED"],
    assertResults: (results) => {
      expectCounts(crossOrganizationName, results, 0, 4);
      if (results.some((result) => !/ERROR:\s+NOT_AUTHORIZED(?:\r?\n|$)/u.test(result.stderr))) {
        throw new Error(`${crossOrganizationName}: every RPC must enforce the selected organization with exact NOT_AUTHORIZED`);
      }
    },
    verify: `do $verify$ begin
      if not exists(select 1 from public.organization_memberships where id=${quote(fixture.foreignPrimaryMembershipId)}::uuid and organization_id=${quote(fixture.organizationId)}::uuid and user_id=${quote(fixture.foreignUserId)}::uuid and role='owner' and status='active') then raise exception 'cross-org invariant failed: adversarial primary membership missing'; end if;
      if not exists(select 1 from public.profiles where id=${quote(fixture.foreignUserId)}::uuid and active_organization_id=${quote(fixture.foreignOrganizationId)}::uuid and status='active') then raise exception 'cross-org invariant failed: foreign selected organization missing'; end if;
      if exists(select 1 from public.artwork_packages where placement_id=${quote(fixture.placements.crossOrganization)}::uuid) then raise exception 'cross-org invariant failed: package created'; end if;
      if not exists(select 1 from public.placements where id=${quote(fixture.placements.crossOrganization)}::uuid and artwork_status='not_requested') then raise exception 'cross-org invariant failed: state changed'; end if;
      if exists(select 1 from public.audit_events where organization_id=${quote(fixture.organizationId)}::uuid and actor_user_id=${quote(fixture.foreignUserId)}::uuid) then raise exception 'cross-org invariant failed: audit residue'; end if;
    end $verify$;`,
  });

  await must("no orphan workflow residue", `do $verify$ begin
    if (select count(*) from public.artwork_packages where organization_id=${quote(fixture.organizationId)}::uuid) <> 5 then raise exception 'orphan invariant failed: package cardinality'; end if;
    if (select count(*) from public.artwork_versions where organization_id=${quote(fixture.organizationId)}::uuid) <> 5 then raise exception 'orphan invariant failed: version cardinality'; end if;
    if (select count(*) from public.artwork_assets where organization_id=${quote(fixture.organizationId)}::uuid) <> 5 then raise exception 'orphan invariant failed: asset cardinality'; end if;
    if (select count(*) from public.artwork_asset_intakes where organization_id=${quote(fixture.organizationId)}::uuid and status='consumed') <> 5 then raise exception 'orphan invariant failed: intake cardinality'; end if;
    if (select count(*) from public.artwork_review_decisions where organization_id=${quote(fixture.organizationId)}::uuid) <> 3 then raise exception 'orphan invariant failed: review cardinality'; end if;
    if (select count(*) from public.artwork_print_ready_releases where organization_id=${quote(fixture.organizationId)}::uuid) <> 1 then raise exception 'orphan invariant failed: release cardinality'; end if;
    if (select count(*) from public.audit_events where organization_id=${quote(fixture.organizationId)}::uuid and event_type='artwork.request_created') <> 5 then raise exception 'orphan invariant failed: request audit cardinality'; end if;
    if (select count(*) from public.audit_events where organization_id=${quote(fixture.organizationId)}::uuid and event_type='artwork.version_recorded') <> 5 then raise exception 'orphan invariant failed: version audit cardinality'; end if;
    if (select count(*) from public.audit_events where organization_id=${quote(fixture.organizationId)}::uuid and event_type='artwork.review_decision_recorded') <> 3 then raise exception 'orphan invariant failed: review audit cardinality'; end if;
    if (select count(*) from public.audit_events where organization_id=${quote(fixture.organizationId)}::uuid and event_type='artwork.print_ready_release_recorded') <> 1 then raise exception 'orphan invariant failed: release audit cardinality'; end if;
    if exists(select 1 from public.artwork_versions v left join public.artwork_packages p on p.organization_id=v.organization_id and p.id=v.artwork_package_id where v.organization_id=${quote(fixture.organizationId)}::uuid and p.id is null) then raise exception 'orphan invariant failed: version'; end if;
    if exists(select 1 from public.artwork_assets a left join public.artwork_versions v on v.organization_id=a.organization_id and v.id=a.artwork_version_id where a.organization_id=${quote(fixture.organizationId)}::uuid and v.id is null) then raise exception 'orphan invariant failed: asset'; end if;
    if exists(select 1 from public.artwork_asset_intakes i left join public.artwork_versions v on v.organization_id=i.organization_id and v.id=i.consumed_by_version_id where i.organization_id=${quote(fixture.organizationId)}::uuid and (i.consumed_by_version_id is null or v.id is null)) then raise exception 'orphan invariant failed: intake'; end if;
    if exists(select 1 from public.artwork_review_decisions r left join public.artwork_versions v on v.organization_id=r.organization_id and v.id=r.artwork_version_id where r.organization_id=${quote(fixture.organizationId)}::uuid and v.id is null) then raise exception 'orphan invariant failed: review'; end if;
    if exists(select 1 from public.artwork_print_ready_releases r left join public.artwork_review_decisions d on d.organization_id=r.organization_id and d.id=r.approval_review_decision_id where r.organization_id=${quote(fixture.organizationId)}::uuid and d.id is null) then raise exception 'orphan invariant failed: release'; end if;
  end $verify$;`);
  console.log("PASS: no orphan residue");
  console.log("PASS: dedicated Artwork workflow concurrency acceptance completed");
} catch (error) {
  runError = error;
} finally {
  if (setupCommitted) {
    const cleanup = await psql(cleanupSql());
    if (!cleanup.ok) {
      const cleanupError = new Error(`Artwork concurrency cleanup failed: ${cleanup.stderr || cleanup.stdout}`);
      if (runError) cleanupError.cause = runError;
      throw cleanupError;
    }
    const cleanupVerification = await psql(`do $verify$ begin
      if exists(select 1 from auth.users where id in (${quote(fixture.userId)}::uuid, ${quote(fixture.foreignUserId)}::uuid))
        or exists(select 1 from public.organizations where id in (${quote(fixture.organizationId)}::uuid, ${quote(fixture.foreignOrganizationId)}::uuid))
        or exists(select 1 from public.organization_memberships where id in (${quote(fixture.membershipId)}::uuid, ${quote(fixture.foreignPrimaryMembershipId)}::uuid, ${quote(fixture.foreignMembershipId)}::uuid))
        or exists(select 1 from public.profiles where id in (${quote(fixture.userId)}::uuid, ${quote(fixture.foreignUserId)}::uuid))
        or exists(select 1 from public.clients where organization_id in (${quote(fixture.organizationId)}::uuid, ${quote(fixture.foreignOrganizationId)}::uuid))
        or exists(select 1 from public.organization_direct_mail_entitlements where organization_id in (${quote(fixture.organizationId)}::uuid, ${quote(fixture.foreignOrganizationId)}::uuid))
        or exists(select 1 from public.organization_client_operations_entitlements where organization_id in (${quote(fixture.organizationId)}::uuid, ${quote(fixture.foreignOrganizationId)}::uuid))
        or exists(select 1 from storage.objects where bucket_id='artwork-assets' and name like ${quote(`${storagePrefix}%`)})
      then raise exception 'Artwork concurrency cleanup left fixture residue'; end if;
    end $verify$;`);
    if (!cleanupVerification.ok) {
      const cleanupError = new Error(cleanupVerification.stderr || cleanupVerification.stdout);
      if (runError) cleanupError.cause = runError;
      throw cleanupError;
    }
    console.log("PASS: Artwork concurrency fixture cleanup verified");
  }
}

if (runError) throw runError;
