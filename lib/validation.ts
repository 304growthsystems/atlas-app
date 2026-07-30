import { z } from "zod";

import {
  artworkSubmissionSources,
  browserArtworkMimeTypes,
} from "@/lib/domain/artwork";
import { artworkAssetAccessModes } from "@/lib/artwork-asset-access";

import { dollarsToCents } from "@/lib/money";

const optionalText = z.string().trim().max(200).optional().default("");

const authEmail = z
  .string()
  .trim()
  .max(320, "Email is too long.")
  .pipe(z.email("Enter a valid email."));

const authPassword = z
  .string()
  .min(1, "Password is required.")
  .min(8, "Password must be at least 8 characters.")
  .max(128, "Password is too long.");

export const loginSchema = z.object({
  email: authEmail,
  password: authPassword,
});

export const signupSchema = z.object({
  email: authEmail,
  password: authPassword,
});

export function codePointLength(value: string): number {
  return Array.from(value).length;
}

export function isValidAdvertiserEmail(value: string): boolean {
  const email = value.trim();

  if (codePointLength(email) > 254 || /\s/.test(email)) {
    return false;
  }

  const separator = email.indexOf("@");

  if (separator <= 0 || separator !== email.lastIndexOf("@")) {
    return false;
  }

  const local = email.slice(0, separator);
  const domain = email.slice(separator + 1);

  if (
    codePointLength(local) < 1 ||
    codePointLength(local) > 64 ||
    codePointLength(domain) < 1 ||
    codePointLength(domain) > 253
  ) {
    return false;
  }

  if (
    local.startsWith(".") ||
    local.endsWith(".") ||
    local.includes("..")
  ) {
    return false;
  }

  const labels = domain.split(".");

  return (
    labels.length >= 2 &&
    labels.every(
      (label) =>
        codePointLength(label) >= 1 &&
        codePointLength(label) <= 63 &&
        /^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?$/.test(label),
    )
  );
}

const advertiserEmail = z
  .string()
  .transform((value) => value.trim())
  .refine(
    (value) => value === "" || isValidAdvertiserEmail(value),
    "Enter a valid email.",
  );

export const advertiserSchema = z.object({
  businessName: z
    .string()
    .trim()
    .min(1, "Business name is required.")
    .max(160),

  category: z
    .string()
    .trim()
    .min(1, "Category is required.")
    .max(80),

  contactName: z.string().trim().min(1).max(160),

  email: advertiserEmail,

  phone: z.string().trim().max(40),

  addressLine1: z.string().trim().min(1).max(200),

  addressLine2: optionalText,

  city: z.string().trim().min(1).max(100),

  state: z.string().trim().min(1).max(100),

  postalCode: z.string().trim().min(1).max(20),
});

const canonicalDate = z.iso.date();

const canonicalInteger = (minimum: number, maximum: number) =>
  z
    .string()
    .regex(
      /^(0|[1-9]\d*)$/,
      "Enter a whole number using digits only.",
    )
    .transform(Number)
    .pipe(z.number().int().min(minimum).max(maximum));

function money(value: string, context: z.RefinementCtx) {
  try {
    return dollarsToCents(value);
  } catch (error) {
    context.addIssue({
      code: "custom",
      message:
        error instanceof Error
          ? error.message
          : "Enter a valid dollar amount.",
    });

    return z.NEVER;
  }
}

export const campaignSchema = z
  .object({
    name: z
      .string()
      .trim()
      .min(1, "Campaign name is required.")
      .max(160),

    territory: z
      .string()
      .trim()
      .min(1, "Territory is required.")
      .max(160),

    productType: z
      .string()
      .trim()
      .min(1, "Product type is required.")
      .max(100),

    publicationDate: canonicalDate,
    salesDeadline: canonicalDate,
    artworkDeadline: canonicalDate,
    proofDeadline: canonicalDate,
    printDeadline: canonicalDate,

    mailingQuantity: canonicalInteger(0, 10_000_000),

    slotCount: canonicalInteger(1, 500),

    estimatedPrintingCost: z
      .string()
      .transform((value, context) => money(value, context))
      .pipe(
        z
          .number()
          .int()
          .min(0)
          .max(100_000_000_000),
      ),

    estimatedPostageCost: z
      .string()
      .transform((value, context) => money(value, context))
      .pipe(
        z
          .number()
          .int()
          .min(0)
          .max(100_000_000_000),
      ),

    standardSlotPrice: z
      .string()
      .transform((value, context) => money(value, context))
      .pipe(
        z
          .number()
          .int()
          .min(0)
          .max(100_000_000_000),
      ),

    categoryExclusivity: z.boolean(),
  })
  .superRefine((values, context) => {
    const dates = [
      ["salesDeadline", values.salesDeadline],
      ["artworkDeadline", values.artworkDeadline],
      ["proofDeadline", values.proofDeadline],
      ["printDeadline", values.printDeadline],
      ["publicationDate", values.publicationDate],
    ] as const;

    dates.slice(1).forEach(([field, value], index) => {
      const previousValue = dates[index][1];

      if (value < previousValue) {
        context.addIssue({
          code: "custom",
          path: [field],
          message:
            "Dates must follow sales, artwork, proof, print, then publication order.",
        });
      }
    });
  });

export const reservationSchema = z.object({
  slotId: z.uuid(),
  advertiserId: z.uuid(),

  salePrice: z
    .string()
    .transform((value, context) => money(value, context)),
});

export const cancellationSchema = z.object({
  placementId: z.uuid(),

  reason: z
    .string()
    .trim()
    .min(1, "A cancellation reason is required.")
    .max(500, "Cancellation reason must be 500 characters or fewer."),
});

/**
 * Advertiser record statuses.
 *
 * These are separate from Campaign statuses. Combining the two schemas caused
 * advertiser archive and restore requests to be rejected before reaching the
 * database.
 */
export const advertiserStatuses = [
  "active",
  "archived",
] as const;

export const advertiserStatusSchema = z.object({
  id: z.uuid(),

  status: z.enum(advertiserStatuses, {
    message: "Select a supported advertiser status.",
  }),
});

/**
 * Campaign lifecycle statuses.
 */
export const campaignStatuses = [
  "draft",
  "selling",
  "artwork_collection",
  "proofing",
  "ready_for_print",
  "sent_to_printer",
  "mailed_or_published",
  "completed",
  "canceled",
] as const;

export const campaignStatusSchema = z.object({
  id: z.uuid(),

  status: z.enum(campaignStatuses, {
    message: "Select a supported campaign status.",
  }),
});

// Backward-compatible name used by existing campaign validation tests.
export const statusSchema = campaignStatusSchema;

export const artworkStatuses = [
  "not_requested",
  "requested",
  "received",
  "revision_required",
  "approved",
  "print_ready",
] as const;

export const artworkStatusSchema = z.object({
  placementId: z.uuid(),
  status: z.enum(artworkStatuses, {
    message: "Select a supported artwork status.",
  }),
});

export const artworkAssetRoleSchema = z
  .string()
  .regex(
    /^[a-z][a-z0-9_]{0,79}$/,
    "Enter a valid artwork asset role.",
  );

export const artworkOriginalFilenameSchema = z
  .string()
  .trim()
  .min(1, "Select a file with a valid name.")
  .max(255, "The filename must be 255 characters or fewer.")
  .refine(
    (value) => !value.includes("/") && !value.includes("\\"),
    "Select a file with a valid name.",
  );

export const artworkAssetUploadReservationSchema = z
  .object({
    placementId: z.uuid("Select a valid artwork placement."),
    assetRole: artworkAssetRoleSchema,
    originalFilename: artworkOriginalFilenameSchema,
    expectedMimeType: z.enum(browserArtworkMimeTypes, {
      message: "Select a PNG, JPEG, WebP, or PDF file.",
    }),
    expectedByteSize: z
      .number({
        error: "The selected file size is invalid.",
      })
      .int("The selected file size must be a whole number.")
      .min(1, "The selected file is empty.")
      .max(104857600, "The selected file must be 100 MiB or smaller."),
  })
  .strict();

export const artworkAssetIntakeLocatorSchema = z
  .object({
    intakeId: z.uuid("The artwork upload reference is invalid."),
  })
  .strict();

export const artworkAssetAccessSchema = z
  .object({
    placementId: z.uuid("Select a valid artwork placement."),
    artworkAssetId: z.uuid("Select a valid artwork asset."),
    accessMode: z.enum(artworkAssetAccessModes, {
      message: "Select a supported artwork access mode.",
    }),
  })
  .strict();

const artworkConsumptionNotesSchema = z.preprocess(
  (value) =>
    typeof value === "string" && value.trim().length === 0
      ? null
      : value,
  z
    .string({
      error: "Notes must be text.",
    })
    .trim()
    .min(1, "Notes cannot be blank.")
    .max(2000, "Notes must be 2000 characters or fewer.")
    .nullish()
    .transform((value) => value ?? null),
);

export const artworkIntakeConsumptionSchema = z
  .object({
    placementId: z.uuid("Select a valid artwork placement."),
    intakeIds: z
      .array(z.uuid("Select a valid uploaded asset."))
      .min(1, "Select at least one uploaded asset.")
      .max(50, "Select no more than 50 uploaded assets."),
    submissionSource: z.enum(artworkSubmissionSources, {
      message: "Select a submission source.",
    }),
    notes: artworkConsumptionNotesSchema,
  })
  .strict()
  .superRefine((value, context) => {
    const seen = new Set<string>();

    value.intakeIds.forEach((intakeId, index) => {
      if (seen.has(intakeId)) {
        context.addIssue({
          code: "custom",
          path: ["intakeIds", index],
          message: "Select each uploaded asset only once.",
        });
      }

      seen.add(intakeId);
    });
  });

export const artworkReviewSchema = z
  .object({
    placementId: z.uuid("Select a valid artwork placement."),
    expectedVersionId: z.uuid("Select a valid artwork version."),
    decision: z.enum(["request_revision", "approve"], {
      message: "Select a supported artwork review decision.",
    }),
    notes: z.union([
      z
        .string({
          error: "Review notes must be text.",
        })
        .refine(
          (value) => codePointLength(value) <= 10_000,
          "Review notes are too long.",
        ),
      z.null(),
    ]),
  })
  .strict();

export const artworkReviewResultSchema = z.object({
  review_decision_id: z.uuid(),
  artwork_version_id: z.uuid(),
  decision: z.enum(["request_revision", "approve"]),
  artwork_status: z.enum(["revision_required", "approved"]),
  replayed: z.boolean(),
});

export const artworkPrintReadyReleaseSchema = z
  .object({
    placementId: z.uuid("Select a valid artwork placement."),
    expectedVersionId: z.uuid("Select a valid artwork version."),
  })
  .strict();

export const artworkPrintReadyReleaseResultSchema = z
  .object({
    print_ready_release_id: z.uuid(),
    artwork_version_id: z.uuid(),
    artwork_status: z.literal("print_ready"),
    replayed: z.boolean(),
  })
  .strict();

export const artworkRequestSchema = z.object({
  placementId: z.uuid(),

  requirementSummary: z
    .string()
    .trim()
    .min(1, "Requirement summary is required.")
    .max(2000, "Requirement summary must be 2000 characters or fewer."),

  requiredAssetCount: z.coerce
    .number()
    .int("Required asset count must be a whole number.")
    .min(1, "At least one asset is required.")
    .max(50, "No more than 50 assets can be required."),

  dueAt: z
    .string()
    .trim()
    .pipe(z.iso.datetime({ offset: true })),
});

const positiveMetadataInteger = (maximum: number, field: string) =>
  z
    .number({
      error: `${field} must be a number.`,
    })
    .int(`${field} must be a whole number.`)
    .min(1, `${field} must be greater than zero.`)
    .max(maximum, `${field} is too large.`);

export const artworkMetadataSchema = z
  .object({
    width_px: positiveMetadataInteger(100_000, "Width").optional(),
    height_px: positiveMetadataInteger(100_000, "Height").optional(),
    page_count: positiveMetadataInteger(10_000, "Page count").optional(),
    color_space: z
      .string({
        error: "Color space must be text.",
      })
      .trim()
      .min(1, "Color space cannot be blank.")
      .max(64, "Color space must be 64 characters or fewer.")
      .optional(),
  })
  .strict();

export const artworkAssetReferenceSchema = z
  .object({
    asset_role: artworkAssetRoleSchema,
    storage_bucket: z
      .string()
      .min(1)
      .max(63)
      .regex(/^[a-z0-9][a-z0-9_-]{0,62}$/),
    storage_object_path: z
      .string()
      .trim()
      .min(1)
      .max(1024)
      .refine((value) => !value.startsWith("/"))
      .refine((value) => !value.includes("//"))
      .refine((value) => !/(^|\/)\.\.(\/|$)/.test(value)),
    original_filename: artworkOriginalFilenameSchema,
    mime_type: z.enum([
      "image/png",
      "image/jpeg",
      "image/webp",
      "image/svg+xml",
      "application/pdf",
    ]),
    byte_size: z.coerce.number().int().min(1).max(104857600),
    sha256_checksum: z
      .string()
      .regex(/^[0-9a-f]{64}$/)
      .nullish()
      .transform((value) => value ?? null),
    metadata: artworkMetadataSchema
      .nullish()
      .transform((value) => value ?? {}),
  })
  .strict();

export const artworkVersionSchema = z
  .object({
    placementId: z.uuid(),
    submissionSource: z.enum(artworkSubmissionSources),
    notes: z
      .string()
      .trim()
      .min(1, "Notes cannot be blank.")
      .max(2000, "Notes must be 2000 characters or fewer.")
      .nullish()
      .transform((value) => value ?? null),
    assets: z
      .array(artworkAssetReferenceSchema)
      .min(1, "At least one asset is required.")
      .max(50, "No more than 50 assets can be recorded."),
  })
  .superRefine((value, context) => {
    const seen = new Set<string>();

    value.assets.forEach((asset, index) => {
      const key = `${asset.storage_bucket}\0${asset.storage_object_path}`;

      if (seen.has(key)) {
        context.addIssue({
          code: "custom",
          path: ["assets", index, "storage_object_path"],
          message: "Each asset storage location must be unique.",
        });
      }

      seen.add(key);
    });
  });

export type ArtworkSubmissionSource = z.infer<
  typeof artworkVersionSchema
>["submissionSource"];

export const campaignCancellationSchema = z.object({
  campaignId: z.uuid(),

  reason: z
    .string()
    .trim()
    .min(1, "A cancellation reason is required.")
    .max(
      500,
      "Cancellation reason must be 500 characters or fewer.",
    ),
});

export type ActionState = {
  success?: boolean;
  message?: string;
  errors?: Record<string, string[]>;
  formErrors?: string[];
  values?: Record<string, string | boolean>;
};

function safeIssueMessage(issue: z.core.$ZodIssue): string {
  if (issue.code === "unrecognized_keys") return "Unrecognized field.";
  if (
    issue.code === "invalid_type" ||
    issue.code === "invalid_format" ||
    issue.code === "invalid_value"
  ) {
    return "Invalid value.";
  }

  return issue.message;
}

function safeIssuePath(path: PropertyKey[]): string | null {
  const parts: string[] = [];

  for (const segment of path) {
    if (
      typeof segment === "number" &&
      Number.isInteger(segment) &&
      segment >= 0
    ) {
      parts.push(String(segment));
      continue;
    }

    if (
      typeof segment === "string" &&
      /^[A-Za-z_][A-Za-z0-9_]*$/.test(segment)
    ) {
      parts.push(segment);
      continue;
    }

    return null;
  }

  return parts.length > 0 ? parts.join(".") : null;
}

export function pathKeyedValidationErrors(
  error: z.ZodError,
): Pick<ActionState, "errors" | "formErrors"> {
  const errors: Record<string, string[]> = {};
  const formErrors: string[] = [];

  for (const issue of error.issues) {
    const path = safeIssuePath(issue.path);
    const message = safeIssueMessage(issue);

    if (!path) {
      formErrors.push(message);
      continue;
    }

    (errors[path] ??= []).push(message);
  }

  return {
    ...(Object.keys(errors).length > 0 ? { errors } : {}),
    ...(formErrors.length > 0 ? { formErrors } : {}),
  };
}
