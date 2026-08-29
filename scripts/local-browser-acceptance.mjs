import { spawn } from "node:child_process";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { createConnection } from "node:net";
import { randomUUID } from "node:crypto";
import { createClient } from "@supabase/supabase-js";

import {
  createLocalDatabaseQuery,
  resolveLocalSupabaseConfigurationAsync,
  runLocalOwnerBootstrap,
} from "./bootstrap-local-owner.mjs";

const APPLICATION_HOST = "127.0.0.1";
const DEFAULT_APPLICATION_PORT = 3001;
const DEFAULT_LOCAL_SUPABASE_URL = "http://127.0.0.1:54321";
const STARTUP_TIMEOUT_MS = 120_000;

export const LOCAL_ACCEPTANCE_OWNER = Object.freeze({
  email: "atlas-acceptance-owner@atlas-local.test",
  password: "AtlasAcceptanceOwner!2026",
  organizationName: "Atlas Acceptance Primary Organization",
  displayName: "Atlas Acceptance Owner",
  timezone: "America/New_York",
});

export function resolveAcceptanceEndpoint(rawPort) {
  const portText = rawPort === undefined
    ? String(DEFAULT_APPLICATION_PORT)
    : rawPort;
  if (typeof portText !== "string" || !/^[1-9][0-9]{0,4}$/u.test(portText)) {
    throw new LocalAcceptanceError(
      "ATLAS_ACCEPTANCE_PORT must be a decimal integer from 1 through 65535.",
    );
  }
  const port = Number(portText);
  if (!Number.isSafeInteger(port) || port > 65_535) {
    throw new LocalAcceptanceError(
      "ATLAS_ACCEPTANCE_PORT must be a decimal integer from 1 through 65535.",
    );
  }
  return Object.freeze({
    host: APPLICATION_HOST,
    port,
    origin: `http://${APPLICATION_HOST}:${port}`,
  });
}

export function createAcceptanceEnvironment(
  config,
  environment = process.env,
  endpoint = resolveAcceptanceEndpoint(environment.ATLAS_ACCEPTANCE_PORT),
) {
  return {
    ...withoutServiceRoleKey(environment),
    NEXT_PUBLIC_SUPABASE_URL: config.url,
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: config.publishableKey,
    SUPABASE_SERVICE_ROLE_KEY: config.serviceRoleKey,
    APP_URL: endpoint.origin,
    PLAYWRIGHT_BASE_URL: endpoint.origin,
  };
}

export function createPlaywrightEnvironment(
  environment = process.env,
  firstRunIdentity,
  endpoint = resolveAcceptanceEndpoint(environment.ATLAS_ACCEPTANCE_PORT),
) {
  const childEnvironment = {
    ...withoutServiceRoleKey(environment),
    PLAYWRIGHT_BASE_URL: endpoint.origin,
    PLAYWRIGHT_LOCAL_OWNER_EMAIL: LOCAL_ACCEPTANCE_OWNER.email,
    PLAYWRIGHT_LOCAL_OWNER_PASSWORD: LOCAL_ACCEPTANCE_OWNER.password,
    PLAYWRIGHT_LOCAL_OWNER_ORGANIZATION: LOCAL_ACCEPTANCE_OWNER.organizationName,
  };
  if (firstRunIdentity) {
    childEnvironment.PLAYWRIGHT_ONBOARDING_EMAIL = firstRunIdentity.email;
    childEnvironment.PLAYWRIGHT_ONBOARDING_PASSWORD = firstRunIdentity.password;
    childEnvironment.PLAYWRIGHT_ONBOARDING_ORGANIZATION = firstRunIdentity.organizationName;
    childEnvironment.PLAYWRIGHT_ONBOARDING_TIMEZONE = firstRunIdentity.timezone;
  }
  return childEnvironment;
}

export function createFirstRunIdentity(id = randomUUID()) {
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u.test(id)) {
    throw new LocalAcceptanceError("The first-run acceptance identity could not be prepared.");
  }
  return Object.freeze({
    email: `onboarding-${id}@atlas-local.test`,
    password: "AtlasFirstRun123!",
    organizationName: `First Run Atlas ${id.slice(0, 8)}`,
    timezone: "America/Chicago",
  });
}

/**
 * @param {{url: string, serviceRoleKey: string}} config
 * @param {{email: string, password: string}} identity
 * @param {(url: string, key: string, options: object) => any} clientFactory
 */
export async function provisionFirstRunUser(config, identity, clientFactory = createClient) {
  const adminClient = clientFactory(config.url, config.serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });
  const { data, error } = await adminClient.auth.admin.createUser({
    email: identity.email,
    password: identity.password,
    email_confirm: true,
    user_metadata: { display_name: "First Run Owner" },
  });
  if (error || typeof data?.user?.id !== "string") {
    throw new LocalAcceptanceError("The first-run acceptance identity could not be prepared.");
  }
  return identity;
}

function withoutServiceRoleKey(environment) {
  const childEnvironment = { ...environment };
  for (const key of Object.keys(childEnvironment)) {
    if (key.toUpperCase() === "SUPABASE_SERVICE_ROLE_KEY") {
      delete childEnvironment[key];
    }
  }
  return childEnvironment;
}

export function playwrightArguments(argumentsToForward) {
  return [
    "node_modules/@playwright/test/cli.js",
    "test",
    "--project=chromium",
    ...argumentsToForward,
  ];
}

export function nextServerArguments(endpoint) {
  return [
    "node_modules/next/dist/bin/next",
    "dev",
    "--hostname",
    endpoint.host,
    "--port",
    String(endpoint.port),
  ];
}

export function safeAcceptanceError(error) {
  return error instanceof LocalAcceptanceError
    ? error.message
    : "Local browser acceptance failed unexpectedly.";
}

export class LocalAcceptanceError extends Error {
  constructor(message) {
    super(message);
    this.name = "LocalAcceptanceError";
  }
}

/**
 * @param {{url: string, serviceRoleKey: string}} config
 * @param {(sql: string, message: string) => Promise<any>} queryDatabase
 * @param {(url: string, key: string, options: object) => any} clientFactory
 */
export async function cleanupLocalAcceptanceFixtures(
  config,
  queryDatabase = createLocalDatabaseQuery(),
  clientFactory = createClient,
) {
  try {
    const fixtures = await queryDatabase(`
      begin;
      create temporary table atlas_acceptance_users(id uuid primary key);
      insert into atlas_acceptance_users(id)
      select id
      from auth.users
      where pg_catalog.lower(email)='atlas-acceptance-owner@atlas-local.test'
         or pg_catalog.lower(email) ~ '^onboarding-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}@atlas-local\\.test$';

      create temporary table atlas_acceptance_organizations(id uuid primary key);
      insert into atlas_acceptance_organizations(id)
      select organization.id
      from public.organizations as organization
      where organization.name='Atlas Acceptance Primary Organization'
         or organization.name ~ '^First Run Atlas [0-9a-f]{8}$';

      set local session_replication_role=replica;
      delete from public.organization_client_operations_entitlements as entitlement
      where entitlement.organization_id in (
        select id from atlas_acceptance_organizations
      );
      delete from public.organization_direct_mail_entitlements as entitlement
      where entitlement.organization_id in (
        select id from atlas_acceptance_organizations
      );
      delete from storage.objects as object
      using atlas_acceptance_organizations as organization
      where object.bucket_id='artwork-assets'
        and object.name like 'organizations/' || organization.id::text || '/%';

      do $cleanup$
      declare
        relation record;
      begin
        for relation in
          select distinct columns.table_name
          from information_schema.columns as columns
          join information_schema.tables as tables
            on tables.table_schema=columns.table_schema
            and tables.table_name=columns.table_name
            and tables.table_type='BASE TABLE'
          where columns.table_schema='public'
            and columns.column_name='organization_id'
            and columns.table_name<>'organizations'
        loop
          execute pg_catalog.format(
            'delete from public.%I where organization_id in (select id from atlas_acceptance_organizations)',
            relation.table_name
          );
        end loop;
      end
      $cleanup$;

      delete from public.organizations
      where id in (select id from atlas_acceptance_organizations);
      set local session_replication_role=origin;

      do $verify$
      declare
        relation record;
        residue bigint;
      begin
        if exists (
          select 1 from public.organizations
          where id in (select id from atlas_acceptance_organizations)
        ) then raise exception 'ATLAS_ACCEPTANCE_ORGANIZATION_RESIDUE'; end if;

        if exists (
          select 1
          from storage.objects as object
          join atlas_acceptance_organizations as organization
            on object.name like 'organizations/' || organization.id::text || '/%'
          where object.bucket_id='artwork-assets'
        ) then raise exception 'ATLAS_ACCEPTANCE_STORAGE_RESIDUE'; end if;

        for relation in
          select distinct columns.table_name
          from information_schema.columns as columns
          join information_schema.tables as tables
            on tables.table_schema=columns.table_schema
            and tables.table_name=columns.table_name
            and tables.table_type='BASE TABLE'
          where columns.table_schema='public'
            and columns.column_name='organization_id'
        loop
          execute pg_catalog.format(
            'select count(*) from public.%I where organization_id in (select id from atlas_acceptance_organizations)',
            relation.table_name
          ) into residue;
          if residue <> 0 then
            raise exception 'ATLAS_ACCEPTANCE_PUBLIC_RESIDUE';
          end if;
        end loop;
      end
      $verify$;
      commit;
      select pg_catalog.json_build_object(
        'userIds', coalesce(pg_catalog.json_agg(actor.id), '[]'::json)
      )::text
      from atlas_acceptance_users as actor;
    `, "Local browser acceptance fixture cleanup failed.");

    if (!fixtures || !Array.isArray(fixtures.userIds)) {
      throw new Error("invalid fixture cleanup result");
    }
    const adminClient = clientFactory(config.url, config.serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    });
    for (const userId of fixtures.userIds) {
      if (typeof userId !== "string" || !/^[0-9a-f-]{36}$/iu.test(userId)) {
        throw new Error("invalid fixture user");
      }
      const { error } = await adminClient.auth.admin.deleteUser(userId);
      if (error) throw new Error("fixture Auth cleanup failed");
    }
    const verification = await queryDatabase(`
      select pg_catalog.json_build_object(
        'remainingUsers', (
          select count(*)
          from auth.users
          where pg_catalog.lower(email)='atlas-acceptance-owner@atlas-local.test'
             or pg_catalog.lower(email) ~ '^onboarding-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}@atlas-local\\.test$'
        ),
        'remainingOrganizations', (
          select count(*)
          from public.organizations as organization
          where organization.name='Atlas Acceptance Primary Organization'
             or organization.name ~ '^First Run Atlas [0-9a-f]{8}$'
        )
      )::text;
    `, "Local browser acceptance fixture cleanup verification failed.");
    if (verification?.remainingUsers !== 0
      || verification?.remainingOrganizations !== 0) {
      throw new Error("fixture residue remains");
    }
  } catch {
    throw new LocalAcceptanceError(
      "Local browser acceptance fixture cleanup did not complete.",
    );
  }
}

function portIsAvailable(host, port) {
  return new Promise((resolveAvailability, reject) => {
    const socket = createConnection({ host, port });
    socket.once("connect", () => {
      socket.destroy();
      resolveAvailability(false);
    });
    socket.once("error", (error) => {
      socket.destroy();
      if (error && typeof error === "object" && "code" in error
        && error.code === "ECONNREFUSED") {
        resolveAvailability(true);
        return;
      }
      reject(new LocalAcceptanceError(
        "The local Atlas acceptance port could not be checked.",
      ));
    });
  });
}

async function waitForServer(server, origin) {
  const deadline = Date.now() + STARTUP_TIMEOUT_MS;
  while (Date.now() < deadline) {
    if (server.exitCode !== null) {
      throw new LocalAcceptanceError(
        "The local Atlas acceptance server exited before it became ready.",
      );
    }
    try {
      const response = await fetch(`${origin}/login`, {
        redirect: "manual",
      });
      if (response.status >= 200 && response.status < 500) return;
    } catch {
      // The server is still starting.
    }
    await new Promise((resolveWait) => setTimeout(resolveWait, 250));
  }
  throw new LocalAcceptanceError(
    "The local Atlas acceptance server did not become ready in time.",
  );
}

function waitForExit(child) {
  return new Promise((resolveExit, reject) => {
    child.once("error", reject);
    child.once("exit", (code, signal) => resolveExit({ code, signal }));
  });
}

export function terminateAcceptanceChildren(children) {
  for (const child of children) {
    if (child && child.exitCode === null) child.kill("SIGTERM");
  }
}

/**
 * @param {() => Array<{exitCode: number | null, kill: (signal: "SIGTERM") => unknown} | undefined>} getChildren
 * @param {() => void} onInterrupt
 * @param {{on: (event: string, listener: () => void) => unknown, off: (event: string, listener: () => void) => unknown}} processTarget
 */
export function registerAcceptanceInterruption(
  getChildren,
  onInterrupt,
  processTarget = process,
) {
  const handleInterruption = () => {
    onInterrupt();
    terminateAcceptanceChildren(getChildren());
  };
  processTarget.on("SIGINT", handleInterruption);
  processTarget.on("SIGTERM", handleInterruption);
  return () => {
    processTarget.off("SIGINT", handleInterruption);
    processTarget.off("SIGTERM", handleInterruption);
  };
}

async function stopServer(server) {
  if (!server || server.exitCode !== null) return;
  server.kill("SIGTERM");
  await Promise.race([
    waitForExit(server),
    new Promise((resolveWait) => setTimeout(resolveWait, 5_000)),
  ]);
  if (server.exitCode === null) server.kill("SIGKILL");
}

export async function runLocalBrowserAcceptance(
  argumentsToForward = process.argv.slice(2),
  environment = process.env,
) {
  const endpoint = resolveAcceptanceEndpoint(environment.ATLAS_ACCEPTANCE_PORT);
  if (!await portIsAvailable(endpoint.host, endpoint.port)) {
    throw new LocalAcceptanceError(
      `Port ${endpoint.port} is already in use. Choose an unused ATLAS_ACCEPTANCE_PORT and retry.`,
    );
  }

  const statusEnvironment = {
    ...environment,
    NEXT_PUBLIC_SUPABASE_URL:
      environment.NEXT_PUBLIC_SUPABASE_URL ?? DEFAULT_LOCAL_SUPABASE_URL,
    SUPABASE_SERVICE_ROLE_KEY: undefined,
  };
  let config;
  try {
    config = await resolveLocalSupabaseConfigurationAsync(statusEnvironment);
  } catch {
    throw new LocalAcceptanceError(
      "Local Supabase is unavailable or is not configured for secure acceptance.",
    );
  }
  const acceptanceEnvironment = createAcceptanceEnvironment(
    config,
    environment,
    endpoint,
  );
  let server;
  let playwright;
  let interrupted = false;
  const unregisterInterruption = registerAcceptanceInterruption(
    () => [playwright, server],
    () => { interrupted = true; },
  );

  try {
    console.log("Removing prior disposable Atlas acceptance fixtures...");
    await cleanupLocalAcceptanceFixtures(config);

    const firstRunIdentity = createFirstRunIdentity();
    console.log("Preparing a fresh first-run Atlas user...");
    await provisionFirstRunUser(config, firstRunIdentity);
    const playwrightEnvironment = createPlaywrightEnvironment(
      environment,
      firstRunIdentity,
      endpoint,
    );

    console.log("Preparing the disposable local Atlas Owner...");
    try {
      await runLocalOwnerBootstrap(acceptanceEnvironment, () => ({
        API_URL: config.url,
        PUBLISHABLE_KEY: config.publishableKey,
        SERVICE_ROLE_KEY: config.serviceRoleKey,
      }), LOCAL_ACCEPTANCE_OWNER);
    } catch {
      throw new LocalAcceptanceError(
        "The disposable local Atlas Owner could not be prepared.",
      );
    }

    console.log(`Starting Atlas acceptance server on ${endpoint.origin}...`);
    server = spawn(process.execPath, nextServerArguments(endpoint), {
      env: acceptanceEnvironment,
      stdio: "inherit",
      windowsHide: true,
    });
    await waitForServer(server, endpoint.origin);
    console.log("Running secure Atlas Chromium acceptance...");
    playwright = spawn(
      process.execPath,
      playwrightArguments(argumentsToForward),
      {
        env: playwrightEnvironment,
        stdio: "inherit",
        windowsHide: true,
      },
    );
    const result = await waitForExit(playwright);
    if (interrupted) {
      throw new LocalAcceptanceError(
        "Atlas Chromium acceptance was interrupted.",
      );
    }
    if (result.code !== 0) {
      throw new LocalAcceptanceError(
        "Atlas Chromium acceptance did not pass.",
      );
    }
  } finally {
    terminateAcceptanceChildren([playwright]);
    await stopServer(server);
    unregisterInterruption();
    console.log("Removing disposable Atlas acceptance fixtures...");
    await cleanupLocalAcceptanceFixtures(config);
  }
}

async function main() {
  try {
    await runLocalBrowserAcceptance();
  } catch (error) {
    console.error(safeAcceptanceError(error));
    process.exitCode = 1;
  }
}

if (process.argv[1]
  && fileURLToPath(import.meta.url) === resolve(process.argv[1])) {
  await main();
}
