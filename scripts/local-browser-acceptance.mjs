import { spawn } from "node:child_process";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { createConnection } from "node:net";
import { randomUUID } from "node:crypto";
import { createClient } from "@supabase/supabase-js";

import {
  resolveLocalSupabaseConfigurationAsync,
  runLocalOwnerBootstrap,
} from "./bootstrap-local-owner.mjs";

const APPLICATION_HOST = "127.0.0.1";
const APPLICATION_PORT = 3001;
const APPLICATION_ORIGIN = `http://${APPLICATION_HOST}:${APPLICATION_PORT}`;
const STARTUP_TIMEOUT_MS = 120_000;

export function createAcceptanceEnvironment(
  config,
  environment = process.env,
) {
  return {
    ...withoutServiceRoleKey(environment),
    NEXT_PUBLIC_SUPABASE_URL: config.url,
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: config.publishableKey,
    SUPABASE_SERVICE_ROLE_KEY: config.serviceRoleKey,
    PLAYWRIGHT_BASE_URL: APPLICATION_ORIGIN,
  };
}

export function createPlaywrightEnvironment(environment = process.env, firstRunIdentity) {
  const childEnvironment = {
    ...withoutServiceRoleKey(environment),
    PLAYWRIGHT_BASE_URL: APPLICATION_ORIGIN,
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
  if (!/^[0-9a-f-]{36}$/u.test(id)) {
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

async function waitForServer(server) {
  const deadline = Date.now() + STARTUP_TIMEOUT_MS;
  while (Date.now() < deadline) {
    if (server.exitCode !== null) {
      throw new LocalAcceptanceError(
        "The local Atlas acceptance server exited before it became ready.",
      );
    }
    try {
      const response = await fetch(`${APPLICATION_ORIGIN}/login`, {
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
) {
  if (!await portIsAvailable(APPLICATION_HOST, APPLICATION_PORT)) {
    throw new LocalAcceptanceError(
      `Port ${APPLICATION_PORT} is already in use. Stop the existing local Atlas server and retry.`,
    );
  }

  const statusEnvironment = {
    ...process.env,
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
    process.env,
  );
  const firstRunIdentity = createFirstRunIdentity();

  console.log("Preparing a fresh first-run Atlas user...");
  await provisionFirstRunUser(config, firstRunIdentity);
  const playwrightEnvironment = createPlaywrightEnvironment(
    process.env,
    firstRunIdentity,
  );

  console.log("Preparing the disposable local Atlas Owner...");
  try {
    await runLocalOwnerBootstrap(acceptanceEnvironment, () => ({
      API_URL: config.url,
      PUBLISHABLE_KEY: config.publishableKey,
      SERVICE_ROLE_KEY: config.serviceRoleKey,
    }));
  } catch {
    throw new LocalAcceptanceError(
      "The disposable local Atlas Owner could not be prepared.",
    );
  }

  let server;
  let playwright;
  let interrupted = false;
  const unregisterInterruption = registerAcceptanceInterruption(
    () => [playwright, server],
    () => { interrupted = true; },
  );

  try {
    console.log(`Starting Atlas acceptance server on ${APPLICATION_ORIGIN}...`);
    server = spawn(process.execPath, [
      "node_modules/next/dist/bin/next",
      "dev",
      "--hostname",
      APPLICATION_HOST,
      "--port",
      String(APPLICATION_PORT),
    ], {
      env: acceptanceEnvironment,
      stdio: "inherit",
      windowsHide: true,
    });
    await waitForServer(server);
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
