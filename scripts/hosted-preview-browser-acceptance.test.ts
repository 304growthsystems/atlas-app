import { spawnSync } from "node:child_process";
import { describe, expect, it, vi } from "vitest";

import {
  HostedPreviewAcceptanceError,
  parseLinkedQueryOutput,
  resolvePreviewAutomationHeaders,
  runHostedPreviewSql,
  validateHostedAcceptanceEnvironment,
} from "./hosted-preview-browser-acceptance.mjs";

const environment = {
  NODE_ENV: "test",
  ATLAS_HOSTED_PREVIEW_CONFIRMATION: "atlas-controlled-pilot-preview",
  ATLAS_ACCEPTANCE_DATABASE_TARGET: "linked-preview",
  ATLAS_HOSTED_PREVIEW_PROJECT_REF: "abcdefghijklmnopqrst",
  PLAYWRIGHT_BASE_URL: "https://atlas-controlled-pilot-preview-pilot.vercel.app",
  VERCEL_AUTOMATION_BYPASS_SECRET: "safe_preview_bypass_1234567890",
} as const satisfies NodeJS.ProcessEnv;

describe("hosted preview browser acceptance", () => {
  it("requires the exact disposable project and private Preview target", () => {
    expect(validateHostedAcceptanceEnvironment(environment)).toEqual({
      projectRef: "abcdefghijklmnopqrst",
    });
    expect(() => validateHostedAcceptanceEnvironment({
      ...environment,
      PLAYWRIGHT_BASE_URL: "https://example.com",
    })).toThrow("Hosted Preview acceptance target verification failed.");
    expect(() => validateHostedAcceptanceEnvironment({
      ...environment,
      ATLAS_HOSTED_PREVIEW_CONFIRMATION: "production",
    })).toThrow("Hosted Preview acceptance target verification failed.");
  });

  it("adds the protection bypass only when a valid transient secret is present", () => {
    expect(resolvePreviewAutomationHeaders(undefined)).toBeUndefined();
    expect(resolvePreviewAutomationHeaders("safe_preview_bypass_1234567890"))
      .toEqual({
        "x-vercel-protection-bypass": "safe_preview_bypass_1234567890",
      });
    expect(() => resolvePreviewAutomationHeaders(" unsafe secret "))
      .toThrow("Hosted Preview automation access is invalid.");
  });

  it("maps Management API rows to the accepted psql scalar format", () => {
    expect(parseLinkedQueryOutput(JSON.stringify({
      boundary: "ignored",
      rows: [
        { first: "alpha", second: 2, empty: null },
        { payload: { status: "ready" }, active: true },
      ],
    }))).toBe('alpha|2|\n{"status":"ready"}|true');
    expect(() => parseLinkedQueryOutput("provider detail"))
      .toThrow("Hosted Preview fixture query returned an invalid result.");
  });

  it("sends fixture SQL over stdin to the exact project without logging results", () => {
    const spawn = vi.fn((_command: string, _args: readonly string[], _options: {
      input?: string;
    }) => {
      void _command;
      void _args;
      void _options;
      return {
        status: 0,
        stdout: JSON.stringify({ rows: [{ count: 1 }] }),
        stderr: "",
      };
    });

    expect(runHostedPreviewSql("select 1 as count;", {
      environment,
      spawn: spawn as unknown as typeof spawnSync,
    }))
      .toBe("1");

    const [, args, options] = spawn.mock.calls[0];
    expect(args).toContain("--linked");
    expect(args).toContain("--project-ref");
    expect(args).toContain("abcdefghijklmnopqrst");
    expect(args).not.toContain("select 1 as count;");
    expect(options.input).toBe("select 1 as count;");
  });

  it("redacts provider failures", () => {
    const spawn = vi.fn(() => ({
      status: 1,
      stdout: "sensitive database payload",
      stderr: "sensitive provider detail",
    }));

    expect(() => runHostedPreviewSql("select 1;", {
      environment,
      spawn: spawn as unknown as typeof spawnSync,
    }))
      .toThrow(new HostedPreviewAcceptanceError("Hosted Preview fixture query failed."));
  });
});
