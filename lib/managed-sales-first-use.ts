import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { hasExactOwnDataKeys } from "@/lib/validation";

export type ManagedSalesMilestoneState = "complete" | "pending";
export type ManagedSalesHandoffState = "complete" | "pending" | "not_applicable" | "locked";
export type ManagedSalesFirstUseStep =
  | "assign_sales_owner"
  | "add_first_lead"
  | "record_first_contact"
  | "add_qualifiable_lead"
  | "qualify_first_lead"
  | "add_convertible_lead"
  | "convert_first_lead"
  | "add_linkable_lead"
  | "advance_first_opportunity"
  | "record_first_onboarding_decision"
  | "complete_first_service_handoff"
  | "complete";

export type ManagedSalesFirstUse = {
  salesScopeState: "active";
  eligibleOwnerState: "ready" | "blocked";
  manualIntakeState: "ready" | "blocked";
  trustedIntakeState: "configured" | "awaiting_platform_provisioning";
  serviceDeliveryScopeState: "active" | "required";
  leadReceivedState: ManagedSalesMilestoneState;
  contactRecordedState: ManagedSalesMilestoneState;
  qualificationState: ManagedSalesMilestoneState;
  opportunityConversionState: ManagedSalesMilestoneState;
  clientLinkageState: ManagedSalesMilestoneState;
  onboardingDecisionState: ManagedSalesMilestoneState;
  serviceHandoffState: ManagedSalesHandoffState;
  currentStep: ManagedSalesFirstUseStep;
  focusKind: "lead_intake" | "lead" | "opportunity" | null;
  focusKey: string | null;
  evaluationComplete: true;
};

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const KEYS = [
  "sales_scope_state",
  "eligible_owner_state",
  "manual_intake_state",
  "trusted_intake_state",
  "service_delivery_scope_state",
  "lead_received_state",
  "contact_recorded_state",
  "qualification_state",
  "opportunity_conversion_state",
  "client_linkage_state",
  "onboarding_decision_state",
  "service_handoff_state",
  "current_step",
  "focus_kind",
  "focus_key",
  "evaluation_complete",
] as const;
const OPAQUE_KEY = /^msp1_[0-9a-f]{64}$/u;
const MILESTONE_STATES = new Set(["complete", "pending"]);
const HANDOFF_STATES = new Set(["complete", "pending", "not_applicable", "locked"]);
const STEPS = new Set<ManagedSalesFirstUseStep>([
  "assign_sales_owner",
  "add_first_lead",
  "record_first_contact",
  "add_qualifiable_lead",
  "qualify_first_lead",
  "add_convertible_lead",
  "convert_first_lead",
  "add_linkable_lead",
  "advance_first_opportunity",
  "record_first_onboarding_decision",
  "complete_first_service_handoff",
  "complete",
]);
const LEAD_INTAKE_STEPS = new Set<ManagedSalesFirstUseStep>([
  "add_first_lead", "add_qualifiable_lead", "add_convertible_lead", "add_linkable_lead",
]);
const LEAD_STEPS = new Set<ManagedSalesFirstUseStep>([
  "record_first_contact", "qualify_first_lead", "convert_first_lead",
]);
const OPPORTUNITY_STEPS = new Set<ManagedSalesFirstUseStep>([
  "advance_first_opportunity",
  "record_first_onboarding_decision",
  "complete_first_service_handoff",
]);

export class ManagedSalesFirstUseQueryError extends Error {
  constructor() {
    super("Managed Sales launch guidance could not be loaded.");
    this.name = "ManagedSalesFirstUseQueryError";
  }
}

function fail(): never {
  throw new ManagedSalesFirstUseQueryError();
}

function state(value: unknown): value is ManagedSalesMilestoneState {
  return typeof value === "string" && MILESTONE_STATES.has(value);
}

function parse(value: unknown): ManagedSalesFirstUse {
  if (!hasExactOwnDataKeys(value, KEYS)
    || value.sales_scope_state !== "active"
    || (value.eligible_owner_state !== "ready" && value.eligible_owner_state !== "blocked")
    || (value.manual_intake_state !== "ready" && value.manual_intake_state !== "blocked")
    || value.manual_intake_state !== value.eligible_owner_state
    || (value.trusted_intake_state !== "configured"
      && value.trusted_intake_state !== "awaiting_platform_provisioning")
    || (value.service_delivery_scope_state !== "active"
      && value.service_delivery_scope_state !== "required")
    || !state(value.lead_received_state)
    || !state(value.contact_recorded_state)
    || !state(value.qualification_state)
    || !state(value.opportunity_conversion_state)
    || !state(value.client_linkage_state)
    || !state(value.onboarding_decision_state)
    || typeof value.service_handoff_state !== "string"
    || !HANDOFF_STATES.has(value.service_handoff_state)
    || typeof value.current_step !== "string"
    || !STEPS.has(value.current_step as ManagedSalesFirstUseStep)
    || !(value.focus_kind === null || value.focus_kind === "lead_intake"
      || value.focus_kind === "lead" || value.focus_kind === "opportunity")
    || !(value.focus_key === null
      || (typeof value.focus_key === "string" && OPAQUE_KEY.test(value.focus_key)))
    || value.evaluation_complete !== true) fail();

  const milestones = [
    value.lead_received_state,
    value.contact_recorded_state,
    value.qualification_state,
    value.opportunity_conversion_state,
    value.client_linkage_state,
    value.onboarding_decision_state,
  ];
  let pendingSeen = false;
  for (const milestone of milestones) {
    if (milestone === "pending") pendingSeen = true;
    if (pendingSeen && milestone === "complete") fail();
  }
  if ((value.service_handoff_state === "locked")
      !== (value.onboarding_decision_state === "pending")
    || (value.service_handoff_state !== "locked"
      && value.onboarding_decision_state !== "complete")) fail();

  const step = value.current_step as ManagedSalesFirstUseStep;
  if (step === "assign_sales_owner") {
    if (value.eligible_owner_state !== "blocked"
      || value.focus_kind !== null || value.focus_key !== null) fail();
  } else if (LEAD_INTAKE_STEPS.has(step)) {
    if (value.eligible_owner_state !== "ready"
      || value.focus_kind !== "lead_intake" || value.focus_key !== null) fail();
  } else if (LEAD_STEPS.has(step)) {
    if (value.focus_kind !== "lead" || typeof value.focus_key !== "string") fail();
  } else if (OPPORTUNITY_STEPS.has(step)) {
    if (value.focus_kind !== "opportunity" || typeof value.focus_key !== "string") fail();
  } else if (step === "complete"
    && (value.focus_kind !== null || value.focus_key !== null
      || value.onboarding_decision_state !== "complete"
      || (value.service_handoff_state !== "complete"
        && value.service_handoff_state !== "not_applicable"))) fail();

  return {
    salesScopeState: value.sales_scope_state,
    eligibleOwnerState: value.eligible_owner_state,
    manualIntakeState: value.manual_intake_state,
    trustedIntakeState: value.trusted_intake_state,
    serviceDeliveryScopeState: value.service_delivery_scope_state,
    leadReceivedState: value.lead_received_state as ManagedSalesMilestoneState,
    contactRecordedState: value.contact_recorded_state as ManagedSalesMilestoneState,
    qualificationState: value.qualification_state as ManagedSalesMilestoneState,
    opportunityConversionState: value.opportunity_conversion_state as ManagedSalesMilestoneState,
    clientLinkageState: value.client_linkage_state as ManagedSalesMilestoneState,
    onboardingDecisionState: value.onboarding_decision_state as ManagedSalesMilestoneState,
    serviceHandoffState: value.service_handoff_state as ManagedSalesHandoffState,
    currentStep: step,
    focusKind: value.focus_kind as ManagedSalesFirstUse["focusKind"],
    focusKey: value.focus_key as string | null,
    evaluationComplete: true,
  };
}

export async function loadManagedSalesFirstUse(): Promise<ManagedSalesFirstUse> {
  const { organizationId, supabase } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(
    "get_managed_sales_first_use", { p_org_id: organizationId },
  );
  if (result.error || !Array.isArray(result.data) || result.data.length !== 1) fail();
  return parse(result.data[0]);
}
