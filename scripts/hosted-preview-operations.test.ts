import { describe, expect, it } from "vitest";

import {
  ENVIRONMENT_INVENTORY,
  HostedPreviewOperationError,
  PREVIEW_PROJECT_NAME,
  RELEASE_BRANCH,
  RELEASE_COMMIT,
  TEMPORARY_CLEANUP_OPTIONS,
  VERCEL_BUILD_ENV_NAMES,
  VERCEL_GIT_METADATA_ARGS,
  VERCEL_PREVIEW_BUILD_ARGS,
  VERCEL_PREVIEW_DEPLOY_ARGS,
  VERCEL_PREVIEW_INSTALL_ARGS,
  VERCEL_PREVIEW_PULL_ARGS,
  VERCEL_PREVIEW_SOURCE_DEPLOY_ARGS,
  VERCEL_RUNTIME_ENV_NAMES,
  VERCEL_SENSITIVE_ENV_NAMES,
  VERCEL_SENSITIVE_ENV_REFERENCE_NAMES,
  assertSafeCommand,
  deploymentEnvironmentArguments,
  includeInDeploymentSource,
  parsePulledEnvironment,
  parseSupabaseProjectInventory,
  redactProviderText,
  resolveCommandInvocation,
  validateHealthResult,
  validateRepositorySnapshot,
  validateSupabaseProject,
} from "./hosted-preview-operations.mjs";

describe("hosted preview operations", () => {
  it("inventories every configured name without values", () => {
    expect(ENVIRONMENT_INVENTORY).toHaveLength(18);
    expect(ENVIRONMENT_INVENTORY).toContainEqual({
      name: "SUPABASE_SERVICE_ROLE_KEY",
      category: "secret",
    });
    expect(ENVIRONMENT_INVENTORY).toContainEqual({
      name: "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
      category: "browser-safe public configuration",
    });
    expect(JSON.stringify(ENVIRONMENT_INVENTORY)).not.toContain("your-local");
  });

  it("prohibits production and linked reset commands", () => {
    expect(() => assertSafeCommand("vercel", ["deploy", "--prod"]))
      .toThrow("Production commands are prohibited.");
    expect(() => assertSafeCommand("vercel", ["deploy", "--target=production"]))
      .toThrow("Production commands are prohibited.");
    expect(() => assertSafeCommand("vercel", ["deploy", "--environment", "production"]))
      .toThrow("Production commands are prohibited.");
    expect(() => assertSafeCommand("supabase", ["db", "reset", "--linked"]))
      .toThrow("Linked database reset is prohibited.");
    expect(() => assertSafeCommand("supabase", ["db", "reset", "--linked=true"]))
      .toThrow("Linked database reset is prohibited.");
    expect(() => assertSafeCommand("supabase", ["db", "reset"])).not.toThrow();
    expect(() => assertSafeCommand("vercel", ["deploy", "--yes"])).not.toThrow();
  });

  it("builds and archives Preview output without changing the deployment target", () => {
    expect(VERCEL_GIT_METADATA_ARGS).toEqual([
      "--meta", "githubDeployment=1",
      "--meta", "githubCommitOrg=304growthsystems",
      "--meta", "githubCommitRepo=atlas-app",
      "--meta", `githubCommitRef=${RELEASE_BRANCH}`,
      "--meta", `githubCommitSha=${RELEASE_COMMIT}`,
      "--meta", "githubCommitAuthorLogin=304growthsystems",
    ]);
    expect(VERCEL_PREVIEW_PULL_ARGS).toEqual([
      "vercel", "pull", "--yes", "--environment=preview",
    ]);
    expect(VERCEL_PREVIEW_BUILD_ARGS).toEqual(["vercel", "build"]);
    expect(VERCEL_PREVIEW_INSTALL_ARGS).toEqual(["ci"]);
    expect(VERCEL_PREVIEW_DEPLOY_ARGS).toEqual([
      "vercel", "deploy", "--yes", "--prebuilt", "--archive=tgz",
      ...VERCEL_GIT_METADATA_ARGS,
    ]);
    expect(VERCEL_PREVIEW_SOURCE_DEPLOY_ARGS).toEqual([
      "vercel", "deploy", "--yes", "--target=preview", "--archive=tgz",
      ...VERCEL_GIT_METADATA_ARGS,
    ]);
    expect(() => assertSafeCommand("npx", VERCEL_PREVIEW_PULL_ARGS)).not.toThrow();
    expect(() => assertSafeCommand("npx", VERCEL_PREVIEW_BUILD_ARGS)).not.toThrow();
    expect(() => assertSafeCommand("npm", VERCEL_PREVIEW_INSTALL_ARGS)).not.toThrow();
    expect(() => assertSafeCommand("npx", VERCEL_PREVIEW_DEPLOY_ARGS)).not.toThrow();
    expect(() => assertSafeCommand("npx", VERCEL_PREVIEW_SOURCE_DEPLOY_ARGS)).not.toThrow();
  });

  it("excludes local Git identity while retaining ordinary source files", () => {
    expect(includeInDeploymentSource("C:/release/.git")).toBe(false);
    expect(includeInDeploymentSource("C:/release/app/.git")).toBe(false);
    expect(includeInDeploymentSource("C:/release/.gitignore")).toBe(true);
    expect(includeInDeploymentSource("C:/release/app/page.tsx")).toBe(true);
    expect(TEMPORARY_CLEANUP_OPTIONS).toEqual({
      recursive: true,
      force: true,
      maxRetries: 10,
      retryDelay: 100,
    });
  });

  it("injects the narrow release environment by name without putting values in arguments", () => {
    const environment = Object.fromEntries(
      VERCEL_RUNTIME_ENV_NAMES.map((name) => [name, `${name}-value`]),
    );
    const args = deploymentEnvironmentArguments(environment, {
      ATLAS_VERCEL_SERVICE_ROLE_ENV_REFERENCE: "env_reference123",
    });

    expect(args.filter((arg) => arg === "--env")).toHaveLength(VERCEL_RUNTIME_ENV_NAMES.length);
    expect(args.filter((arg) => arg === "--build-env")).toHaveLength(VERCEL_BUILD_ENV_NAMES.length);
    expect(args.some((arg) => arg.endsWith("-value"))).toBe(false);
    expect(args).toContain("SUPABASE_SERVICE_ROLE_KEY=@env_reference123");
    expect(() => deploymentEnvironmentArguments({})).toThrow(
      "Hosted Preview environment is incomplete.",
    );
  });

  it("parses quoted provider values and fails closed on malformed quotes", () => {
    expect(parsePulledEnvironment('APP_URL="https://pilot.example"\nFLAG=true\n')).toEqual({
      APP_URL: "https://pilot.example",
      FLAG: "true",
    });
    expect(parsePulledEnvironment('APP_URL="unterminated"extra\n')).toEqual({
      APP_URL: '"unterminated"extra',
    });
  });

  it("uses only the approved provider reference for the Sensitive variable", () => {
    expect(VERCEL_SENSITIVE_ENV_NAMES).toEqual(["SUPABASE_SERVICE_ROLE_KEY"]);
    expect(VERCEL_SENSITIVE_ENV_REFERENCE_NAMES).toEqual({
      SUPABASE_SERVICE_ROLE_KEY: "ATLAS_VERCEL_SERVICE_ROLE_ENV_REFERENCE",
    });
  });

  it("fails closed for an absent, malformed, or plaintext Sensitive reference", () => {
    const environment = Object.fromEntries(
      VERCEL_RUNTIME_ENV_NAMES.map((name) => [name, `${name}-value`]),
    );
    expect(() => deploymentEnvironmentArguments(environment, {}))
      .toThrow("Hosted Preview environment is incomplete.");
    expect(() => deploymentEnvironmentArguments(environment, {
      ATLAS_VERCEL_SERVICE_ROLE_ENV_REFERENCE: "sb_secret_plaintext",
    })).toThrow("Hosted Preview environment is incomplete.");
    expect(() => deploymentEnvironmentArguments(environment, {
      ATLAS_VERCEL_SERVICE_ROLE_ENV_REFERENCE: "env_reference-unsafe",
    })).toThrow("Hosted Preview environment is incomplete.");
  });

  it("requires the release worktree, branch, origin, ancestor, and clean state", () => {
    expect(validateRepositorySnapshot({
      root: "C:/workspace/atlas-controlled-pilot-preview",
      head: RELEASE_COMMIT,
      branch: RELEASE_BRANCH,
      origin: "https://github.com/304growthsystems/atlas-app.git",
      releaseCommit: RELEASE_COMMIT,
      releaseIsAncestor: true,
      status: "",
    })).toEqual({
      branch: RELEASE_BRANCH,
      operatorHead: RELEASE_COMMIT,
      releaseCommit: RELEASE_COMMIT,
      clean: true,
    });
    expect(() => validateRepositorySnapshot({
      root: "C:/workspace/atlas-sites-studio",
      head: RELEASE_COMMIT,
      branch: RELEASE_BRANCH,
      origin: "https://github.com/304growthsystems/atlas-app.git",
      releaseCommit: RELEASE_COMMIT,
      releaseIsAncestor: true,
      status: "",
    })).toThrow("Release repository verification failed.");
  });

  it("matches only the exact named Supabase preview project", () => {
    const ref = "abcdefghijklmnopqrst";
    expect(() => validateSupabaseProject([
      { id: ref, name: PREVIEW_PROJECT_NAME },
    ], ref)).not.toThrow();
    expect(() => validateSupabaseProject([
      { id: ref, name: "atlas-production" },
    ], ref)).toThrow("Supabase preview project verification failed.");
  });

  it("parses Supabase project JSON independently of provider diagnostics", () => {
    const inventory = JSON.stringify([{ id: "abcdefghijklmnopqrst", name: PREVIEW_PROJECT_NAME }]);
    expect(parseSupabaseProjectInventory(`\n${inventory}\n`)).toHaveLength(1);
    expect(() => parseSupabaseProjectInventory(`${inventory}\nprovider warning`))
      .toThrow("Supabase project inventory was not safely readable.");
    expect(() => parseSupabaseProjectInventory("{}"))
      .toThrow("Supabase project inventory was not safely readable.");
  });

  it("accepts only the exact coarse hosted health contract", () => {
    const body = {
      status: "ready",
      release: "atlas-controlled-pilot-preview-v1",
      environment: "hosted_preview",
      notificationDelivery: "in_app_only",
      productionReady: false,
    };
    expect(validateHealthResult(200, body)).toBe(body);
    expect(() => validateHealthResult(503, body)).toThrow(
      "Hosted Preview health verification failed.",
    );
    expect(() => validateHealthResult(200, { ...body, detail: "private" })).toThrow(
      "Hosted Preview health verification failed.",
    );
  });

  it("redacts secrets, hashes, and identifiers from provider text", () => {
    const secret = "super-private-value";
    const output = redactProviderText(
      `${secret} eyJabcdef 01234567-89ab-cdef-0123-456789abcdef ${"a".repeat(64)}`,
      [secret],
    );
    expect(output).not.toContain(secret);
    expect(output).not.toContain("eyJabcdef");
    expect(output).not.toContain("01234567-89ab-cdef-0123-456789abcdef");
    expect(output).not.toContain("a".repeat(64));
  });

  it("uses one safe public error type", () => {
    expect(new HostedPreviewOperationError("safe").message).toBe("safe");
  });

  it("invokes npm entrypoints directly on Windows without a command shell", () => {
    expect(resolveCommandInvocation("npx.cmd", ["vercel", "whoami"], {
      platform: "win32",
      execPath: "C:/Program Files/nodejs/node.exe",
      npmExecPath: "C:/Program Files/nodejs/node_modules/npm/bin/npm-cli.js",
      fileExists: () => true,
    })).toEqual({
      command: "C:/Program Files/nodejs/node.exe",
      args: [
        "C:\\Program Files\\nodejs\\node_modules\\npm\\bin\\npx-cli.js",
        "vercel",
        "whoami",
      ],
    });
  });
});
