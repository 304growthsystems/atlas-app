import { expect, test, type Locator, type Page } from "@playwright/test";

const OWNER_EMAIL = process.env.PLAYWRIGHT_LOCAL_OWNER_EMAIL ?? "owner@example.com";
const OWNER_PASSWORD = process.env.PLAYWRIGHT_LOCAL_OWNER_PASSWORD ?? "AtlasDev123!";
const FIRST_PNG = Buffer.from(
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl2ZQAAAABJRU5ErkJggg==",
  "base64",
);
const REVISED_PNG = Buffer.from(
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8zwAAAgEBAP+X2ioAAAAASUVORK5CYII=",
  "base64",
);

async function signIn(page: Page) {
  await page.goto("/login");
  await page.getByLabel("Email").fill(OWNER_EMAIL);
  await page.getByLabel("Password").fill(OWNER_PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

function artworkCard(page: Page, campaignName: string) {
  return page
    .getByRole("heading", { level: 3, name: campaignName, exact: true })
    .locator("xpath=ancestor::article[1]");
}

async function expectArtworkStatus(
  page: Page,
  campaignName: string,
  status: string,
) {
  await expect(
    artworkCard(page, campaignName).getByLabel(`Artwork status: ${status}`),
  ).toBeVisible();
}

async function openArtworkHistory(card: Locator) {
  const details = card.locator("details");
  if ((await details.getAttribute("open")) === null) {
    await details
      .getByText("Inspect package and version history", { exact: true })
      .click();
  }
  await expect(details.locator('section[aria-label="Current version"]')).toBeVisible();
  return details;
}

async function primaryActionGroupOutsideHistory(card: Locator, name: string) {
  const details = await openArtworkHistory(card);
  await expect(
    details.locator('section[aria-label="Immutable version history"]'),
  ).toBeVisible();
  await expect(details.getByRole("group", { name })).toHaveCount(0);

  const group = card.getByRole("group", { name });
  await expect(group).toBeVisible();
  return group;
}

async function uploadArtworkAsset({
  page,
  campaignName,
  filename,
  contents,
}: {
  page: Page;
  campaignName: string;
  filename: string;
  contents: Buffer;
}) {
  const card = artworkCard(page, campaignName);
  const form = card
    .getByRole("heading", {
      level: 4,
      name: `Upload artwork asset for ${campaignName}`,
    })
    .locator("xpath=ancestor::form[1]");

  await form.getByLabel("Asset role").fill("front_panel");
  await form.getByLabel("Artwork file").setInputFiles({
    name: filename,
    mimeType: "image/png",
    buffer: contents,
  });
  await form.getByRole("button", { name: "Upload artwork asset" }).click();
  await expect(form.getByRole("status")).toHaveText(
    "Artwork asset uploaded securely.",
  );
  await page.reload();
  await expect(artworkCard(page, campaignName).getByText(filename, { exact: true }).first()).toBeVisible();
}

async function recordArtworkVersion({
  page,
  campaignName,
  filename,
  submissionSource,
  notes,
  revised,
}: {
  page: Page;
  campaignName: string;
  filename: string;
  submissionSource: "advertiser_supplied" | "designer_created";
  notes: string;
  revised: boolean;
}) {
  const card = artworkCard(page, campaignName);
  const formTitle = revised
    ? `Submit revised artwork version for ${campaignName}`
    : `Record received artwork version for ${campaignName}`;
  const buttonName = revised
    ? "Submit revised artwork version"
    : "Record received artwork version";
  const form = card
    .getByRole("heading", { level: 4, name: formTitle })
    .locator("xpath=ancestor::form[1]");

  await form.getByRole("checkbox", { name: new RegExp(filename) }).check();
  await form.getByLabel("Submission source").selectOption(submissionSource);
  await form.getByLabel("Notes (optional)").fill(notes);
  const recordResponse = page.waitForResponse((response) => (
    response.request().method() === "POST"
    && new URL(response.url()).pathname === "/artwork"
  ));
  const successMessage = expect(form.getByRole("status"))
    .toHaveText("Artwork version recorded.");
  await form.getByRole("button", { name: buttonName }).click();
  expect((await recordResponse).ok()).toBe(true);
  await successMessage;
  await page.reload();
  await expectArtworkStatus(page, campaignName, "Received");
}

function definitionValue(scope: Locator, label: string) {
  return scope.getByText(label, { exact: true }).locator("..").locator("dd");
}

test("owner completes the paid Artwork journey with private immutable evidence", async ({
  page,
}) => {
  test.setTimeout(600_000);

  const suffix = `${Date.now()}-${process.pid}`;
  const advertiserName = `Artwork Dental ${suffix}`;
  const campaignName = `Artwork Postcard ${suffix}`;
  const firstFilename = `artwork-v1-${suffix}.png`;
  const revisedFilename = `artwork-v2-${suffix}.png`;
  const observedUploadLocators: string[] = [];
  let campaignUrl = "";

  page.on("request", (request) => {
    if (request.method() !== "POST") return;

    const pathname = new URL(request.url()).pathname;
    const marker = "/storage/v1/object/";
    const markerIndex = pathname.indexOf(marker);
    if (markerIndex === -1) return;

    observedUploadLocators.push(
      decodeURIComponent(pathname.slice(markerIndex + marker.length)),
    );
  });

  await test.step("confirm a fully paid sale through the real UI", async () => {
    await signIn(page);

    await page.goto("/advertisers/new");
    await page.getByLabel("Business name").fill(advertiserName);
    await page.getByLabel("Category").fill(`Dental ${suffix}`);
    await page.getByLabel("Primary contact name").fill("Alex Morgan");
    await page.getByLabel("Email").fill(`artwork-${suffix}@example.com`);
    await page.getByLabel("Phone").fill("555-0100");
    await page.getByLabel("Address line 1").fill("1 Main Street");
    await page.getByLabel("City").fill("Wheeling");
    await page.getByLabel("State").fill("WV");
    await page.getByLabel("Postal code").fill("26003");
    await page.getByRole("button", { name: "Create advertiser" }).click();
    await expect(page).toHaveURL(/\/advertisers\?created=1$/);

    await page.goto("/campaigns/new");
    await page.getByLabel("Campaign name").fill(campaignName);
    await page.getByLabel("Territory").fill("Ohio Valley");
    await page.getByLabel("Product type").fill("Postcard");
    await page.getByLabel("Mail or publication date").fill("2028-03-05");
    await page.getByLabel("Sales deadline").fill("2028-03-01");
    await page.getByLabel("Artwork deadline").fill("2028-03-02");
    await page.getByLabel("Proof deadline").fill("2028-03-03");
    await page.getByLabel("Print deadline").fill("2028-03-04");
    await page.getByLabel("Mailing quantity").fill("1000");
    await page.getByLabel("Estimated printing cost ($)").fill("20.00");
    await page.getByLabel("Estimated postage cost ($)").fill("30.00");
    await page.getByLabel("Number of campaign slots").fill("1");
    await page.getByLabel("Standard slot price ($)").fill("100.00");
    await page
      .getByRole("button", { name: "Create campaign and slots" })
      .click();
    await expect(page).toHaveURL(/\/campaigns\/[0-9a-f-]{36}$/i);
    campaignUrl = page.url();
    await expect(page.getByRole("heading", { level: 1, name: campaignName })).toBeVisible();

    const slotCard = page
      .getByRole("heading", { name: "Slot 1" })
      .locator("xpath=ancestor::article[1]");
    await slotCard.getByLabel("Advertiser").selectOption({ label: advertiserName });
    const reservationResponse = page.waitForResponse((response) => (
      response.request().method() === "POST"
      && new URL(response.url()).pathname === new URL(campaignUrl).pathname
    ));
    await slotCard.getByRole("button", { name: "Confirm reservation" }).click();
    expect((await reservationResponse).ok()).toBe(true);
    await page.reload();
    const reservedSlot = page
      .getByRole("heading", { name: "Slot 1" })
      .locator("xpath=ancestor::article[1]");
    await expect(reservedSlot.getByText("Placement:").locator("strong")).toHaveText(
      "reserved",
      { ignoreCase: true },
    );

    await page.goto("/payments");
    const placementRecord = page
      .getByRole("heading", {
        name: new RegExp(`${advertiserName}.*${campaignName}.*Slot 1`),
      })
      .locator("../..");
    await placementRecord
      .getByRole("button", { name: "Create payment requirement" })
      .click();
    await expect(placementRecord.getByRole("status")).toContainText(
      "Payment requirement established",
    );

    await page.reload();
    const receiptForm = page
      .getByRole("heading", { name: "Record payment receipt" })
      .locator("..");
    await receiptForm.getByLabel("Advertiser").selectOption({ label: advertiserName });
    await receiptForm.getByLabel("Gross amount").fill("100.00");
    await receiptForm.getByLabel("Currency").fill("USD");
    await receiptForm.getByLabel("Received date and time").fill("2026-08-17T12:00");
    await receiptForm.getByLabel("Payment method").selectOption("ach");
    await receiptForm.getByRole("button", { name: "Record payment receipt" }).click();
    await expect(receiptForm.getByRole("status")).toContainText(
      "Payment receipt recorded",
    );

    await page.reload();
    const receipt = page
      .getByRole("heading", { level: 3, name: advertiserName, exact: true })
      .locator("xpath=ancestor::article[1]");
    const clearanceForm = receipt
      .getByRole("heading", { name: "Clear payment receipt" })
      .locator("..");
    const clearedAtInput = clearanceForm.getByLabel("Cleared date and time");
    await expect(clearedAtInput).toBeEnabled();
    await clearedAtInput.fill("2026-08-17T12:30");
    await expect(clearedAtInput).toHaveValue("2026-08-17T12:30");
    await clearanceForm
      .getByRole("button", { name: "Record receipt clearance" })
      .click();
    await expect(clearanceForm.getByRole("status")).toContainText(
      "Payment receipt cleared",
    );

    await page.reload();
    const clearedReceipt = page
      .getByRole("heading", { level: 3, name: advertiserName, exact: true })
      .locator("xpath=ancestor::article[1]");
    const allocationForm = clearedReceipt
      .getByRole("heading", {
        name: "Allocate receipt to placement requirement",
      })
      .locator("..");
    await allocationForm
      .getByLabel("Placement requirement")
      .selectOption({ index: 1 });
    await allocationForm.getByLabel("Allocation amount").fill("100.00");
    await allocationForm.getByRole("button", { name: "Allocate payment" }).click();
    await expect(allocationForm.getByRole("status")).toContainText(
      "Payment allocated to the placement",
    );

    await page.reload();
    const satisfiedPlacement = page
      .getByRole("heading", {
        name: new RegExp(`${advertiserName}.*${campaignName}.*Slot 1`),
      })
      .locator("../..");
    await expect(
      satisfiedPlacement.getByText("Satisfied", { exact: true }),
    ).toBeVisible();

    await page.goto("/dashboard");
    const confirmationAttention = page
      .getByText("Placement confirmation required", { exact: true })
      .locator("xpath=ancestor::li[1]")
      .filter({ hasText: advertiserName });
    await expect(confirmationAttention.getByText(`Context: ${advertiserName}`)).toBeVisible();
    await expect(confirmationAttention.getByText("Next action: Confirm the placement")).toBeVisible();
    await expect(confirmationAttention.getByRole("link", { name: "View Campaign" })).toBeVisible();

    await page.goto("/payments");
    const confirmablePlacement = page
      .getByRole("heading", {
        name: new RegExp(`${advertiserName}.*${campaignName}.*Slot 1`),
      })
      .locator("../..");
    await confirmablePlacement.getByRole("button", { name: "Confirm Sale" }).click();
    await expect(page.getByText("Sale confirmed.", { exact: true })).toBeVisible();

    await page.goto("/dashboard");
    await expect(
      page.getByText("Placement confirmation required", { exact: true })
        .locator("xpath=ancestor::li[1]")
        .filter({ hasText: advertiserName }),
    ).toHaveCount(0);
  });

  await test.step(
    "preserve sale ownership and enter artwork collection",
    async () => {
      await page.goto(campaignUrl);
      const soldSlot = page
        .getByRole("heading", { name: "Slot 1" })
        .locator("xpath=ancestor::article[1]");

      await expect(soldSlot.getByText("sold", { exact: true })).toBeVisible();
      await expect(soldSlot.getByText("Placement:").locator("strong")).toHaveText(
        "confirmed",
        { ignoreCase: true },
      );
      await expect(soldSlot.getByText("Opportunity:").locator("strong")).toHaveText(
        "won",
        { ignoreCase: true },
      );
      await expect(soldSlot.getByText("Sale price:").locator("strong")).toHaveText(
        "$100.00",
      );
      const artworkCollectionForm = page
        .getByRole("button", { name: "Move to artwork collection" })
        .locator("xpath=ancestor::form[1]");
      const artworkCollectionResponse = page.waitForResponse((response) => (
        response.request().method() === "POST"
        && new URL(response.url()).pathname === new URL(campaignUrl).pathname
      ));
      await artworkCollectionForm
        .getByRole("button", { name: "Move to artwork collection" })
        .click();
      expect((await artworkCollectionResponse).ok()).toBe(true);
      await page.reload();
      await expect(
        page.getByRole("button", { name: "Move to proofing" }),
      ).toBeVisible();
    },
  );

  await test.step("request artwork and record immutable Version 1", async () => {
    await page.goto("/artwork");
    const card = artworkCard(page, campaignName);
    const requestForm = card
      .getByRole("button", { name: "Request artwork" })
      .locator("xpath=ancestor::form[1]");
    await requestForm
      .getByLabel("Requirement summary")
      .fill("One print-ready postcard front panel with offer and contact details.");
    await requestForm.getByLabel("Required asset count").fill("1");
    await requestForm.getByLabel("Due date and time").fill("2028-03-02T12:00");
    const artworkRequestResponse = page.waitForResponse((response) => (
      response.request().method() === "POST"
      && new URL(response.url()).pathname === "/artwork"
    ));
    await requestForm.getByRole("button", { name: "Request artwork" }).click();
    expect((await artworkRequestResponse).ok()).toBe(true);
    await page.reload();
    await expectArtworkStatus(page, campaignName, "Requested");

    await uploadArtworkAsset({
      page,
      campaignName,
      filename: firstFilename,
      contents: FIRST_PNG,
    });
    await expect.poll(() => observedUploadLocators.length).toBe(1);
    await recordArtworkVersion({
      page,
      campaignName,
      filename: firstFilename,
      submissionSource: "advertiser_supplied",
      notes: "Version 1 supplied by advertiser.",
      revised: false,
    });

    const history = await openArtworkHistory(artworkCard(page, campaignName));
    await expect(
      history.locator('section[aria-label="Current version"]').getByText("Version 1", {
        exact: true,
      }).first(),
    ).toBeVisible();
    await expect(history.getByText(firstFilename).first()).toBeVisible();

    await page.goto("/dashboard");
    const reviewAttention = page
      .getByText("Artwork review required", { exact: true })
      .locator("xpath=ancestor::li[1]")
      .filter({ hasText: advertiserName });
    await expect(reviewAttention.getByText(`Context: ${advertiserName}`)).toBeVisible();
    await expect(reviewAttention.getByText("Next action: Review the current artwork")).toBeVisible();
    await expect(reviewAttention.getByRole("link", { name: "Open Artwork" })).toBeVisible();

    await page.goto("/artwork");
  });

  await test.step("request a revision and record immutable Version 2", async () => {
    const card = artworkCard(page, campaignName);
    const review = await primaryActionGroupOutsideHistory(
      card,
      "Review current artwork",
    );
    await review
      .getByLabel("Review notes")
      .fill("Replace the first offer with the approved summer offer.");
    await review.getByRole("button", { name: "Request revision" }).click();
    await expect(review.getByRole("status")).toHaveText("Artwork revision was requested.");
    await page.reload();
    await expectArtworkStatus(page, campaignName, "Revision required");

    await page.goto("/dashboard");
    await expect(
      page.getByText("Artwork review required", { exact: true })
        .locator("xpath=ancestor::li[1]")
        .filter({ hasText: advertiserName }),
    ).toHaveCount(0);
    await page.goto("/artwork");

    await uploadArtworkAsset({
      page,
      campaignName,
      filename: revisedFilename,
      contents: REVISED_PNG,
    });
    await expect.poll(() => observedUploadLocators.length).toBe(2);
    await recordArtworkVersion({
      page,
      campaignName,
      filename: revisedFilename,
      submissionSource: "designer_created",
      notes: "Version 2 contains the requested summer offer.",
      revised: true,
    });

    const history = await openArtworkHistory(artworkCard(page, campaignName));
    const immutableHistory = history.locator(
      'section[aria-label="Immutable version history"]',
    );
    const firstVersion = immutableHistory
      .getByRole("heading", { level: 5, name: "Version 1" })
      .locator("xpath=ancestor::article[1]");
    const secondVersion = immutableHistory
      .getByRole("heading", { level: 5, name: "Version 2" })
      .locator("xpath=ancestor::article[1]");

    await expect(firstVersion.getByText("Historical", { exact: true })).toBeVisible();
    await expect(firstVersion.getByText(firstFilename).first()).toBeVisible();
    await expect(
      firstVersion.getByText("Version 1 supplied by advertiser.", { exact: true }),
    ).toBeVisible();
    await expect(secondVersion.getByText("Current", { exact: true })).toBeVisible();
    await expect(secondVersion.getByText(revisedFilename).first()).toBeVisible();

    await page.goto("/dashboard");
    const revisedReviewAttention = page
      .getByText("Artwork review required", { exact: true })
      .locator("xpath=ancestor::li[1]")
      .filter({ hasText: advertiserName });
    await expect(revisedReviewAttention.getByText(`Context: ${advertiserName}`)).toBeVisible();
    await page.goto("/artwork");
  });

  await test.step("enter proofing, approve Version 2, and release it print ready", async () => {
    await page.goto(campaignUrl);
    const proofingResponse = page.waitForResponse((response) => (
      response.request().method() === "POST"
      && new URL(response.url()).pathname === new URL(campaignUrl).pathname
    ));
    await page.getByRole("button", { name: "Move to proofing" }).click();
    expect((await proofingResponse).ok()).toBe(true);
    await page.reload();
    await expect(
      page.getByText("Status", { exact: true }).locator("..").getByText("proofing", {
        exact: true,
      }),
    ).toBeVisible();

    await page.goto("/artwork");
    let card = artworkCard(page, campaignName);
    const review = await primaryActionGroupOutsideHistory(
      card,
      "Review current artwork",
    );
    await review
      .getByLabel("Review notes")
      .fill("Version 2 matches the approved offer and print specification.");
    await review.getByRole("button", { name: "Approve current version" }).click();
    await expect(review.getByRole("status")).toHaveText("Artwork was approved.");
    await page.reload();
    await expectArtworkStatus(page, campaignName, "Approved");

    await page.goto("/dashboard");
    const releaseAttention = page
      .getByText("Artwork print release required", { exact: true })
      .locator("xpath=ancestor::li[1]")
      .filter({ hasText: advertiserName });
    await expect(releaseAttention.getByText(`Context: ${advertiserName}`)).toBeVisible();
    await expect(releaseAttention.getByText("Next action: Release approved artwork for print")).toBeVisible();
    await expect(releaseAttention.getByRole("link", { name: "Open Artwork" })).toBeVisible();
    await expect(
      page.getByText("Artwork review required", { exact: true })
        .locator("xpath=ancestor::li[1]")
        .filter({ hasText: advertiserName }),
    ).toHaveCount(0);

    await page.goto("/artwork");
    card = artworkCard(page, campaignName);
    const release = await primaryActionGroupOutsideHistory(
      card,
      "Release current artwork for printing",
    );
    await release
      .getByRole("button", { name: "Mark current version print ready" })
      .click();
    await expect(release.getByRole("status")).toHaveText(
      "Artwork was released as print ready.",
    );
    await page.reload();
    await expectArtworkStatus(page, campaignName, "Print ready");

    await page.goto("/dashboard");
    await expect(
      page.getByText("Artwork print release required", { exact: true })
        .locator("xpath=ancestor::li[1]")
        .filter({ hasText: advertiserName }),
    ).toHaveCount(0);
    await expect(page.getByRole("heading", { name: "Progress / Handled Evidence" })).toBeVisible();
    await expect(page.getByText("Artwork print-ready placements", { exact: true })).toBeVisible();

    await page.goto("/artwork");
  });

  await test.step("retain immutable history and redact every private locator", async () => {
    await page.reload();
    const history = await openArtworkHistory(artworkCard(page, campaignName));
    const immutableHistory = history.locator(
      'section[aria-label="Immutable version history"]',
    );
    const firstVersion = immutableHistory
      .getByRole("heading", { level: 5, name: "Version 1" })
      .locator("xpath=ancestor::article[1]");
    const secondVersion = immutableHistory
      .getByRole("heading", { level: 5, name: "Version 2" })
      .locator("xpath=ancestor::article[1]");

    await expect(firstVersion.getByText("Historical", { exact: true })).toBeVisible();
    await expect(firstVersion.getByText(firstFilename).first()).toBeVisible();
    await expect(secondVersion.getByText("Current", { exact: true })).toBeVisible();
    await expect(secondVersion.getByText(revisedFilename).first()).toBeVisible();
    expect(new Set(observedUploadLocators).size).toBe(2);
    for (const locator of observedUploadLocators) {
      expect(locator).toMatch(
        /^artwork-assets\/organizations\/[0-9a-f-]{36}\/artwork-intakes\/[0-9a-f-]{36}$/i,
      );
    }

    const secureAccess = history.getByRole("group", {
      name: `Secure access for ${revisedFilename}`,
    });
    const popupPromise = page.waitForEvent("popup");
    await secureAccess
      .getByRole("button", { name: `View ${revisedFilename} securely` })
      .click();
    const popup = await popupPromise;
    await expect.poll(() => popup.url()).toContain("/storage/v1/object/sign/");
    const signedUrl = popup.url();
    await popup.close();
    await expect(secureAccess.getByRole("status")).toHaveText(
      "Secure artwork link opened.",
    );

    const browserExposure = await page.evaluate(() => ({
      html: document.body.innerHTML,
      attributes: [...document.querySelectorAll("*")].flatMap((element) =>
        [...element.attributes].map((attribute) => attribute.value),
      ).join("\n"),
      localStorage: JSON.stringify({ ...localStorage }),
      sessionStorage: JSON.stringify({ ...sessionStorage }),
      text: document.body.innerText,
    }));
    const exposedBrowserState = Object.values(browserExposure).join("\n");
    for (const sensitiveValue of [...observedUploadLocators, signedUrl]) {
      expect(exposedBrowserState).not.toContain(sensitiveValue);
      expect(exposedBrowserState).not.toContain(encodeURI(sensitiveValue));
    }
    await expect(
      page.locator('a[href*="/storage/v1/object/"]'),
    ).toHaveCount(0);
  });

  await test.step("prove campaign readiness and paid-sale integrity", async () => {
    await page.goto(campaignUrl);
    const readiness = page
      .getByRole("heading", { level: 2, name: "Production Readiness" })
      .locator("xpath=ancestor::section[1]");
    const artworkReadiness = readiness
      .getByRole("heading", { level: 3, name: "Artwork" })
      .locator("xpath=ancestor::article[1]");
    const financialReadiness = readiness
      .getByRole("heading", { level: 3, name: "Financial requirements" })
      .locator("xpath=ancestor::article[1]");
    const overallReadiness = readiness
      .getByRole("heading", { level: 3, name: "Overall readiness" })
      .locator("xpath=ancestor::article[1]");

    await expect(artworkReadiness.getByText("Ready", { exact: true })).toBeVisible();
    await expect(definitionValue(artworkReadiness, "Artwork-ready Placements")).toHaveText("1");
    await expect(
      financialReadiness.getByText("Ready", { exact: true }).first(),
    ).toBeVisible();
    await expect(
      definitionValue(financialReadiness, "Financially ready Placements"),
    ).toHaveText("1");
    await expect(
      overallReadiness.getByText("Ready for production", { exact: true }),
    ).toBeVisible();
    await expect(
      page.getByRole("button", { name: "Release campaign to production" }),
    ).toBeVisible();

    const soldSlot = page
      .getByRole("heading", { name: "Slot 1" })
      .locator("xpath=ancestor::article[1]");
    await expect(soldSlot.getByText("sold", { exact: true })).toBeVisible();
    await expect(soldSlot.getByText("Placement:").locator("strong")).toHaveText(
      "confirmed",
      { ignoreCase: true },
    );
    await expect(soldSlot.getByText("Opportunity:").locator("strong")).toHaveText(
      "won",
      { ignoreCase: true },
    );
    await expect(soldSlot.getByText("Sale price:").locator("strong")).toHaveText(
      "$100.00",
    );

    await page.goto("/payments");
    const paidPlacement = page
      .getByRole("heading", {
        name: new RegExp(`${advertiserName}.*${campaignName}.*Slot 1`),
      })
      .locator("../..");
    await expect(paidPlacement.getByText("Satisfied", { exact: true })).toBeVisible();
    await expect(definitionValue(paidPlacement, "Required amount")).toHaveText(
      "USD 100.00",
    );
    await expect(definitionValue(paidPlacement, "Net cleared")).toHaveText(
      "USD 100.00",
    );
    await expect(definitionValue(paidPlacement, "Reversals")).toHaveText(
      "USD 0.00",
    );
    await expect(
      paidPlacement
        .locator("p")
        .filter({ hasText: "Placement status:" })
        .locator("span"),
    ).toHaveText("confirmed");
    await expect(
      paidPlacement.getByRole("heading", { name: "Waive full payment requirement" }),
    ).toHaveCount(0);
    await expect(
      paidPlacement.getByRole("button", { name: "Confirm Sale" }),
    ).toHaveCount(0);
  });

  await test.step("release and create the immutable production package from Command Center", async () => {
    await page.goto(campaignUrl);
    const productionReleaseForm = page
      .getByRole("button", { name: "Release campaign to production" })
      .locator("xpath=ancestor::form[1]");
    await productionReleaseForm
      .getByRole("button", { name: "Release campaign to production" })
      .click();
    await expect(productionReleaseForm.getByRole("status")).toHaveText(
      "Campaign released and is ready for print.",
    );
    await page.reload();
    await expect(
      page.getByText("Status", { exact: true }).locator("..").getByText(
        "ready for print",
        { exact: true },
      ),
    ).toBeVisible();

    const campaignPath = new URL(campaignUrl).pathname;
    await page.goto("/dashboard");
    const packageAttention = page
      .getByText("Production package required", { exact: true })
      .locator("xpath=ancestor::li[1]")
      .filter({ hasText: campaignName });
    const packageLink = packageAttention.getByRole("link", { name: "View Campaign" });
    await expect(packageLink).toHaveAttribute("href", `${campaignPath}#production-package`);
    await packageLink.click();
    await expect(page).toHaveURL(new RegExp(`${campaignPath}#production-package$`));

    const packageForm = page
      .getByRole("heading", { level: 3, name: "Create production package" })
      .locator("xpath=ancestor::section[1]");
    await packageForm.getByLabel("Finished width").fill("6.25");
    await packageForm.getByLabel("Finished height").fill("9");
    await packageForm.getByLabel("Unit").selectOption("in");
    await packageForm.getByLabel("Bleed").fill("0.125");
    await packageForm.getByLabel("Safe margin").fill("0.25");
    await packageForm.getByLabel("Printed sides").fill("2");
    await packageForm.getByLabel("Color mode").fill("CMYK");
    await packageForm.getByLabel("Minimum resolution DPI").fill("300");
    await packageForm.getByLabel("Stock/substrate").fill("100# Gloss Cover");
    await packageForm.getByLabel("Finish/coating").fill("Aqueous");
    await packageForm.getByLabel("Printer-facing production notes").fill(
      "Use the approved print-ready Artwork and preserve trim alignment.",
    );
    await packageForm.getByRole("button", { name: "Create production package" }).click();
    await expect(packageForm.getByRole("status")).toHaveText(
      "Production package created successfully.",
    );
    await page.reload();

    await expect(page.getByRole("heading", { level: 3, name: "Package summary" })).toBeVisible();
    await expect(page.getByText("Integrity verified", { exact: true })).toBeVisible();
    await expect(page.getByText("6.25 x 9 in", { exact: true })).toBeVisible();
    await expect(page.getByText("CMYK, 300 DPI", { exact: true })).toBeVisible();
    await expect(page.getByRole("link", { name: "Download production manifest" })).toHaveAttribute(
      "href",
      `${campaignPath}/production-package/manifest`,
    );
    await expect(page.getByRole("link", { name: "Download asset 1.1" })).toBeVisible();

    await page.goto("/dashboard");
    await expect(
      page.getByText("Production package required", { exact: true })
        .locator("xpath=ancestor::li[1]")
        .filter({ hasText: campaignName }),
    ).toHaveCount(0);
    const printerAttention = page
      .getByText("Printer submission required", { exact: true })
      .locator("xpath=ancestor::li[1]")
      .filter({ hasText: campaignName });
    const printerLink = printerAttention.getByRole("link", { name: "View Campaign" });
    await expect(printerLink).toHaveAttribute("href", `${campaignPath}#printer-submission`);
    await printerLink.click();
    await expect(page).toHaveURL(new RegExp(`${campaignPath}#printer-submission$`));
  });

  await test.step("record the printer handoff and retain safe operator evidence", async () => {
    const printerForm = page
      .getByRole("heading", { level: 3, name: "Submit campaign to printer" })
      .locator("xpath=ancestor::section[1]");
    await printerForm.getByLabel("Printer name").fill("Atlas Regional Print");
    await printerForm.getByLabel("Submission method").selectOption("printer_portal");
    await printerForm.getByLabel("External printer/job reference").fill("ATLAS-JOB-42");
    await printerForm.getByRole("button", { name: "Submit to printer" }).click();
    await expect(printerForm.getByRole("status")).toHaveText(
      "Campaign submitted to printer successfully.",
    );
    await page.reload();

    const evidence = page
      .getByRole("heading", { level: 3, name: "Printer submission recorded" })
      .locator("xpath=ancestor::article[1]");
    await expect(evidence.getByText("Atlas Regional Print", { exact: true })).toBeVisible();
    await expect(evidence.getByText("printer portal", { exact: true })).toBeVisible();
    await expect(evidence.getByText("ATLAS-JOB-42", { exact: true })).toBeVisible();
    await expect(
      page.getByText("Status", { exact: true }).locator("..").getByText(
        "sent to printer",
        { exact: true },
      ),
    ).toBeVisible();
    await expect(page.getByRole("button", { name: "Submit to printer" })).toHaveCount(0);

    await page.goto("/dashboard");
    await expect(
      page.getByText("Printer submission required", { exact: true })
        .locator("xpath=ancestor::li[1]")
        .filter({ hasText: campaignName }),
    ).toHaveCount(0);
    await expect(page.getByText("Printer handoffs recorded", { exact: true })).toBeVisible();
  });

  await test.step("record real-world fulfillment and complete the campaign", async () => {
    const campaignPath = new URL(campaignUrl).pathname;
    await page.goto(`${campaignPath}#production-closeout`);
    const fulfillmentForm = page
      .getByRole("heading", { level: 3, name: "Record mailing or publication" })
      .locator("xpath=ancestor::section[1]");
    await fulfillmentForm.getByLabel("Fulfillment type").selectOption("mailed");
    await page.waitForTimeout(2_000);
    const localNow = await page.evaluate(() => {
      const date = new Date(Date.now() - 1_000);
      const pad = (value: number) => String(value).padStart(2, "0");
      return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}:${pad(date.getSeconds())}`;
    });
    await fulfillmentForm.getByLabel("Actual fulfillment date and time").fill(localNow);
    await fulfillmentForm.getByLabel("Actual quantity (optional)").fill("1000");
    await fulfillmentForm.getByLabel("Confirmation source").fill("Mail-house manifest");
    await fulfillmentForm.getByLabel("Evidence reference").fill("ATLAS-DROP-42");
    await fulfillmentForm.getByLabel("Schedule or quantity discrepancy note").fill(
      "Acceptance test records the actual mail drop before the planned publication date.",
    );
    await fulfillmentForm.getByRole("button", { name: "Record fulfillment evidence" }).click();
    await expect(fulfillmentForm.getByRole("status")).toHaveText(
      "Fulfillment evidence recorded.",
    );
    await page.reload();

    await expect(
      page.getByRole("heading", { level: 3, name: /mailed evidence recorded/i }),
    ).toBeVisible();
    await expect(page.getByText("ATLAS-DROP-42", { exact: true })).toBeVisible();
    await expect(
      page.locator("#production-closeout").getByText("mailed or published", { exact: true }),
    ).toBeVisible();

    await page.goto("/dashboard");
    const completionAttention = page
      .getByText("Campaign closeout required", { exact: true })
      .locator("xpath=ancestor::li[1]")
      .filter({ hasText: campaignName });
    const completionLink = completionAttention.getByRole("link", { name: "View Campaign" });
    await expect(completionLink).toHaveAttribute("href", `${campaignPath}#production-closeout`);
    await completionLink.click();

    const closeoutForm = page
      .getByRole("button", { name: "Complete campaign" })
      .locator("xpath=ancestor::form[1]");
    await closeoutForm.getByRole("button", { name: "Complete campaign" }).click();
    await expect(closeoutForm.getByRole("status")).toHaveText("Campaign completed.");
    await page.reload();
    await expect(page.getByRole("heading", { level: 3, name: "Campaign closeout complete" })).toBeVisible();
    await expect(page.getByText("ATLAS-DROP-42", { exact: true })).toBeVisible();
    await expect(
      page.locator("#production-closeout").getByText("completed", { exact: true }),
    ).toBeVisible();
    await page.goto("/dashboard");
    await expect(
      page.getByText("Campaign closeout required", { exact: true })
        .locator("xpath=ancestor::li[1]")
        .filter({ hasText: campaignName }),
    ).toHaveCount(0);

    const renewalAttention = page
      .getByText("Renewal follow-up available", { exact: true })
      .locator("xpath=ancestor::li[1]")
      .filter({ hasText: advertiserName });
    await expect(renewalAttention.getByText(`Context: ${advertiserName}`)).toBeVisible();
    await expect(renewalAttention.getByText("Next action: Start renewal follow-up")).toBeVisible();
    const renewalLink = renewalAttention.getByRole("link", { name: "Open Pipeline" });
    await expect(renewalLink).toHaveAttribute(
      "href",
      /^\/pipeline\?focus=ccn1_[0-9a-f]{64}$/,
    );
    await expect(renewalLink).not.toHaveAttribute("href", new RegExp(campaignPath));
    await renewalLink.click();
    await expect(page).toHaveURL(/\/pipeline\?focus=ccn1_[0-9a-f]{64}$/);

    const candidateCard = page
      .getByRole("heading", { level: 3, name: advertiserName, exact: true })
      .locator("xpath=ancestor::li[1]");
    await expect(candidateCard.getByText("Opened from Command Center", { exact: true })).toBeVisible();
    await expect(candidateCard.getByText(`Prior Campaign: ${campaignName}`, { exact: true })).toBeVisible();
    const renewalForm = candidateCard
      .getByRole("button", { name: "Start renewal follow-up" })
      .locator("xpath=ancestor::form[1]");
    const followUpOn = await page.evaluate(() => {
      const date = new Date();
      date.setDate(date.getDate() + 7);
      const pad = (value: number) => String(value).padStart(2, "0");
      return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
    });
    await renewalForm.getByLabel("Next follow-up date").fill(followUpOn);
    await renewalForm.getByRole("button", { name: "Start renewal follow-up" }).click();
    await expect(renewalForm.getByRole("status")).toHaveText("Renewal follow-up started.");
    await page.reload();

    const activeRenewal = page
      .getByText(advertiserName, { exact: true })
      .locator("xpath=ancestor::li[1]");
    await expect(activeRenewal.getByText("Renewal Due", { exact: true })).toBeVisible();
    await expect(activeRenewal.getByText(campaignName, { exact: true })).toBeVisible();
    await expect(page.getByRole("heading", { level: 3, name: advertiserName })).toHaveCount(0);

    await page.goto("/dashboard");
    await expect(
      page.getByText("Renewal follow-up available", { exact: true })
        .locator("xpath=ancestor::li[1]")
        .filter({ hasText: advertiserName }),
    ).toHaveCount(0);

    await page.goto("/payments");
    const completedAllocation = page
      .getByRole("heading", {
        level: 3,
        name: new RegExp(`${advertiserName}.*${campaignName}.*Slot 1`),
      })
      .locator("xpath=ancestor::article[1]");
    const reversalForm = completedAllocation
      .getByRole("heading", { name: "Record allocation reversal evidence" })
      .locator("xpath=ancestor::form[1]");
    await reversalForm.getByLabel("Reversal type").selectOption("refund");
    await reversalForm.getByLabel("Reversal amount").fill("1.00");
    await reversalForm.getByLabel("Effective date and time").fill("2026-08-18T12:00");
    await reversalForm.getByLabel("Reason").fill("Post-completion receivable acceptance proof");
    await reversalForm.getByRole("button", { name: "Record reversal" }).click();
    await expect(reversalForm.getByRole("status")).toContainText("Payment reversal recorded");

    await page.reload();
    const collectiblePlacement = page
      .getByRole("heading", {
        name: new RegExp(`${advertiserName}.*${campaignName}.*Slot 1`),
      })
      .locator("../..");
    await expect(
      collectiblePlacement.getByText("Partially satisfied", { exact: true }),
    ).toBeVisible();
    await expect(definitionValue(collectiblePlacement, "Net cleared")).toHaveText("USD 99.00");
    await expect(definitionValue(collectiblePlacement, "Reversals")).toHaveText("USD 1.00");
    await expect(
      collectiblePlacement.locator("p").filter({ hasText: "Placement status:" }).locator("span"),
    ).toHaveText("completed");
    await expect(definitionValue(completedAllocation, "Remaining reversible")).toHaveText(
      "USD 99.00",
    );

    await page.goto("/dashboard");
    await expect(
      page.getByText("Campaign closeout required", { exact: true })
        .locator("xpath=ancestor::li[1]")
        .filter({ hasText: campaignName }),
    ).toHaveCount(0);
    await expect(
      page.getByText("Renewal follow-up available", { exact: true })
        .locator("xpath=ancestor::li[1]")
        .filter({ hasText: advertiserName }),
    ).toHaveCount(0);
  });
});
