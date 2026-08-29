import { spawnSync } from "node:child_process";
import { cpSync, existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, resolve } from "node:path";
import { pathToFileURL } from "node:url";

export const RELEASE_COMMIT = "9f5d593f6172e13e58b16e1dc7d36494d5beb4de";
export const RELEASE_BRANCH = "release/controlled-pilot-preview-v1";
export const PREVIEW_PROJECT_NAME = "atlas-controlled-pilot-preview";
export const RELEASE_ID = "atlas-controlled-pilot-preview-v1";
export const SCHEMA_VERSION = "202609120001";
export const VERCEL_GIT_METADATA_ARGS = Object.freeze([
  "--meta", "githubDeployment=1",
  "--meta", "githubCommitOrg=304growthsystems",
  "--meta", "githubCommitRepo=atlas-app",
  "--meta", `githubCommitRef=${RELEASE_BRANCH}`,
  "--meta", `githubCommitSha=${RELEASE_COMMIT}`,
  "--meta", "githubCommitAuthorLogin=304growthsystems",
]);
export const VERCEL_PREVIEW_DEPLOY_ARGS = Object.freeze([
  "vercel", "deploy", "--yes", "--prebuilt", "--archive=tgz",
  ...VERCEL_GIT_METADATA_ARGS,
]);
export const VERCEL_PREVIEW_SOURCE_DEPLOY_ARGS = Object.freeze([
  "vercel", "deploy", "--yes", "--target=preview", "--archive=tgz",
  ...VERCEL_GIT_METADATA_ARGS,
]);
export const VERCEL_PREVIEW_PULL_ARGS = Object.freeze([
  "vercel", "pull", "--yes", "--environment=preview",
]);
export const VERCEL_PREVIEW_BUILD_ARGS = Object.freeze(["vercel", "build"]);
export const VERCEL_PREVIEW_INSTALL_ARGS = Object.freeze(["ci"]);
export const VERCEL_RUNTIME_ENV_NAMES = Object.freeze([
  "NEXT_PUBLIC_SUPABASE_URL",
  "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
  "SUPABASE_SERVICE_ROLE_KEY",
  "APP_URL",
  "ATLAS_RELEASE_ENVIRONMENT",
  "ATLAS_AUTH_REDIRECT_URLS",
  "ATLAS_AUTH_REDIRECTS_VERIFIED",
  "ATLAS_TRUSTED_INTAKE_ENABLED",
  "ATLAS_TRUSTED_INTAKE_PUBLIC_URL",
  "ATLAS_NOTIFICATION_DELIVERY_MODE",
  "ATLAS_PRODUCTION_READY_CLAIM",
  "ATLAS_PREVIEW_ACCESS_MODE",
  "ATLAS_PREVIEW_TLS_VERIFIED",
  "ATLAS_PREVIEW_MONITORING_MODE",
  "ATLAS_PREVIEW_RESET_POLICY",
  "ATLAS_PREVIEW_INCIDENT_OWNER",
  "ATLAS_RELEASE_REVISION",
  "ATLAS_PROVIDER_DEPLOYMENT_REVISION",
]);
export const VERCEL_BUILD_ENV_NAMES = Object.freeze([
  "NEXT_PUBLIC_SUPABASE_URL",
  "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY",
]);
export const VERCEL_SENSITIVE_ENV_NAMES = Object.freeze([
  "SUPABASE_SERVICE_ROLE_KEY",
]);
export const VERCEL_SENSITIVE_ENV_REFERENCE_NAMES = Object.freeze({
  SUPABASE_SERVICE_ROLE_KEY: "ATLAS_VERCEL_SERVICE_ROLE_ENV_REFERENCE",
});
export const TEMPORARY_CLEANUP_OPTIONS = Object.freeze({
  recursive: true,
  force: true,
  maxRetries: 10,
  retryDelay: 100,
});

export function includeInDeploymentSource(source) {
  return basename(source) !== ".git";
}

export function parsePulledEnvironment(contents) {
  const environment = {};
  for (const line of contents.split(/\r?\n/gu)) {
    const match = /^([A-Z][A-Z0-9_]*)=(.*)$/u.exec(line);
    if (!match) continue;
    const [, name, rawValue] = match;
    let value = rawValue;
    if (rawValue.startsWith('"') && rawValue.endsWith('"')) {
      try { value = JSON.parse(rawValue); } catch { value = ""; }
    }
    environment[name] = value;
  }
  return environment;
}

/**
 * @param {Record<string, string | undefined>} environment
 * @param {Record<string, string | undefined>} referenceEnvironment
 */
export function deploymentEnvironmentArguments(
  environment,
  referenceEnvironment = process.env,
) {
  for (const name of VERCEL_RUNTIME_ENV_NAMES) {
    if (VERCEL_SENSITIVE_ENV_NAMES.includes(name)) continue;
    if (typeof environment[name] !== "string" || environment[name].trim() === ""
      || environment[name] === "[SENSITIVE]") {
      throw new HostedPreviewOperationError("Hosted Preview environment is incomplete.");
    }
  }
  const sensitiveArguments = VERCEL_SENSITIVE_ENV_NAMES.flatMap((name) => {
    const referenceName = VERCEL_SENSITIVE_ENV_REFERENCE_NAMES[name];
    const reference = referenceEnvironment[referenceName];
    if (typeof reference !== "string" || !/^env_[A-Za-z0-9]+$/u.test(reference)) {
      throw new HostedPreviewOperationError("Hosted Preview environment is incomplete.");
    }
    return ["--env", `${name}=@${reference}`];
  });
  return [
    ...VERCEL_RUNTIME_ENV_NAMES
      .filter((name) => !VERCEL_SENSITIVE_ENV_NAMES.includes(name))
      .flatMap((name) => ["--env", name]),
    ...sensitiveArguments,
    ...VERCEL_BUILD_ENV_NAMES.flatMap((name) => ["--build-env", name]),
  ];
}

const WINDOWS = process.platform === "win32";
const NPM = WINDOWS ? "npm.cmd" : "npm";
const NPX = WINDOWS ? "npx.cmd" : "npx";
const SAFE_COMMIT = /^[0-9a-f]{40}$/u;
const SAFE_PROJECT_REF = /^[a-z0-9]{20}$/u;
const SAFE_PREVIEW_URL = /^https:\/\/[a-z0-9.-]+$/u;

export const ENVIRONMENT_INVENTORY = Object.freeze([
  { name: "NEXT_PUBLIC_SUPABASE_URL", category: "browser-safe public configuration" },
  { name: "NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY", category: "browser-safe public configuration" },
  { name: "SUPABASE_SERVICE_ROLE_KEY", category: "secret" },
  { name: "APP_URL", category: "server-only configuration" },
  { name: "ATLAS_RELEASE_ENVIRONMENT", category: "server-only configuration" },
  { name: "ATLAS_AUTH_REDIRECT_URLS", category: "server-only configuration" },
  { name: "ATLAS_AUTH_REDIRECTS_VERIFIED", category: "human-gated external configuration" },
  { name: "ATLAS_TRUSTED_INTAKE_ENABLED", category: "server-only configuration" },
  { name: "ATLAS_TRUSTED_INTAKE_PUBLIC_URL", category: "server-only configuration" },
  { name: "ATLAS_NOTIFICATION_DELIVERY_MODE", category: "server-only configuration" },
  { name: "ATLAS_PRODUCTION_READY_CLAIM", category: "server-only configuration" },
  { name: "ATLAS_PREVIEW_ACCESS_MODE", category: "human-gated external configuration" },
  { name: "ATLAS_PREVIEW_TLS_VERIFIED", category: "human-gated external configuration" },
  { name: "ATLAS_PREVIEW_MONITORING_MODE", category: "human-gated external configuration" },
  { name: "ATLAS_PREVIEW_RESET_POLICY", category: "human-gated external configuration" },
  { name: "ATLAS_PREVIEW_INCIDENT_OWNER", category: "human-gated external configuration" },
  { name: "ATLAS_RELEASE_REVISION", category: "server-only configuration" },
  { name: "ATLAS_PROVIDER_DEPLOYMENT_REVISION", category: "server-only configuration" },
]);

export const CONCURRENCY_HARNESSES = Object.freeze([
  "scripts/concurrency-harness.mjs",
  "scripts/artwork-workflow-concurrency-harness.mjs",
  "scripts/renewal-opportunity-concurrency-harness.mjs",
  "scripts/membership-boundary-concurrency-harness.mjs",
  "scripts/service-catalog-concurrency-harness.mjs",
  "scripts/managed-service-control-plane-concurrency-harness.mjs",
  "scripts/managed-client-provisioning-concurrency-harness.mjs",
  "scripts/initial-client-access-concurrency-harness.mjs",
  "scripts/trusted-website-source-provisioning-concurrency-harness.mjs",
  "scripts/managed-lead-concurrency-harness.mjs",
  "scripts/managed-lead-conversion-concurrency-harness.mjs",
  "scripts/client-request-concurrency-harness.mjs",
  "scripts/service-delivery-playbook-concurrency-harness.mjs",
  "scripts/general-sales-opportunity-concurrency-harness.mjs",
  "scripts/won-sale-service-handoff-concurrency-harness.mjs",
  "scripts/won-sale-existing-service-link-concurrency-harness.mjs",
  "scripts/client-service-report-concurrency-harness.mjs",
  "scripts/trusted-website-lead-intake-concurrency-harness.mjs",
]);

export class HostedPreviewOperationError extends Error {
  constructor(message) {
    super(message);
    this.name = "HostedPreviewOperationError";
  }
}

export function assertSafeCommand(command, args) {
  const normalized = [command, ...args].map((value) => value.toLowerCase());
  const production = normalized.some((value, index) =>
    /^--prod(?:=|$)/u.test(value)
      || value === "production"
      || value === "--target=production"
      || value === "--environment=production"
      || (["--target", "--environment"].includes(value)
        && normalized[index + 1] === "production"));
  if (production) {
    throw new HostedPreviewOperationError("Production commands are prohibited.");
  }
  const reset = normalized.indexOf("reset");
  if (reset >= 0 && normalized.some((value) => /^--linked(?:=|$)/u.test(value))) {
    throw new HostedPreviewOperationError("Linked database reset is prohibited.");
  }
}

export function redactProviderText(value, secrets = []) {
  let redacted = String(value ?? "");
  for (const secret of secrets.filter(Boolean)) {
    redacted = redacted.replaceAll(secret, "[redacted]");
  }
  redacted = redacted
    .replace(/\b(?:sb_secret|sb_publishable|eyJ)[A-Za-z0-9._-]+\b/gu, "[redacted]")
    .replace(/\b[a-f0-9]{64}\b/gu, "[redacted-hash]")
    .replace(/\b[0-9a-f]{8}-[0-9a-f-]{27,}\b/gu, "[redacted-id]");
  return redacted;
}

export function resolveCommandInvocation(command, args, options = {}) {
  const platform = options.platform ?? process.platform;
  const execPath = options.execPath ?? process.execPath;
  const npmExecPath = options.npmExecPath ?? process.env.npm_execpath;
  const fileExists = options.fileExists ?? existsSync;
  if (platform !== "win32" || !["npm.cmd", "npx.cmd"].includes(command)) {
    return { command, args };
  }
  const npmCli = npmExecPath
    ?? resolve(dirname(execPath), "node_modules", "npm", "bin", "npm-cli.js");
  const cli = command === "npm.cmd" ? npmCli : resolve(dirname(npmCli), "npx-cli.js");
  if (!fileExists(cli)) {
    throw new HostedPreviewOperationError("Provider command launcher is unavailable.");
  }
  return { command: execPath, args: [cli, ...args] };
}

function execute(command, args, options = {}) {
  assertSafeCommand(command, args);
  let invocation;
  try {
    invocation = resolveCommandInvocation(command, args);
  } catch {
    throw new HostedPreviewOperationError(options.failure ?? "Hosted-preview command failed.");
  }
  const result = spawnSync(invocation.command, invocation.args, {
    cwd: options.cwd ?? process.cwd(),
    env: options.env ?? process.env,
    encoding: "utf8",
    stdio: options.inherit ? "inherit" : "pipe",
    windowsHide: true,
  });
  if (result.error || result.status !== 0) {
    throw new HostedPreviewOperationError(options.failure ?? "Hosted-preview command failed.");
  }
  if (options.inherit) return "";
  return options.stdoutOnly
    ? `${result.stdout ?? ""}`
    : `${result.stdout ?? ""}${result.stderr ?? ""}`;
}

function git(args, options = {}) {
  return execute("git", args, { ...options, failure: "Repository verification failed." }).trim();
}

export function validateRepositorySnapshot(snapshot, requireClean = true) {
  if (basename(snapshot.root).toLowerCase() !== "atlas-controlled-pilot-preview"
    || snapshot.branch !== RELEASE_BRANCH
    || snapshot.origin !== "https://github.com/304growthsystems/atlas-app.git"
    || snapshot.releaseCommit !== RELEASE_COMMIT
    || snapshot.releaseIsAncestor !== true
    || (requireClean && snapshot.status !== "")) {
    throw new HostedPreviewOperationError("Release repository verification failed.");
  }
  return Object.freeze({
    branch: snapshot.branch,
    operatorHead: snapshot.head,
    releaseCommit: snapshot.releaseCommit,
    clean: snapshot.status === "",
  });
}

export function repositorySnapshot(cwd = process.cwd(), requireClean = true) {
  const root = git(["rev-parse", "--show-toplevel"], { cwd });
  const head = git(["rev-parse", "HEAD"], { cwd });
  const branch = git(["branch", "--show-current"], { cwd });
  const origin = git(["remote", "get-url", "origin"], { cwd });
  const releaseCommit = git(["rev-parse", RELEASE_COMMIT], { cwd });
  let releaseIsAncestor = true;
  try {
    git(["merge-base", "--is-ancestor", RELEASE_COMMIT, head], { cwd });
  } catch {
    releaseIsAncestor = false;
  }
  const status = git(["status", "--short"], { cwd });
  return validateRepositorySnapshot({
    root,
    head,
    branch,
    origin,
    releaseCommit,
    releaseIsAncestor,
    status,
  }, requireClean);
}

function requireNonproductionConfirmation(environment = process.env) {
  if (environment.ATLAS_HOSTED_PREVIEW_CONFIRMATION !== PREVIEW_PROJECT_NAME) {
    throw new HostedPreviewOperationError(
      `Set ATLAS_HOSTED_PREVIEW_CONFIRMATION=${PREVIEW_PROJECT_NAME} for this disposable target.`,
    );
  }
}

function parseFlags(values) {
  const flags = {};
  for (let index = 0; index < values.length; index += 2) {
    const key = values[index];
    const value = values[index + 1];
    if (!key?.startsWith("--") || !value || value.startsWith("--")) {
      throw new HostedPreviewOperationError("Hosted-preview arguments are invalid.");
    }
    flags[key.slice(2)] = value;
  }
  return flags;
}

export function validateSupabaseProject(projects, projectRef) {
  if (!SAFE_PROJECT_REF.test(projectRef) || !Array.isArray(projects)) {
    throw new HostedPreviewOperationError("Supabase preview project verification failed.");
  }
  const match = projects.find((project) => project && typeof project === "object"
    && (project.id === projectRef || project.ref === projectRef));
  if (!match || match.name !== PREVIEW_PROJECT_NAME) {
    throw new HostedPreviewOperationError("Supabase preview project verification failed.");
  }
}

export function parseSupabaseProjectInventory(output) {
  let projects;
  try {
    projects = JSON.parse(output.trim());
  } catch {
    throw new HostedPreviewOperationError("Supabase project inventory was not safely readable.");
  }
  if (!Array.isArray(projects)) {
    throw new HostedPreviewOperationError("Supabase project inventory was not safely readable.");
  }
  return projects;
}

function inspectSupabaseProject(projectRef) {
  const output = execute(NPX, ["supabase", "projects", "list", "--output", "json"], {
    failure: "Supabase authentication or project discovery is unavailable.",
    stdoutOnly: true,
  });
  const projects = parseSupabaseProjectInventory(output);
  validateSupabaseProject(projects, projectRef);
}

function supabaseMigrationOperation(projectRef, apply) {
  requireNonproductionConfirmation();
  repositorySnapshot();
  inspectSupabaseProject(projectRef);
  execute(NPX, ["supabase", "link", "--project-ref", projectRef], {
    failure: "Supabase preview project linking failed.",
  });
  execute(NPX, ["supabase", "migration", "list", "--linked"], {
    failure: "Supabase migration history verification failed.",
  });
  const args = ["supabase", "db", "push", "--linked"];
  if (!apply) args.push("--dry-run");
  execute(NPX, args, {
    failure: apply ? "Supabase preview migration application failed."
      : "Supabase preview migration dry-run failed.",
  });
  return { target: PREVIEW_PROJECT_NAME, schemaVersion: SCHEMA_VERSION, applied: apply };
}

function verifyVercelLink(cwd = process.cwd()) {
  const linkPath = resolve(cwd, ".vercel", "project.json");
  if (!existsSync(linkPath)) {
    throw new HostedPreviewOperationError("Vercel preview project is not linked.");
  }
  let link;
  try {
    link = JSON.parse(readFileSync(linkPath, "utf8"));
  } catch {
    throw new HostedPreviewOperationError("Vercel preview project link is invalid.");
  }
  if (link.projectName !== PREVIEW_PROJECT_NAME
    || typeof link.projectId !== "string" || typeof link.orgId !== "string") {
    throw new HostedPreviewOperationError("Vercel preview project identity is invalid.");
  }
  return linkPath;
}

function linkVercelProject() {
  requireNonproductionConfirmation();
  repositorySnapshot();
  execute(NPX, ["vercel", "link", "--yes", "--project", PREVIEW_PROJECT_NAME], {
    failure: "Vercel preview project linking failed.",
  });
  verifyVercelLink();
  return { target: PREVIEW_PROJECT_NAME, environment: "preview" };
}

function deployCommitAsPreview(commit) {
  requireNonproductionConfirmation();
  repositorySnapshot();
  if (!SAFE_COMMIT.test(commit)) {
    throw new HostedPreviewOperationError("Preview deployment commit is invalid.");
  }
  git(["cat-file", "-e", `${commit}^{commit}`]);
  const linkPath = verifyVercelLink();
  const temporaryParent = mkdtempSync(resolve(tmpdir(), "atlas-preview-release-"));
  const worktree = resolve(temporaryParent, "release");
  const deploymentSource = resolve(temporaryParent, "source");
  const environmentFile = resolve(temporaryParent, "preview.env");
  let added = false;
  try {
    git(["worktree", "add", "--detach", worktree, commit]);
    added = true;
    cpSync(resolve(linkPath, ".."), resolve(worktree, ".vercel"), { recursive: true });
    execute(NPX, [
      "vercel", "env", "pull", environmentFile,
      "--environment=preview", "--git-branch", RELEASE_BRANCH, "--yes",
    ], {
      cwd: worktree,
      failure: "Vercel Preview environment pull failed.",
    });
    const deploymentEnvironment = parsePulledEnvironment(readFileSync(environmentFile, "utf8"));
    rmSync(environmentFile, { force: true });
    const environmentArgs = deploymentEnvironmentArguments(deploymentEnvironment);
    for (const name of VERCEL_SENSITIVE_ENV_NAMES) delete deploymentEnvironment[name];
    if (WINDOWS) {
      cpSync(worktree, deploymentSource, {
        recursive: true,
        filter: includeInDeploymentSource,
      });
    } else {
      execute(NPM, VERCEL_PREVIEW_INSTALL_ARGS, {
        cwd: worktree,
        failure: "Vercel Preview dependency installation failed.",
      });
      execute(NPX, VERCEL_PREVIEW_PULL_ARGS, {
        cwd: worktree,
        failure: "Vercel Preview configuration pull failed.",
      });
      execute(NPX, VERCEL_PREVIEW_BUILD_ARGS, {
        cwd: worktree,
        failure: "Vercel Preview local build failed.",
      });
    }
    const deployArgs = WINDOWS
      ? VERCEL_PREVIEW_SOURCE_DEPLOY_ARGS : VERCEL_PREVIEW_DEPLOY_ARGS;
    const output = execute(NPX, [...deployArgs, ...environmentArgs], {
      cwd: WINDOWS ? deploymentSource : worktree,
      env: { ...process.env, ...deploymentEnvironment },
      failure: "Vercel Preview deployment failed.",
    });
    const urls = output.match(/https:\/\/[a-z0-9.-]+/gu) ?? [];
    const url = urls.at(-1);
    if (!url || !SAFE_PREVIEW_URL.test(url)) {
      throw new HostedPreviewOperationError("Vercel Preview URL was not safely established.");
    }
    return { commit, environment: "preview", url };
  } finally {
    if (added) {
      try { git(["worktree", "remove", "--force", worktree]); } catch { /* bounded temp cleanup */ }
    }
    try { rmSync(temporaryParent, TEMPORARY_CLEANUP_OPTIONS); } catch { /* bounded temp cleanup */ }
  }
}

export function validateHealthResult(status, body) {
  const keys = body && typeof body === "object" && !Array.isArray(body)
    ? Object.keys(body).sort() : [];
  const expectedKeys = [
    "environment",
    "notificationDelivery",
    "productionReady",
    "release",
    "status",
  ];
  if (status !== 200 || JSON.stringify(keys) !== JSON.stringify(expectedKeys)
    || body.status !== "ready" || body.release !== RELEASE_ID
    || body.environment !== "hosted_preview"
    || body.notificationDelivery !== "in_app_only" || body.productionReady !== false) {
    throw new HostedPreviewOperationError("Hosted Preview health verification failed.");
  }
  return body;
}

async function verifyHealth(origin, environment = process.env) {
  if (!SAFE_PREVIEW_URL.test(origin)) {
    throw new HostedPreviewOperationError("Hosted Preview URL must be a canonical HTTPS origin.");
  }
  const headers = {};
  if (environment.ATLAS_PREVIEW_BYPASS_SECRET) {
    headers["x-vercel-protection-bypass"] = environment.ATLAS_PREVIEW_BYPASS_SECRET;
  }
  let response;
  let body;
  try {
    response = await fetch(`${origin}/api/health/preview`, {
      headers,
      redirect: "error",
      signal: AbortSignal.timeout(20_000),
    });
    body = await response.json();
  } catch {
    throw new HostedPreviewOperationError("Hosted Preview health verification failed.");
  }
  return validateHealthResult(response.status, body);
}

function runPreflight() {
  repositorySnapshot();
  const commands = [
    [NPM, ["ci"]],
    [NPM, ["run", "lint"]],
    [NPX, ["tsc", "--noEmit", "--incremental", "false"]],
    [NPM, ["test"]],
    [NPM, ["run", "build"]],
    [NPM, ["audit", "--audit-level=high"]],
    [NPX, ["supabase", "db", "reset"]],
    [NPX, ["supabase", "test", "db"]],
    ...CONCURRENCY_HARNESSES.map((harness) => [process.execPath, [harness]]),
    [NPM, ["run", "test:acceptance"]],
    ["git", ["diff", "--check"]],
  ];
  for (const [command, args] of commands) {
    execute(command, args, { inherit: true, failure: "Hosted-preview preflight failed." });
  }
  repositorySnapshot();
  return { releaseCommit: RELEASE_COMMIT, status: "passed" };
}

function providerStatus() {
  repositorySnapshot();
  execute(NPX, ["supabase", "projects", "list", "--output", "json"], {
    failure: "Supabase authentication is unavailable.",
  });
  execute(NPX, ["vercel", "whoami"], { failure: "Vercel authentication is unavailable." });
  return { supabaseAuthenticated: true, vercelAuthenticated: true };
}

export async function runHostedPreviewOperation(argv = process.argv.slice(2)) {
  const [action, ...rest] = argv;
  const flags = parseFlags(rest);
  switch (action) {
    case "inventory":
      return { environment: "preview", variables: ENVIRONMENT_INVENTORY };
    case "preflight":
      return runPreflight();
    case "provider-status":
      return providerStatus();
    case "supabase-dry-run":
      return supabaseMigrationOperation(flags["project-ref"], false);
    case "supabase-apply":
      return supabaseMigrationOperation(flags["project-ref"], true);
    case "vercel-link":
      return linkVercelProject();
    case "vercel-deploy": {
      if (flags.commit && flags.commit !== RELEASE_COMMIT) {
        throw new HostedPreviewOperationError("Preview deployment must use the fixed release commit.");
      }
      return deployCommitAsPreview(RELEASE_COMMIT);
    }
    case "health":
      return verifyHealth(flags.url);
    case "rollback-verify": {
      const commit = flags.commit;
      if (!SAFE_COMMIT.test(commit ?? "")) {
        throw new HostedPreviewOperationError("Rollback rehearsal requires an exact prior commit.");
      }
      git(["merge-base", "--is-ancestor", commit, RELEASE_COMMIT]);
      const deployment = deployCommitAsPreview(commit);
      await verifyHealth(deployment.url);
      return { ...deployment, rollbackVerified: true };
    }
    case "evidence":
      return {
        startingCommit: RELEASE_COMMIT,
        releaseBranch: RELEASE_BRANCH,
        releaseId: RELEASE_ID,
        schemaVersion: SCHEMA_VERSION,
        environment: "preview",
        variableNamesAndCategories: ENVIRONMENT_INVENTORY,
        productionUsed: false,
        realClientDataUsed: false,
      };
    default:
      throw new HostedPreviewOperationError("Choose a documented hosted-preview operation.");
  }
}

async function main() {
  try {
    const result = await runHostedPreviewOperation();
    console.log(JSON.stringify(result, null, 2));
  } catch (error) {
    const message = error instanceof HostedPreviewOperationError
      ? error.message : "Hosted-preview operation failed unexpectedly.";
    console.error(message);
    process.exitCode = 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  await main();
}
