"use client";

import { useActionState } from "react";

import { updateOrganizationTimezone } from "@/app/(workspace)/organizations/settings/actions";

export function OrganizationTimezoneForm({
  contextKey,
  currentTimezone,
  timezoneConfirmed,
}: {
  contextKey: string;
  currentTimezone: string;
  timezoneConfirmed: boolean;
}) {
  const [state, action, pending] = useActionState(updateOrganizationTimezone, {});
  const error = state.errors?.timezone?.[0];
  const errorId = "organization-timezone-error";

  return (
    <form action={action} className="mt-5 max-w-xl space-y-4" noValidate>
      <input type="hidden" name="contextKey" value={contextKey} />
      <input type="hidden" name="expectedTimezone" value={currentTimezone} />
      <input type="hidden" name="expectedConfirmed" value={String(timezoneConfirmed)} />
      <p className={timezoneConfirmed
        ? "rounded-lg bg-emerald-50 p-3 text-sm font-semibold text-emerald-800"
        : "rounded-lg bg-amber-50 p-3 text-sm font-semibold text-amber-900"}
      >
        {timezoneConfirmed
          ? "Timezone confirmed"
          : "Confirmation required before Atlas can report a healthy workspace"}
      </p>
      <label htmlFor="organization-timezone" className="grid gap-1.5 text-sm font-semibold text-slate-900">
        IANA timezone
        <input
          id="organization-timezone"
          name="timezone"
          type="text"
          required
          maxLength={100}
          autoComplete="off"
          defaultValue={String(state.values?.timezone ?? currentTimezone)}
          placeholder="America/New_York"
          aria-invalid={Boolean(error)}
          aria-describedby={error ? errorId : "organization-timezone-help"}
          disabled={pending || state.success === true}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2.5 font-normal text-slate-900 disabled:opacity-60"
        />
      </label>
      {error ? (
        <p id={errorId} role="alert" className="text-sm font-semibold text-red-700">{error}</p>
      ) : (
        <p id="organization-timezone-help" className="text-sm text-slate-600">
          Use a canonical name such as America/New_York. PostgreSQL validates the final value.
        </p>
      )}
      {state.message ? (
        <p
          role="status"
          className={state.success
            ? "rounded-lg bg-emerald-50 p-3 text-sm text-emerald-800"
            : "rounded-lg bg-red-50 p-3 text-sm text-red-800"}
        >
          {state.message}
        </p>
      ) : null}
      <button
        type="submit"
        disabled={pending || state.success === true}
        className="rounded-lg bg-red-700 px-4 py-2.5 font-bold text-white disabled:opacity-60"
      >
        {pending
          ? "Saving..."
          : state.success
            ? "Timezone saved"
            : timezoneConfirmed
              ? "Save timezone"
              : "Confirm timezone"}
      </button>
    </form>
  );
}
