import "server-only";

import { hasExactOwnDataKeys } from "@/lib/validation";

const READINESS_KEY = /^cpr1_[0-9a-f]{64}$/u;
const SAFE_TEXT = /^[^<>\u0000-\u001f\u007f-\u009f]+$/u;
const UUID = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/iu;
const DESTINATIONS = new Set([
  "/managed-clients", "/managed-portfolio",
]);

export type ControlledPilotFact = {
  code: string;
  label: string;
  state: "ready" | "blocked" | "not_required";
  detail: string;
  resolver: string;
  destination: string;
};

export type ControlledPilotReadiness = {
  key: string;
  organizationName: string;
  localPilotState: "ready" | "blocked";
  hostedPreviewState: "not_established";
  productionState: "configuration_incomplete";
  facts: ControlledPilotFact[];
};

type RpcClient = {
  rpc: (name: string) => PromiseLike<{ data: unknown; error: unknown }>;
};

export class ControlledPilotReadinessQueryError extends Error {
  constructor() {
    super("CONTROLLED_PILOT_READINESS_QUERY_FAILED");
    this.name = "ControlledPilotReadinessQueryError";
  }
}

function safeText(value: unknown, max: number): value is string {
  return typeof value === "string" && value === value.normalize("NFKC").trim()
    && [...value].length >= 1 && [...value].length <= max
    && SAFE_TEXT.test(value) && !UUID.test(value);
}

function parseFact(value: unknown): ControlledPilotFact {
  if (!hasExactOwnDataKeys(value, [
    "code", "label", "state", "detail", "resolver", "destination",
  ]) || !safeText(value.code, 40) || !/^[a-z][a-z0-9_]{0,39}$/u.test(value.code)
    || !safeText(value.label, 80) || !safeText(value.detail, 240)
    || !safeText(value.resolver, 80) || typeof value.destination !== "string"
    || !DESTINATIONS.has(value.destination)
    || !["ready", "blocked", "not_required"].includes(String(value.state))) {
    throw new ControlledPilotReadinessQueryError();
  }
  return {
    code: value.code,
    label: value.label,
    state: value.state as ControlledPilotFact["state"],
    detail: value.detail,
    resolver: value.resolver,
    destination: value.destination,
  };
}

export async function loadControlledPilotReadiness(
  supabase: RpcClient,
): Promise<ControlledPilotReadiness[] | null> {
  const result = await supabase.rpc("get_controlled_pilot_readiness");
  if (result.error) return null;
  if (!Array.isArray(result.data) || result.data.length > 200) {
    throw new ControlledPilotReadinessQueryError();
  }
  return result.data.map((row) => {
    if (!hasExactOwnDataKeys(row, [
      "readiness_key", "organization_name", "local_pilot_state",
      "hosted_preview_state", "production_state", "facts",
    ]) || typeof row.readiness_key !== "string" || !READINESS_KEY.test(row.readiness_key)
      || !safeText(row.organization_name, 160)
      || !["ready", "blocked"].includes(String(row.local_pilot_state))
      || row.hosted_preview_state !== "not_established"
      || row.production_state !== "configuration_incomplete"
      || !Array.isArray(row.facts) || row.facts.length !== 9) {
      throw new ControlledPilotReadinessQueryError();
    }
    const facts = row.facts.map(parseFact);
    if (new Set(facts.map((fact) => fact.code)).size !== facts.length
      || (row.local_pilot_state === "ready") !== facts.every((fact) => fact.state !== "blocked")) {
      throw new ControlledPilotReadinessQueryError();
    }
    return {
      key: row.readiness_key,
      organizationName: row.organization_name,
      localPilotState: row.local_pilot_state as "ready" | "blocked",
      hostedPreviewState: "not_established" as const,
      productionState: "configuration_incomplete" as const,
      facts,
    };
  });
}
