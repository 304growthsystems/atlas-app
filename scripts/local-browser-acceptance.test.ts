import { describe, expect, it, vi } from "vitest";
import { EventEmitter } from "node:events";

import {
  LOCAL_ACCEPTANCE_OWNER,
  LocalAcceptanceError,
  createAcceptanceEnvironment,
  createFirstRunIdentity,
  createPlaywrightEnvironment,
  cleanupLocalAcceptanceFixtures,
  nextServerArguments,
  playwrightArguments,
  registerAcceptanceInterruption,
  provisionFirstRunUser,
  safeAcceptanceError,
  resolveAcceptanceEndpoint,
  runLocalBrowserAcceptance,
  terminateAcceptanceChildren,
} from "./local-browser-acceptance.mjs";

describe("local browser acceptance runner", () => {
  it("uses a stable fictional acceptance Owner identity", () => {
    expect(LOCAL_ACCEPTANCE_OWNER).toEqual({
      email: "atlas-acceptance-owner@atlas-local.test",
      password: "AtlasAcceptanceOwner!2026",
      organizationName: "Atlas Acceptance Primary Organization",
      displayName: "Atlas Acceptance Owner",
      timezone: "America/New_York",
    });
  });

  it("injects transient local credentials only into the child environment", () => {
    const parent = {
      KEEP_ME: "yes",
      NODE_ENV: "test" as const,
      supabase_service_role_key: "stale-value",
    };
    const child = createAcceptanceEnvironment({
      url: "http://127.0.0.1:54321",
      publishableKey: "publishable-local",
      serviceRoleKey: "service-role-local",
    }, parent);

    expect(child).toMatchObject({
      KEEP_ME: "yes",
      NEXT_PUBLIC_SUPABASE_URL: "http://127.0.0.1:54321",
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: "publishable-local",
      APP_URL: "http://127.0.0.1:3001",
      PLAYWRIGHT_BASE_URL: "http://127.0.0.1:3001",
      SUPABASE_SERVICE_ROLE_KEY: "service-role-local",
    });
    expect(child).not.toHaveProperty("supabase_service_role_key");
    expect(parent.supabase_service_role_key).toBe("stale-value");
  });

  it("defaults to the safe loopback acceptance port", () => {
    expect(resolveAcceptanceEndpoint(undefined)).toEqual({
      host: "127.0.0.1",
      port: 3001,
      origin: "http://127.0.0.1:3001",
    });
  });

  it("derives child origins and server arguments from the configured port", () => {
    const environment = {
      ATLAS_ACCEPTANCE_PORT: "4317",
      NODE_ENV: "test" as const,
    };
    const endpoint = resolveAcceptanceEndpoint(environment.ATLAS_ACCEPTANCE_PORT);
    const config = {
      url: "http://127.0.0.1:54321",
      publishableKey: "publishable-local",
      serviceRoleKey: "service-role-local",
    };

    expect(createAcceptanceEnvironment(config, environment, endpoint)
      .PLAYWRIGHT_BASE_URL).toBe("http://127.0.0.1:4317");
    expect(createAcceptanceEnvironment(config, environment, endpoint)
      .APP_URL).toBe("http://127.0.0.1:4317");
    expect(createPlaywrightEnvironment(environment, undefined, endpoint)
      .PLAYWRIGHT_BASE_URL).toBe("http://127.0.0.1:4317");
    expect(nextServerArguments(endpoint)).toEqual([
      "node_modules/next/dist/bin/next",
      "dev",
      "--hostname",
      "127.0.0.1",
      "--port",
      "4317",
    ]);
  });

  it.each([
    "",
    "0",
    "03001",
    "+3001",
    "-3001",
    "3001.0",
    "3e3",
    " 3001",
    "3001 ",
    "65536",
  ])("rejects non-canonical or out-of-range acceptance port %j", (rawPort) => {
    expect(() => resolveAcceptanceEndpoint(rawPort)).toThrow(
      "ATLAS_ACCEPTANCE_PORT must be a decimal integer from 1 through 65535.",
    );
  });

  it("rejects an invalid configured port before starting acceptance work", async () => {
    await expect(runLocalBrowserAcceptance([], {
      ATLAS_ACCEPTANCE_PORT: "not-a-port",
      NODE_ENV: "test",
    })).rejects.toThrow(
      "ATLAS_ACCEPTANCE_PORT must be a decimal integer from 1 through 65535.",
    );
  });

  it("pins Chromium while forwarding optional focused specs", () => {
    expect(playwrightArguments([])).toEqual([
      "node_modules/@playwright/test/cli.js",
      "test",
      "--project=chromium",
    ]);
    expect(playwrightArguments(["e2e/example.spec.ts"])).toEqual([
      "node_modules/@playwright/test/cli.js",
      "test",
      "--project=chromium",
      "e2e/example.spec.ts",
    ]);
  });

  it("never exposes the service-role key to Playwright", () => {
    const identity = createFirstRunIdentity("00000000-0000-4000-8000-000000000001");
    const child = createPlaywrightEnvironment({
      NODE_ENV: "test",
      SUPABASE_SERVICE_ROLE_KEY: "server-only-secret",
      Supabase_Service_Role_Key: "mixed-case-secret",
    }, identity);

    expect(child.PLAYWRIGHT_BASE_URL).toBe("http://127.0.0.1:3001");
    expect(Object.keys(child).some(
      (key) => key.toUpperCase() === "SUPABASE_SERVICE_ROLE_KEY",
    )).toBe(false);
    expect(child).toMatchObject({
      PLAYWRIGHT_LOCAL_OWNER_EMAIL: LOCAL_ACCEPTANCE_OWNER.email,
      PLAYWRIGHT_LOCAL_OWNER_PASSWORD: LOCAL_ACCEPTANCE_OWNER.password,
      PLAYWRIGHT_LOCAL_OWNER_ORGANIZATION: LOCAL_ACCEPTANCE_OWNER.organizationName,
      PLAYWRIGHT_ONBOARDING_EMAIL: identity.email,
      PLAYWRIGHT_ONBOARDING_PASSWORD: identity.password,
      PLAYWRIGHT_ONBOARDING_ORGANIZATION: identity.organizationName,
      PLAYWRIGHT_ONBOARDING_TIMEZONE: identity.timezone,
    });
  });

  it("provisions an Auth-only first-run user with no Atlas authority payload", async () => {
    const identity = createFirstRunIdentity("00000000-0000-4000-8000-000000000001");
    const createUser = vi.fn().mockResolvedValue({
      data: { user: { id: "10000000-0000-4000-8000-000000000001" } },
      error: null,
    });
    const clientFactory = vi.fn(() => ({ auth: { admin: { createUser } } }));

    await expect(provisionFirstRunUser({
      url: "http://127.0.0.1:54321",
      serviceRoleKey: "local-service-role",
    }, identity, clientFactory)).resolves.toBe(identity);
    expect(createUser).toHaveBeenCalledWith({
      email: identity.email,
      password: identity.password,
      email_confirm: true,
      user_metadata: { display_name: "First Run Owner" },
    });
    expect(JSON.stringify(createUser.mock.calls)).not.toContain("organizationId");
    expect(JSON.stringify(createUser.mock.calls)).not.toContain("role");
  });

  it("redacts first-run provisioning failures", async () => {
    const identity = createFirstRunIdentity("00000000-0000-4000-8000-000000000001");
    const clientFactory = vi.fn(() => ({
      auth: { admin: { createUser: vi.fn().mockResolvedValue({
        data: null,
        error: { message: "private provider detail" },
      }) } },
    }));

    await expect(provisionFirstRunUser({
      url: "http://127.0.0.1:54321",
      serviceRoleKey: "local-service-role",
    }, identity, clientFactory)).rejects.toThrow(
      "The first-run acceptance identity could not be prepared.",
    );
  });

  it("redacts unexpected launcher failures", () => {
    expect(safeAcceptanceError(new Error("secret-value"))).toBe(
      "Local browser acceptance failed unexpectedly.",
    );
    expect(safeAcceptanceError(new LocalAcceptanceError("Safe failure.")))
      .toBe("Safe failure.");
  });

  it("cleans only launcher-owned local identities and their Organization-scoped data", async () => {
    const queryDatabase = vi.fn()
      .mockResolvedValueOnce({
        userIds: ["10000000-0000-4000-8000-000000000001"],
      })
      .mockResolvedValueOnce({ remainingUsers: 0, remainingOrganizations: 0 });
    const deleteUser = vi.fn().mockResolvedValue({ error: null });
    const clientFactory = vi.fn(() => ({ auth: { admin: { deleteUser } } }));

    await cleanupLocalAcceptanceFixtures({
      url: "http://127.0.0.1:54321",
      serviceRoleKey: "local-service-role",
    }, queryDatabase, clientFactory);

    expect(queryDatabase).toHaveBeenCalledTimes(2);
    const [sql, message] = queryDatabase.mock.calls[0];
    const [verificationSql, verificationMessage] = queryDatabase.mock.calls[1];
    for (const statement of [sql, verificationSql]) {
      expect(statement).toContain(
        "pg_catalog.lower(email)='atlas-acceptance-owner@atlas-local.test'",
      );
      expect(statement).toContain(
        "^onboarding-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}@atlas-local\\.test$",
      );
      expect(statement).not.toContain("owner@example.com");
    }
    expect(sql).toContain("organization.name='Atlas Acceptance Primary Organization'");
    expect(sql).toContain("organization.name ~ '^First Run Atlas [0-9a-f]{8}$'");
    expect(sql).not.toContain("join atlas_acceptance_users");
    expect(sql).not.toContain("where not exists");
    expect(sql).toContain("object.name like 'organizations/' || organization.id::text || '/%'");
    expect(sql).toContain("delete from public.organization_client_operations_entitlements");
    expect(sql).toContain("delete from public.organization_direct_mail_entitlements");
    expect(sql).toContain("where entitlement.organization_id in");
    expect(sql).toContain("select id from atlas_acceptance_organizations");
    expect(sql).toContain("ATLAS_ACCEPTANCE_ORGANIZATION_RESIDUE");
    expect(sql).toContain("ATLAS_ACCEPTANCE_STORAGE_RESIDUE");
    expect(sql).toContain("ATLAS_ACCEPTANCE_PUBLIC_RESIDUE");
    expect(sql.indexOf("delete from public.organization_client_operations_entitlements"))
      .toBeLessThan(sql.indexOf("delete from public.organizations"));
    expect(sql).not.toContain("truncate");
    expect(message).toBe("Local browser acceptance fixture cleanup failed.");
    expect(verificationSql).toContain("'remainingUsers'");
    expect(verificationSql).toContain("select count(*)");
    expect(verificationSql).toContain("'remainingOrganizations'");
    expect(verificationSql).toContain(
      "organization.name='Atlas Acceptance Primary Organization'",
    );
    expect(verificationSql).toContain(
      "organization.name ~ '^First Run Atlas [0-9a-f]{8}$'",
    );
    expect(verificationMessage)
      .toBe("Local browser acceptance fixture cleanup verification failed.");
    expect(deleteUser).toHaveBeenCalledWith("10000000-0000-4000-8000-000000000001");
  });

  it("rejects independently verified reserved Organization residue", async () => {
    const queryDatabase = vi.fn()
      .mockResolvedValueOnce({ userIds: [] })
      .mockResolvedValueOnce({ remainingUsers: 0, remainingOrganizations: 1 });
    const clientFactory = vi.fn(() => ({
      auth: { admin: { deleteUser: vi.fn() } },
    }));

    await expect(cleanupLocalAcceptanceFixtures({
      url: "http://127.0.0.1:54321",
      serviceRoleKey: "local-service-role",
    }, queryDatabase, clientFactory)).rejects.toThrow(
      "Local browser acceptance fixture cleanup did not complete.",
    );
  });

  it("redacts cleanup provider and database details", async () => {
    const queryDatabase = vi.fn().mockRejectedValue(
      new Error("private local database detail"),
    );

    await expect(cleanupLocalAcceptanceFixtures({
      url: "http://127.0.0.1:54321",
      serviceRoleKey: "local-service-role",
    }, queryDatabase)).rejects.toThrow(
      "Local browser acceptance fixture cleanup did not complete.",
    );
  });

  it("terminates only acceptance children that are still running", () => {
    const running = { exitCode: null, kill: vi.fn() };
    const exited = { exitCode: 0, kill: vi.fn() };

    terminateAcceptanceChildren([running, exited, undefined]);

    expect(running.kill).toHaveBeenCalledWith("SIGTERM");
    expect(exited.kill).not.toHaveBeenCalled();
  });

  it("keeps interruption cleanup active until explicitly unregistered", () => {
    const processTarget = new EventEmitter();
    const running = { exitCode: null, kill: vi.fn() };
    const onInterrupt = vi.fn();
    const unregister = registerAcceptanceInterruption(
      () => [running],
      onInterrupt,
      processTarget,
    );

    processTarget.emit("SIGINT");
    processTarget.emit("SIGTERM");

    expect(onInterrupt).toHaveBeenCalledTimes(2);
    expect(running.kill).toHaveBeenCalledTimes(2);
    unregister();
    processTarget.emit("SIGINT");
    expect(onInterrupt).toHaveBeenCalledTimes(2);
  });
});
