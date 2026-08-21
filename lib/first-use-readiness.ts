import "server-only";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const KEYS = [
  "setup_state",
  "projection",
  "timezone_state",
  "has_active_service",
  "has_active_client",
  "has_active_client_service",
  "has_active_obligation",
] as const;

type DetailedReadiness = {
  setupState: "action_required" | "operational";
  projection: "detailed";
  timezoneState: "confirmed" | "unconfirmed" | "invalid";
  hasActiveService: boolean;
  hasActiveClient: boolean;
  hasActiveClientService: boolean;
  hasActiveObligation: boolean;
};

type CoarseReadiness = {
  setupState: "administrator_required" | "operational";
  projection: "coarse";
  timezoneState: null;
  hasActiveService: null;
  hasActiveClient: null;
  hasActiveClientService: null;
  hasActiveObligation: null;
};

export type FirstUseReadiness = DetailedReadiness | CoarseReadiness;

export class FirstUseReadinessError extends Error {
  constructor() {
    super("Workspace setup status could not be loaded.");
    this.name = "FirstUseReadinessError";
  }
}

function exactRow(value: unknown): value is Record<(typeof KEYS)[number], unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false;
  const names = Object.keys(value);
  return names.length === KEYS.length && names.every((name) => KEYS.includes(
    name as (typeof KEYS)[number],
  ));
}

function parseRow(value: unknown): FirstUseReadiness {
  if (!exactRow(value)) throw new FirstUseReadinessError();

  if (value.projection === "coarse") {
    if ((value.setup_state !== "administrator_required" && value.setup_state !== "operational")
      || value.timezone_state !== null
      || value.has_active_service !== null
      || value.has_active_client !== null
      || value.has_active_client_service !== null
      || value.has_active_obligation !== null) {
      throw new FirstUseReadinessError();
    }
    return {
      setupState: value.setup_state,
      projection: "coarse",
      timezoneState: null,
      hasActiveService: null,
      hasActiveClient: null,
      hasActiveClientService: null,
      hasActiveObligation: null,
    };
  }

  const timezoneState = value.timezone_state;
  const facts = [
    value.has_active_service,
    value.has_active_client,
    value.has_active_client_service,
    value.has_active_obligation,
  ];
  if (value.projection !== "detailed"
    || (value.setup_state !== "action_required" && value.setup_state !== "operational")
    || (timezoneState !== "confirmed" && timezoneState !== "unconfirmed"
      && timezoneState !== "invalid")
    || facts.some((fact) => typeof fact !== "boolean")) {
    throw new FirstUseReadinessError();
  }

  const operational = timezoneState === "confirmed" && facts.every(Boolean);
  const validDependencies = !value.has_active_client_service
    || (value.has_active_client && value.has_active_service);
  const validObligationDependency = !value.has_active_obligation
    || value.has_active_client_service;
  if ((value.setup_state === "operational") !== operational
    || !validDependencies
    || !validObligationDependency) {
    throw new FirstUseReadinessError();
  }

  return {
    setupState: value.setup_state,
    projection: "detailed",
    timezoneState,
    hasActiveService: value.has_active_service as boolean,
    hasActiveClient: value.has_active_client as boolean,
    hasActiveClientService: value.has_active_client_service as boolean,
    hasActiveObligation: value.has_active_obligation as boolean,
  };
}

export async function loadFirstUseReadiness(): Promise<FirstUseReadiness> {
  try {
    const { getCurrentContext } = await import("@/lib/auth");
    const context = await getCurrentContext();
    if (!UUID.test(context.organizationId)) throw new FirstUseReadinessError();
    const result = await (context.supabase as unknown as {
      rpc: (name: string, input: Record<string, unknown>) => Promise<{
        data: unknown;
        error: unknown;
      }>;
    }).rpc("get_selected_organization_first_use_readiness", {
      p_org_id: context.organizationId,
    });
    if (result.error || !Array.isArray(result.data) || result.data.length !== 1) {
      throw new FirstUseReadinessError();
    }
    return parseRow(result.data[0]);
  } catch (error) {
    if (error instanceof FirstUseReadinessError) throw error;
    throw new FirstUseReadinessError();
  }
}
