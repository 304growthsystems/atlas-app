import "server-only";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/;
const KEYS = [
  "evaluated_at", "workflow_count", "service_count", "task_count",
  "evaluation_complete", "no_visible_attention",
] as const;

export type CommandCenterEvaluation = {
  evaluatedAt: string;
  workflowCount: number;
  serviceCount: number;
  taskCount: number;
  complete: boolean;
  noVisibleAttention: boolean;
};

export class CommandCenterEvaluationError extends Error {
  constructor() {
    super("Command Center evaluation could not be loaded.");
    this.name = "CommandCenterEvaluationError";
  }
}

function exactRow(value: unknown): value is Record<(typeof KEYS)[number], unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false;
  const names = Object.keys(value);
  return names.length === KEYS.length && names.every((name) => KEYS.includes(
    name as (typeof KEYS)[number],
  ));
}

function count(value: unknown, maximum: number): value is number {
  return Number.isSafeInteger(value) && (value as number) >= 0
    && (value as number) <= maximum;
}

export async function loadCommandCenterEvaluation(
  limit = 100,
): Promise<CommandCenterEvaluation> {
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 199) {
    throw new CommandCenterEvaluationError();
  }
  try {
    const { getCurrentContext } = await import("@/lib/auth");
    const context = await getCurrentContext();
    if (!UUID.test(context.organizationId)) throw new CommandCenterEvaluationError();
    const result = await (context.supabase as unknown as {
      rpc: (name: string, input: Record<string, unknown>) => Promise<{
        data: unknown;
        error: unknown;
      }>;
    }).rpc("get_command_center_evaluation", {
      p_org_id: context.organizationId,
      p_limit: limit,
    });
    if (result.error || !Array.isArray(result.data) || result.data.length !== 1
      || !exactRow(result.data[0])) throw new CommandCenterEvaluationError();
    const row = result.data[0];
    const maximumCount = limit + 1;
    if (typeof row.evaluated_at !== "string"
      || !TIMESTAMP.test(row.evaluated_at)
      || !Number.isFinite(Date.parse(row.evaluated_at))
      || !count(row.workflow_count, maximumCount)
      || !count(row.service_count, maximumCount)
      || !count(row.task_count, maximumCount)
      || typeof row.evaluation_complete !== "boolean"
      || typeof row.no_visible_attention !== "boolean"
      || (row.no_visible_attention
        && (row.workflow_count !== 0 || row.service_count !== 0
          || row.task_count !== 0 || !row.evaluation_complete))) {
      throw new CommandCenterEvaluationError();
    }
    return {
      evaluatedAt: new Date(row.evaluated_at).toISOString(),
      workflowCount: row.workflow_count,
      serviceCount: row.service_count,
      taskCount: row.task_count,
      complete: row.evaluation_complete,
      noVisibleAttention: row.no_visible_attention,
    };
  } catch (error) {
    if (error instanceof CommandCenterEvaluationError) throw error;
    throw new CommandCenterEvaluationError();
  }
}
