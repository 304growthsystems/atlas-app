import { generateKeyPairSync, sign } from "node:crypto";
import { spawnSync } from "node:child_process";

import { expect, test } from "@playwright/test";

const PASSWORD = "AtlasTrustedIntakeV1!2026";
const USER_ID = "ed100000-0000-4000-8000-000000000001";
const USER_EMAIL = "trusted-intake-owner@atlas-local.test";
const PROVIDER_ORG_ID = "ed200000-0000-4000-8000-000000000001";
const CLIENT_ORG_ID = "ed200000-0000-4000-8000-000000000002";
const PROVIDER_MEMBERSHIP_ID = "ed300000-0000-4000-8000-000000000001";
const EXECUTION_MEMBERSHIP_ID = "ed300000-0000-4000-8000-000000000002";
const RELATIONSHIP_ID = "ed400000-0000-4000-8000-000000000001";
const ASSIGNMENT_ID = "ed500000-0000-4000-8000-000000000001";
const SOURCE_ID = "ed600000-0000-4000-8000-000000000001";
const SOURCE_KEY = `wli1_${"d".repeat(64)}`;
const BUSINESS_NAME = "Fictional Signed Website Prospect";
const keyPair = generateKeyPairSync("ed25519");
const publicKeyHex = keyPair.publicKey.export({ type: "spki", format: "der" })
  .subarray(-32).toString("hex");

function runSql(sql: string): string {
  const result = spawnSync("docker", [
    "exec", "-i", "supabase_db_atlas-app", "psql", "-U", "postgres",
    "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-Atq",
  ], { input: sql, encoding: "utf8", windowsHide: true });
  if (result.status !== 0) throw new Error("Trusted intake browser fixture failed.");
  return result.stdout.trim();
}

function cleanupFixture(): void {
  runSql(`begin; set local session_replication_role=replica;
    delete from public.trusted_website_lead_intake_events where organization_id='${CLIENT_ORG_ID}'::uuid;
    delete from public.trusted_website_lead_intakes where organization_id='${CLIENT_ORG_ID}'::uuid;
    delete from public.trusted_website_lead_sources where id='${SOURCE_ID}'::uuid;
    delete from public.managed_leads where organization_id='${CLIENT_ORG_ID}'::uuid;
    update public.profiles set active_managed_service_assignment_id=null
      where id='${USER_ID}'::uuid;
    delete from public.managed_service_operator_assignments where id='${ASSIGNMENT_ID}'::uuid;
    delete from public.managed_service_relationships where id='${RELATIONSHIP_ID}'::uuid;
    delete from public.organization_client_operations_entitlements
      where organization_id in ('${PROVIDER_ORG_ID}'::uuid,'${CLIENT_ORG_ID}'::uuid);
    delete from public.profiles where id='${USER_ID}'::uuid;
    delete from public.organization_memberships where organization_id in (
      '${PROVIDER_ORG_ID}'::uuid,'${CLIENT_ORG_ID}'::uuid);
    delete from public.organizations where id in ('${PROVIDER_ORG_ID}'::uuid,'${CLIENT_ORG_ID}'::uuid);
    delete from auth.identities where user_id='${USER_ID}'::uuid;
    delete from auth.users where id='${USER_ID}'::uuid;
    commit;
    do $verify$ begin if
      exists(select 1 from auth.users where id='${USER_ID}'::uuid)
      or exists(select 1 from public.organizations where id in ('${PROVIDER_ORG_ID}'::uuid,'${CLIENT_ORG_ID}'::uuid))
      or exists(select 1 from public.trusted_website_lead_sources where id='${SOURCE_ID}'::uuid)
      or exists(select 1 from public.trusted_website_lead_intakes where organization_id='${CLIENT_ORG_ID}'::uuid)
      or exists(select 1 from public.managed_leads where organization_id='${CLIENT_ORG_ID}'::uuid)
    then raise exception 'TRUSTED_INTAKE_BROWSER_RESIDUE'; end if; end $verify$;`);
}

function setupFixture(): void {
  cleanupFixture();
  runSql(`begin;
    insert into auth.users(
      id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,
      confirmation_token,recovery_token,email_change_token_new,email_change,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at
    ) values ('${USER_ID}'::uuid,'00000000-0000-0000-0000-000000000000'::uuid,
      'authenticated','authenticated','${USER_EMAIL}',
      extensions.crypt('${PASSWORD}',extensions.gen_salt('bf')),now(),'','','','',
      '{"provider":"email","providers":["email"]}'::jsonb,
      '{"display_name":"Trusted Intake Owner"}'::jsonb,now(),now());
    insert into auth.identities(
      id,user_id,provider_id,identity_data,provider,last_sign_in_at,created_at,updated_at
    ) values ('${USER_ID}'::uuid,'${USER_ID}'::uuid,'${USER_ID}',
      '{"sub":"${USER_ID}","email":"${USER_EMAIL}"}'::jsonb,'email',now(),now(),now());
    insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
      ('${PROVIDER_ORG_ID}'::uuid,'Fictional Trusted Intake Provider','America/New_York',true,'active'),
      ('${CLIENT_ORG_ID}'::uuid,'Fictional Trusted Intake Client','America/New_York',true,'active');
    insert into public.organization_memberships(id,organization_id,user_id,role,status) values
      ('${PROVIDER_MEMBERSHIP_ID}'::uuid,'${PROVIDER_ORG_ID}'::uuid,'${USER_ID}'::uuid,'owner','active'),
      ('${EXECUTION_MEMBERSHIP_ID}'::uuid,'${CLIENT_ORG_ID}'::uuid,'${USER_ID}'::uuid,'administrator','archived');
    insert into public.profiles(id,display_name,normalized_email,active_organization_id,status)
    values ('${USER_ID}'::uuid,'Trusted Intake Owner','${USER_EMAIL}','${PROVIDER_ORG_ID}'::uuid,'active');
    insert into public.managed_service_relationships(
      id,provider_organization_id,client_organization_id,scopes,status
    ) values ('${RELATIONSHIP_ID}'::uuid,'${PROVIDER_ORG_ID}'::uuid,'${CLIENT_ORG_ID}'::uuid,
      array['client_core','client_requests','reporting','sales','service_delivery']
        ::public.managed_service_scope[],'active');
    insert into public.managed_service_operator_assignments(
      id,relationship_id,provider_organization_id,client_organization_id,
      operator_user_id,provider_membership_id,execution_membership_id,effective_role,scopes,status
    ) values ('${ASSIGNMENT_ID}'::uuid,'${RELATIONSHIP_ID}'::uuid,'${PROVIDER_ORG_ID}'::uuid,
      '${CLIENT_ORG_ID}'::uuid,'${USER_ID}'::uuid,'${PROVIDER_MEMBERSHIP_ID}'::uuid,
      '${EXECUTION_MEMBERSHIP_ID}'::uuid,'administrator',
      array['client_core','client_requests','reporting','sales','service_delivery']
        ::public.managed_service_scope[],'active');
    insert into public.trusted_website_lead_sources(
      id,source_key,organization_id,provider_organization_id,managed_relationship_id,
      routing_assignment_id,external_system_reference,external_site_reference,
      external_form_reference,source_label,verification_public_key,status
    ) values ('${SOURCE_ID}'::uuid,'${SOURCE_KEY}','${CLIENT_ORG_ID}'::uuid,
      '${PROVIDER_ORG_ID}'::uuid,'${RELATIONSHIP_ID}'::uuid,'${ASSIGNMENT_ID}'::uuid,
      'atlas-sites-studio','fictional-site','contact','Signed website form',
      decode('${publicKeyHex}','hex'),'active');
    commit;`);
}

function signedSubmission(payload: Record<string, unknown>, signedAt: string) {
  const body = JSON.stringify(payload);
  const signedBytes = Buffer.concat([
    Buffer.from(`atlas-ed25519-v1\n${SOURCE_KEY}\n${signedAt}\n`, "utf8"),
    Buffer.from(body, "utf8"),
  ]);
  return {
    data: body,
    headers: {
      "content-type": "application/json",
      "x-atlas-signature-version": "atlas-ed25519-v1",
      "x-atlas-source": SOURCE_KEY,
      "x-atlas-signed-at": signedAt,
      "x-atlas-signature": sign(null, signedBytes, keyPair.privateKey).toString("base64"),
    },
  };
}

test.beforeAll(setupFixture);
test.afterAll(cleanupFixture);

test("accepts one signed website Lead and surfaces normal provider attention", async ({ page }) => {
  const signedAt = new Date().toISOString();
  const payload = {
    schema_version: "atlas.website-lead.v1",
    source_submission_id: "fictional-browser-submission-001",
    occurred_at: signedAt,
    site_reference: "fictional-site",
    form_reference: "contact",
    contact_name: "Jordan Example",
    business_name: BUSINESS_NAME,
    email: "jordan@example.test",
    message: "Please follow up about a fictional managed service inquiry.",
    contact_permission: "email",
    consent_reference: "fictional-consent-001",
    source_metadata: { page: "contact" },
  };
  const first = await page.request.post(
    "/api/trusted-intake/website-leads", signedSubmission(payload, signedAt),
  );
  expect(first.status()).toBe(201);
  const accepted = await first.json() as Record<string, string>;
  expect(accepted.status).toBe("accepted");
  expect(accepted.receipt).toMatch(/^wlr1_[0-9a-f]{64}$/u);
  expect(JSON.stringify(accepted)).not.toContain(SOURCE_KEY);
  expect(JSON.stringify(accepted)).not.toContain("Jordan Example");

  const replay = await page.request.post(
    "/api/trusted-intake/website-leads", signedSubmission(payload, signedAt),
  );
  expect(replay.status()).toBe(200);
  expect(await replay.json()).toEqual({ status: "replayed", receipt: accepted.receipt });
  const conflictPayload = { ...payload, message: "Changed fictional message." };
  const conflict = await page.request.post(
    "/api/trusted-intake/website-leads", signedSubmission(conflictPayload, signedAt),
  );
  expect(conflict.status()).toBe(409);
  expect(JSON.stringify(await conflict.json())).not.toContain("Changed fictional message");

  expect(runSql(`select pg_catalog.concat_ws('|',
    (select count(*) from public.managed_leads where organization_id='${CLIENT_ORG_ID}'::uuid),
    (select count(*) from public.trusted_website_lead_intakes where organization_id='${CLIENT_ORG_ID}'::uuid),
    (select count(*) from public.trusted_website_lead_intake_events where organization_id='${CLIENT_ORG_ID}'::uuid),
    (select count(*) from public.general_sales_opportunities where organization_id='${CLIENT_ORG_ID}'::uuid),
    (select count(*) from public.client_services where organization_id='${CLIENT_ORG_ID}'::uuid),
    (select count(*) from public.client_requests where organization_id='${CLIENT_ORG_ID}'::uuid),
    (select count(*) from public.opportunities where organization_id='${CLIENT_ORG_ID}'::uuid));`))
    .toBe("1|1|1|0|0|0|0");

  await page.goto("/login");
  await page.getByLabel("Email").fill(USER_EMAIL);
  await page.getByLabel("Password").fill(PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/u);
  await page.goto("/managed-portfolio");
  const main = page.getByRole("main");
  await expect(main.getByRole("heading", { name: "Managed Lead Attention" })).toBeVisible();
  const leadCard = main.getByRole("listitem").filter({ hasText: BUSINESS_NAME });
  await expect(leadCard.getByText(BUSINESS_NAME, { exact: true })).toBeVisible();
  await expect(leadCard.getByText("Signed website form", { exact: true })).toBeVisible();
  await expect(leadCard.getByText("New lead", { exact: true })).toBeVisible();
  await expect(leadCard.getByRole("button", { name: "Open managed lead" })).toBeVisible();
  const visibleText = await leadCard.innerText();
  expect(visibleText).not.toContain(SOURCE_KEY);
  expect(visibleText).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}/iu);
});
