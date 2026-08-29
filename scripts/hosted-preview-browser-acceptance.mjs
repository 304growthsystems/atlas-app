import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";

const PREVIEW_PROJECT_NAME = "atlas-controlled-pilot-preview";
const HOSTED_PREVIEW_ORIGIN = "https://atlas-controlled-pilot-preview-pilot.vercel.app";
const HOSTED_DATABASE_TARGET = "linked-preview";
const SAFE_PROJECT_REF = /^[a-z0-9]{20}$/u;
const SAFE_BYPASS_SECRET = /^[A-Za-z0-9_-]{16,256}$/u;

export class HostedPreviewAcceptanceError extends Error {
  constructor(message) {
    super(message);
    this.name = "HostedPreviewAcceptanceError";
  }
}

export function resolvePreviewAutomationHeaders(rawSecret) {
  if (rawSecret === undefined) return undefined;
  if (typeof rawSecret !== "string" || rawSecret !== rawSecret.trim()
    || !SAFE_BYPASS_SECRET.test(rawSecret)) {
    throw new HostedPreviewAcceptanceError(
      "Hosted Preview automation access is invalid.",
    );
  }
  return { "x-vercel-protection-bypass": rawSecret };
}

export function validateHostedAcceptanceEnvironment(environment = process.env) {
  const projectRef = environment.ATLAS_HOSTED_PREVIEW_PROJECT_REF;
  if (environment.ATLAS_HOSTED_PREVIEW_CONFIRMATION !== PREVIEW_PROJECT_NAME
    || environment.ATLAS_ACCEPTANCE_DATABASE_TARGET !== HOSTED_DATABASE_TARGET
    || environment.PLAYWRIGHT_BASE_URL !== HOSTED_PREVIEW_ORIGIN
    || typeof projectRef !== "string" || !SAFE_PROJECT_REF.test(projectRef)) {
    throw new HostedPreviewAcceptanceError(
      "Hosted Preview acceptance target verification failed.",
    );
  }
  resolvePreviewAutomationHeaders(environment.VERCEL_AUTOMATION_BYPASS_SECRET);
  return Object.freeze({ projectRef });
}

function formatPsqlValue(value) {
  if (value === null) return "";
  if (typeof value === "object") return JSON.stringify(value);
  return String(value);
}

export function parseLinkedQueryOutput(output) {
  let body;
  try {
    body = JSON.parse(output);
  } catch {
    throw new HostedPreviewAcceptanceError(
      "Hosted Preview fixture query returned an invalid result.",
    );
  }
  if (!body || typeof body !== "object" || !Array.isArray(body.rows)
    || body.rows.some((row) => !row || typeof row !== "object" || Array.isArray(row))) {
    throw new HostedPreviewAcceptanceError(
      "Hosted Preview fixture query returned an invalid result.",
    );
  }
  return body.rows.map((row) => Object.values(row).map(formatPsqlValue).join("|"))
    .join("\n");
}

function runNpx(args, options = {}, spawn = spawnSync) {
  let invocation = { command: "npx", args };
  if (process.platform === "win32") {
    const npmCli = process.env.npm_execpath
      ?? resolve(dirname(process.execPath), "node_modules", "npm", "bin", "npm-cli.js");
    const npxCli = resolve(dirname(npmCli), "npx-cli.js");
    if (!existsSync(npxCli)) {
      throw new HostedPreviewAcceptanceError(
        "Hosted Preview command launcher is unavailable.",
      );
    }
    invocation = { command: process.execPath, args: [npxCli, ...args] };
  }
  return spawn(invocation.command, invocation.args, {
    cwd: options.cwd ?? process.cwd(),
    env: options.environment ?? process.env,
    input: options.input,
    encoding: "utf8",
    windowsHide: true,
    timeout: options.timeout ?? 120_000,
    maxBuffer: 20 * 1024 * 1024,
  });
}

export function runHostedPreviewSql(
  sql,
  { environment = process.env, spawn = spawnSync } = {},
) {
  const { projectRef } = validateHostedAcceptanceEnvironment(environment);
  if (typeof sql !== "string" || sql.trim() === "" || sql.length > 1_000_000) {
    throw new HostedPreviewAcceptanceError(
      "Hosted Preview fixture query is invalid.",
    );
  }
  const result = runNpx(
    ["supabase", "db", "query", "--linked", "--project-ref", projectRef],
    { environment, input: sql },
    spawn,
  );
  if (result.error || result.status !== 0) {
    throw new HostedPreviewAcceptanceError(
      "Hosted Preview fixture query failed.",
    );
  }
  return parseLinkedQueryOutput(result.stdout ?? "");
}

function verifyHostedPreviewProject(environment) {
  const { projectRef } = validateHostedAcceptanceEnvironment(environment);
  const linkedRef = readFileSync(
    resolve(process.cwd(), "supabase", ".temp", "project-ref"),
    "utf8",
  ).trim();
  if (linkedRef !== projectRef) {
    throw new HostedPreviewAcceptanceError(
      "Hosted Preview acceptance target verification failed.",
    );
  }
  const result = runNpx(
    ["supabase", "projects", "list", "--output", "json"],
    { environment },
  );
  if (result.error || result.status !== 0) {
    throw new HostedPreviewAcceptanceError(
      "Hosted Preview acceptance target verification failed.",
    );
  }
  let projects;
  try {
    projects = JSON.parse((result.stdout ?? "").trim());
  } catch {
    throw new HostedPreviewAcceptanceError(
      "Hosted Preview acceptance target verification failed.",
    );
  }
  const project = Array.isArray(projects)
    ? projects.find((item) => item && typeof item === "object"
      && (item.id === projectRef || item.ref === projectRef))
    : undefined;
  if (!project || project.name !== PREVIEW_PROJECT_NAME) {
    throw new HostedPreviewAcceptanceError(
      "Hosted Preview acceptance target verification failed.",
    );
  }
}

function runHostedAcceptance() {
  try {
    verifyHostedPreviewProject(process.env);
    const result = spawnSync(process.execPath, [
      "node_modules/@playwright/test/cli.js",
      "test",
      "--project=chromium",
      "e2e/managed-service-control-plane-journey.spec.ts",
    ], {
      cwd: process.cwd(),
      env: process.env,
      encoding: "utf8",
      stdio: "inherit",
      windowsHide: true,
    });
    if (result.error || result.status !== 0) {
      throw new HostedPreviewAcceptanceError(
        "Hosted Preview browser acceptance failed.",
      );
    }
  } catch (error) {
    console.error(error instanceof HostedPreviewAcceptanceError
      ? error.message : "Hosted Preview browser acceptance failed unexpectedly.");
    process.exitCode = 1;
  }
}

const isMain = process.argv[1]
  && resolve(process.argv[1]) === resolve(
    process.cwd(),
    "scripts",
    "hosted-preview-browser-acceptance.mjs",
  );
if (isMain) runHostedAcceptance();
