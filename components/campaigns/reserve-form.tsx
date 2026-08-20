"use client";

import {
  useActionState,
  useEffect,
  useRef,
  useState,
  type FormEvent,
} from "react";

import { reserveSlot } from "@/app/actions";
import { formatCurrency } from "@/lib/money";
import { isCanonicalUuid } from "@/lib/validation";

export type ReservationOpportunityOption = {
  opportunityKey: string;
  advertiserRef: string;
  advertiserName: string;
  stage: string;
  assignedOwnerName: string;
  sourceCampaignName: string | null;
  isRenewal: boolean;
};

type ReserveFormProps = {
  campaignId: string;
  slotId: string;
  price: number;
  advertisers: Array<{ id: string; name: string }>;
  opportunities?: ReservationOpportunityOption[];
  focusedOpportunityKey?: string | null;
};

function stageLabel(stage: string): string {
  return stage.replaceAll("_", " ").replace(/\b\w/gu, (letter) => letter.toUpperCase());
}

function opportunityLabel(opportunity: ReservationOpportunityOption): string {
  const context = opportunity.sourceCampaignName
    ? `renewal after ${opportunity.sourceCampaignName}`
    : stageLabel(opportunity.stage);
  return `${context} - ${opportunity.assignedOwnerName}`;
}

export function ReserveForm({
  campaignId,
  slotId,
  price,
  advertisers,
  opportunities = [],
  focusedOpportunityKey = null,
}: ReserveFormProps) {
  const [actionState, formAction, pending] = useActionState(reserveSlot, {});
  const submissionLock = useRef(false);
  const terminalLock = useRef(false);
  const operationInput = useRef<HTMLInputElement>(null);
  const attempt = useRef<{ fingerprint: string; operationId: string } | null>(null);
  const [localMessage, setLocalMessage] = useState("");
  const focused = opportunities.find(
    (opportunity) => opportunity.opportunityKey === focusedOpportunityKey,
  );
  const [advertiserRef, setAdvertiserRef] = useState(focused?.advertiserRef ?? "");
  const initialOptions = opportunities.filter(
    (opportunity) => opportunity.advertiserRef === focused?.advertiserRef,
  );
  const [opportunityKey, setOpportunityKey] = useState(
    initialOptions.length === 1 ? initialOptions[0].opportunityKey : "",
  );
  const eligible = opportunities.filter(
    (opportunity) => opportunity.advertiserRef === advertiserRef,
  );

  useEffect(() => {
    if (pending) return;
    if (actionState.success) terminalLock.current = true;
    else submissionLock.current = false;
  }, [actionState, pending]);

  function resetAttempt() {
    if (pending || terminalLock.current) return;
    attempt.current = null;
    submissionLock.current = false;
    if (operationInput.current) operationInput.current.value = "";
    setLocalMessage("");
  }

  function changeAdvertiser(nextAdvertiserRef: string) {
    setAdvertiserRef(nextAdvertiserRef);
    const next = opportunities.filter(
      (opportunity) => opportunity.advertiserRef === nextAdvertiserRef,
    );
    setOpportunityKey(next.length === 1 ? next[0].opportunityKey : "");
    resetAttempt();
  }

  function handleSubmit(event: FormEvent<HTMLFormElement>) {
    if (submissionLock.current || terminalLock.current) {
      event.preventDefault();
      return;
    }
    if (eligible.length > 0) {
      const selectedKey = eligible.length === 1
        ? eligible[0].opportunityKey
        : opportunityKey;
      const formData = new FormData(event.currentTarget);
      const salePrice = formData.get("salePrice");
      const fingerprint = `${slotId}:${advertiserRef}:${selectedKey}:${salePrice}`;
      const operationId = attempt.current?.fingerprint === fingerprint
        ? attempt.current.operationId
        : crypto.randomUUID();
      if (!selectedKey || !isCanonicalUuid(operationId) || !operationInput.current) {
        event.preventDefault();
        setLocalMessage("Choose a valid Opportunity for this reservation.");
        return;
      }
      attempt.current = { fingerprint, operationId };
      operationInput.current.value = operationId;
    }
    submissionLock.current = true;
    setLocalMessage("");
  }

  return (
    <form action={formAction} onSubmit={handleSubmit} className="mt-4 space-y-3">
      <input type="hidden" name="campaignId" value={campaignId} />
      <input type="hidden" name="slotId" value={slotId} />
      <input ref={operationInput} type="hidden" name="operationId" defaultValue="" />
      <label className="grid gap-1 text-sm font-semibold">
        Advertiser
        <select
          required
          name="advertiserRef"
          value={advertiserRef}
          onChange={(event) => changeAdvertiser(event.currentTarget.value)}
          className="rounded-lg border p-2 font-normal"
        >
          <option value="" disabled>Select advertiser</option>
          {advertisers.map((advertiser) => (
            <option key={advertiser.id} value={advertiser.id}>{advertiser.name}</option>
          ))}
        </select>
      </label>

      {eligible.length === 1 ? (
        <>
          <input type="hidden" name="opportunityKey" value={eligible[0].opportunityKey} />
          <p className="rounded-lg border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-950">
            Using the active {opportunityLabel(eligible[0])} Opportunity.
          </p>
        </>
      ) : eligible.length > 1 ? (
        <label className="grid gap-1 text-sm font-semibold">
          Opportunity
          <select
            required
            name="opportunityKey"
            value={opportunityKey}
            onChange={(event) => {
              setOpportunityKey(event.currentTarget.value);
              resetAttempt();
            }}
            className="rounded-lg border p-2 font-normal"
          >
            <option value="" disabled>Select the Opportunity to reserve</option>
            {eligible.map((opportunity) => (
              <option key={opportunity.opportunityKey} value={opportunity.opportunityKey}>
                {opportunityLabel(opportunity)}
              </option>
            ))}
          </select>
          <span className="text-xs font-normal text-slate-600">
            Other active Opportunities will remain unchanged.
          </span>
        </label>
      ) : advertiserRef ? (
        <p className="rounded-lg border border-slate-200 bg-slate-50 p-3 text-sm text-slate-700">
          No active Opportunity is eligible, so this direct reservation will create one.
        </p>
      ) : null}

      <label className="grid gap-1 text-sm font-semibold">
        Sale price ($)
        <input
          required
          name="salePrice"
          defaultValue={(price / 100).toFixed(2)}
          onChange={resetAttempt}
          className="rounded-lg border p-2 font-normal"
        />
      </label>
      <p className="text-xs text-slate-500">
        Standard price: {formatCurrency(price)}. Submitting confirms this direct reservation.
      </p>
      {(localMessage || actionState.message) ? (
        <p
          role="status"
          className={`rounded-lg p-3 text-sm ${actionState.success
            ? "bg-emerald-50 text-emerald-800"
            : "bg-red-50 text-red-800"}`}
        >
          {localMessage || actionState.message}
        </p>
      ) : null}
      <button
        disabled={pending || actionState.success === true}
        className="rounded-lg bg-red-700 px-4 py-2.5 font-bold text-white disabled:opacity-60"
      >
        {pending ? "Saving..." : "Confirm reservation"}
      </button>
    </form>
  );
}
