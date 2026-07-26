// @vitest-environment jsdom

import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import {
  act,
  cleanup,
  fireEvent,
  render,
  screen,
  within,
} from "@testing-library/react";
import userEvent from "@testing-library/user-event";

const mocks = vi.hoisted(() => ({
  consume: vi.fn(),
  refresh: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  consumeArtworkAssetIntakesIntoVersion: mocks.consume,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  ArtworkIntakeConsumptionForm,
  type ArtworkIntakeConsumptionFormProps,
  type ArtworkIntakeConsumptionRecord,
} from "./artwork-intake-consumption-form";

const placementId = "80000000-0000-4000-8000-000000000001";
const secondPlacementId = "80000000-0000-4000-8000-000000000002";
const intakeId = (index: number) =>
  `81000000-0000-4000-8000-${String(index).padStart(12, "0")}`;

function uploadedIntake(
  index: number,
  overrides: Partial<ArtworkIntakeConsumptionRecord> = {},
): ArtworkIntakeConsumptionRecord {
  return {
    intakeId: intakeId(index),
    originalFilename: `panel-${index}.png`,
    assetRoleLabel: index === 1 ? "Front panel" : "Back panel",
    mimeType: "image/png",
    byteSizeLabel: `${index} MiB`,
    uploadedAtLabel: `Jan ${index}, 2028, 10:00 AM`,
    ...overrides,
  };
}

const intakes = [uploadedIntake(1), uploadedIntake(2), uploadedIntake(3)];
const defaultProps: ArtworkIntakeConsumptionFormProps = {
  placementId,
  campaignName: "Spring Mailer",
  advertiserName: "Atlas Dental",
  currentArtworkStatus: "requested",
  requiredAssetCount: 2,
  uploadedIntakes: intakes,
};

function renderForm(
  overrides: Partial<ArtworkIntakeConsumptionFormProps> = {},
) {
  return render(<ArtworkIntakeConsumptionForm {...defaultProps} {...overrides} />);
}

function ParentRerenderHarness({ renderCount }: { renderCount: number }) {
  return (
    <div>
      <span data-testid="parent-render-count">{renderCount}</span>
      <ArtworkIntakeConsumptionForm {...defaultProps} />
    </div>
  );
}

function formControls(form: HTMLElement) {
  return [
    ...within(form).getAllByRole("checkbox"),
    within(form).getByRole("combobox", { name: "Submission source" }),
    within(form).getByRole("textbox", { name: "Notes (optional)" }),
    within(form).getByRole("button"),
  ] as Array<HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement | HTMLButtonElement>;
}

function expectAllControlsDisabled(form: HTMLElement) {
  for (const control of formControls(form)) {
    expect(control.disabled).toBe(true);
  }
}

function expectAllControlsEnabled(form: HTMLElement) {
  for (const control of formControls(form)) {
    expect(control.disabled).toBe(false);
  }
}

function expectIdentifiersAbsent(
  container: HTMLElement,
  identifiers: readonly string[],
) {
  for (const identifier of identifiers) {
    expect(container.textContent).not.toContain(identifier);
  }

  for (const element of container.querySelectorAll("*")) {
    for (const attribute of [...element.attributes]) {
      for (const identifier of identifiers) {
        expect(attribute.value).not.toContain(identifier);
      }
    }
  }

  expect(container.querySelector('input[type="hidden"]')).toBeNull();
}

function chooseValidValues(
  selectedIndexes: number[] = [1, 2],
  notes = "Keep crop marks",
) {
  for (const index of selectedIndexes) {
    fireEvent.click(
      screen.getByRole("checkbox", { name: new RegExp(`panel-${index}\\.png`) }),
    );
  }
  fireEvent.change(
    screen.getByRole("combobox", { name: "Submission source" }),
    { target: { value: "staff_entered" } },
  );
  fireEvent.change(screen.getByRole("textbox", { name: "Notes (optional)" }), {
    target: { value: notes },
  });
}

function deferred<T>() {
  let resolve!: (value: T) => void;
  let reject!: (reason?: unknown) => void;
  const promise = new Promise<T>((resolvePromise, rejectPromise) => {
    resolve = resolvePromise;
    reject = rejectPromise;
  });
  return { promise, resolve, reject };
}

const success = {
  ok: true,
  message: "Artwork version recorded.",
  replayed: false,
  refreshRecommended: false,
} as const;
const replay = {
  ok: true,
  message: "Artwork version was already recorded.",
  replayed: true,
  refreshRecommended: false,
} as const;
const staleFailure = {
  ok: false,
  message: "The artwork workflow changed. Refresh the workspace and try again.",
  refreshRecommended: true,
} as const;
const genericFailure = {
  ok: false,
  message: "The artwork version could not be recorded.",
  refreshRecommended: false,
} as const;

beforeEach(() => {
  vi.clearAllMocks();
});

afterEach(() => {
  cleanup();
});

describe("mounted artwork intake consumption accessibility", () => {
  it("computes form, fieldset, control, and live-region names from the real DOM", () => {
    render(
      <div>
        <ArtworkIntakeConsumptionForm {...defaultProps} />
        <ArtworkIntakeConsumptionForm
          {...defaultProps}
          placementId={secondPlacementId}
          campaignName="Summer Mailer"
          advertiserName="Northside Market"
          currentArtworkStatus="revision_required"
          requiredAssetCount={1}
          uploadedIntakes={[uploadedIntake(4)]}
        />
      </div>,
    );

    const requestedForm = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });
    const revisionForm = screen.getByRole("form", {
      name: "Submit revised artwork version for Summer Mailer",
    });
    expect(requestedForm).toBeTruthy();
    expect(revisionForm).toBeTruthy();
    expect(
      within(requestedForm).getByRole("group", {
        name: "Uploaded assets to include",
      }),
    ).toBeTruthy();

    expect(
      within(requestedForm).getByRole("checkbox", {
        name: "panel-1.png, Front panel, image/png, 1 MiB, Uploaded Jan 1, 2028, 10:00 AM",
      }),
    ).toBeTruthy();
    expect(
      within(requestedForm).getByRole("checkbox", {
        name: "panel-2.png, Back panel, image/png, 2 MiB, Uploaded Jan 2, 2028, 10:00 AM",
      }),
    ).toBeTruthy();
    expect(
      within(requestedForm).getByRole("combobox", {
        name: "Submission source",
      }),
    ).toBeTruthy();
    expect(
      within(requestedForm).getByRole("textbox", {
        name: "Notes (optional)",
      }),
    ).toBeTruthy();

    const liveRegion = within(requestedForm).getByRole("status");
    expect(liveRegion.getAttribute("aria-live")).toBe("polite");

    const ids = [...document.querySelectorAll("[id]")].map(
      (element) => element.id,
    );
    expect(ids.length).toBeGreaterThan(0);
    expect(new Set(ids).size).toBe(ids.length);
    expect(ids.every((id) => !id.includes(placementId))).toBe(true);
    expect(ids.every((id) => !id.includes(secondPlacementId))).toBe(true);
    expectIdentifiersAbsent(document.body, [
      placementId,
      secondPlacementId,
      ...intakes.map((intake) => intake.intakeId),
      intakeId(4),
    ]);
  });
});

describe("mounted identifier non-exposure", () => {
  it("keeps placement and intake UUIDs out of DOM content and attributes across lifecycle states", async () => {
    const identifiers = [placementId, ...intakes.map((intake) => intake.intakeId)];

    const initial = renderForm();
    expectIdentifiersAbsent(initial.container, identifiers);
    fireEvent.click(screen.getByRole("checkbox", { name: /panel-1\.png/ }));
    expectIdentifiersAbsent(initial.container, identifiers);
    fireEvent.submit(
      screen.getByRole("form", {
        name: "Record received artwork version for Spring Mailer",
      }),
    );
    await screen.findByText("Select at least 2 uploaded assets.");
    expectIdentifiersAbsent(initial.container, identifiers);
    cleanup();

    const pendingAction = deferred<typeof success>();
    mocks.consume.mockReturnValueOnce(pendingAction.promise);
    const pending = renderForm();
    chooseValidValues();
    fireEvent.submit(
      screen.getByRole("form", {
        name: "Record received artwork version for Spring Mailer",
      }),
    );
    await screen.findByText("Recording artwork version...");
    expectIdentifiersAbsent(pending.container, identifiers);
    cleanup();

    for (const result of [success, replay, staleFailure, genericFailure]) {
      mocks.consume.mockReset();
      mocks.consume.mockResolvedValueOnce(result);
      const rendered = renderForm();
      chooseValidValues();
      fireEvent.submit(
        screen.getByRole("form", {
          name: "Record received artwork version for Spring Mailer",
        }),
      );
      await screen.findByText(result.message);
      expectIdentifiersAbsent(rendered.container, identifiers);
      cleanup();
    }
  });
});

describe("mounted selection, source, notes, and payload behavior", () => {
  it("changes controlled checked state, deselects, and submits reverse clicks in displayed order", async () => {
    const user = userEvent.setup();
    mocks.consume.mockResolvedValue(success);
    renderForm();
    const first = screen.getByRole("checkbox", { name: /panel-1\.png/ });
    const third = screen.getByRole("checkbox", { name: /panel-3\.png/ });

    await user.click(third);
    await user.click(first);
    expect((third as HTMLInputElement).checked).toBe(true);
    expect((first as HTMLInputElement).checked).toBe(true);
    await user.click(third);
    expect((third as HTMLInputElement).checked).toBe(false);
    await user.click(third);
    await user.selectOptions(
      screen.getByRole("combobox", { name: "Submission source" }),
      "staff_entered",
    );
    await user.type(
      screen.getByRole("textbox", { name: "Notes (optional)" }),
      "Keep crop marks",
    );
    await user.click(screen.getByRole("button", {
      name: "Record received artwork version",
    }));

    await screen.findByText(success.message);
    expect(mocks.consume).toHaveBeenCalledWith({
      placementId,
      intakeIds: [intakeId(1), intakeId(3)],
      submissionSource: "staff_entered",
      notes: "Keep crop marks",
    });
  });

  it("releases the synchronous lock after client validation and succeeds on a corrected retry", async () => {
    const user = userEvent.setup();
    mocks.consume.mockResolvedValue(success);
    renderForm();
    const first = screen.getByRole("checkbox", {
      name: /panel-1\.png/,
    }) as HTMLInputElement;
    const second = screen.getByRole("checkbox", {
      name: /panel-2\.png/,
    }) as HTMLInputElement;
    const source = screen.getByRole("combobox", {
      name: "Submission source",
    }) as HTMLSelectElement;
    const notes = screen.getByRole("textbox", {
      name: "Notes (optional)",
    }) as HTMLTextAreaElement;
    expect(source.value).toBe("");

    await user.click(first);
    await user.selectOptions(source, "designer_created");
    await user.type(notes, "Preserve these notes");
    await user.click(screen.getByRole("button", {
      name: "Record received artwork version",
    }));

    const selectionError = await screen.findByText(
      "Select at least 2 uploaded assets.",
    );
    expect(mocks.consume).not.toHaveBeenCalled();
    expect(first.getAttribute("aria-describedby")).toContain(selectionError.id);
    expect(first.checked).toBe(true);
    expect(second.checked).toBe(false);
    expect(source.value).toBe("designer_created");
    expect(notes.value).toBe("Preserve these notes");
    const form = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });
    expectAllControlsEnabled(form);

    await user.click(second);
    await user.click(screen.getByRole("button", {
      name: "Record received artwork version",
    }));

    expect(await screen.findByText(success.message)).toBeTruthy();
    expect(mocks.consume).toHaveBeenCalledTimes(1);
    expect(mocks.consume).toHaveBeenCalledWith({
      placementId,
      intakeIds: [intakeId(1), intakeId(2)],
      submissionSource: "designer_created",
      notes: "Preserve these notes",
    });
    expectAllControlsDisabled(form);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
  });

  it("submits at the required count with only the four accepted fields and exact untrimmed notes", async () => {
    mocks.consume.mockResolvedValue(success);
    renderForm();
    chooseValidValues([2, 1], "  Exact browser notes  ");

    fireEvent.submit(
      screen.getByRole("form", {
        name: "Record received artwork version for Spring Mailer",
      }),
    );
    await screen.findByText(success.message);

    expect(mocks.consume).toHaveBeenCalledTimes(1);
    expect(mocks.consume).toHaveBeenCalledWith({
      placementId,
      intakeIds: [intakeId(1), intakeId(2)],
      submissionSource: "staff_entered",
      notes: "  Exact browser notes  ",
    });
    expect(Object.keys(mocks.consume.mock.calls[0][0]).sort()).toEqual([
      "intakeIds",
      "notes",
      "placementId",
      "submissionSource",
    ]);
    const payload = JSON.stringify(mocks.consume.mock.calls[0][0]);
    for (const forbidden of [
      "organization",
      "membership",
      "role",
      "campaign",
      "package",
      "assets",
      "mime",
      "size",
      "bucket",
      "path",
      "metadata",
    ]) {
      expect(payload.toLowerCase()).not.toContain(forbidden);
    }
  });

  it("submits above the required count where allowed and retains displayed order", async () => {
    mocks.consume.mockResolvedValue(success);
    renderForm();
    chooseValidValues([3, 2, 1]);

    fireEvent.submit(
      screen.getByRole("form", {
        name: "Record received artwork version for Spring Mailer",
      }),
    );
    await screen.findByText(success.message);
    expect(mocks.consume.mock.calls[0][0].intakeIds).toEqual([
      intakeId(1),
      intakeId(2),
      intakeId(3),
    ]);
  });

  it("disables only unchecked items at 50 and re-enables them after deselection", () => {
    const manyIntakes = Array.from({ length: 51 }, (_, index) =>
      uploadedIntake(index + 1),
    );
    renderForm({ uploadedIntakes: manyIntakes, requiredAssetCount: 1 });
    const checkboxes = screen.getAllByRole("checkbox") as HTMLInputElement[];

    for (const checkbox of checkboxes.slice(0, 50)) {
      fireEvent.click(checkbox);
    }
    expect(checkboxes.slice(0, 50).every((checkbox) => checkbox.checked)).toBe(
      true,
    );
    expect(checkboxes[50].checked).toBe(false);
    expect(checkboxes[50].disabled).toBe(true);
    expect(checkboxes[0].disabled).toBe(false);

    fireEvent.click(checkboxes[0]);
    expect(checkboxes[0].checked).toBe(false);
    expect(checkboxes[50].disabled).toBe(false);
  });

  it("associates server validation errors with real controls and restores them", async () => {
    mocks.consume.mockResolvedValue({
      ok: false,
      message: "Review the artwork version details.",
      fieldErrors: {
        intakeIds: ["Server rejected the selection."],
        submissionSource: ["Server rejected the source."],
        notes: ["Server rejected the notes."],
      },
      refreshRecommended: false,
    });
    renderForm();
    chooseValidValues();
    const form = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });
    fireEvent.submit(form);

    const selectionError = await screen.findByText(
      "Server rejected the selection.",
    );
    const sourceError = screen.getByText("Server rejected the source.");
    const notesError = screen.getByText("Server rejected the notes.");
    expect(
      screen.getByRole("checkbox", { name: /panel-1\.png/ })
        .getAttribute("aria-describedby"),
    ).toContain(selectionError.id);
    expect(
      screen.getByRole("combobox", { name: "Submission source" })
        .getAttribute("aria-describedby"),
    ).toContain(sourceError.id);
    expect(
      screen.getByRole("textbox", { name: "Notes (optional)" })
        .getAttribute("aria-describedby"),
    ).toContain(notesError.id);
    expectAllControlsEnabled(form);
    expect(mocks.refresh).not.toHaveBeenCalled();
  });
});

describe("mounted synchronous duplicate-operation locking", () => {
  it("allows only one action invocation from a rapid double click", async () => {
    const pending = deferred<typeof success>();
    mocks.consume.mockReturnValue(pending.promise);
    renderForm();
    chooseValidValues();
    const button = screen.getByRole("button", {
      name: "Record received artwork version",
    });

    fireEvent.click(button);
    fireEvent.click(button);

    expect(mocks.consume).toHaveBeenCalledTimes(1);
    pending.resolve(success);
    await screen.findByText(success.message);
  });

  it("allows only one action invocation from two submit events in one React batch", async () => {
    const pending = deferred<typeof success>();
    mocks.consume.mockReturnValue(pending.promise);
    renderForm();
    chooseValidValues();
    const form = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });

    act(() => {
      form.dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
      form.dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
    });

    expect(mocks.consume).toHaveBeenCalledTimes(1);
    pending.resolve(success);
    await screen.findByText(success.message);
  });

  it("rejects Enter/form reentry while the first action is pending", async () => {
    const pending = deferred<typeof success>();
    mocks.consume.mockReturnValue(pending.promise);
    renderForm();
    chooseValidValues();
    const form = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });
    fireEvent.submit(form);
    await screen.findByText("Recording artwork version...");

    fireEvent.keyDown(
      screen.getByRole("combobox", { name: "Submission source" }),
      { key: "Enter", code: "Enter" },
    );
    fireEvent.submit(form);

    expect(mocks.consume).toHaveBeenCalledTimes(1);
    pending.resolve(success);
    await screen.findByText(success.message);
  });
});

describe("mounted pending, terminal, and retryable outcomes", () => {
  it("disables every control and shows only the accepted pending UI", async () => {
    const pending = deferred<typeof success>();
    mocks.consume.mockReturnValue(pending.promise);
    renderForm();
    chooseValidValues();
    const form = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });
    fireEvent.submit(form);

    expect(await screen.findByText("Recording artwork version...")).toBeTruthy();
    expectAllControlsDisabled(form);
    for (const fabricated of [
      "Version 1",
      "History",
      "Approved",
      "Remove intake",
    ]) {
      expect(form.textContent).not.toContain(fabricated);
    }
  });

  it.each([
    ["first success", success],
    ["exact replay", replay],
  ])("survives a parent rerender and rejects genuine submissions after %s", async (_label, result) => {
    const user = userEvent.setup();
    mocks.consume.mockResolvedValue(result);
    const rendered = render(<ParentRerenderHarness renderCount={1} />);
    chooseValidValues();
    const form = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });
    fireEvent.submit(form);

    expect(await screen.findByText(result.message)).toBeTruthy();
    expectAllControlsDisabled(form);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);

    rendered.rerender(<ParentRerenderHarness renderCount={2} />);
    expect(screen.getByTestId("parent-render-count").textContent).toBe("2");
    const rerenderedForm = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });
    const rerenderedCheckboxes = within(rerenderedForm).getAllByRole(
      "checkbox",
    ) as HTMLInputElement[];
    const button = screen.getByRole("button", {
      name: "Record received artwork version",
    });
    expectAllControlsDisabled(rerenderedForm);
    expect(
      rerenderedCheckboxes.map((checkbox) => checkbox.checked),
    ).toEqual([true, true, false]);
    expect(
      (within(rerenderedForm).getByRole("combobox", {
        name: "Submission source",
      }) as HTMLSelectElement).value,
    ).toBe("staff_entered");
    expect(
      (within(rerenderedForm).getByRole("textbox", {
        name: "Notes (optional)",
      }) as HTMLTextAreaElement).value,
    ).toBe("Keep crop marks");
    expect(screen.getByText(result.message)).toBeTruthy();

    await user.click(button);
    fireEvent.submit(rerenderedForm);
    // jsdom does not synthesize implicit form submission from Enter on this
    // form's checkbox/select/textarea controls, so dispatch a second genuine
    // submit event to exercise the actual React form handler equivalently.
    fireEvent.submit(rerenderedForm);
    await act(async () => {
      await Promise.resolve();
    });

    expect(mocks.consume).toHaveBeenCalledTimes(1);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    expectAllControlsDisabled(rerenderedForm);
    expect(screen.getByText(result.message)).toBeTruthy();
  });

  it("locks a refresh-recommended failure, preserves values, and rejects every resubmission route", async () => {
    const user = userEvent.setup();
    mocks.consume.mockResolvedValue(staleFailure);
    renderForm();
    chooseValidValues([1, 3], "Preserve stale values");
    const form = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });
    const checkboxes = within(form).getAllByRole(
      "checkbox",
    ) as HTMLInputElement[];
    const source = within(form).getByRole("combobox", {
      name: "Submission source",
    }) as HTMLSelectElement;
    const notes = within(form).getByRole("textbox", {
      name: "Notes (optional)",
    }) as HTMLTextAreaElement;
    const beforeSubmit = {
      checked: checkboxes.map((checkbox) => checkbox.checked),
      source: source.value,
      notes: notes.value,
    };
    fireEvent.submit(form);

    expect(await screen.findByText(staleFailure.message)).toBeTruthy();
    expectAllControlsDisabled(form);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    expect({
      checked: checkboxes.map((checkbox) => checkbox.checked),
      source: source.value,
      notes: notes.value,
    }).toEqual(beforeSubmit);

    await user.click(
      screen.getByRole("button", {
        name: "Record received artwork version",
      }),
    );
    fireEvent.submit(form);
    // See the jsdom implicit-Enter limitation documented in the terminal
    // success/replay test above. This second real submit reaches onSubmit.
    fireEvent.submit(form);
    await act(async () => {
      await Promise.resolve();
    });

    expect(mocks.consume).toHaveBeenCalledTimes(1);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    expectAllControlsDisabled(form);
    expect(screen.getByText(staleFailure.message)).toBeTruthy();
    expect({
      checked: checkboxes.map((checkbox) => checkbox.checked),
      source: source.value,
      notes: notes.value,
    }).toEqual(beforeSubmit);
    expectIdentifiersAbsent(
      form,
      [placementId, ...intakes.map((intake) => intake.intakeId)],
    );
  });

  it("restores operation capability after a retryable failure", async () => {
    mocks.consume
      .mockResolvedValueOnce(genericFailure)
      .mockResolvedValueOnce(success);
    renderForm();
    chooseValidValues();
    const form = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });
    fireEvent.submit(form);

    expect(await screen.findByText(genericFailure.message)).toBeTruthy();
    expectAllControlsEnabled(form);
    expect(mocks.consume).toHaveBeenCalledTimes(1);
    expect(mocks.refresh).not.toHaveBeenCalled();

    fireEvent.submit(form);
    expect(await screen.findByText(success.message)).toBeTruthy();
    expect(mocks.consume).toHaveBeenCalledTimes(2);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
  });

  it("recovers from promise rejection, hides raw text, and succeeds on retry", async () => {
    mocks.consume
      .mockRejectedValueOnce(new Error("raw transport secret"))
      .mockResolvedValueOnce(success);
    renderForm();
    chooseValidValues([], "Preserved after rejection");
    fireEvent.click(screen.getByRole("checkbox", { name: /panel-1\.png/ }));
    fireEvent.click(screen.getByRole("checkbox", { name: /panel-2\.png/ }));
    const form = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });
    fireEvent.submit(form);

    expect(
      await screen.findByText("The artwork version could not be recorded."),
    ).toBeTruthy();
    expect(document.body.textContent).not.toContain("raw transport secret");
    expectAllControlsEnabled(form);
    expect(
      (screen.getByRole("textbox", {
        name: "Notes (optional)",
      }) as HTMLTextAreaElement).value,
    ).toBe("Preserved after rejection");
    expect(mocks.refresh).not.toHaveBeenCalled();

    fireEvent.submit(form);
    expect(await screen.findByText(success.message)).toBeTruthy();
    expect(mocks.consume).toHaveBeenCalledTimes(2);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
  });

  it("recovers from a synchronous action throw, preserves values, and succeeds on retry", async () => {
    mocks.consume
      .mockImplementationOnce(() => {
        throw new Error("raw synchronous action secret");
      })
      .mockResolvedValueOnce(success);
    renderForm();
    chooseValidValues([1, 3], "Preserved after synchronous throw");
    const form = screen.getByRole("form", {
      name: "Record received artwork version for Spring Mailer",
    });
    const checkboxes = within(form).getAllByRole(
      "checkbox",
    ) as HTMLInputElement[];
    const source = within(form).getByRole("combobox", {
      name: "Submission source",
    }) as HTMLSelectElement;
    const notes = within(form).getByRole("textbox", {
      name: "Notes (optional)",
    }) as HTMLTextAreaElement;

    fireEvent.submit(form);

    expect(
      await screen.findByText("The artwork version could not be recorded."),
    ).toBeTruthy();
    expect(document.body.textContent).not.toContain(
      "raw synchronous action secret",
    );
    expectAllControlsEnabled(form);
    expect(checkboxes.map((checkbox) => checkbox.checked)).toEqual([
      true,
      false,
      true,
    ]);
    expect(source.value).toBe("staff_entered");
    expect(notes.value).toBe("Preserved after synchronous throw");
    expect(mocks.refresh).not.toHaveBeenCalled();

    fireEvent.submit(form);
    expect(await screen.findByText(success.message)).toBeTruthy();
    expect(mocks.consume).toHaveBeenCalledTimes(2);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
  });
});
