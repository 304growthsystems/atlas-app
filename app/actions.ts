"use server";
import { redirect } from "next/navigation"; import { revalidatePath } from "next/cache"; import { createClient } from "@/lib/supabase/server"; import { getCurrentContext } from "@/lib/auth";
import {advertiserSchema,advertiserStatusSchema,artworkAssetIntakeLocatorSchema,artworkAssetUploadReservationSchema,artworkRequestSchema,artworkStatusSchema,artworkVersionSchema,campaignSchema,campaignCancellationSchema,campaignStatusSchema,cancellationSchema,loginSchema,pathKeyedValidationErrors,reservationSchema,signupSchema,type ActionState,} from "@/lib/validation"; import { canCancelCampaign,canManageFirstSlice,getAuthCallbackUrl,permittedArtworkTransitions,permittedCampaignTransitions,safeErrorMessage } from "@/lib/security";
const fields=(f:FormData)=>Object.fromEntries(f.entries()); const report=(op:string,e:unknown):ActionState=>{console.error(`${op} failed`,e);return{message:safeErrorMessage(e)}};
export async function login(_:ActionState,f:FormData):Promise<ActionState>{const p=loginSchema.safeParse(fields(f));if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the sign-in details."};const s=await createClient();const{error}=await s.auth.signInWithPassword(p.data);if(error){console.error("Login failed",{code:error.code});return{message:"Unable to sign in. Check your credentials and try again."}}redirect("/dashboard")}
export async function signup(_:ActionState,f:FormData):Promise<ActionState>{const p=signupSchema.safeParse(fields(f));if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the account details."};try{const s=await createClient();const{error}=await s.auth.signUp({...p.data,options:{emailRedirectTo:getAuthCallbackUrl()}});if(error){console.error("Signup failed",{code:error.code});return{message:"Unable to create the account. Check the form and try again."}}return{success:true,message:"If the account can be created, check your email for the next step."}}catch(e){return report("Signup",e)}}
export async function signout(){const s=await createClient();await s.auth.signOut();redirect("/login")}
export async function createOrganization(_:ActionState,f:FormData):Promise<ActionState>{const s=await createClient();const{error}=await s.rpc("create_organization_with_owner",{org_name:String(f.get("name"))});if(error)return report("Organization creation",error);redirect("/dashboard")}
export async function setActiveOrganization(_:ActionState,f:FormData):Promise<ActionState>{const id=String(f.get("organizationId"));if(!/^[0-9a-f-]{36}$/i.test(id))return{message:"Select a valid organization."};const s=await createClient();const{error}=await s.rpc("set_active_organization",{org_id:id});if(error)return report("Organization selection",error);redirect("/dashboard")}
export async function createAdvertiser(_:ActionState,f:FormData):Promise<ActionState>{const p=advertiserSchema.safeParse(fields(f));if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the highlighted fields."};try{const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to create advertisers."};const d=p.data;const{error}=await supabase.rpc("create_advertiser_with_details",{org_id:organizationId,payload:{name:d.businessName,category:d.category,contact_name:d.contactName,email:d.email,phone:d.phone,address_line_1:d.addressLine1,address_line_2:d.addressLine2,city:d.city,state:d.state,postal_code:d.postalCode}});if(error)return report("Advertiser creation",error)}catch(e){return report("Advertiser creation",e)}revalidatePath("/advertisers");redirect("/advertisers?created=1")}
const campaignFieldNames=["name","territory","productType","publicationDate","salesDeadline","artworkDeadline","proofDeadline","printDeadline","mailingQuantity","estimatedPrintingCost","estimatedPostageCost","slotCount","standardSlotPrice"] as const;
function campaignInput(f:FormData){const input=Object.fromEntries(campaignFieldNames.map(name=>[name,typeof f.get(name)==="string"?f.get(name):""])) as Record<(typeof campaignFieldNames)[number],string>;return{...input,categoryExclusivity:f.has("categoryExclusivity")}}
export async function createCampaign(_:ActionState,f:FormData):Promise<ActionState>{const input=campaignInput(f);const values={...input};const p=campaignSchema.safeParse(input);if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the highlighted fields.",values};const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to create campaigns.",values};const d=p.data;let campaignId:string;try{const{data,error}=await supabase.rpc("create_campaign_with_slots",{org_id:organizationId,payload:{name:d.name,territory:d.territory,product_type:d.productType,publication_date:d.publicationDate,sales_deadline:d.salesDeadline,artwork_deadline:d.artworkDeadline,proof_deadline:d.proofDeadline,print_deadline:d.printDeadline,mailing_quantity:d.mailingQuantity,estimated_printing_cost_cents:d.estimatedPrintingCost,estimated_postage_cost_cents:d.estimatedPostageCost,slot_count:d.slotCount,standard_slot_price_cents:d.standardSlotPrice,category_exclusivity_enabled:d.categoryExclusivity}});if(error)return{...report("Campaign creation",error),values};if(typeof data!=="string"||!data)return{message:"The campaign was created but its identifier was not returned.",values};campaignId=data}catch(e){return{...report("Campaign creation",e),values}}revalidatePath("/campaigns");redirect(`/campaigns/${campaignId}`)}
export async function reserveSlot(_:ActionState,f:FormData):Promise<ActionState>{const p=reservationSchema.safeParse(fields(f));if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the reservation."};const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to reserve campaign slots."};const{data,error}=await supabase.rpc("reserve_campaign_slot",{org_id:organizationId,slot_id:p.data.slotId,advertiser_id:p.data.advertiserId,sale_price_cents:p.data.salePrice});if(error)return report("Reservation",error);const result=Array.isArray(data)?data[0]:data;if(!result?.campaign_id)return{message:"The reservation completed but its campaign could not be refreshed."};revalidatePath(`/campaigns/${result.campaign_id}`);return{success:true,message:"Slot reserved."}}

const advertiserPayload=(d:z.infer<typeof advertiserSchema>)=>({name:d.businessName,category:d.category,contact_name:d.contactName,email:d.email,phone:d.phone,address_line_1:d.addressLine1,address_line_2:d.addressLine2,city:d.city,state:d.state,postal_code:d.postalCode});
import type { z } from "zod";
export async function updateAdvertiser(_:ActionState,f:FormData):Promise<ActionState>{const values=fields(f) as Record<string,string>;const p=advertiserSchema.safeParse(values);if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the highlighted fields.",values};const id=String(f.get("advertiserId"));const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to edit advertisers.",values};const{data,error}=await supabase.rpc("update_advertiser_with_details",{org_id:organizationId,advertiser_id:id,payload:advertiserPayload(p.data)});if(error)return{...report("Advertiser update",error),values};if(typeof data!=="string")return{message:"The advertiser was updated but its identifier was not returned.",values};revalidatePath(`/advertisers/${data}`);redirect(`/advertisers/${data}?updated=1`)}
export async function changeAdvertiserStatus(_:ActionState,f:FormData):Promise<ActionState>{const p=advertiserStatusSchema.safeParse({id:f.get("advertiserId"),status:f.get("status")});if(!p.success)return{message:"Invalid status request."};const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to change advertiser status."};const{error}=await supabase.rpc("change_advertiser_status",{org_id:organizationId,advertiser_id:p.data.id,new_status:p.data.status});if(error)return report("Advertiser status",error);revalidatePath(`/advertisers/${p.data.id}`);return{success:true,message:"Advertiser status updated."}}
export async function updateCampaign(_:ActionState,f:FormData):Promise<ActionState>{const input=campaignInput(f),values={...input};const p=campaignSchema.safeParse(input);if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the highlighted fields.",values};const id=String(f.get("campaignId"));const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to edit campaigns.",values};const d=p.data;const{data,error}=await supabase.rpc("update_campaign_with_slots",{org_id:organizationId,campaign_id:id,payload:{name:d.name,territory:d.territory,product_type:d.productType,publication_date:d.publicationDate,sales_deadline:d.salesDeadline,artwork_deadline:d.artworkDeadline,proof_deadline:d.proofDeadline,print_deadline:d.printDeadline,mailing_quantity:d.mailingQuantity,estimated_printing_cost_cents:d.estimatedPrintingCost,estimated_postage_cost_cents:d.estimatedPostageCost,slot_count:d.slotCount,standard_slot_price_cents:d.standardSlotPrice,category_exclusivity_enabled:d.categoryExclusivity}});if(error)return{...report("Campaign update",error),values};if(typeof data!=="string")return{message:"The campaign was updated but its identifier was not returned.",values};revalidatePath(`/campaigns/${data}`);redirect(`/campaigns/${data}?updated=1`)}
export async function transitionCampaign(_:ActionState,f:FormData):Promise<ActionState>{const p=campaignStatusSchema.safeParse({id:f.get("campaignId"),status:f.get("status")});if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Invalid status request."};const{supabase,organizationId,membership}=await getCurrentContext();const current=String(f.get("currentStatus"));if(!permittedCampaignTransitions(membership.role,current).includes(p.data.status))return{message:"You are not authorized to perform that campaign transition."};const{data,error}=await supabase.rpc("transition_campaign_status",{org_id:organizationId,campaign_id:p.data.id,new_status:p.data.status});if(error)return report("Campaign transition",error);const result=Array.isArray(data)?data[0]:data;if(!result?.authoritative_campaign_id||!result?.status)return{message:"The campaign changed but its authoritative result was unavailable."};revalidatePath(`/campaigns/${result.authoritative_campaign_id}`);return{success:true,message:`Campaign moved to ${String(result.status).replaceAll("_"," ")}.`}}
export async function transitionArtwork(_:ActionState,f:FormData):Promise<ActionState>{const p=artworkStatusSchema.safeParse({placementId:f.get("placementId"),status:f.get("status")});if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Invalid artwork status request."};const{supabase,organizationId,membership}=await getCurrentContext();const{data:placement,error:lookupError}=await supabase.from("placements").select("id,campaign_id,artwork_status,assigned_membership_id,opportunity_id").eq("organization_id",organizationId).eq("id",p.data.placementId).maybeSingle();if(lookupError)return report("Artwork lookup",lookupError);if(!placement)return{message:"Invalid artwork status request."};const{data:opportunity,error:opportunityLookupError}=await supabase.from("opportunities").select("assigned_membership_id").eq("organization_id",organizationId).eq("id",String(placement.opportunity_id)).maybeSingle();if(opportunityLookupError)return report("Artwork lookup",opportunityLookupError);if(!opportunity)return{message:"Invalid artwork status request."};const isAssigned=placement.assigned_membership_id===membership.id||opportunity.assigned_membership_id===membership.id;if(!permittedArtworkTransitions(membership.role,String(placement.artwork_status),isAssigned).includes(p.data.status))return{message:"You are not authorized to perform that artwork transition."};const{data,error}=await supabase.rpc("transition_artwork_status",{org_id:organizationId,placement_id:p.data.placementId,new_status:p.data.status});if(error)return report("Artwork transition",error);const result=Array.isArray(data)?data[0]:data;if(!result?.authoritative_placement_id||!result?.campaign_id||!result?.artwork_status)return{message:"The artwork status changed but its authoritative result was unavailable."};revalidatePath("/artwork");revalidatePath(`/campaigns/${result.campaign_id}`);return{success:true,message:`Artwork moved to ${String(result.artwork_status).replaceAll("_"," ")}.`}}
type ArtworkPlacement={id:string;campaign_id:string;artwork_status?:string;assigned_membership_id:string|null;opportunity_id:string|null};
type ArtworkLookupClient={from:(table:string)=>{select:(columns:string)=>{eq:(column:string,value:string)=>{eq:(column:string,value:string)=>{maybeSingle:()=>PromiseLike<{data:unknown;error:unknown}>}}}}};
type ArtworkWorkflowResolution={placement:ArtworkPlacement;isAssigned:boolean;state?:never}|{state:ActionState;placement?:never;isAssigned?:never};
const canUseArtworkWorkflow=(role:string,isAssigned:boolean)=>["owner","administrator","sales_manager","designer"].includes(role)||(role==="salesperson"&&isAssigned);
async function resolveArtworkWorkflowPlacement(supabase:ArtworkLookupClient,organizationId:string,membership:{id:string;role:string},placementId:string):Promise<ArtworkWorkflowResolution>{const{data:placement,error:lookupError}=await supabase.from("placements").select("id,campaign_id,artwork_status,assigned_membership_id,opportunity_id").eq("organization_id",organizationId).eq("id",placementId).maybeSingle();if(lookupError)return{state:report("Artwork lookup",lookupError)};if(!placement)return{state:{message:"Invalid artwork status request."}};const artworkPlacement=placement as ArtworkPlacement;const{data:opportunity,error:opportunityLookupError}=await supabase.from("opportunities").select("assigned_membership_id").eq("organization_id",organizationId).eq("id",String(artworkPlacement.opportunity_id)).maybeSingle();if(opportunityLookupError)return{state:report("Artwork lookup",opportunityLookupError)};if(!opportunity)return{state:{message:"Invalid artwork status request."}};const artworkOpportunity=opportunity as {assigned_membership_id:string|null};return{placement:artworkPlacement,isAssigned:artworkPlacement.assigned_membership_id===membership.id||artworkOpportunity.assigned_membership_id===membership.id};}
function parsedAssets(value:FormDataEntryValue|null){if(typeof value!=="string")return undefined;try{return JSON.parse(value)}catch{return undefined}}
export async function requestPlacementArtwork(_:ActionState,f:FormData):Promise<ActionState>{const{supabase,organizationId,membership}=await getCurrentContext();const p=artworkRequestSchema.safeParse({placementId:f.get("placementId"),requirementSummary:f.get("requirementSummary"),requiredAssetCount:f.get("requiredAssetCount"),dueAt:f.get("dueAt")});if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Review the artwork request."};const resolved=await resolveArtworkWorkflowPlacement(supabase as unknown as ArtworkLookupClient,organizationId,membership,p.data.placementId);if(resolved.state)return resolved.state;if(!canUseArtworkWorkflow(membership.role,resolved.isAssigned))return{message:"You are not authorized to perform that artwork transition."};const{data,error}=await supabase.rpc("request_placement_artwork",{p_org_id:organizationId,p_placement_id:p.data.placementId,p_requirement_summary:p.data.requirementSummary,p_required_asset_count:p.data.requiredAssetCount,p_due_at:p.data.dueAt});if(error)return report("Artwork request",error);const result=Array.isArray(data)?data[0]:data;if(!result?.artwork_package_id||!result?.placement_id||result.artwork_status!=="requested")return{message:"The artwork request completed but its authoritative result was unavailable."};revalidatePath("/artwork");revalidatePath(`/campaigns/${resolved.placement.campaign_id}`);return{success:true,message:"Artwork requested."}}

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

export async function recordPlacementArtworkVersion(_:ActionState,f:FormData):Promise<ActionState>{const{supabase,organizationId,membership}=await getCurrentContext();const p=artworkVersionSchema.safeParse({placementId:f.get("placementId"),submissionSource:f.get("submissionSource"),notes:f.has("notes")?f.get("notes"):null,assets:parsedAssets(f.get("assets"))});if(!p.success)return{...pathKeyedValidationErrors(p.error),message:"Review the artwork version."};const resolved=await resolveArtworkWorkflowPlacement(supabase as unknown as ArtworkLookupClient,organizationId,membership,p.data.placementId);if(resolved.state)return resolved.state;if(!canUseArtworkWorkflow(membership.role,resolved.isAssigned))return{message:"You are not authorized to perform that artwork transition."};const{data,error}=await supabase.rpc("record_placement_artwork_version",{p_org_id:organizationId,p_placement_id:p.data.placementId,p_submission_source:p.data.submissionSource,p_notes:p.data.notes,p_assets:p.data.assets});if(error){console.error("Artwork version failed",error);if(typeof error==="object"&&error&&"message" in error&&String(error.message).includes("ARTWORK_VERSION_STATE_CONFLICT"))return{message:"Artwork version state changed. Refresh the workspace and try again."};return{message:safeErrorMessage(error)}}const result=Array.isArray(data)?data[0]:data;if(!result?.artwork_package_id||!result?.artwork_version_id||result.placement_id!==p.data.placementId||result.artwork_status!=="received")return{message:"The artwork version was recorded but its authoritative result was unavailable."};revalidatePath("/artwork");revalidatePath(`/campaigns/${resolved.placement.campaign_id}`);return{success:true,message:"Artwork version recorded."}}
export async function cancelCampaign(_:ActionState,f:FormData):Promise<ActionState>{const values={reason:String(f.get("reason")??"")};const p=campaignCancellationSchema.safeParse({campaignId:f.get("campaignId"),reason:values.reason});if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Provide a cancellation reason.",values};const{supabase,organizationId,membership}=await getCurrentContext();if(!canCancelCampaign(membership.role,String(f.get("currentStatus"))))return{message:"You are not authorized to cancel this campaign.",values};const{data,error}=await supabase.rpc("cancel_campaign",{org_id:organizationId,campaign_id:p.data.campaignId,reason:p.data.reason});if(error)return{...report("Campaign cancellation",error),values};const result=Array.isArray(data)?data[0]:data;if(!result?.authoritative_campaign_id)return{message:"The campaign was canceled but its authoritative result was unavailable.",values};const campaignId=result.authoritative_campaign_id;revalidatePath(`/campaigns/${campaignId}`);redirect(`/campaigns/${campaignId}?canceled=1`)}
export async function cancelReservation(_:ActionState,f:FormData):Promise<ActionState>{const values={reason:String(f.get("reason")??"")};const p=cancellationSchema.safeParse(fields(f));if(!p.success)return{errors:p.error.flatten().fieldErrors,message:"Provide a cancellation reason.",values};const{supabase,organizationId,membership}=await getCurrentContext();if(!canManageFirstSlice(membership.role))return{message:"You are not authorized to cancel reservations.",values};const{data,error}=await supabase.rpc("cancel_reservation",{org_id:organizationId,placement_id:p.data.placementId,reason:p.data.reason});if(error)return{...report("Reservation cancellation",error),values};const result=Array.isArray(data)?data[0]:data;if(!result?.campaign_id)return{message:"The reservation was canceled but its campaign could not be refreshed.",values};revalidatePath(`/campaigns/${result.campaign_id}`);return{success:true,message:"Reservation canceled and slot released."}}
