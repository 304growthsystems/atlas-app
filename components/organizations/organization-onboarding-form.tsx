"use client";

import { useActionState } from "react";

import { createOrganization } from "@/app/actions";

export function OrganizationOnboardingForm() {
  const [state, action, pending] = useActionState(createOrganization, {});
  const disabled = pending || state.success === true;
  const nameError = state.errors?.name?.[0];
  const timezoneError = state.errors?.timezone?.[0];

  return (
    <form action={action} className="mt-6 space-y-5" noValidate>
      <label htmlFor="organization-name" className="grid gap-1.5 text-sm font-semibold text-slate-900">
        Organization name
        <input
          id="organization-name"
          name="name"
          type="text"
          required
          autoComplete="organization"
          defaultValue={String(state.values?.name ?? "")}
          aria-invalid={Boolean(nameError)}
          aria-describedby={nameError ? "organization-name-error" : undefined}
          disabled={disabled}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2.5 font-normal disabled:opacity-60"
        />
      </label>
      {nameError ? <p id="organization-name-error" role="alert" className="text-sm font-semibold text-red-700">{nameError}</p> : null}

      <label htmlFor="organization-timezone" className="grid gap-1.5 text-sm font-semibold text-slate-900">
        IANA timezone
        <input
          id="organization-timezone"
          name="timezone"
          type="text"
          required
          maxLength={100}
          autoComplete="off"
          defaultValue={String(state.values?.timezone ?? "")}
          placeholder="America/New_York"
          aria-invalid={Boolean(timezoneError)}
          aria-describedby={timezoneError ? "organization-timezone-error" : "organization-timezone-help"}
          disabled={disabled}
          className="rounded-lg border border-slate-300 bg-white px-3 py-2.5 font-normal disabled:opacity-60"
        />
      </label>
      {timezoneError ? (
        <p id="organization-timezone-error" role="alert" className="text-sm font-semibold text-red-700">{timezoneError}</p>
      ) : (
        <p id="organization-timezone-help" className="text-sm leading-6 text-slate-600">
          Enter a canonical timezone such as America/New_York. Atlas verifies it with PostgreSQL before creating the workspace.
        </p>
      )}

      {state.message ? (
        <p
          role={state.success ? "status" : "alert"}
          className={state.success
            ? "rounded-lg bg-emerald-50 p-3 text-sm text-emerald-800"
            : "rounded-lg bg-red-50 p-3 text-sm text-red-800"}
        >
          {state.message}
        </p>
      ) : null}
      <button
        type="submit"
        disabled={disabled}
        className="rounded-lg bg-red-700 px-4 py-2.5 font-bold text-white disabled:opacity-60"
      >
        {pending ? "Creating..." : state.success ? "Organization created" : "Create organization"}
      </button>
    </form>
  );
}
