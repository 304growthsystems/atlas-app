"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";

import { ClientServiceReportCommandError, executeFinalizeReport } from "@/lib/client-service-reports";
import { hasExactOwnDataKeys, isCanonicalUuid } from "@/lib/validation";

export type FinalizeReportActionResult = { ok: true; revision: number; replayed: boolean }
  | { ok: false; code: "INVALID_INPUT" | "NOT_AUTHORIZED" | "INCOMPLETE" | "STALE" | "CONFLICT" | "FAILED" };
const UNSAFE = /[<>\p{Cc}\p{Cf}]/u;
const SECRET = /(?:password|passwd|api[ _-]?key|access[ _-]?token|secret|bearer)\s*[:=]|(?:sk|pk|rk)_[A-Za-z0-9_-]{16,}/iu;
const canonical = z.string().transform((value) => value.normalize("NFKC").trim())
  .refine((value) => [...value].length >= 1 && [...value].length <= 1_000)
  .refine((value) => !UNSAFE.test(value) && !SECRET.test(value));
const schema = z.object({ clientServiceKey: z.string().regex(/^msp1_[0-9a-f]{64}$/), windowStart: z.iso.date(),
  windowEnd: z.iso.date(), operatorSummary: canonical, operatorPriorities: canonical,
  expectedRevision: z.number().int().safe().min(0), operationId: z.string().refine(isCanonicalUuid) }).strict();

export async function finalizeClientServiceReportAction(input: unknown): Promise<FinalizeReportActionResult> {
  if (!hasExactOwnDataKeys(input, ["clientServiceKey", "windowStart", "windowEnd", "operatorSummary", "operatorPriorities", "expectedRevision", "operationId"])) return { ok: false, code: "INVALID_INPUT" };
  const parsed = schema.safeParse(input);
  if (!parsed.success) return { ok: false, code: "INVALID_INPUT" };
  try {
    const report = await executeFinalizeReport(parsed.data);
    revalidatePath("/client-service-reports");
    revalidatePath("/client-home");
    return { ok: true, revision: report.revision, replayed: report.replayed };
  } catch (error) {
    if (error instanceof ClientServiceReportCommandError && error.code !== "FAILED") {
      return { ok: false, code: error.code };
    }
    return { ok: false, code: "FAILED" };
  }
}
