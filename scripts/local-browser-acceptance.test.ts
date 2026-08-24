import { describe, expect, it, vi } from "vitest";
import { EventEmitter } from "node:events";

import {
  LocalAcceptanceError,
  createAcceptanceEnvironment,
  createFirstRunIdentity,
  createPlaywrightEnvironment,
  cleanupLocalAcceptanceFixtures,
  playwrightArguments,
  registerAcceptanceInterruption,
  provisionFirstRunUser,
  safeAcceptanceError,
  terminateAcceptanceChildren,
} from "./local-browser-acceptance.mjs";

describe("local browser acceptance runner", () => {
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
      PLAYWRIGHT_BASE_URL: "http://127.0.0.1:3001",
      SUPABASE_SERVICE_ROLE_KEY: "service-role-local",
    });
    expect(child).not.toHaveProperty("supabase_service_role_key");
    expect(parent.supabase_service_role_key).toBe("stale-value");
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
      .mockResolvedValueOnce({ remainingUsers: 0 });
    const deleteUser = vi.fn().mockResolvedValue({ error: null });
    const clientFactory = vi.fn(() => ({ auth: { admin: { deleteUser } } }));

    await cleanupLocalAcceptanceFixtures({
      url: "http://127.0.0.1:54321",
      serviceRoleKey: "local-service-role",
    }, queryDatabase, clientFactory);

    expect(queryDatabase).toHaveBeenCalledTimes(2);
    const [sql, message] = queryDatabase.mock.calls[0];
    expect(sql).toContain("pg_catalog.lower(email)='owner@example.com'");
    expect(sql).toContain("pg_catalog.lower(email) like 'onboarding-%@atlas-local.test'");
    expect(sql).toContain("object.name like 'organizations/' || organization.id::text || '/%'");
    expect(sql).toContain("delete from public.organization_client_operations_entitlements");
    expect(sql).toContain("delete from public.organization_direct_mail_entitlements");
    expect(sql.indexOf("delete from public.organization_client_operations_entitlements"))
      .toBeLessThan(sql.indexOf("delete from public.organizations"));
    expect(sql).not.toContain("truncate");
    expect(message).toBe("Local browser acceptance fixture cleanup failed.");
    expect(deleteUser).toHaveBeenCalledWith("10000000-0000-4000-8000-000000000001");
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
