"use server";
import { redirect } from "next/navigation"; import { revalidatePath } from "next/cache"; import { createClient } from "@/lib/supabase/server"; import { getCurrentContext } from "@/lib/auth";
import {advertiserSchema,advertiserStatusSchema,artworkAssetAccessSchema,artworkAssetIntakeLocatorSchema,artworkAssetUploadReservationSchema,artworkIntakeConsumptionSchema,artworkPrintReadyReleaseResultSchema,artworkPrintReadyReleaseSchema,artworkRequestSchema,artworkReviewResultSchema,artworkReviewSchema,artworkStatusSchema,campaignSchema,campaignCancellationSchema,campaignStatusSchema,cancellationSchema,loginSchema,organizationOnboardingSchema,reservationSchema,signupSchema,type ActionState,} from "@/lib/validation"; import { canCancelCampaign,canConfirmReservedPlacement,canManageFirstSlice,canReserveCampaignSlot,getAuthCallbackUrl,getTrustedAuthContinuation,permittedArtworkTransitions,permittedCampaignTransitions,safeErrorMessage } from "@/lib/security";
import {
  allocatePaymentReceiptSchema,
  clearPaymentReceiptSchema,
  confirmReservedPlacementSchema,
  ensurePlacementPaymentRequirementSchema,
  pathKeyedValidationErrors,
  paymentAllocationResultSchema,
  paymentAllocationReversalResultSchema,
  paymentReceiptClearanceResultSchema,
  paymentReceiptResultSchema,
  placementPaymentRequirementResultSchema,
  placementPaymentWaiverResultSchema,
  recordPaymentAllocationReversalSchema,
  recordPaymentReceiptSchema,
  type ReleaseCampaignToReadyForPrintInput,
  validateReleaseCampaignToReadyForPrintInput,
  waivePlacementPaymentRequirementSchema,
} from "@/lib/validation";
import {
  hasExactOwnDataKeys,
  isCanonicalIsoTimestamp,
  isCanonicalPositiveBigintString,
  isCanonicalUuid,
} from "@/lib/validation";
import type { ProductionPackageSpecificationsInput } from "@/lib/production-package";
import { acceptedArtworkAssetMimeTypes, ARTWORK_ASSET_ACCESS_EXPIRES_IN_SECONDS, inlineSafeArtworkMimeTypes, safeArtworkDownloadFilename, type ArtworkAssetAccessMode } from "@/lib/artwork-asset-access";
import { createStorageAdminClient } from "@/lib/supabase/storage-admin";
const fields=(f:FormData)=>Object.fromEntries(f.entries()); const report=(op:string,e:unknown):ActionState=>{const code=typeof e==="object"&&e!==null&&"code" in e&&/^[A-Z0-9_]{1,40}$/u.test(String(e.code))?String(e.code):"UNEXPECTED";console.error(`${op} failed`,{code});return{message:safeErrorMessage(e)}};
export async function login(_:ActionState,f:FormData):Promise<ActionState>{const p=loginSchema.safeParse(fields(f));if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the sign-in details."};const destination=getTrustedAuthContinuation(f.get("next"));const s=await createClient();const{error}=await s.auth.signInWithPassword(p.data);if(error){console.error("Login failed",{code:error.code});return{message:"Unable to sign in. Check your credentials and try again."}}redirect(destination)}
export async function signup(_:ActionState,f:FormData):Promise<ActionState>{const p=signupSchema.safeParse(fields(f));if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the account details."};try{const s=await createClient();const{error}=await s.auth.signUp({...p.data,options:{emailRedirectTo:getAuthCallbackUrl()}});if(error){console.error("Signup failed",{code:error.code});return{message:"Unable to create the account. Check the form and try again."}}return{success:true,message:"If the account can be created, check your email for the next step."}}catch(e){return report("Signup",e)}}
export async function signout(){const s=await createClient();await s.auth.signOut();redirect("/login")}
export async function createOrganization(_: ActionState, formData: FormData): Promise<ActionState> {
  const values = {
    name: typeof formData.get("name") === "string" ? String(formData.get("name")) : "",
    timezone: typeof formData.get("timezone") === "string" ? String(formData.get("timezone")) : "",
  };
  const parsed = organizationOnboardingSchema.safeParse(values);
  if (!parsed.success) {
    return {
      errors: parsed.error.flatten().fieldErrors,
      values,
      message: "Review the Organization setup details.",
    };
  }

  let organizationId: unknown;
  try {
    const supabase = await createClient();
    const { data, error } = await supabase.rpc(
      "create_organization_with_owner_and_timezone",
      { org_name: parsed.data.name, org_timezone: parsed.data.timezone },
    );
    if (error) {
      const token = typeof error === "object" && error !== null && "message" in error
        ? String(error.message)
        : "";
      if (token.includes("INVALID_ORGANIZATION")) {
        return {
          errors: { timezone: ["Choose a timezone recognized by the database."] },
          values,
          message: "Review the Organization setup details.",
        };
      }
      if (token.includes("ONBOARDING_ALREADY_COMPLETE")) {
        return {
          values,
          message: "Organization setup was already completed. Refresh to continue.",
        };
      }
      const code = typeof error === "object" && error !== null && "code" in error
        ? String(error.code)
        : "UNKNOWN";
      console.error("Organization creation failed", { code });
      return { values, message: "The Organization could not be created. Please try again." };
    }
    organizationId = data;
  } catch {
    console.error("Organization creation failed", { code: "UNEXPECTED" });
    return { values, message: "The Organization could not be created. Please try again." };
  }

  if (!isCanonicalUuid(organizationId)) {
    return { values, message: "The Organization could not be verified. Please try again." };
  }
  redirect("/dashboard");
}
export async function setActiveOrganization(
  _: ActionState,
  form: FormData,
): Promise<ActionState> {
  const organizationKey = String(form.get("organizationKey"));
  const direct = /^org1_[0-9a-f]{64}$/.test(organizationKey);
  const managed = /^msp1_[0-9a-f]{64}$/.test(organizationKey);
  if (!direct && !managed) {
    return { message: "Select a valid organization." };
  }
  try {
    const supabase = await createClient();
    const { data, error } = managed
      ? await supabase.rpc("set_active_managed_organization_by_key", {
          p_assignment_key: organizationKey,
        })
      : await supabase.rpc("set_active_organization_by_key", {
          p_organization_key: organizationKey,
        });
    if (error) return report("Organization selection", error);
    if (data !== true) {
      return { message: "The organization selection could not be verified. Please try again." };
    }
  } catch (error) {
    return report("Organization selection", error);
  }
  redirect("/dashboard");
}
export async function createAdvertiser(_:ActionState,f:FormData):Promise<ActionState>{const p=advertiserSchema.safeParse(fields(f));if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the highlighted fields."};try{const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to create advertisers."};const d=p.data;const{error}=await supabase.rpc("create_advertiser_with_details",{org_id:organizationId,payload:{name:d.businessName,category:d.category,contact_name:d.contactName,email:d.email,phone:d.phone,address_line_1:d.addressLine1,address_line_2:d.addressLine2,city:d.city,state:d.state,postal_code:d.postalCode}});if(error)return report("Advertiser creation",error)}catch(e){return report("Advertiser creation",e)}revalidatePath("/advertisers");redirect("/advertisers?created=1")}
const campaignFieldNames=["name","territory","productType","publicationDate","salesDeadline","artworkDeadline","proofDeadline","printDeadline","mailingQuantity","estimatedPrintingCost","estimatedPostageCost","slotCount","standardSlotPrice"] as const;
function campaignInput(f:FormData){const input=Object.fromEntries(campaignFieldNames.map(name=>[name,typeof f.get(name)==="string"?f.get(name):""])) as Record<(typeof campaignFieldNames)[number],string>;return{...input,categoryExclusivity:f.has("categoryExclusivity")}}
export async function createCampaign(_:ActionState,f:FormData):Promise<ActionState>{const input=campaignInput(f);const values={...input};const p=campaignSchema.safeParse(input);if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the highlighted fields.",values};const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to create campaigns.",values};const d=p.data;let campaignId:string;try{const{data,error}=await supabase.rpc("create_campaign_with_slots",{org_id:organizationId,payload:{name:d.name,territory:d.territory,product_type:d.productType,publication_date:d.publicationDate,sales_deadline:d.salesDeadline,artwork_deadline:d.artworkDeadline,proof_deadline:d.proofDeadline,print_deadline:d.printDeadline,mailing_quantity:d.mailingQuantity,estimated_printing_cost_cents:d.estimatedPrintingCost,estimated_postage_cost_cents:d.estimatedPostageCost,slot_count:d.slotCount,standard_slot_price_cents:d.standardSlotPrice,category_exclusivity_enabled:d.categoryExclusivity}});if(error)return{...report("Campaign creation",error),values};if(typeof data!=="string"||!data)return{message:"The campaign was created but its identifier was not returned.",values};campaignId=data}catch(e){return{...report("Campaign creation",e),values}}revalidatePath("/campaigns");redirect(`/campaigns/${campaignId}`)}
export async function reserveSlot(_:ActionState,f:FormData):Promise<ActionState>{const p=reservationSchema.safeParse(fields(f));if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the reservation."};try{const{supabase,organizationId,membership}=await getCurrentContext();if(!canReserveCampaignSlot(membership.role))return{message:"You are not authorized to reserve campaign slots."};const parameters:Record<string,unknown>={org_id:organizationId,slot_id:p.data.slotId,sale_price_cents:p.data.salePrice};if(p.data.opportunityKey&&p.data.operationId){parameters.advertiser_key=p.data.advertiserRef;parameters.opportunity_key=p.data.opportunityKey;parameters.operation_id=p.data.operationId}else{parameters.advertiser_id=p.data.advertiserRef}const{data,error}=await supabase.rpc("reserve_campaign_slot",parameters);if(error)return report("Reservation",error);const keys=p.data.opportunityKey?["placement_id","campaign_id","replayed"]:["placement_id","campaign_id"];const result=Array.isArray(data)&&data.length===1?data[0]:null;if(!hasExactOwnDataKeys(result,keys)||!isCanonicalUuid(result.placement_id)||result.campaign_id!==p.data.campaignId||!isCanonicalUuid(result.campaign_id)||(p.data.opportunityKey&&typeof result.replayed!=="boolean"))return{message:"The reservation completed but its campaign could not be refreshed."};revalidatePath(`/campaigns/${p.data.campaignId}`);revalidatePath("/pipeline");return{success:true,message:result.replayed?"Slot reservation was already completed.":"Slot reserved."}}catch(e){return report("Reservation",e)}}

const advertiserPayload=(d:z.infer<typeof advertiserSchema>)=>({name:d.businessName,category:d.category,contact_name:d.contactName,email:d.email,phone:d.phone,address_line_1:d.addressLine1,address_line_2:d.addressLine2,city:d.city,state:d.state,postal_code:d.postalCode});
import type { z } from "zod";
export async function updateAdvertiser(_:ActionState,f:FormData):Promise<ActionState>{const values=fields(f) as Record<string,string>;const p=advertiserSchema.safeParse(values);if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the highlighted fields.",values};const id=String(f.get("advertiserId"));const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to edit advertisers.",values};const{data,error}=await supabase.rpc("update_advertiser_with_details",{org_id:organizationId,advertiser_id:id,payload:advertiserPayload(p.data)});if(error)return{...report("Advertiser update",error),values};if(typeof data!=="string")return{message:"The advertiser was updated but its identifier was not returned.",values};revalidatePath(`/advertisers/${data}`);redirect(`/advertisers/${data}?updated=1`)}
export async function changeAdvertiserStatus(_:ActionState,f:FormData):Promise<ActionState>{const p=advertiserStatusSchema.safeParse({id:f.get("advertiserId"),status:f.get("status")});if(!p.success)return{message:"Invalid status request."};const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to change advertiser status."};const{error}=await supabase.rpc("change_advertiser_status",{org_id:organizationId,advertiser_id:p.data.id,new_status:p.data.status});if(error)return report("Advertiser status",error);revalidatePath(`/advertisers/${p.data.id}`);return{success:true,message:"Advertiser status updated."}}
export async function updateCampaign(_:ActionState,f:FormData):Promise<ActionState>{const input=campaignInput(f),values={...input};const p=campaignSchema.safeParse(input);if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the highlighted fields.",values};const id=String(f.get("campaignId"));const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to edit campaigns.",values};const d=p.data;const{data,error}=await supabase.rpc("update_campaign_with_slots",{org_id:organizationId,campaign_id:id,payload:{name:d.name,territory:d.territory,product_type:d.productType,publication_date:d.publicationDate,sales_deadline:d.salesDeadline,artwork_deadline:d.artworkDeadline,proof_deadline:d.proofDeadline,print_deadline:d.printDeadline,mailing_quantity:d.mailingQuantity,estimated_printing_cost_cents:d.estimatedPrintingCost,estimated_postage_cost_cents:d.estimatedPostageCost,slot_count:d.slotCount,standard_slot_price_cents:d.standardSlotPrice,category_exclusivity_enabled:d.categoryExclusivity}});if(error)return{...report("Campaign update",error),values};if(typeof data!=="string")return{message:"The campaign was updated but its identifier was not returned.",values};revalidatePath(`/campaigns/${data}`);redirect(`/campaigns/${data}?updated=1`)}
export async function transitionCampaign(_:ActionState,f:FormData):Promise<ActionState>{const p=campaignStatusSchema.safeParse({id:f.get("campaignId"),status:f.get("status")});if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Invalid status request."};const{supabase,organizationId,membership}=await getCurrentContext();const current=String(f.get("currentStatus"));if(!permittedCampaignTransitions(membership.role,current).includes(p.data.status))return{message:"You are not authorized to perform that campaign transition."};const{data,error}=await supabase.rpc("transition_campaign_status",{org_id:organizationId,campaign_id:p.data.id,new_status:p.data.status});if(error)return report("Campaign transition",error);const result=Array.isArray(data)?data[0]:data;if(!result?.authoritative_campaign_id||!result?.status)return{message:"The campaign changed but its authoritative result was unavailable."};revalidatePath(`/campaigns/${result.authoritative_campaign_id}`);return{success:true,message:`Campaign moved to ${String(result.status).replaceAll("_"," ")}.`}}
export async function transitionArtwork(_:ActionState,f:FormData):Promise<ActionState>{const p=artworkStatusSchema.safeParse({placementId:f.get("placementId"),status:f.get("status")});if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Invalid artwork status request."};if(p.data.status==="revision_required"||p.data.status==="approved")return{message:"Use the artwork review workflow to review received artwork."};if(p.data.status==="print_ready")return{message:"Use the print-ready release workflow to release approved artwork."};const{supabase,organizationId,membership}=await getCurrentContext();const resolved=await resolveArtworkWorkflowPlacement(supabase as unknown as ArtworkLookupClient,organizationId,membership,p.data.placementId);if(resolved.state)return resolved.state;if(!permittedArtworkTransitions(membership.role,String(resolved.placement.artwork_status),resolved.isAssigned).includes(p.data.status))return{message:"You are not authorized to perform that artwork transition."};const{data,error}=await supabase.rpc("transition_artwork_status",{org_id:organizationId,placement_id:p.data.placementId,new_status:p.data.status});if(error)return report("Artwork transition",error);const result=Array.isArray(data)?data[0]:data;if(!result?.authoritative_placement_id||!result?.campaign_id||!result?.artwork_status)return{message:"The artwork status changed but its authoritative result was unavailable."};revalidatePath("/artwork");revalidatePath(`/campaigns/${result.campaign_id}`);return{success:true,message:`Artwork moved to ${String(result.artwork_status).replaceAll("_"," ")}.`}}
type ArtworkPlacement={id:string;campaign_id:string;artwork_status?:string;assigned_membership_id:string|null;opportunity_id:string|null};
type ArtworkLookupClient={rpc:(name:string,args:Record<string,unknown>)=>PromiseLike<{data:unknown;error:unknown}>};
type ArtworkWorkflowResolution={placement:ArtworkPlacement;isAssigned:boolean;state?:never}|{state:ActionState;placement?:never;isAssigned?:never};
const canUseArtworkWorkflow=(role:string,isAssigned:boolean)=>["owner","administrator","sales_manager","designer"].includes(role)||(role==="salesperson"&&isAssigned);
async function resolveArtworkWorkflowPlacement(supabase:ArtworkLookupClient,organizationId:string,membership:{id:string;role:string},placementId:string):Promise<ArtworkWorkflowResolution>{const{data,error}=await supabase.rpc("get_artwork_placement_context",{p_org_id:organizationId,p_placement_id:placementId});if(error)return{state:report("Artwork lookup",error)};if(!Array.isArray(data)||data.length!==1){const supervisory=["owner","administrator","sales_manager","designer"].includes(membership.role);return{state:{message:supervisory?"Invalid artwork status request.":"You are not authorized to perform that artwork transition."}}}const row=data[0] as Record<string,unknown>;if(row.placement_id!==placementId||typeof row.campaign_id!=="string"||typeof row.artwork_status!=="string")return{state:{message:"Invalid artwork status request."}};const placement:ArtworkPlacement={id:placementId,campaign_id:row.campaign_id,artwork_status:row.artwork_status,assigned_membership_id:typeof row.placement_assigned_membership_id==="string"?row.placement_assigned_membership_id:null,opportunity_id:null};const opportunityAssigned=typeof row.opportunity_assigned_membership_id==="string"?row.opportunity_assigned_membership_id:null;return{placement,isAssigned:placement.assigned_membership_id===membership.id||opportunityAssigned===membership.id};}
export async function requestPlacementArtwork(_:ActionState,f:FormData):Promise<ActionState>{const{supabase,organizationId,membership}=await getCurrentContext();const p=artworkRequestSchema.safeParse({placementId:f.get("placementId"),requirementSummary:f.get("requirementSummary"),requiredAssetCount:f.get("requiredAssetCount"),dueAt:f.get("dueAt")});if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the artwork request."};const resolved=await resolveArtworkWorkflowPlacement(supabase as unknown as ArtworkLookupClient,organizationId,membership,p.data.placementId);if(resolved.state)return resolved.state;if(!canUseArtworkWorkflow(membership.role,resolved.isAssigned))return{message:"You are not authorized to perform that artwork transition."};const{data,error}=await supabase.rpc("request_placement_artwork",{p_org_id:organizationId,p_placement_id:p.data.placementId,p_requirement_summary:p.data.requirementSummary,p_required_asset_count:p.data.requiredAssetCount,p_due_at:p.data.dueAt});if(error)return report("Artwork request",error);const result=Array.isArray(data)?data[0]:data;if(!result?.artwork_package_id||!result?.placement_id||result.artwork_status!=="requested")return{message:"The artwork request completed but its authoritative result was unavailable."};revalidatePath("/artwork");revalidatePath(`/campaigns/${resolved.placement.campaign_id}`);return{success:true,message:"Artwork requested."}}

export type ArtworkAssetAccessInput = {
  placementId: string;
  artworkAssetId: string;
  accessMode: ArtworkAssetAccessMode;
};

export type ArtworkAssetAccessActionResult =
  | {
      ok: true;
      message: string;
      url: string;
      effectiveAccessMode: ArtworkAssetAccessMode;
      filename: string;
      mimeType: string;
      expiresInSeconds: number;
    }
  | {
      ok: false;
      message: string;
    };

type ArtworkAssetAccessRow = {
  artwork_asset_id: string;
  storage_bucket: string;
  storage_object_path: string;
  original_filename: string;
  mime_type: string;
  byte_size: number;
  effective_access_mode: ArtworkAssetAccessMode;
};

const artworkAssetAccessErrorCodes = {
  AUTH_REQUIRED: "28000",
  NOT_AUTHORIZED: "42501",
  PLACEMENT_NOT_FOUND: "22023",
  PLACEMENT_CANCELED: "55000",
  ARTWORK_ASSET_NOT_FOUND: "22023",
  ARTWORK_ASSET_STATE_CONFLICT: "55000",
  ARTWORK_ASSET_ACCESS_INVALID: "22023",
  ARTWORK_UPLOAD_NOT_FOUND: "55000",
  ARTWORK_UPLOAD_METADATA_MISMATCH: "55000",
} as const;

type ArtworkAssetAccessErrorToken =
  keyof typeof artworkAssetAccessErrorCodes;

function artworkAssetAccessErrorToken(
  error: unknown,
): ArtworkAssetAccessErrorToken | null {
  if (
    typeof error !== "object"
    || error === null
    || !("code" in error)
    || !("message" in error)
    || typeof error.code !== "string"
    || typeof error.message !== "string"
  ) {
    return null;
  }

  const token = error.message;
  if (!Object.hasOwn(artworkAssetAccessErrorCodes, token)) return null;

  const acceptedToken = token as ArtworkAssetAccessErrorToken;
  return error.code === artworkAssetAccessErrorCodes[acceptedToken]
    ? acceptedToken
    : null;
}

function mapArtworkAssetAccessError(error: unknown): string {
  const token = artworkAssetAccessErrorToken(error);

  if (token === "AUTH_REQUIRED" || token === "NOT_AUTHORIZED") {
    return "You are no longer authorized to access this artwork.";
  }
  if (
    token === "PLACEMENT_NOT_FOUND"
    || token === "PLACEMENT_CANCELED"
    || token === "ARTWORK_ASSET_NOT_FOUND"
    || token === "ARTWORK_ASSET_STATE_CONFLICT"
  ) {
    return "The artwork asset is no longer available.";
  }
  if (token === "ARTWORK_ASSET_ACCESS_INVALID") {
    return "The artwork access request is invalid.";
  }
  if (token === "ARTWORK_UPLOAD_NOT_FOUND") {
    return "The artwork file could not be verified.";
  }
  if (token === "ARTWORK_UPLOAD_METADATA_MISMATCH") {
    return "The artwork file did not match its recorded metadata.";
  }

  return "A secure artwork link could not be created.";
}

function isArtworkAssetAccessRow(
  value: unknown,
  expectedAssetId: string,
): value is ArtworkAssetAccessRow {
  if (!value || typeof value !== "object") return false;

  const row = value as Record<string, unknown>;
  const acceptedMimeTypes = acceptedArtworkAssetMimeTypes as readonly string[];
  const inlineMimeTypes = inlineSafeArtworkMimeTypes as readonly string[];

  return (
    row.artwork_asset_id === expectedAssetId
    && typeof row.storage_bucket === "string"
    && /^[a-z0-9][a-z0-9_-]{0,62}$/.test(row.storage_bucket)
    && typeof row.storage_object_path === "string"
    && row.storage_object_path.trim().length > 0
    && row.storage_object_path.length <= 1024
    && !row.storage_object_path.startsWith("/")
    && !row.storage_object_path.includes("//")
    && !/(^|\/)\.\.(\/|$)/.test(row.storage_object_path)
    && typeof row.original_filename === "string"
    && row.original_filename.trim().length > 0
    && row.original_filename.length <= 255
    && typeof row.mime_type === "string"
    && acceptedMimeTypes.includes(row.mime_type)
    && typeof row.byte_size === "number"
    && Number.isSafeInteger(row.byte_size)
    && row.byte_size > 0
    && row.byte_size <= 104857600
    && (row.effective_access_mode === "download"
      || (
        row.effective_access_mode === "inline"
        && inlineMimeTypes.includes(row.mime_type)
      ))
  );
}

export async function createArtworkAssetAccess(
  input: ArtworkAssetAccessInput,
): Promise<ArtworkAssetAccessActionResult> {
  const parsed = artworkAssetAccessSchema.safeParse(input);
  if (!parsed.success) {
    return {
      ok: false,
      message: "The artwork access request is invalid.",
    };
  }

  try {
    const { user, organizationId } = await getCurrentContext();
    const storageAdmin = createStorageAdminClient();
    const { data, error } = await storageAdmin.rpc(
      "resolve_artwork_asset_access",
      {
        p_actor_user_id: user.id,
        p_org_id: organizationId,
        p_placement_id: parsed.data.placementId,
        p_artwork_asset_id: parsed.data.artworkAssetId,
        p_access_mode: parsed.data.accessMode,
      },
    );

    if (error) {
      console.error("Artwork asset access resolution failed", {
        code: error.code,
      });
      return {
        ok: false,
        message: mapArtworkAssetAccessError(error),
      };
    }

    const rows = Array.isArray(data) ? data : data ? [data] : [];
    if (
      rows.length !== 1
      || !isArtworkAssetAccessRow(rows[0], parsed.data.artworkAssetId)
    ) {
      return {
        ok: false,
        message: "A secure artwork link could not be created.",
      };
    }

    const resolved = rows[0];
    const filename = safeArtworkDownloadFilename(
      resolved.original_filename,
    );
    const storage = storageAdmin.storage.from(
      resolved.storage_bucket,
    );
    const signed =
      resolved.effective_access_mode === "download"
        ? await storage.createSignedUrl(
            resolved.storage_object_path,
            ARTWORK_ASSET_ACCESS_EXPIRES_IN_SECONDS,
            { download: filename },
          )
        : await storage.createSignedUrl(
            resolved.storage_object_path,
            ARTWORK_ASSET_ACCESS_EXPIRES_IN_SECONDS,
          );

    if (
      signed.error
      || !signed.data
      || typeof signed.data.signedUrl !== "string"
      || signed.data.signedUrl.trim().length === 0
    ) {
      console.error("Artwork asset signed URL creation failed");
      return {
        ok: false,
        message: "A secure artwork link could not be created.",
      };
    }

    return {
      ok: true,
      message: "Secure artwork link created.",
      url: signed.data.signedUrl,
      effectiveAccessMode: resolved.effective_access_mode,
      filename,
      mimeType: resolved.mime_type,
      expiresInSeconds: ARTWORK_ASSET_ACCESS_EXPIRES_IN_SECONDS,
    };
  } catch {
    console.error("Artwork asset access failed unexpectedly");
    return {
      ok: false,
      message: "A secure artwork link could not be created.",
    };
  }
}

export type ArtworkAssetUploadReservationInput = {
  placementId: string;
  assetRole: string;
  originalFilename: string;
  expectedMimeType: string;
  expectedByteSize: number;
};

export type ArtworkAssetReservationResult =
  | {
      success: true;
      intakeId: string;
      bucket: string;
      objectPath: string;
    }
  | {
      success?: false;
      message: string;
      errors?: Record<string, string[]>;
    };

export type ArtworkAssetIntakeActionResult =
  | { success: true; message: string }
  | {
      success?: false;
      message: string;
      retryable: boolean;
      mayAbandon: boolean;
    };

function intakeErrorMessage(error: unknown): string {
  if (typeof error !== "object" || error === null || !("message" in error)) {
    return "";
  }

  return String(error.message);
}

function mapReservationError(error: unknown): string {
  const message = intakeErrorMessage(error);

  if (message.includes("ARTWORK_INTAKE_LIMIT_REACHED")) {
    return "This placement already has too many active upload reservations.";
  }
  if (message.includes("PLACEMENT_CANCELED")) {
    return "Artwork cannot be uploaded for a canceled placement.";
  }
  if (
    message.includes("ARTWORK_VERSION_STATE_CONFLICT")
    || message.includes("ARTWORK_INTAKE_STATE_CONFLICT")
  ) {
    return "The artwork workflow changed. Refresh the workspace and try again.";
  }
  if (message.includes("NOT_AUTHORIZED") || message.includes("AUTH_REQUIRED")) {
    return "You are no longer authorized to upload artwork for this placement.";
  }
  if (
    message.includes("ARTWORK_INTAKE_INVALID")
    || message.includes("PLACEMENT_NOT_FOUND")
  ) {
    return "The artwork upload request is no longer valid.";
  }

  return "The secure upload could not be prepared. Please try again.";
}

function mapIntakeMutationError(error: unknown): Omit<
  Extract<ArtworkAssetIntakeActionResult, { success?: false }>,
  "success"
> {
  const message = intakeErrorMessage(error);

  if (message.includes("ARTWORK_UPLOAD_METADATA_MISMATCH")) {
    return {
      message: "The uploaded asset did not match the selected file.",
      retryable: false,
      mayAbandon: true,
    };
  }
  if (message.includes("ARTWORK_UPLOAD_NOT_FOUND")) {
    return {
      message: "The uploaded asset could not be verified.",
      retryable: false,
      mayAbandon: true,
    };
  }
  if (message.includes("ARTWORK_INTAKE_STATE_CONFLICT")) {
    return {
      message: "This upload reservation is no longer active. Start a new upload.",
      retryable: false,
      mayAbandon: true,
    };
  }
  if (message.includes("PLACEMENT_CANCELED")) {
    return {
      message: "Artwork cannot be uploaded for a canceled placement.",
      retryable: false,
      mayAbandon: true,
    };
  }
  if (
    message.includes("ARTWORK_VERSION_STATE_CONFLICT")
    || message.includes("INVALID_ARTWORK_VERSION_STATUS")
  ) {
    return {
      message: "The artwork workflow changed. Refresh the workspace and try again.",
      retryable: false,
      mayAbandon: true,
    };
  }
  if (message.includes("NOT_AUTHORIZED") || message.includes("AUTH_REQUIRED")) {
    return {
      message: "You are no longer authorized to complete this artwork upload.",
      retryable: false,
      mayAbandon: true,
    };
  }
  if (message.includes("ARTWORK_INTAKE_NOT_FOUND")) {
    return {
      message: "This upload reservation is no longer available.",
      retryable: false,
      mayAbandon: false,
    };
  }

  return {
    message: "The artwork upload could not be completed.",
    retryable: false,
    mayAbandon: true,
  };
}

export async function reserveArtworkAssetUpload(
  input: ArtworkAssetUploadReservationInput,
): Promise<ArtworkAssetReservationResult> {
  const parsed = artworkAssetUploadReservationSchema.safeParse(input);
  if (!parsed.success) {
    return {
      message: "Review the artwork asset details.",
      errors: parsed.error.flatten().fieldErrors,
    };
  }

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc(
      "reserve_artwork_asset_intake",
      {
        p_org_id: organizationId,
        p_placement_id: parsed.data.placementId,
        p_asset_role: parsed.data.assetRole,
        p_original_filename: parsed.data.originalFilename,
        p_expected_mime_type: parsed.data.expectedMimeType,
        p_expected_byte_size: parsed.data.expectedByteSize,
        p_metadata: {},
      },
    );

    if (error) {
      console.error("Artwork asset reservation failed", {
        code: error.code,
      });
      return { message: mapReservationError(error) };
    }

    const result = Array.isArray(data) ? data[0] : data;
    if (
      !result
      || typeof result.intake_id !== "string"
      || typeof result.storage_bucket !== "string"
      || typeof result.storage_object_path !== "string"
    ) {
      return {
        message: "The secure upload could not be prepared. Please try again.",
      };
    }

    return {
      success: true,
      intakeId: result.intake_id,
      bucket: result.storage_bucket,
      objectPath: result.storage_object_path,
    };
  } catch (error) {
    console.error("Artwork asset reservation failed", error);
    return {
      message: "The secure upload could not be prepared. Please try again.",
    };
  }
}

export async function finalizeArtworkAssetUpload(
  input: { intakeId: string },
): Promise<ArtworkAssetIntakeActionResult> {
  const parsed = artworkAssetIntakeLocatorSchema.safeParse(input);
  if (!parsed.success) {
    return {
      message: "The artwork upload reference is invalid.",
      retryable: false,
      mayAbandon: false,
    };
  }

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc(
      "finalize_artwork_asset_intake",
      {
        p_org_id: organizationId,
        p_intake_id: parsed.data.intakeId,
      },
    );

    if (error) {
      console.error("Artwork asset finalization failed", {
        code: error.code,
      });
      return mapIntakeMutationError(error);
    }

    const result = Array.isArray(data) ? data[0] : data;
    if (
      !result
      || result.intake_id !== parsed.data.intakeId
      || result.status !== "uploaded"
    ) {
      return {
        message: "The artwork upload could not be completed.",
        retryable: false,
        mayAbandon: true,
      };
    }

    revalidatePath("/artwork");
    return {
      success: true,
      message: "Artwork asset uploaded securely.",
    };
  } catch (error) {
    console.error("Artwork asset finalization failed", error);
    return {
      message: "Verification was interrupted. Retry verification.",
      retryable: true,
      mayAbandon: false,
    };
  }
}

export async function abandonArtworkAssetUpload(
  input: { intakeId: string },
): Promise<ArtworkAssetIntakeActionResult> {
  const parsed = artworkAssetIntakeLocatorSchema.safeParse(input);
  if (!parsed.success) {
    return {
      message: "The artwork upload reference is invalid.",
      retryable: false,
      mayAbandon: false,
    };
  }

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc(
      "abandon_artwork_asset_intake",
      {
        p_org_id: organizationId,
        p_intake_id: parsed.data.intakeId,
      },
    );

    if (error) {
      console.error("Artwork asset abandonment failed", {
        code: error.code,
      });
      return mapIntakeMutationError(error);
    }

    const result = Array.isArray(data) ? data[0] : data;
    if (
      !result
      || result.intake_id !== parsed.data.intakeId
      || result.status !== "abandoned"
    ) {
      return {
        message: "The upload reservation could not be released.",
        retryable: false,
        mayAbandon: false,
      };
    }

    revalidatePath("/artwork");
    return {
      success: true,
      message:
        "Reservation abandoned. Private upload cleanup may occur later.",
    };
  } catch (error) {
    console.error("Artwork asset abandonment failed", error);
    return {
      message: "The upload reservation could not be released.",
      retryable: false,
      mayAbandon: false,
    };
  }
}

export type ArtworkIntakeConsumptionInput = {
  placementId: string;
  intakeIds: string[];
  submissionSource: string;
  notes: string | null;
};

export type ArtworkIntakeConsumptionActionResult =
  | {
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: false;
    }
  | {
      ok: false;
      message: string;
      fieldErrors?: Record<string, string[]>;
      formErrors?: string[];
      refreshRecommended: boolean;
    };

function consumptionFailure(
  message: string,
  refreshRecommended: boolean,
): ArtworkIntakeConsumptionActionResult {
  return { ok: false, message, refreshRecommended };
}

const artworkIntakeConsumptionErrorCodes = {
  AUTH_REQUIRED: "28000",
  NOT_AUTHORIZED: "42501",
  PLACEMENT_NOT_FOUND: "22023",
  PLACEMENT_CANCELED: "55000",
  ARTWORK_VERSION_STATE_CONFLICT: "55000",
  ARTWORK_INTAKE_INVALID: "22023",
  ARTWORK_INTAKE_NOT_FOUND: "22023",
  ARTWORK_INTAKE_STATE_CONFLICT: "55000",
  ARTWORK_UPLOAD_NOT_FOUND: "55000",
  ARTWORK_UPLOAD_METADATA_MISMATCH: "55000",
} as const;

type ArtworkIntakeConsumptionErrorToken =
  keyof typeof artworkIntakeConsumptionErrorCodes;

function artworkIntakeConsumptionErrorToken(
  error: unknown,
): ArtworkIntakeConsumptionErrorToken | null {
  if (
    typeof error !== "object"
    || error === null
    || !("code" in error)
    || !("message" in error)
    || typeof error.code !== "string"
    || typeof error.message !== "string"
  ) {
    return null;
  }

  const token = error.message.trim();
  if (!Object.hasOwn(artworkIntakeConsumptionErrorCodes, token)) {
    return null;
  }

  const acceptedToken = token as ArtworkIntakeConsumptionErrorToken;
  return error.code === artworkIntakeConsumptionErrorCodes[acceptedToken]
    ? acceptedToken
    : null;
}

function mapArtworkIntakeConsumptionError(
  error: unknown,
): ArtworkIntakeConsumptionActionResult {
  const token = artworkIntakeConsumptionErrorToken(error);

  if (token === "AUTH_REQUIRED" || token === "NOT_AUTHORIZED") {
    return consumptionFailure(
      "You are no longer authorized to record this artwork version.",
      true,
    );
  }
  if (token === "PLACEMENT_NOT_FOUND") {
    return consumptionFailure(
      "This artwork placement is no longer available.",
      true,
    );
  }
  if (token === "PLACEMENT_CANCELED") {
    return consumptionFailure(
      "Artwork cannot be recorded for a canceled placement.",
      true,
    );
  }
  if (token === "ARTWORK_VERSION_STATE_CONFLICT") {
    return consumptionFailure(
      "The artwork workflow changed. Refresh the workspace and try again.",
      true,
    );
  }
  if (token === "ARTWORK_INTAKE_INVALID") {
    return consumptionFailure(
      "The selected uploads do not meet the current artwork requirements.",
      true,
    );
  }
  if (token === "ARTWORK_INTAKE_NOT_FOUND") {
    return consumptionFailure(
      "One or more selected uploads are no longer available.",
      true,
    );
  }
  if (token === "ARTWORK_INTAKE_STATE_CONFLICT") {
    return consumptionFailure(
      "One or more selected uploads are no longer uploaded.",
      true,
    );
  }
  if (token === "ARTWORK_UPLOAD_NOT_FOUND") {
    return consumptionFailure(
      "An uploaded asset could not be verified.",
      true,
    );
  }
  if (token === "ARTWORK_UPLOAD_METADATA_MISMATCH") {
    return consumptionFailure(
      "An uploaded asset did not match its finalized metadata.",
      true,
    );
  }

  return consumptionFailure(
    "The artwork version could not be recorded.",
    false,
  );
}

export async function consumeArtworkAssetIntakesIntoVersion(
  input: ArtworkIntakeConsumptionInput,
): Promise<ArtworkIntakeConsumptionActionResult> {
  const parsed = artworkIntakeConsumptionSchema.safeParse(input);
  if (!parsed.success) {
    const flattened = parsed.error.flatten();
    return {
      ok: false,
      message: "Review the artwork version details.",
      fieldErrors: flattened.fieldErrors,
      formErrors: flattened.formErrors.length
        ? ["The submitted artwork version details are invalid."]
        : undefined,
      refreshRecommended: false,
    };
  }

  try {
  const { supabase, organizationId, membership } = await getCurrentContext();
  const resolved = await resolveArtworkWorkflowPlacement(
    supabase as unknown as ArtworkLookupClient,
    organizationId,
    membership,
    parsed.data.placementId,
  );
  if (resolved.state) {
    return consumptionFailure(
      "This artwork placement is no longer available.",
      true,
    );
  }

  const { data, error } = await supabase.rpc(
    "consume_artwork_asset_intakes_into_version",
    {
      p_org_id: organizationId,
      p_placement_id: parsed.data.placementId,
      p_intake_ids: parsed.data.intakeIds,
      p_submission_source: parsed.data.submissionSource,
      p_notes: parsed.data.notes,
    },
  );

  if (error) {
    console.error("Artwork intake consumption failed", { code: error.code });
    return mapArtworkIntakeConsumptionError(error);
  }

  const result = Array.isArray(data) ? data[0] : data;
  if (
    !result
    || typeof result.version_id !== "string"
    || !Number.isInteger(result.version_number)
    || result.version_number < 1
    || result.consumed_intake_count !== parsed.data.intakeIds.length
    || result.artwork_status !== "received"
    || typeof result.replayed !== "boolean"
  ) {
    return consumptionFailure(
      "The artwork version could not be recorded.",
      true,
    );
  }

  revalidatePath("/artwork");
  revalidatePath(`/campaigns/${resolved.placement.campaign_id}`);

  return {
    ok: true,
    message: result.replayed
      ? "Artwork version was already recorded."
      : "Artwork version recorded.",
    replayed: result.replayed,
    refreshRecommended: false,
  };
  } catch {
    console.error("Artwork intake consumption failed unexpectedly");
    return consumptionFailure(
      "The artwork version could not be recorded.",
      false,
    );
  }
}

export type ArtworkReviewInput = {
  placementId: string;
  expectedVersionId: string;
  decision: "request_revision" | "approve";
  notes: string | null;
};

export type ArtworkReviewActionResult =
  | {
      ok: true;
      message: string;
      decision: "request_revision" | "approve";
      artworkStatus: "revision_required" | "approved";
      replayed: boolean;
      refreshRecommended: true;
    }
  | {
      ok: false;
      message: string;
      refreshRecommended: boolean;
    };

function artworkReviewFailure(
  message: string,
  refreshRecommended: boolean,
): ArtworkReviewActionResult {
  return { ok: false, message, refreshRecommended };
}

const artworkReviewErrorCodes = {
  AUTH_REQUIRED: "28000",
  NOT_AUTHORIZED: "42501",
  PLACEMENT_NOT_FOUND: "22023",
  PLACEMENT_CANCELED: "55000",
  ARTWORK_REVIEW_STATE_CONFLICT: "55000",
  ARTWORK_VERSION_STATE_CONFLICT: "55000",
  ARTWORK_REVIEW_INVALID: "22023",
  ARTWORK_ASSET_STATE_CONFLICT: "55000",
  ARTWORK_UPLOAD_NOT_FOUND: "55000",
  ARTWORK_UPLOAD_METADATA_MISMATCH: "55000",
  ARTWORK_REVIEW_REQUIRED: "55000",
} as const;

type ArtworkReviewErrorToken = keyof typeof artworkReviewErrorCodes;

function artworkReviewErrorToken(
  error: unknown,
): ArtworkReviewErrorToken | null {
  if (
    typeof error !== "object"
    || error === null
  ) {
    return null;
  }

  const descriptors = Object.getOwnPropertyDescriptors(error);
  const codeDescriptor = descriptors.code;
  const messageDescriptor = descriptors.message;
  if (
    codeDescriptor === undefined
    || messageDescriptor === undefined
    || !Object.hasOwn(codeDescriptor, "value")
    || !Object.hasOwn(messageDescriptor, "value")
    || codeDescriptor.enumerable !== true
    || messageDescriptor.enumerable !== true
    || typeof codeDescriptor.value !== "string"
    || typeof messageDescriptor.value !== "string"
    || !Object.hasOwn(artworkReviewErrorCodes, messageDescriptor.value)
  ) {
    return null;
  }

  const token = messageDescriptor.value as ArtworkReviewErrorToken;
  return codeDescriptor.value === artworkReviewErrorCodes[token] ? token : null;
}

function mapArtworkReviewError(
  error: unknown,
): ArtworkReviewActionResult {
  const token = artworkReviewErrorToken(error);

  if (token === "AUTH_REQUIRED" || token === "NOT_AUTHORIZED") {
    return artworkReviewFailure(
      "You are no longer authorized to review this artwork.",
      true,
    );
  }
  if (token === "PLACEMENT_NOT_FOUND" || token === "PLACEMENT_CANCELED") {
    return artworkReviewFailure(
      "The artwork is no longer available for review.",
      true,
    );
  }
  if (token === "ARTWORK_REVIEW_STATE_CONFLICT") {
    return artworkReviewFailure(
      "This artwork review is no longer current because the version, decision, or status has changed. Refresh the page and review the latest artwork state.",
      true,
    );
  }
  if (token === "ARTWORK_VERSION_STATE_CONFLICT") {
    return artworkReviewFailure(
      "This artwork version is no longer current. Refresh the page and review the latest version.",
      true,
    );
  }
  if (token === "ARTWORK_REVIEW_INVALID") {
    return artworkReviewFailure(
      "Revision notes are required and must be 2,000 characters or fewer.",
      false,
    );
  }
  if (token === "ARTWORK_ASSET_STATE_CONFLICT") {
    return artworkReviewFailure(
      "The current artwork files could not be verified for approval.",
      true,
    );
  }
  if (token === "ARTWORK_UPLOAD_NOT_FOUND") {
    return artworkReviewFailure(
      "One or more artwork files are missing.",
      true,
    );
  }
  if (token === "ARTWORK_UPLOAD_METADATA_MISMATCH") {
    return artworkReviewFailure(
      "One or more artwork files no longer match their recorded metadata.",
      true,
    );
  }
  if (token === "ARTWORK_REVIEW_REQUIRED") {
    return artworkReviewFailure(
      "The artwork review could not be completed.",
      true,
    );
  }

  return artworkReviewFailure(
    "The artwork review could not be completed.",
    false,
  );
}

const artworkReviewResultFields = [
  "review_decision_id",
  "artwork_version_id",
  "decision",
  "artwork_status",
  "replayed",
] as const;

function isPlainArtworkReviewResultRow(
  value: unknown,
): value is Record<string, unknown> {
  if (
    typeof value !== "object"
    || value === null
    || Array.isArray(value)
  ) {
    return false;
  }

  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) {
    return false;
  }

  const ownKeys = Reflect.ownKeys(value);
  if (
    ownKeys.length !== artworkReviewResultFields.length
    || ownKeys.some(
      (key) =>
        typeof key !== "string"
        || !artworkReviewResultFields.includes(
          key as (typeof artworkReviewResultFields)[number],
        ),
    )
  ) {
    return false;
  }

  const descriptors = Object.getOwnPropertyDescriptors(value);
  return artworkReviewResultFields.every((field) => {
    const descriptor = descriptors[field];
    return descriptor !== undefined
      && Object.hasOwn(descriptor, "value")
      && descriptor.enumerable === true
      && typeof descriptor.get === "undefined"
      && typeof descriptor.set === "undefined";
  });
}

export async function reviewCurrentArtworkVersion(
  input: ArtworkReviewInput,
): Promise<ArtworkReviewActionResult> {
  const parsed = artworkReviewSchema.safeParse(input);
  if (!parsed.success) {
    return artworkReviewFailure(
      "Review the artwork review details.",
      false,
    );
  }

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc(
      "review_current_artwork_version",
      {
        p_org_id: organizationId,
        p_placement_id: parsed.data.placementId,
        p_expected_version_id: parsed.data.expectedVersionId,
        p_decision: parsed.data.decision,
        p_notes: parsed.data.notes,
      },
    );

    if (error) {
      console.error("Artwork review failed");
      return mapArtworkReviewError(error);
    }

    const row =
      Array.isArray(data) && data.length === 1 ? data[0] : null;
    const result = isPlainArtworkReviewResultRow(row)
      ? artworkReviewResultSchema.safeParse(row)
      : null;
    const expectedStatus =
      parsed.data.decision === "request_revision"
        ? "revision_required"
        : "approved";

    if (
      !result
      || !result.success
      || result.data.artwork_version_id !== parsed.data.expectedVersionId
      || result.data.decision !== parsed.data.decision
      || result.data.artwork_status !== expectedStatus
    ) {
      return artworkReviewFailure(
        "The artwork review could not be completed.",
        true,
      );
    }

    try {
      revalidatePath("/artwork");
    } catch {
      console.error("Artwork review revalidation failed");
    }

    return {
      ok: true,
      message: result.data.replayed
        ? parsed.data.decision === "request_revision"
          ? "This artwork revision request was already recorded."
          : "This artwork approval was already recorded."
        : parsed.data.decision === "request_revision"
          ? "Artwork revision was requested."
          : "Artwork was approved.",
      decision: parsed.data.decision,
      artworkStatus: expectedStatus,
      replayed: result.data.replayed,
      refreshRecommended: true,
    };
  } catch {
    console.error("Artwork review failed unexpectedly");
    return artworkReviewFailure(
      "The artwork review could not be completed.",
      false,
    );
  }
}

export type ArtworkPrintReadyReleaseInput = {
  placementId: string;
  expectedVersionId: string;
};

export type ArtworkPrintReadyReleaseActionResult =
  | {
      ok: true;
      message: string;
      artworkStatus: "print_ready";
      replayed: boolean;
      refreshRecommended: true;
    }
  | {
      ok: false;
      message: string;
      refreshRecommended: boolean;
    };

const artworkPrintReadyReleaseErrorCodes = {
  AUTH_REQUIRED: "28000",
  NOT_AUTHORIZED: "42501",
  PLACEMENT_NOT_FOUND: "22023",
  PLACEMENT_CANCELED: "55000",
  ARTWORK_PRINT_READY_INVALID: "22023",
  ARTWORK_PRINT_READY_STATE_CONFLICT: "55000",
  ARTWORK_VERSION_STATE_CONFLICT: "55000",
  ARTWORK_REVIEW_STATE_CONFLICT: "55000",
  ARTWORK_ASSET_STATE_CONFLICT: "55000",
  ARTWORK_UPLOAD_NOT_FOUND: "55000",
  ARTWORK_UPLOAD_METADATA_MISMATCH: "55000",
  ARTWORK_PRINT_READY_RELEASE_REQUIRED: "55000",
  ARTWORK_PRINT_READY_RELEASE_IMMUTABLE: "55000",
} as const;

type ArtworkPrintReadyReleaseErrorToken =
  keyof typeof artworkPrintReadyReleaseErrorCodes;

function artworkPrintReadyReleaseFailure(
  message: string,
  refreshRecommended: boolean,
): ArtworkPrintReadyReleaseActionResult {
  return { ok: false, message, refreshRecommended };
}

function artworkPrintReadyReleaseErrorToken(
  error: unknown,
): ArtworkPrintReadyReleaseErrorToken | null {
  if (
    typeof error !== "object"
    || error === null
  ) {
    return null;
  }

  const descriptors = Object.getOwnPropertyDescriptors(error);
  const codeDescriptor = descriptors.code;
  const messageDescriptor = descriptors.message;
  if (
    codeDescriptor === undefined
    || messageDescriptor === undefined
    || !Object.hasOwn(codeDescriptor, "value")
    || !Object.hasOwn(messageDescriptor, "value")
    || codeDescriptor.enumerable !== true
    || messageDescriptor.enumerable !== true
    || typeof codeDescriptor.value !== "string"
    || typeof messageDescriptor.value !== "string"
    || !Object.hasOwn(
      artworkPrintReadyReleaseErrorCodes,
      messageDescriptor.value,
    )
  ) {
    return null;
  }

  const token = messageDescriptor.value as ArtworkPrintReadyReleaseErrorToken;
  return codeDescriptor.value === artworkPrintReadyReleaseErrorCodes[token]
    ? token
    : null;
}

function mapArtworkPrintReadyReleaseError(
  error: unknown,
): ArtworkPrintReadyReleaseActionResult {
  const token = artworkPrintReadyReleaseErrorToken(error);

  if (token === "AUTH_REQUIRED" || token === "NOT_AUTHORIZED") {
    return artworkPrintReadyReleaseFailure(
      "You are no longer authorized to release this artwork for printing.",
      true,
    );
  }
  if (token === "PLACEMENT_NOT_FOUND" || token === "PLACEMENT_CANCELED") {
    return artworkPrintReadyReleaseFailure(
      "The artwork is no longer available for print-ready release.",
      true,
    );
  }
  if (token === "ARTWORK_PRINT_READY_INVALID") {
    return artworkPrintReadyReleaseFailure(
      "Review the print-ready release details.",
      false,
    );
  }
  if (token === "ARTWORK_PRINT_READY_STATE_CONFLICT") {
    return artworkPrintReadyReleaseFailure(
      "The print-ready release state has changed or could not be verified. Refresh the page and review the current artwork.",
      true,
    );
  }
  if (token === "ARTWORK_VERSION_STATE_CONFLICT") {
    return artworkPrintReadyReleaseFailure(
      "The current artwork version could not be verified. Refresh the page and review the latest version.",
      true,
    );
  }
  if (token === "ARTWORK_REVIEW_STATE_CONFLICT") {
    return artworkPrintReadyReleaseFailure(
      "The required artwork approval could not be verified.",
      true,
    );
  }
  if (token === "ARTWORK_ASSET_STATE_CONFLICT") {
    return artworkPrintReadyReleaseFailure(
      "The current artwork files could not be verified for printing.",
      true,
    );
  }
  if (token === "ARTWORK_UPLOAD_NOT_FOUND") {
    return artworkPrintReadyReleaseFailure(
      "One or more artwork files are missing.",
      true,
    );
  }
  if (token === "ARTWORK_UPLOAD_METADATA_MISMATCH") {
    return artworkPrintReadyReleaseFailure(
      "One or more artwork files no longer match their recorded metadata.",
      true,
    );
  }

  return artworkPrintReadyReleaseFailure(
    "The artwork could not be released as print ready.",
    false,
  );
}

const artworkPrintReadyReleaseResultFields = [
  "print_ready_release_id",
  "artwork_version_id",
  "artwork_status",
  "replayed",
] as const;

function isPlainPrintReadyReleaseResultRow(
  value: unknown,
): value is Record<string, unknown> {
  if (
    typeof value !== "object"
    || value === null
    || Array.isArray(value)
  ) {
    return false;
  }

  const prototype = Object.getPrototypeOf(value);
  if (prototype !== Object.prototype && prototype !== null) {
    return false;
  }

  const ownKeys = Reflect.ownKeys(value);
  if (
    ownKeys.length !== artworkPrintReadyReleaseResultFields.length
    || ownKeys.some(
      (key) =>
        typeof key !== "string"
        || !artworkPrintReadyReleaseResultFields.includes(
          key as (typeof artworkPrintReadyReleaseResultFields)[number],
        ),
    )
  ) {
    return false;
  }

  const descriptors = Object.getOwnPropertyDescriptors(value);
  return artworkPrintReadyReleaseResultFields.every((field) => {
    const descriptor = descriptors[field];
    return descriptor !== undefined
      && Object.hasOwn(descriptor, "value")
      && descriptor.enumerable === true
      && typeof descriptor.get === "undefined"
      && typeof descriptor.set === "undefined";
  });
}

export async function releaseCurrentArtworkVersionForPrint(
  input: ArtworkPrintReadyReleaseInput,
): Promise<ArtworkPrintReadyReleaseActionResult> {
  const parsed = artworkPrintReadyReleaseSchema.safeParse(input);
  if (!parsed.success) {
    return artworkPrintReadyReleaseFailure(
      "Review the print-ready release details.",
      false,
    );
  }

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc(
      "release_current_artwork_version_for_print",
      {
        p_org_id: organizationId,
        p_placement_id: parsed.data.placementId,
        p_expected_version_id: parsed.data.expectedVersionId,
      },
    );

    if (error) {
      console.error("Artwork print-ready release failed");
      return mapArtworkPrintReadyReleaseError(error);
    }

    const row =
      Array.isArray(data) && data.length === 1 ? data[0] : null;
    const result = isPlainPrintReadyReleaseResultRow(row)
      ? artworkPrintReadyReleaseResultSchema.safeParse(row)
      : null;

    if (
      !result
      || !result.success
      || result.data.artwork_version_id !== parsed.data.expectedVersionId
    ) {
      return artworkPrintReadyReleaseFailure(
        "The artwork could not be released as print ready.",
        false,
      );
    }

    try {
      revalidatePath("/artwork");
    } catch {
      console.error("Artwork print-ready release revalidation failed");
    }

    return {
      ok: true,
      message: result.data.replayed
        ? "This artwork was already released as print ready."
        : "Artwork was released as print ready.",
      artworkStatus: "print_ready",
      replayed: result.data.replayed,
      refreshRecommended: true,
    };
  } catch {
    console.error("Artwork print-ready release failed unexpectedly");
    return artworkPrintReadyReleaseFailure(
      "The artwork could not be released as print ready.",
      false,
    );
  }
}

export type CampaignProductionReleaseActionResult =
  | {
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }
  | {
      ok: false;
      message: string;
      refreshRecommended: false;
    };

export type { ReleaseCampaignToReadyForPrintInput } from "@/lib/validation";

const campaignProductionReleaseErrorCodes = {
  AUTH_REQUIRED: ["28000"],
  CAMPAIGN_RELEASE_NOT_AUTHORIZED: ["42501"],
  CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID: ["22023", "42501"],
  CAMPAIGN_NOT_FOUND: ["22023"],
  CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID: ["55000"],
  CAMPAIGN_ALREADY_RELEASED: ["55000"],
  CAMPAIGN_RELEASE_OPERATION_CONFLICT: ["55000"],
  CAMPAIGN_RELEASE_CONCURRENT_STATE_CHANGE: ["40001"],
  CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID: ["55000"],
  CAMPAIGN_RELEASE_NO_SLOTS: ["55000"],
  CAMPAIGN_RELEASE_SLOT_COUNT_MISMATCH: ["55000"],
  CAMPAIGN_RELEASE_SLOT_INCOMPLETE: ["55000"],
  CAMPAIGN_RELEASE_UNSUPPORTED_SLOT_STATE: ["55000"],
  CAMPAIGN_RELEASE_HOUSE_AD_UNSUPPORTED: ["55000"],
  CAMPAIGN_RELEASE_PLACEMENT_CONFLICT: ["55000"],
  CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT: ["55000"],
  CAMPAIGN_RELEASE_CATEGORY_CONFLICT: ["55000"],
  CAMPAIGN_RELEASE_RESOURCE_LIMIT: ["55000"],
  CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE: ["55000"],
  CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT: ["55000"],
  CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING: ["55000"],
  CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED: ["55000"],
  CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT: ["55000"],
  CAMPAIGN_RELEASE_INVARIANT_FAILURE: ["55000"],
} as const;

type CampaignProductionReleaseErrorToken =
  keyof typeof campaignProductionReleaseErrorCodes;

function campaignProductionReleaseFailure(
  message: string,
): CampaignProductionReleaseActionResult {
  return { ok: false, message, refreshRecommended: false };
}

function campaignProductionReleaseErrorToken(
  error: unknown,
): CampaignProductionReleaseErrorToken | null {
  if (typeof error !== "object" || error === null) return null;

  const descriptors = Object.getOwnPropertyDescriptors(error);
  const code = descriptors.code;
  const message = descriptors.message;
  if (
    !code
    || !message
    || !Object.hasOwn(code, "value")
    || !Object.hasOwn(message, "value")
    || code.enumerable !== true
    || message.enumerable !== true
    || typeof code.value !== "string"
    || typeof message.value !== "string"
    || !Object.hasOwn(
      campaignProductionReleaseErrorCodes,
      message.value,
    )
  ) {
    return null;
  }

  const token = message.value as CampaignProductionReleaseErrorToken;
  const acceptedCodes = (
    campaignProductionReleaseErrorCodes[token]
  ) as unknown as readonly string[];
  return acceptedCodes.includes(code.value) ? token : null;
}

function mapCampaignProductionReleaseError(
  error: unknown,
): CampaignProductionReleaseActionResult {
  const token = campaignProductionReleaseErrorToken(error);

  if (token === "AUTH_REQUIRED") {
    return campaignProductionReleaseFailure(
      "Sign in again to release this campaign.",
    );
  }
  if (
    token === "CAMPAIGN_RELEASE_NOT_AUTHORIZED"
    || token === "CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID"
  ) {
    return campaignProductionReleaseFailure(
      "You are not authorized to release this campaign.",
    );
  }
  if (token === "CAMPAIGN_NOT_FOUND") {
    return campaignProductionReleaseFailure(
      "The campaign is no longer available.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID") {
    return campaignProductionReleaseFailure(
      "The campaign must be in proofing before it can be released.",
    );
  }
  if (token === "CAMPAIGN_ALREADY_RELEASED") {
    return campaignProductionReleaseFailure(
      "The campaign has already been released. Refresh the page to view its current status.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_OPERATION_CONFLICT") {
    return campaignProductionReleaseFailure(
      "This release request conflicts with an earlier operation.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_CONCURRENT_STATE_CHANGE") {
    return campaignProductionReleaseFailure(
      "The campaign changed while release was in progress. Refresh the page and try again.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID") {
    return campaignProductionReleaseFailure(
      "Review the campaign production details before release.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_NO_SLOTS") {
    return campaignProductionReleaseFailure(
      "Add campaign slots before releasing the campaign.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_SLOT_COUNT_MISMATCH") {
    return campaignProductionReleaseFailure(
      "The campaign slot configuration must be completed before release.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_SLOT_INCOMPLETE") {
    return campaignProductionReleaseFailure(
      "Complete every campaign slot before release.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_UNSUPPORTED_SLOT_STATE") {
    return campaignProductionReleaseFailure(
      "One or more campaign slots must be resolved before release.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_HOUSE_AD_UNSUPPORTED") {
    return campaignProductionReleaseFailure(
      "House-ad slots are not supported for production release.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_PLACEMENT_CONFLICT") {
    return campaignProductionReleaseFailure(
      "Resolve conflicting campaign placements before release.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT") {
    return campaignProductionReleaseFailure(
      "Resolve inconsistent campaign placement relationships before release.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_CATEGORY_CONFLICT") {
    return campaignProductionReleaseFailure(
      "Resolve campaign category conflicts before release.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_RESOURCE_LIMIT") {
    return campaignProductionReleaseFailure(
      "The campaign is too large to verify for production release.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE") {
    return campaignProductionReleaseFailure(
      "Complete and release all artwork for print before releasing the campaign.",
    );
  }
  if (token === "CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT") {
    return campaignProductionReleaseFailure(
      "Artwork readiness could not be verified. Review the current artwork.",
    );
  }
  if (
    token === "CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING"
    || token === "CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED"
    || token === "CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT"
  ) {
    return campaignProductionReleaseFailure(
      "Financial requirements are not ready for production.",
    );
  }

  return campaignProductionReleaseFailure(
    "Campaign release could not be completed safely.",
  );
}

const campaignProductionReleaseResultFields = [
  "campaign_id",
  "previous_status",
  "current_status",
  "production_release_id",
  "released_at",
  "replayed",
] as const;

type CampaignProductionReleaseRow = {
  campaign_id: string;
  previous_status: "proofing";
  current_status: "ready_for_print";
  production_release_id: string;
  released_at: string;
  replayed: boolean;
};

function exactCampaignProductionReleaseRow(
  data: unknown,
  expectedCampaignId: string,
): CampaignProductionReleaseRow | null {
  if (!Array.isArray(data) || data.length !== 1) return null;

  const row = data[0];
  if (
    !hasExactOwnDataKeys(row, campaignProductionReleaseResultFields)
    || Object.keys(row).length
      !== campaignProductionReleaseResultFields.length
  ) {
    return null;
  }

  for (const key in row) {
    if (!Object.hasOwn(row, key)) return null;
  }

  const descriptors = Object.getOwnPropertyDescriptors(row);
  const campaignId = descriptors.campaign_id?.value;
  const previousStatus = descriptors.previous_status?.value;
  const currentStatus = descriptors.current_status?.value;
  const productionReleaseId = descriptors.production_release_id?.value;
  const releasedAt = descriptors.released_at?.value;
  const replayed = descriptors.replayed?.value;

  if (
    !isCanonicalUuid(campaignId)
    || campaignId !== expectedCampaignId
    || previousStatus !== "proofing"
    || currentStatus !== "ready_for_print"
    || !isCanonicalUuid(productionReleaseId)
    || !isCanonicalIsoTimestamp(releasedAt)
    || typeof replayed !== "boolean"
  ) {
    return null;
  }

  return {
    campaign_id: campaignId,
    previous_status: previousStatus,
    current_status: currentStatus,
    production_release_id: productionReleaseId,
    released_at: releasedAt,
    replayed,
  };
}

export async function releaseCampaignToReadyForPrint(
  input: ReleaseCampaignToReadyForPrintInput,
): Promise<CampaignProductionReleaseActionResult> {
  const parsed = validateReleaseCampaignToReadyForPrintInput(input);
  if (!parsed) {
    return campaignProductionReleaseFailure(
      "Review the campaign release details.",
    );
  }

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc(
      "release_campaign_to_ready_for_print",
      {
        p_org_id: organizationId,
        p_campaign_id: parsed.campaignId,
        p_operation_id: parsed.operationId,
      },
    );

    if (error) {
      console.error("Campaign production release failed");
      return mapCampaignProductionReleaseError(error);
    }

    const row = exactCampaignProductionReleaseRow(
      data,
      parsed.campaignId,
    );
    if (!row) {
      return campaignProductionReleaseFailure(
        "Campaign release could not be completed safely.",
      );
    }

    return {
      ok: true,
      message: row.replayed
        ? "Campaign was already released successfully."
        : "Campaign released and is ready for print.",
      replayed: row.replayed,
      refreshRecommended: true,
    };
  } catch {
    console.error("Campaign production release failed unexpectedly");
    return campaignProductionReleaseFailure(
      "Campaign release could not be completed safely.",
    );
  }
}

export type CreateCampaignProductionPackageInput = {
  campaignId: string;
  operationId: string;
  specifications: {
    finishedWidth: string;
    finishedHeight: string;
    dimensionUnit: "in" | "mm";
    bleed: string;
    safeMargin: string;
    printedSides: number;
    colorMode: string;
    minimumResolutionDpi: number;
    stockSubstrate: string;
    finishCoating: string;
    outputProfile: string | null;
    preferredPrintMethod: string | null;
    proofType: string | null;
    quantityTolerancePercent: string | null;
    productionNotes: string | null;
  };
};

export type CreateCampaignProductionPackageActionResult =
  | {
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }
  | {
      ok: false;
      message: string;
      refreshRecommended: false;
    };

const productionPackageInputFields = [
  "campaignId",
  "operationId",
  "specifications",
] as const;

const productionPackageSpecificationFields = [
  "finishedWidth",
  "finishedHeight",
  "dimensionUnit",
  "bleed",
  "safeMargin",
  "printedSides",
  "colorMode",
  "minimumResolutionDpi",
  "stockSubstrate",
  "finishCoating",
  "outputProfile",
  "preferredPrintMethod",
  "proofType",
  "quantityTolerancePercent",
  "productionNotes",
] as const;

function exactEnumerableDataObject(
  value: unknown,
  fields: readonly string[],
): value is Record<string, unknown> {
  if (
    !hasExactOwnDataKeys(value, fields)
    || Object.keys(value).length !== fields.length
  ) {
    return false;
  }

  for (const key in value) {
    if (!Object.hasOwn(value, key)) return false;
  }
  return true;
}

function validateCreateCampaignProductionPackageInput(
  value: unknown,
): CreateCampaignProductionPackageInput | null {
  if (!exactEnumerableDataObject(value, productionPackageInputFields)) {
    return null;
  }

  const outer = Object.getOwnPropertyDescriptors(value);
  const campaignId = outer.campaignId.value;
  const operationId = outer.operationId.value;
  const specifications = outer.specifications.value;
  if (
    !isCanonicalUuid(campaignId)
    || !isCanonicalUuid(operationId)
    || !exactEnumerableDataObject(
      specifications,
      productionPackageSpecificationFields,
    )
  ) {
    return null;
  }

  const specificationDescriptors = Object.getOwnPropertyDescriptors(
    specifications,
  );
  const exactSpecifications = Object.fromEntries(
    productionPackageSpecificationFields.map((field) => [
      field,
      specificationDescriptors[field].value,
    ]),
  ) as CreateCampaignProductionPackageInput["specifications"];

  return { campaignId, operationId, specifications: exactSpecifications };
}

const productionPackageResultFields = [
  "campaignId",
  "productionPackageId",
  "createdAt",
  "assetCount",
  "totalAssetBytes",
  "manifestSha256Checksum",
  "packageFingerprintSha256Checksum",
  "replayed",
] as const;

function exactProductionPackageResult(
  value: unknown,
  expectedCampaignId: string,
): { replayed: boolean } | null {
  if (!exactEnumerableDataObject(value, productionPackageResultFields)) {
    return null;
  }

  const descriptors = Object.getOwnPropertyDescriptors(value);
  const campaignId = descriptors.campaignId.value;
  const productionPackageId = descriptors.productionPackageId.value;
  const createdAt = descriptors.createdAt.value;
  const assetCount = descriptors.assetCount.value;
  const totalAssetBytes = descriptors.totalAssetBytes.value;
  const manifestSha256Checksum = descriptors.manifestSha256Checksum.value;
  const packageFingerprintSha256Checksum =
    descriptors.packageFingerprintSha256Checksum.value;
  const replayed = descriptors.replayed.value;

  if (
    !isCanonicalUuid(campaignId)
    || campaignId !== expectedCampaignId
    || !isCanonicalUuid(productionPackageId)
    || !isCanonicalIsoTimestamp(createdAt)
    || !Number.isInteger(assetCount)
    || assetCount < 1
    || assetCount > 25_000
    || !isCanonicalPositiveBigintString(totalAssetBytes)
    || typeof manifestSha256Checksum !== "string"
    || !/^[0-9a-f]{64}$/.test(manifestSha256Checksum)
    || typeof packageFingerprintSha256Checksum !== "string"
    || !/^[0-9a-f]{64}$/.test(packageFingerprintSha256Checksum)
    || typeof replayed !== "boolean"
  ) {
    return null;
  }

  return { replayed };
}

const productionPackageErrorMessages = {
  AUTH_REQUIRED: "Sign in again to create the production package.",
  CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID:
    "You are not authorized to create this production package.",
  CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED:
    "You are not authorized to create this production package.",
  CAMPAIGN_NOT_FOUND: "The campaign is no longer available.",
  CAMPAIGN_PRODUCTION_RELEASE_REQUIRED:
    "Release the campaign for production before creating its production package.",
  CAMPAIGN_PRODUCTION_PACKAGE_SOURCE_STATUS_INVALID:
    "The campaign is not ready for production-package creation.",
  CAMPAIGN_PRODUCTION_PACKAGE_ALREADY_EXISTS:
    "A production package already exists. Refresh the page to view its current status.",
  CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT:
    "This production-package request conflicts with an earlier operation.",
  CAMPAIGN_PRODUCTION_PACKAGE_SPECIFICATIONS_INVALID:
    "Production specifications are invalid.",
  CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH:
    "Campaign artwork could not be verified. Review the current artwork.",
  CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH:
    "Campaign artwork storage evidence could not be verified. Review the current artwork.",
  CAMPAIGN_PRODUCTION_PACKAGE_CONCURRENT_STATE_CHANGE:
    "The campaign changed while production-package creation was in progress. Refresh the page and try again.",
  CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE:
    "Production package could not be created safely.",
} as const;

type ProductionPackageErrorToken = keyof typeof productionPackageErrorMessages;

function productionPackageFailure(
  message = "Production package could not be created safely.",
): CreateCampaignProductionPackageActionResult {
  return { ok: false, message, refreshRecommended: false };
}

function mapProductionPackageError(
  error: unknown,
  errorConstructor: (new (token: string) => Error) | null,
): CreateCampaignProductionPackageActionResult {
  if (!errorConstructor || !(error instanceof errorConstructor)) {
    return productionPackageFailure();
  }

  const message = Object.getOwnPropertyDescriptor(error, "message");
  if (
    !message
    || !Object.hasOwn(message, "value")
    || typeof message.value !== "string"
    || !Object.hasOwn(productionPackageErrorMessages, message.value)
  ) {
    return productionPackageFailure();
  }

  return productionPackageFailure(
    productionPackageErrorMessages[message.value as ProductionPackageErrorToken],
  );
}

export async function createCampaignProductionPackage(
  input: CreateCampaignProductionPackageInput,
): Promise<CreateCampaignProductionPackageActionResult> {
  const parsed = validateCreateCampaignProductionPackageInput(input);
  if (!parsed) {
    return productionPackageFailure("Review the production package details.");
  }

  let errorConstructor: (new (token: string) => Error) | null = null;
  try {
    const productionPackage = await import("@/lib/production-package");
    errorConstructor = productionPackage.ProductionPackageError;
    const result = await productionPackage.prepareCampaignProductionPackage({
      campaignId: parsed.campaignId,
      operationId: parsed.operationId,
      specifications:
        parsed.specifications as ProductionPackageSpecificationsInput,
    });
    const exactResult = exactProductionPackageResult(
      result,
      parsed.campaignId,
    );
    if (!exactResult) return productionPackageFailure();

    return {
      ok: true,
      message: exactResult.replayed
        ? "Production package was already created successfully."
        : "Production package created successfully.",
      replayed: exactResult.replayed,
      refreshRecommended: true,
    };
  } catch (error) {
    console.error("Campaign production package creation failed");
    return mapProductionPackageError(error, errorConstructor);
  }
}

export type SubmitCampaignToPrinterInput = {
  campaignId: string;
  operationId: string;
  submissionMethod:
    | "email"
    | "printer_portal"
    | "secure_file_transfer"
    | "other";
  printerName: string;
  externalReference: string | null;
};

export type SubmitCampaignToPrinterActionResult =
  | {
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }
  | {
      ok: false;
      message: string;
      refreshRecommended: false;
    };

const printerSubmissionInputFields = [
  "campaignId",
  "operationId",
  "submissionMethod",
  "printerName",
  "externalReference",
] as const;

const printerSubmissionMethods = [
  "email",
  "printer_portal",
  "secure_file_transfer",
  "other",
] as const;

const printerSubmissionControlCharacters = /[\u0000-\u001f\u007f-\u009f]/u;

function isPrinterSubmissionMethod(
  value: unknown,
): value is SubmitCampaignToPrinterInput["submissionMethod"] {
  return typeof value === "string"
    && (printerSubmissionMethods as readonly string[]).includes(value);
}

function isSafePrinterNameInput(value: unknown): value is string {
  return typeof value === "string"
    && value.trim().length > 0
    && value.length <= 160
    && !printerSubmissionControlCharacters.test(value);
}

function validateSubmitCampaignToPrinterInput(
  value: unknown,
): SubmitCampaignToPrinterInput | null {
  if (!exactEnumerableDataObject(value, printerSubmissionInputFields)) {
    return null;
  }

  const descriptors = Object.getOwnPropertyDescriptors(value);
  const campaignId = descriptors.campaignId.value;
  const operationId = descriptors.operationId.value;
  const submissionMethod = descriptors.submissionMethod.value;
  const printerName = descriptors.printerName.value;
  const externalReference = descriptors.externalReference.value;

  if (
    !isCanonicalUuid(campaignId)
    || !isCanonicalUuid(operationId)
    || !isPrinterSubmissionMethod(submissionMethod)
    || !isSafePrinterNameInput(printerName)
    || (typeof externalReference !== "string" && externalReference !== null)
  ) {
    return null;
  }

  return {
    campaignId,
    operationId,
    submissionMethod,
    printerName,
    externalReference,
  };
}

const printerSubmissionResultFields = [
  "campaign_id",
  "previous_status",
  "current_status",
  "submitted_at",
  "submission_method",
  "printer_name",
  "external_reference",
  "replayed",
] as const;

function isAuthoritativePrinterName(value: unknown): value is string {
  return typeof value === "string"
    && value.length > 0
    && value.length <= 160
    && value === value.trim()
    && !printerSubmissionControlCharacters.test(value)
    && !/[<>]/u.test(value);
}

function isAuthoritativeExternalReference(
  value: unknown,
): value is string | null {
  return value === null
    || (
      typeof value === "string"
      && value.length > 0
      && value.length <= 200
      && value === value.trim()
      && !printerSubmissionControlCharacters.test(value)
      && !/[<>]/u.test(value)
    );
}

function exactCampaignPrinterSubmissionRow(
  data: unknown,
  expectedCampaignId: string,
): { replayed: boolean } | null {
  if (!Array.isArray(data) || data.length !== 1) return null;

  const row = data[0];
  if (!exactEnumerableDataObject(row, printerSubmissionResultFields)) {
    return null;
  }

  const descriptors = Object.getOwnPropertyDescriptors(row);
  const campaignId = descriptors.campaign_id.value;
  const previousStatus = descriptors.previous_status.value;
  const currentStatus = descriptors.current_status.value;
  const submittedAt = descriptors.submitted_at.value;
  const submissionMethod = descriptors.submission_method.value;
  const printerName = descriptors.printer_name.value;
  const externalReference = descriptors.external_reference.value;
  const replayed = descriptors.replayed.value;

  if (
    !isCanonicalUuid(campaignId)
    || campaignId !== expectedCampaignId
    || previousStatus !== "ready_for_print"
    || currentStatus !== "sent_to_printer"
    || !isCanonicalIsoTimestamp(submittedAt)
    || !isPrinterSubmissionMethod(submissionMethod)
    || !isAuthoritativePrinterName(printerName)
    || !isAuthoritativeExternalReference(externalReference)
    || typeof replayed !== "boolean"
  ) {
    return null;
  }

  return { replayed };
}

const printerSubmissionErrorCodes = {
  AUTH_REQUIRED: ["28000"],
  CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID: ["22023", "42501"],
  CAMPAIGN_PRINTER_SUBMISSION_NOT_AUTHORIZED: ["42501"],
  CAMPAIGN_PRINTER_SUBMISSION_INVALID: ["22023"],
  CAMPAIGN_NOT_FOUND: ["22023"],
  CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED: ["55000"],
  CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE: ["55000"],
  CAMPAIGN_PRINTER_SUBMISSION_SOURCE_STATUS_INVALID: ["55000"],
  CAMPAIGN_PRINTER_SUBMISSION_OPERATION_CONFLICT: ["55000"],
  CAMPAIGN_ALREADY_SUBMITTED_TO_PRINTER: ["55000"],
  CAMPAIGN_PRINTER_SUBMISSION_CONCURRENT_STATE_CHANGE: ["40001"],
  CAMPAIGN_PRINTER_SUBMISSION_INVARIANT_FAILURE: ["55000"],
  CAMPAIGN_PRINTER_SUBMISSION_REQUIRED: ["55000"],
  CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED: ["55000"],
} as const;

type PrinterSubmissionErrorToken = keyof typeof printerSubmissionErrorCodes;

function printerSubmissionFailure(
  message = "Campaign could not be submitted to the printer safely.",
): SubmitCampaignToPrinterActionResult {
  return { ok: false, message, refreshRecommended: false };
}

function printerSubmissionErrorToken(
  error: unknown,
): PrinterSubmissionErrorToken | null {
  if (typeof error !== "object" || error === null) return null;

  const descriptors = Object.getOwnPropertyDescriptors(error);
  const code = descriptors.code;
  const message = descriptors.message;
  if (
    !code
    || !message
    || !Object.hasOwn(code, "value")
    || !Object.hasOwn(message, "value")
    || code.enumerable !== true
    || message.enumerable !== true
    || typeof code.value !== "string"
    || typeof message.value !== "string"
    || !Object.hasOwn(printerSubmissionErrorCodes, message.value)
  ) {
    return null;
  }

  const token = message.value as PrinterSubmissionErrorToken;
  const acceptedCodes = printerSubmissionErrorCodes[token] as readonly string[];
  return acceptedCodes.includes(code.value) ? token : null;
}

function mapPrinterSubmissionError(
  error: unknown,
): SubmitCampaignToPrinterActionResult {
  const token = printerSubmissionErrorToken(error);

  if (token === "AUTH_REQUIRED") {
    return printerSubmissionFailure(
      "Sign in again to submit this campaign to a printer.",
    );
  }
  if (
    token === "CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID"
    || token === "CAMPAIGN_PRINTER_SUBMISSION_NOT_AUTHORIZED"
  ) {
    return printerSubmissionFailure(
      "You are not authorized to submit this campaign to a printer.",
    );
  }
  if (token === "CAMPAIGN_PRINTER_SUBMISSION_INVALID") {
    return printerSubmissionFailure(
      "Printer submission information is invalid.",
    );
  }
  if (token === "CAMPAIGN_NOT_FOUND") {
    return printerSubmissionFailure("The campaign is no longer available.");
  }
  if (
    token === "CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED"
    || token === "CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE"
  ) {
    return printerSubmissionFailure(
      "A valid production package is required before printer submission.",
    );
  }
  if (token === "CAMPAIGN_PRINTER_SUBMISSION_SOURCE_STATUS_INVALID") {
    return printerSubmissionFailure(
      "The campaign is not ready for printer submission.",
    );
  }
  if (token === "CAMPAIGN_PRINTER_SUBMISSION_OPERATION_CONFLICT") {
    return printerSubmissionFailure(
      "This printer-submission request conflicts with an earlier operation.",
    );
  }
  if (token === "CAMPAIGN_ALREADY_SUBMITTED_TO_PRINTER") {
    return printerSubmissionFailure(
      "This campaign has already been submitted to a printer.",
    );
  }
  if (token === "CAMPAIGN_PRINTER_SUBMISSION_CONCURRENT_STATE_CHANGE") {
    return printerSubmissionFailure(
      "The campaign changed while printer submission was in progress. Refresh the page and try again.",
    );
  }

  return printerSubmissionFailure();
}

export async function submitCampaignToPrinter(
  input: SubmitCampaignToPrinterInput,
): Promise<SubmitCampaignToPrinterActionResult> {
  const parsed = validateSubmitCampaignToPrinterInput(input);
  if (!parsed) {
    return printerSubmissionFailure(
      "Printer submission information is invalid.",
    );
  }

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc(
      "submit_campaign_to_printer",
      {
        p_org_id: organizationId,
        p_campaign_id: parsed.campaignId,
        p_operation_id: parsed.operationId,
        p_submission_method: parsed.submissionMethod,
        p_printer_name: parsed.printerName,
        p_external_reference: parsed.externalReference,
      },
    );

    if (error) {
      console.error("Campaign printer submission failed");
      return mapPrinterSubmissionError(error);
    }

    const row = exactCampaignPrinterSubmissionRow(data, parsed.campaignId);
    if (!row) return printerSubmissionFailure();

    return {
      ok: true,
      message: row.replayed
        ? "Campaign was already submitted to the printer successfully."
        : "Campaign submitted to printer successfully.",
      replayed: row.replayed,
      refreshRecommended: true,
    };
  } catch {
    console.error("Campaign printer submission failed unexpectedly");
    return printerSubmissionFailure();
  }
}

export type RecordCampaignFulfillmentInput = {
  campaignId: string;
  operationId: string;
  fulfillmentKind: "mailed" | "published";
  occurredAt: string;
  actualQuantity: number | null;
  confirmationSource: string;
  evidenceReference: string;
  discrepancyNote: string | null;
};

export type CampaignCloseoutActionResult =
  | { ok: true; message: string; replayed: boolean; refreshRecommended: true }
  | { ok: false; message: string; refreshRecommended: false };

const fulfillmentInputFields = ["campaignId", "operationId", "fulfillmentKind", "occurredAt",
  "actualQuantity", "confirmationSource", "evidenceReference", "discrepancyNote"] as const;
const completionInputFields = ["campaignId", "operationId"] as const;
const controlCharacters = /[\u0000-\u001f\u007f-\u009f]/u;

function normalizedCloseoutText(value: unknown, max: number, optional = false): string | null {
  if (optional && value === null) return null;
  if (typeof value !== "string") return null;
  const normalized = value.normalize("NFKC").trim();
  return [...normalized].length >= 1 && [...normalized].length <= max
    && !controlCharacters.test(normalized) && !/[<>]/u.test(normalized)
    ? normalized : null;
}

function validateFulfillmentInput(value: unknown): RecordCampaignFulfillmentInput | null {
  if (!exactEnumerableDataObject(value, fulfillmentInputFields)) return null;
  const input = value as Record<string, unknown>;
  const confirmationSource = normalizedCloseoutText(input.confirmationSource, 160);
  const evidenceReference = normalizedCloseoutText(input.evidenceReference, 500);
  const discrepancyNote = normalizedCloseoutText(input.discrepancyNote, 2000, true);
  if (!isCanonicalUuid(input.campaignId) || !isCanonicalUuid(input.operationId)
    || (input.fulfillmentKind !== "mailed" && input.fulfillmentKind !== "published")
    || typeof input.occurredAt !== "string" || !Number.isFinite(Date.parse(input.occurredAt))
    || !(input.actualQuantity === null || (Number.isInteger(input.actualQuantity)
      && Number(input.actualQuantity) >= 1 && Number(input.actualQuantity) <= 10_000_000))
    || confirmationSource === null || evidenceReference === null
    || (input.discrepancyNote !== null && discrepancyNote === null)) return null;
  return {
    campaignId: input.campaignId, operationId: input.operationId,
    fulfillmentKind: input.fulfillmentKind, occurredAt: new Date(input.occurredAt).toISOString(),
    actualQuantity: input.actualQuantity as number | null, confirmationSource,
    evidenceReference, discrepancyNote,
  };
}

function closeoutFailure(message = "Production closeout could not be completed safely."): CampaignCloseoutActionResult {
  return { ok: false, message, refreshRecommended: false };
}

function closeoutErrorMessage(error: unknown): string {
  const message = typeof error === "object" && error !== null
    && Object.getOwnPropertyDescriptor(error, "message")?.enumerable === true
    ? Object.getOwnPropertyDescriptor(error, "message")?.value : null;
  if (typeof message !== "string") return "Production closeout could not be completed safely.";
  if (message === "AUTH_REQUIRED") return "Sign in again to complete this production step.";
  if (message.includes("NOT_AUTHORIZED")) return "You are not authorized to complete this production step.";
  if (message.includes("OPERATION_CONFLICT")) return "This request conflicts with an earlier closeout operation.";
  if (message.includes("PACKAGE_STALE")) return "The submitted production package needs investigation before closeout can continue.";
  if (message.includes("SOURCE_STATUS_INVALID") || message.includes("ALREADY_")) return "The Campaign changed. Refresh before continuing closeout.";
  if (message.includes("INVALID")) return "Review the closeout information and try again.";
  return "Production closeout could not be completed safely.";
}

function exactFulfillmentResult(data: unknown, campaignId: string): { replayed: boolean } | null {
  const fields = ["campaign_id", "previous_status", "current_status", "fulfillment_kind", "occurred_at",
    "actual_quantity", "confirmation_source", "evidence_reference", "discrepancy_note", "replayed"] as const;
  if (!Array.isArray(data) || data.length !== 1 || !exactEnumerableDataObject(data[0], fields)) return null;
  const row = data[0] as Record<string, unknown>;
  if (row.campaign_id !== campaignId || row.previous_status !== "sent_to_printer"
    || row.current_status !== "mailed_or_published"
    || (row.fulfillment_kind !== "mailed" && row.fulfillment_kind !== "published")
    || !isCanonicalIsoTimestamp(row.occurred_at) || typeof row.replayed !== "boolean"
    || normalizedCloseoutText(row.confirmation_source, 160) !== row.confirmation_source
    || normalizedCloseoutText(row.evidence_reference, 500) !== row.evidence_reference
    || !(row.actual_quantity === null || (Number.isInteger(row.actual_quantity) && Number(row.actual_quantity) >= 1))
    || !(row.discrepancy_note === null || normalizedCloseoutText(row.discrepancy_note, 2000) === row.discrepancy_note)) return null;
  return { replayed: row.replayed };
}

export async function recordCampaignFulfillment(
  input: RecordCampaignFulfillmentInput,
): Promise<CampaignCloseoutActionResult> {
  const parsed = validateFulfillmentInput(input);
  if (!parsed) return closeoutFailure("Review the fulfillment evidence and try again.");
  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc("record_campaign_fulfillment", {
      p_org_id: organizationId, p_campaign_id: parsed.campaignId,
      p_operation_id: parsed.operationId, p_fulfillment_kind: parsed.fulfillmentKind,
      p_occurred_at: parsed.occurredAt, p_actual_quantity: parsed.actualQuantity,
      p_confirmation_source: parsed.confirmationSource,
      p_evidence_reference: parsed.evidenceReference,
      p_discrepancy_note: parsed.discrepancyNote,
    });
    if (error) return closeoutFailure(closeoutErrorMessage(error));
    const result = exactFulfillmentResult(data, parsed.campaignId);
    if (!result) return closeoutFailure();
    revalidatePath("/dashboard");
    revalidatePath(`/campaigns/${parsed.campaignId}`);
    return { ok: true, message: result.replayed ? "Fulfillment evidence was already recorded successfully." : "Fulfillment evidence recorded.", replayed: result.replayed, refreshRecommended: true };
  } catch { return closeoutFailure(); }
}

export type CompleteCampaignCloseoutInput = { campaignId: string; operationId: string };

export async function completeCampaignCloseout(
  input: CompleteCampaignCloseoutInput,
): Promise<CampaignCloseoutActionResult> {
  if (!exactEnumerableDataObject(input, completionInputFields)
    || !isCanonicalUuid(input.campaignId) || !isCanonicalUuid(input.operationId)) return closeoutFailure();
  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc("complete_campaign_closeout", {
      p_org_id: organizationId, p_campaign_id: input.campaignId, p_operation_id: input.operationId,
    });
    if (error) return closeoutFailure(closeoutErrorMessage(error));
    const fields = ["campaign_id", "previous_status", "current_status", "completed_at", "completed_placement_count", "replayed"] as const;
    if (!Array.isArray(data) || data.length !== 1 || !exactEnumerableDataObject(data[0], fields)) return closeoutFailure();
    const row = data[0] as Record<string, unknown>;
    if (row.campaign_id !== input.campaignId || row.previous_status !== "mailed_or_published"
      || row.current_status !== "completed" || !isCanonicalIsoTimestamp(row.completed_at)
      || !Number.isInteger(row.completed_placement_count) || Number(row.completed_placement_count) < 0
      || typeof row.replayed !== "boolean") return closeoutFailure();
    revalidatePath("/dashboard");
    revalidatePath(`/campaigns/${input.campaignId}`);
    return { ok: true, message: row.replayed ? "Campaign closeout was already completed successfully." : "Campaign completed.", replayed: row.replayed, refreshRecommended: true };
  } catch { return closeoutFailure(); }
}

export type CreateCampaignRenewalOpportunityInput = {
  candidateKey: string;
  operationId: string;
  nextFollowUpOn: string;
};

export type CreateCampaignRenewalOpportunityActionResult =
  | { ok: true; message: string; replayed: boolean; refreshRecommended: true }
  | { ok: false; message: string; refreshRecommended: false };

const renewalOpportunityInputFields = [
  "candidateKey",
  "operationId",
  "nextFollowUpOn",
] as const;
const renewalOpportunityResultFields = [
  "opportunity_key",
  "advertiser_name",
  "source_campaign_name",
  "next_follow_up_on",
  "assigned_owner_name",
  "replayed",
] as const;
const renewalCandidateKey = /^ccn1_[0-9a-f]{64}$/;
const renewalOpportunityKey = /^cc1_[0-9a-f]{64}$/;
const canonicalDatePattern = /^(\d{4})-(\d{2})-(\d{2})$/;
const renewalUuidInText = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i;
const unsafeRenewalDisplay = /(?:https?:\/\/|www\.)|(?:sqlstate|organization_id|membership_id|storage_object|receipt_id|allocation_id|waiver_id)/i;

function isCanonicalDate(value: unknown): value is string {
  if (typeof value !== "string") return false;
  const match = canonicalDatePattern.exec(value);
  if (!match) return false;
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const date = new Date(0);
  date.setUTCFullYear(year, month - 1, day);
  date.setUTCHours(0, 0, 0, 0);
  return year >= 1
    && date.getUTCFullYear() === year
    && date.getUTCMonth() === month - 1
    && date.getUTCDate() === day;
}

function renewalFailure(
  message = "Renewal follow-up could not be started safely.",
): CreateCampaignRenewalOpportunityActionResult {
  return { ok: false, message, refreshRecommended: false };
}

function renewalErrorToken(error: unknown): string | null {
  if (typeof error !== "object" || error === null) return null;
  const descriptors = Object.getOwnPropertyDescriptors(error);
  const code = descriptors.code;
  const message = descriptors.message;
  if (!code || !message || !("value" in code) || !("value" in message)
    || !code.enumerable || !message.enumerable
    || typeof code.value !== "string" || typeof message.value !== "string") {
    return null;
  }
  const accepted = new Map<string, string>([
    ["28000:AUTH_REQUIRED", "auth"],
    ["42501:NOT_AUTHORIZED", "unauthorized"],
    ["22023:RENEWAL_OPPORTUNITY_INVALID", "invalid"],
    ["55000:RENEWAL_OPERATION_CONFLICT", "conflict"],
    ["55000:RENEWAL_ALREADY_ACTIVE", "active"],
    ["40001:RENEWAL_CONCURRENT_STATE_CHANGE", "concurrent"],
  ]);
  return accepted.get(`${code.value}:${message.value}`) ?? null;
}

function mapRenewalError(
  error: unknown,
): CreateCampaignRenewalOpportunityActionResult {
  switch (renewalErrorToken(error)) {
    case "auth":
      return renewalFailure("Sign in again to start renewal follow-up.");
    case "unauthorized":
      return renewalFailure("This renewal candidate is no longer available to you.");
    case "invalid":
      return renewalFailure("Review the renewal follow-up date and try again.");
    case "conflict":
      return renewalFailure("This request conflicts with an earlier renewal operation.");
    case "active":
      return renewalFailure("Renewal follow-up is already active for this completed sale.");
    case "concurrent":
      return renewalFailure("The renewal candidate changed. Refresh the page and try again.");
    default:
      return renewalFailure();
  }
}

function exactRenewalResult(data: unknown): { replayed: boolean } | null {
  if (!Array.isArray(data) || data.length !== 1
    || !exactEnumerableDataObject(data[0], renewalOpportunityResultFields)) {
    return null;
  }
  const row = data[0] as Record<string, unknown>;
  if (!renewalOpportunityKey.test(String(row.opportunity_key))
    || !safeRenewalLabel(row.advertiser_name, 160)
    || !safeRenewalLabel(row.source_campaign_name, 160)
    || !safeRenewalLabel(row.assigned_owner_name, 200)
    || !isCanonicalDate(row.next_follow_up_on)
    || typeof row.replayed !== "boolean") {
    return null;
  }
  return { replayed: row.replayed };
}

function safeRenewalLabel(value: unknown, maximum: number): value is string {
  return normalizedCloseoutText(value, maximum) === value
    && !renewalUuidInText.test(value as string)
    && !unsafeRenewalDisplay.test(value as string);
}

export async function createCampaignRenewalOpportunity(
  input: CreateCampaignRenewalOpportunityInput,
): Promise<CreateCampaignRenewalOpportunityActionResult> {
  if (!exactEnumerableDataObject(input, renewalOpportunityInputFields)
    || !renewalCandidateKey.test(String(input.candidateKey))
    || !isCanonicalUuid(input.operationId)
    || !isCanonicalDate(input.nextFollowUpOn)) {
    return renewalFailure("Review the renewal follow-up date and try again.");
  }
  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc("create_campaign_renewal_opportunity", {
      p_org_id: organizationId,
      p_candidate_key: input.candidateKey,
      p_operation_id: input.operationId,
      p_next_follow_up_on: input.nextFollowUpOn,
    });
    if (error) return mapRenewalError(error);
    const result = exactRenewalResult(data);
    if (!result) return renewalFailure();
    revalidatePath("/dashboard");
    revalidatePath("/pipeline");
    return {
      ok: true,
      message: result.replayed
        ? "Renewal follow-up was already started successfully."
        : "Renewal follow-up started.",
      replayed: result.replayed,
      refreshRecommended: true,
    };
  } catch {
    return renewalFailure();
  }
}

export type EnsurePlacementPaymentRequirementInput = {
  placementId: string;
};

export type ConfirmReservedPlacementInput = {
  placementId: string;
  operationId: string;
};

export type PlacementConfirmationActionResult =
  | {
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }
  | {
      ok: false;
      message: string;
      refreshRecommended: boolean;
    };

export type RecordPaymentReceiptInput = {
  operationId: string;
  advertiserId: string;
  grossAmount: string;
  currency: string;
  receivedAt: string;
  paymentMethod: "cash" | "check" | "ach" | "card" | "money_order" | "other";
  reference?: string | null;
};

export type ClearPaymentReceiptInput = {
  receiptId: string;
  clearedAt: string;
  clearanceReference?: string | null;
};

export type AllocatePaymentReceiptInput = {
  operationId: string;
  receiptId: string;
  placementId: string;
  allocatedAmount: string;
};

export type RecordPaymentAllocationReversalInput = {
  operationId: string;
  paymentAllocationId: string;
  reversalType: "refund" | "dispute" | "chargeback";
  reversalAmount: string;
  effectiveAt: string;
  reason: string;
};

export type WaivePlacementPaymentRequirementInput = {
  operationId: string;
  placementId: string;
  reason: string;
};

export type FinancialMutationActionResult =
  | {
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }
  | {
      ok: false;
      message: string;
      fieldErrors?: Record<string, string[]>;
      formErrors?: string[];
      refreshRecommended: boolean;
    };

const financialRpcErrorCodes = {
  AUTH_REQUIRED: "28000",
  NOT_AUTHORIZED: "42501",
  PAYMENT_ALLOCATION_INVALID: "22023",
  PAYMENT_ALLOCATION_NOT_FOUND: "22023",
  PAYMENT_ALLOCATION_REVERSAL_INVALID: "22023",
  PAYMENT_RECEIPT_ADVERTISER_NOT_FOUND: "22023",
  PAYMENT_RECEIPT_CLEARANCE_INVALID: "22023",
  PAYMENT_RECEIPT_INVALID: "22023",
  PAYMENT_RECEIPT_NOT_FOUND: "22023",
  PLACEMENT_NOT_FOUND: "22023",
  PLACEMENT_PAYMENT_REQUIREMENT_INVALID: "22023",
  PLACEMENT_PAYMENT_WAIVER_INVALID: "22023",
  PAYMENT_ALLOCATION_OVERREVERSED: "23514",
  PAYMENT_RECEIPT_OVERALLOCATED: "23514",
  PAYMENT_ALLOCATION_ADVERTISER_MISMATCH: "55000",
  PAYMENT_ALLOCATION_CURRENCY_MISMATCH: "55000",
  PAYMENT_ALLOCATION_IDEMPOTENCY_CONFLICT: "55000",
  PAYMENT_ALLOCATION_PLACEMENT_INVALID_STATE: "55000",
  PAYMENT_ALLOCATION_RECEIPT_NOT_CLEARED: "55000",
  PAYMENT_ALLOCATION_RELATIONSHIP_CONFLICT: "55000",
  PAYMENT_ALLOCATION_REVERSAL_IDEMPOTENCY_CONFLICT: "55000",
  PAYMENT_RECEIPT_CLEARANCE_CONFLICT: "55000",
  PAYMENT_RECEIPT_IDEMPOTENCY_CONFLICT: "55000",
  PAYMENT_RECEIPT_STATE_CONFLICT: "55000",
  PLACEMENT_CANCELED: "55000",
  PLACEMENT_PAYMENT_RELATIONSHIP_CONFLICT: "55000",
  PLACEMENT_PAYMENT_REQUIREMENT_CONFLICT: "55000",
  PLACEMENT_PAYMENT_REQUIREMENT_INVALID_STATE: "55000",
  PLACEMENT_PAYMENT_REQUIREMENT_NOT_FOUND: "55000",
  PLACEMENT_PAYMENT_WAIVER_ALREADY_EXISTS: "55000",
  PLACEMENT_PAYMENT_WAIVER_IDEMPOTENCY_CONFLICT: "55000",
  PLACEMENT_PAYMENT_WAIVER_INVALID_STATE: "55000",
} as const;

type FinancialRpcErrorToken = keyof typeof financialRpcErrorCodes;

function financialFailure(
  message: string,
  refreshRecommended: boolean,
  fieldErrors?: Record<string, string[]>,
  formErrors?: string[],
): FinancialMutationActionResult {
  return {
    ok: false,
    message,
    ...(fieldErrors ? { fieldErrors } : {}),
    ...(formErrors ? { formErrors } : {}),
    refreshRecommended,
  };
}

function financialValidationFailure(error: z.ZodError): FinancialMutationActionResult {
  const validation = pathKeyedValidationErrors(error);
  return financialFailure(
    "Review the financial transaction details.",
    false,
    validation.errors,
    validation.formErrors,
  );
}

function financialRpcErrorToken(error: unknown): FinancialRpcErrorToken | null {
  if (typeof error !== "object" || error === null) return null;

  const descriptors = Object.getOwnPropertyDescriptors(error);
  const code = descriptors.code;
  const message = descriptors.message;
  if (
    !code
    || !message
    || !Object.hasOwn(code, "value")
    || !Object.hasOwn(message, "value")
    || code.enumerable !== true
    || message.enumerable !== true
    || typeof code.value !== "string"
    || typeof message.value !== "string"
  ) {
    return null;
  }

  const token = message.value.trim();
  if (!Object.hasOwn(financialRpcErrorCodes, token)) return null;

  const accepted = token as FinancialRpcErrorToken;
  return code.value === financialRpcErrorCodes[accepted] ? accepted : null;
}

function mapFinancialRpcError(error: unknown): FinancialMutationActionResult {
  const token = financialRpcErrorToken(error);

  if (token === "AUTH_REQUIRED" || token === "NOT_AUTHORIZED") {
    return financialFailure(
      "You are no longer authorized to manage this financial transaction.",
      true,
    );
  }
  if (
    token === "PLACEMENT_NOT_FOUND"
    || token === "PAYMENT_RECEIPT_ADVERTISER_NOT_FOUND"
    || token === "PAYMENT_RECEIPT_NOT_FOUND"
    || token === "PAYMENT_ALLOCATION_NOT_FOUND"
    || token === "PLACEMENT_PAYMENT_REQUIREMENT_NOT_FOUND"
  ) {
    return financialFailure(
      "The related financial record is no longer available.",
      true,
    );
  }
  if (token === "PLACEMENT_CANCELED") {
    return financialFailure(
      "Financial changes cannot be recorded for a canceled placement.",
      true,
    );
  }
  if (token === "PAYMENT_RECEIPT_OVERALLOCATED") {
    return financialFailure(
      "The allocation exceeds the receipt amount still available.",
      true,
    );
  }
  if (token === "PAYMENT_ALLOCATION_OVERREVERSED") {
    return financialFailure(
      "The reversal exceeds the allocation amount still reversible.",
      true,
    );
  }
  if (token === "PAYMENT_ALLOCATION_RECEIPT_NOT_CLEARED") {
    return financialFailure(
      "The allocation cannot be reversed until its receipt is cleared.",
      true,
    );
  }
  if (token?.endsWith("_INVALID")) {
    return financialFailure(
      "Review the financial transaction details.",
      false,
    );
  }
  if (token === "PLACEMENT_PAYMENT_WAIVER_ALREADY_EXISTS") {
    return financialFailure(
      "This payment requirement has already been waived.",
      true,
    );
  }
  if (token) {
    return financialFailure(
      "The financial state changed. Refresh the payment workspace and try again.",
      true,
    );
  }

  return financialFailure(
    "The financial transaction could not be completed.",
    false,
  );
}

function exactFinancialRpcRow(
  data: unknown,
  fields: readonly string[],
): Record<string, unknown> | null {
  if (!Array.isArray(data) || data.length !== 1) return null;

  const row = data[0];
  if (typeof row !== "object" || row === null || Array.isArray(row)) {
    return null;
  }

  const prototype = Object.getPrototypeOf(row);
  if (prototype !== Object.prototype && prototype !== null) return null;

  const ownKeys = Reflect.ownKeys(row);
  if (
    ownKeys.length !== fields.length
    || ownKeys.some((key) => typeof key !== "string" || !fields.includes(key))
  ) {
    return null;
  }

  const descriptors = Object.getOwnPropertyDescriptors(row);
  return fields.every((field) => {
    const descriptor = descriptors[field];
    return descriptor !== undefined
      && Object.hasOwn(descriptor, "value")
      && descriptor.enumerable === true
      && typeof descriptor.get === "undefined"
      && typeof descriptor.set === "undefined";
  })
    ? row as Record<string, unknown>
    : null;
}

function revalidatePaymentsAfterFinancialMutation(): void {
  try {
    revalidatePath("/payments");
  } catch {
    console.error("Financial payment revalidation failed");
  }
}

const requirementResultFields = [
  "payment_requirement_id",
  "placement_id",
  "required_amount_cents",
  "currency",
  "requirement_basis",
  "replayed",
] as const;

const placementConfirmationResultFields = [
  "placement_id",
  "campaign_id",
  "campaign_slot_id",
  "previous_placement_status",
  "current_placement_status",
  "previous_slot_status",
  "current_slot_status",
  "placement_confirmation_id",
  "confirmed_at",
  "replayed",
] as const;

function placementConfirmationFailure(
  message: string,
  refreshRecommended = false,
): PlacementConfirmationActionResult {
  return { ok: false, message, refreshRecommended };
}

function mapPlacementConfirmationError(
  error: unknown,
): PlacementConfirmationActionResult {
  const message = typeof error === "object" && error !== null && "message" in error
    ? String(error.message)
    : "";

  if (message.includes("PLACEMENT_CONFIRMATION_PAYMENT_REQUIREMENT_MISSING")
    || message.includes("PLACEMENT_CONFIRMATION_PAYMENT_NOT_SATISFIED")) {
    return placementConfirmationFailure(
      "Confirm Sale is available after the full payment requirement is satisfied.",
      true,
    );
  }
  if (message.includes("PLACEMENT_CONFIRMATION_FINANCIAL_EVIDENCE_CONFLICT")) {
    return placementConfirmationFailure(
      "Financial evidence needs administrative review before this sale can be confirmed.",
      true,
    );
  }
  if (message.includes("PLACEMENT_ALREADY_CONFIRMED")) {
    return placementConfirmationFailure(
      "This sale is already confirmed. Refresh to see the current result.",
      true,
    );
  }
  if (message.includes("PLACEMENT_CONFIRMATION_NOT_AUTHORIZED")
    || message.includes("PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID")
    || message.includes("AUTH_REQUIRED")) {
    return placementConfirmationFailure(
      "You are no longer authorized to confirm this sale.",
      true,
    );
  }
  if (message.includes("PLACEMENT_CONFIRMATION_CAMPAIGN_STATUS_INVALID")
    || message.includes("PLACEMENT_CONFIRMATION_SOURCE_STATUS_INVALID")
    || message.includes("PLACEMENT_CONFIRMATION_SLOT_STATUS_INVALID")
    || message.includes("PLACEMENT_CONFIRMATION_RELATIONSHIP_CONFLICT")
    || message.includes("PLACEMENT_CONFIRMATION_CONCURRENT_STATE_CHANGE")
    || message.includes("PLACEMENT_NOT_FOUND")) {
    return placementConfirmationFailure(
      "The reservation changed and can no longer be confirmed from this view.",
      true,
    );
  }
  if (message.includes("PLACEMENT_CONFIRMATION_OPERATION_CONFLICT")) {
    return placementConfirmationFailure(
      "This confirmation attempt no longer matches the reservation. Try again.",
      true,
    );
  }
  return placementConfirmationFailure(
    "The sale could not be confirmed safely. Refresh and try again.",
    true,
  );
}

export async function confirmReservedPlacement(
  input: ConfirmReservedPlacementInput,
): Promise<PlacementConfirmationActionResult> {
  const parsed = confirmReservedPlacementSchema.safeParse(input);
  if (!parsed.success) {
    return placementConfirmationFailure("The sale confirmation request is invalid.");
  }

  try {
    const { supabase, organizationId, membership } = await getCurrentContext();
    if (!canConfirmReservedPlacement(membership.role)) {
      return placementConfirmationFailure(
        "You are not authorized to confirm this sale.",
      );
    }
    const { data, error } = await supabase.rpc("confirm_reserved_placement", {
      p_org_id: organizationId,
      p_placement_id: parsed.data.placementId,
      p_operation_id: parsed.data.operationId,
    });
    if (error) return mapPlacementConfirmationError(error);

    const rows = Array.isArray(data) ? data : data ? [data] : [];
    const row = rows[0];
    if (rows.length !== 1
      || !hasExactOwnDataKeys(row, placementConfirmationResultFields)
      || Object.keys(row).length !== placementConfirmationResultFields.length
      || row.placement_id !== parsed.data.placementId
      || !isCanonicalUuid(String(row.campaign_id))
      || !isCanonicalUuid(String(row.campaign_slot_id))
      || row.previous_placement_status !== "reserved"
      || row.current_placement_status !== "confirmed"
      || row.previous_slot_status !== "reserved"
      || row.current_slot_status !== "sold"
      || !isCanonicalUuid(String(row.placement_confirmation_id))
      || !isCanonicalIsoTimestamp(row.confirmed_at)
      || typeof row.replayed !== "boolean") {
      return placementConfirmationFailure(
        "The sale changed but its authoritative result was unavailable.",
        true,
      );
    }

    revalidatePath(`/campaigns/${row.campaign_id}`);
    revalidatePath("/campaigns");
    revalidatePath("/payments");
    revalidatePath("/dashboard");
    return {
      ok: true,
      message: "Sale confirmed.",
      replayed: row.replayed,
      refreshRecommended: true,
    };
  } catch (error) {
    return mapPlacementConfirmationError(error);
  }
}

export async function ensurePlacementPaymentRequirement(
  input: EnsurePlacementPaymentRequirementInput,
): Promise<FinancialMutationActionResult> {
  const parsed = ensurePlacementPaymentRequirementSchema.safeParse(input);
  if (!parsed.success) return financialValidationFailure(parsed.error);

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc(
      "ensure_placement_payment_requirement",
      {
        p_org_id: organizationId,
        p_placement_id: parsed.data.placementId,
      },
    );
    if (error) {
      console.error("Placement payment requirement failed");
      return mapFinancialRpcError(error);
    }

    const row = exactFinancialRpcRow(data, requirementResultFields);
    const result = row
      ? placementPaymentRequirementResultSchema.safeParse(row)
      : null;
    if (
      !result
      || !result.success
      || result.data.placement_id !== parsed.data.placementId
    ) {
      return financialFailure(
        "The payment requirement could not be verified.",
        true,
      );
    }

    revalidatePaymentsAfterFinancialMutation();
    return {
      ok: true,
      message: result.data.replayed
        ? "The payment requirement was already established."
        : "Payment requirement established.",
      replayed: result.data.replayed,
      refreshRecommended: true,
    };
  } catch {
    console.error("Placement payment requirement failed unexpectedly");
    return financialFailure(
      "The payment requirement could not be established.",
      false,
    );
  }
}

const receiptResultFields = [
  "receipt_id",
  "advertiser_id",
  "gross_amount_cents",
  "currency",
  "payment_method",
  "received_at",
  "cleared",
  "replayed",
] as const;

export async function recordPaymentReceipt(
  input: RecordPaymentReceiptInput,
): Promise<FinancialMutationActionResult> {
  const parsed = recordPaymentReceiptSchema.safeParse(input);
  if (!parsed.success) return financialValidationFailure(parsed.error);

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc("record_payment_receipt", {
      p_org_id: organizationId,
      p_operation_id: parsed.data.operationId,
      p_advertiser_id: parsed.data.advertiserId,
      p_gross_amount_cents: parsed.data.grossAmount,
      p_currency: parsed.data.currency,
      p_received_at: parsed.data.receivedAt,
      p_payment_method: parsed.data.paymentMethod,
      p_reference: parsed.data.reference,
    });
    if (error) {
      console.error("Payment receipt recording failed");
      return mapFinancialRpcError(error);
    }

    const row = exactFinancialRpcRow(data, receiptResultFields);
    const result = row ? paymentReceiptResultSchema.safeParse(row) : null;
    if (
      !result
      || !result.success
      || result.data.advertiser_id !== parsed.data.advertiserId
      || result.data.currency !== parsed.data.currency
      || result.data.payment_method !== parsed.data.paymentMethod
    ) {
      return financialFailure(
        "The recorded payment receipt could not be verified.",
        true,
      );
    }

    revalidatePaymentsAfterFinancialMutation();
    return {
      ok: true,
      message: result.data.replayed
        ? "This payment receipt was already recorded."
        : "Payment receipt recorded.",
      replayed: result.data.replayed,
      refreshRecommended: true,
    };
  } catch {
    console.error("Payment receipt recording failed unexpectedly");
    return financialFailure(
      "The payment receipt could not be recorded.",
      false,
    );
  }
}

const clearanceResultFields = [
  "receipt_clearance_id",
  "receipt_id",
  "gross_amount_cents",
  "currency",
  "cleared_at",
  "replayed",
] as const;

export async function clearPaymentReceipt(
  input: ClearPaymentReceiptInput,
): Promise<FinancialMutationActionResult> {
  const parsed = clearPaymentReceiptSchema.safeParse(input);
  if (!parsed.success) return financialValidationFailure(parsed.error);

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc("clear_payment_receipt", {
      p_org_id: organizationId,
      p_receipt_id: parsed.data.receiptId,
      p_cleared_at: parsed.data.clearedAt,
      p_clearance_reference: parsed.data.clearanceReference,
    });
    if (error) {
      console.error("Payment receipt clearance failed");
      return mapFinancialRpcError(error);
    }

    const row = exactFinancialRpcRow(data, clearanceResultFields);
    const result = row
      ? paymentReceiptClearanceResultSchema.safeParse(row)
      : null;
    if (
      !result
      || !result.success
      || result.data.receipt_id !== parsed.data.receiptId
    ) {
      return financialFailure(
        "The payment receipt clearance could not be verified.",
        true,
      );
    }

    revalidatePaymentsAfterFinancialMutation();
    return {
      ok: true,
      message: result.data.replayed
        ? "This payment receipt was already cleared."
        : "Payment receipt cleared.",
      replayed: result.data.replayed,
      refreshRecommended: true,
    };
  } catch {
    console.error("Payment receipt clearance failed unexpectedly");
    return financialFailure(
      "The payment receipt could not be cleared.",
      false,
    );
  }
}

const allocationResultFields = [
  "payment_allocation_id",
  "receipt_id",
  "payment_requirement_id",
  "placement_id",
  "allocated_amount_cents",
  "currency",
  "receipt_cleared",
  "replayed",
] as const;

export async function allocatePaymentReceiptToPlacement(
  input: AllocatePaymentReceiptInput,
): Promise<FinancialMutationActionResult> {
  const parsed = allocatePaymentReceiptSchema.safeParse(input);
  if (!parsed.success) return financialValidationFailure(parsed.error);

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc(
      "allocate_payment_receipt_to_placement",
      {
        p_org_id: organizationId,
        p_operation_id: parsed.data.operationId,
        p_receipt_id: parsed.data.receiptId,
        p_placement_id: parsed.data.placementId,
        p_allocated_amount_cents: parsed.data.allocatedAmount,
      },
    );
    if (error) {
      console.error("Payment allocation failed");
      return mapFinancialRpcError(error);
    }

    const row = exactFinancialRpcRow(data, allocationResultFields);
    const result = row ? paymentAllocationResultSchema.safeParse(row) : null;
    if (
      !result
      || !result.success
      || result.data.receipt_id !== parsed.data.receiptId
      || result.data.placement_id !== parsed.data.placementId
    ) {
      return financialFailure(
        "The payment allocation could not be verified.",
        true,
      );
    }

    revalidatePaymentsAfterFinancialMutation();
    return {
      ok: true,
      message: result.data.replayed
        ? "This payment allocation was already recorded."
        : "Payment allocated to the placement.",
      replayed: result.data.replayed,
      refreshRecommended: true,
    };
  } catch {
    console.error("Payment allocation failed unexpectedly");
    return financialFailure(
      "The payment could not be allocated.",
      false,
    );
  }
}

const reversalResultFields = [
  "reversal_id",
  "payment_allocation_id",
  "reversal_type",
  "reversal_amount_cents",
  "currency",
  "effective_at",
  "replayed",
] as const;

export async function recordPaymentAllocationReversal(
  input: RecordPaymentAllocationReversalInput,
): Promise<FinancialMutationActionResult> {
  const parsed = recordPaymentAllocationReversalSchema.safeParse(input);
  if (!parsed.success) return financialValidationFailure(parsed.error);

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc(
      "record_payment_allocation_reversal",
      {
        p_org_id: organizationId,
        p_operation_id: parsed.data.operationId,
        p_payment_allocation_id: parsed.data.paymentAllocationId,
        p_reversal_type: parsed.data.reversalType,
        p_reversal_amount_cents: parsed.data.reversalAmount,
        p_effective_at: parsed.data.effectiveAt,
        p_reason: parsed.data.reason,
      },
    );
    if (error) {
      console.error("Payment allocation reversal failed");
      return mapFinancialRpcError(error);
    }

    const row = exactFinancialRpcRow(data, reversalResultFields);
    const result = row
      ? paymentAllocationReversalResultSchema.safeParse(row)
      : null;
    if (
      !result
      || !result.success
      || result.data.payment_allocation_id !== parsed.data.paymentAllocationId
      || result.data.reversal_type !== parsed.data.reversalType
    ) {
      return financialFailure(
        "The payment reversal could not be verified.",
        true,
      );
    }

    revalidatePaymentsAfterFinancialMutation();
    return {
      ok: true,
      message: result.data.replayed
        ? "This payment reversal was already recorded."
        : "Payment reversal recorded.",
      replayed: result.data.replayed,
      refreshRecommended: true,
    };
  } catch {
    console.error("Payment allocation reversal failed unexpectedly");
    return financialFailure(
      "The payment reversal could not be recorded.",
      false,
    );
  }
}

const waiverResultFields = [
  "waiver_id",
  "payment_requirement_id",
  "placement_id",
  "required_amount_cents",
  "currency",
  "replayed",
] as const;

export async function waivePlacementPaymentRequirement(
  input: WaivePlacementPaymentRequirementInput,
): Promise<FinancialMutationActionResult> {
  const parsed = waivePlacementPaymentRequirementSchema.safeParse(input);
  if (!parsed.success) return financialValidationFailure(parsed.error);

  try {
    const { supabase, organizationId } = await getCurrentContext();
    const { data, error } = await supabase.rpc(
      "waive_placement_payment_requirement",
      {
        p_org_id: organizationId,
        p_operation_id: parsed.data.operationId,
        p_placement_id: parsed.data.placementId,
        p_reason: parsed.data.reason,
      },
    );
    if (error) {
      console.error("Placement payment waiver failed");
      return mapFinancialRpcError(error);
    }

    const row = exactFinancialRpcRow(data, waiverResultFields);
    const result = row
      ? placementPaymentWaiverResultSchema.safeParse(row)
      : null;
    if (
      !result
      || !result.success
      || result.data.placement_id !== parsed.data.placementId
    ) {
      return financialFailure(
        "The payment requirement waiver could not be verified.",
        true,
      );
    }

    revalidatePaymentsAfterFinancialMutation();
    return {
      ok: true,
      message: result.data.replayed
        ? "This payment requirement waiver was already recorded."
        : "Payment requirement waived.",
      replayed: result.data.replayed,
      refreshRecommended: true,
    };
  } catch {
    console.error("Placement payment waiver failed unexpectedly");
    return financialFailure(
      "The payment requirement could not be waived.",
      false,
    );
  }
}

export async function cancelCampaign(_:ActionState,f:FormData):Promise<ActionState>{const values={reason:String(f.get("reason")??"")};const p=campaignCancellationSchema.safeParse({campaignId:f.get("campaignId"),reason:values.reason});if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Provide a cancellation reason.",values};const{supabase,organizationId,membership}=await getCurrentContext();if(!canCancelCampaign(membership.role,String(f.get("currentStatus"))))return{message:"You are not authorized to cancel this campaign.",values};const{data,error}=await supabase.rpc("cancel_campaign",{org_id:organizationId,campaign_id:p.data.campaignId,reason:p.data.reason});if(error)return{...report("Campaign cancellation",error),values};const result=Array.isArray(data)?data[0]:data;if(!result?.authoritative_campaign_id)return{message:"The campaign was canceled but its authoritative result was unavailable.",values};const campaignId=result.authoritative_campaign_id;revalidatePath(`/campaigns/${campaignId}`);redirect(`/campaigns/${campaignId}?canceled=1`)}
export async function cancelReservation(_:ActionState,f:FormData):Promise<ActionState>{const values={reason:String(f.get("reason")??"")};const p=cancellationSchema.safeParse(fields(f));if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Provide a cancellation reason.",values};const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to cancel reservations.",values};const{data,error}=await supabase.rpc("cancel_reservation",{org_id:organizationId,placement_id:p.data.placementId,reason:p.data.reason});if(error)return{...report("Reservation cancellation",error),values};const result=Array.isArray(data)?data[0]:data;if(!result?.campaign_id)return{message:"The reservation was canceled but its campaign could not be refreshed.",values};revalidatePath(`/campaigns/${result.campaign_id}`);return{success:true,message:"Reservation canceled and slot released."}}
