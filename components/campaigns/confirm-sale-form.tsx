"use client";

import Link from "next/link";
import { useRef, useState, type FormEvent } from "react";
import { useRouter } from "next/navigation";

import {
  confirmReservedPlacement,
  type PlacementConfirmationActionResult,
} from "@/app/actions";
import { isCanonicalUuid } from "@/lib/validation";

export type ConfirmSaleFormProps = {
  placementId: string;
  advertiserName: string;
  slotIdentifier: string;
};

const resultKeys = {
  success: ["ok", "message", "replayed", "refreshRecommended"],
  failure: ["ok", "message", "refreshRecommended"],
} as const;

function validResult(value: unknown): value is PlacementConfirmationActionResult {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const row = value as Record<string, unknown>;
  const keys = row.ok === true ? resultKeys.success : resultKeys.failure;
  return Object.keys(row).length === keys.length
    && keys.every((key) => Object.hasOwn(row, key))
    && typeof row.message === "string"
    && row.message.length > 0
    && typeof row.refreshRecommended === "boolean"
    && (row.ok === true
      ? row.refreshRecommended === true && typeof row.replayed === "boolean"
      : row.ok === false);
}

export function ConfirmSaleForm({
  placementId,
  advertiserName,
  slotIdentifier,
}: ConfirmSaleFormProps) {
  const router = useRouter();
  const operationId = useRef<string | null>(null);
  const locked = useRef(false);
  const [result, setResult] = useState<PlacementConfirmationActionResult | null>(null);
  const [pending, setPending] = useState(false);

  async function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (locked.current) return;
    if (!isCanonicalUuid(placementId)) {
      setResult({
        ok: false,
        message: "The reservation reference is invalid. Refresh and try again.",
        refreshRecommended: false,
      });
      return;
    }

    locked.current = true;
    setPending(true);
    operationId.current ??= crypto.randomUUID();
    try {
      const response = await confirmReservedPlacement({
        placementId,
        operationId: operationId.current,
      });
      const accepted = validResult(response)
        ? response
        : {
            ok: false as const,
            message: "The sale could not be confirmed safely. Refresh and try again.",
            refreshRecommended: true,
          };
      setResult(accepted);
      if (accepted.ok && accepted.refreshRecommended) router.refresh();
      if (!accepted.ok) locked.current = false;
    } catch {
      setResult({
        ok: false,
        message: "The sale could not be confirmed safely. Refresh and try again.",
        refreshRecommended: true,
      });
      locked.current = false;
    } finally {
      setPending(false);
    }
  }

  return (
    <form onSubmit={onSubmit} className="mt-4 rounded-xl border border-emerald-200 bg-emerald-50 p-4">
      <h4 className="font-bold text-emerald-950">Ready to complete this sale</h4>
      <p className="mt-1 text-sm text-emerald-900">
        Payment is satisfied. Confirm that {advertiserName} owns {slotIdentifier}.
      </p>
      <button
        type="submit"
        disabled={pending || result?.ok === true}
        className="mt-3 rounded-lg bg-emerald-800 px-4 py-2 text-sm font-bold text-white disabled:opacity-60"
      >
        {pending ? "Confirming sale..." : "Confirm Sale"}
      </button>
      <div aria-live="polite" className="mt-3 text-sm text-emerald-950">
        {result?.ok ? (
          <>
            <p role="status" className="font-bold">Sale confirmed.</p>
            <p>{advertiserName} owns {slotIdentifier}.</p>
            <p>Next: <Link href="/artwork" className="font-semibold underline">obtain or complete artwork</Link>.</p>
          </>
        ) : result ? <p role="alert">{result.message}</p> : null}
      </div>
    </form>
  );
}
