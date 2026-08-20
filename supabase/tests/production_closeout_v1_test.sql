begin;
create extension if not exists pgtap;
select no_plan();

-- Schema, privilege, and exact public contracts.
select has_table('public','campaign_fulfillment_evidence','fulfillment evidence exists');
select has_table('public','campaign_closeout_completions','closeout completion evidence exists');
select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.campaign_fulfillment_evidence'::regclass),'fulfillment RLS is enabled');
select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.campaign_closeout_completions'::regclass),'completion RLS is enabled');
select policies_are('public','campaign_fulfillment_evidence',array[]::text[],'fulfillment has zero policies');
select policies_are('public','campaign_closeout_completions',array[]::text[],'completion has zero policies');
select table_privs_are('public','campaign_fulfillment_evidence','authenticated',array[]::text[],'authenticated has no fulfillment table privileges');
select table_privs_are('public','campaign_closeout_completions','authenticated',array[]::text[],'authenticated has no completion table privileges');
select table_privs_are('public','campaign_fulfillment_evidence','service_role',array[]::text[],'service role has no fulfillment table privileges');
select table_privs_are('public','campaign_closeout_completions','service_role',array[]::text[],'service role has no completion table privileges');
select has_function('public','record_campaign_fulfillment',array['uuid','uuid','uuid','text','timestamp with time zone','integer','text','text','text'],'fulfillment RPC exists');
select has_function('public','complete_campaign_closeout',array['uuid','uuid','uuid'],'completion RPC exists');
select has_function('public','get_campaign_production_closeout',array['uuid','uuid'],'safe closeout read exists');
select is_definer('public','record_campaign_fulfillment',array['uuid','uuid','uuid','text','timestamp with time zone','integer','text','text','text'],'fulfillment RPC is definer');
select is_definer('public','complete_campaign_closeout',array['uuid','uuid','uuid'],'completion RPC is definer');
select is_definer('public','get_campaign_production_closeout',array['uuid','uuid'],'read RPC is definer');
select function_privs_are('public','record_campaign_fulfillment',array['uuid','uuid','uuid','text','timestamp with time zone','integer','text','text','text'],'authenticated',array['EXECUTE'],'authenticated can record fulfillment through RPC');
select function_privs_are('public','complete_campaign_closeout',array['uuid','uuid','uuid'],'authenticated',array['EXECUTE'],'authenticated can request completion through RPC');
select function_privs_are('public','get_campaign_production_closeout',array['uuid','uuid'],'authenticated',array['EXECUTE'],'authenticated can use safe read RPC');
select function_privs_are('public','record_campaign_fulfillment',array['uuid','uuid','uuid','text','timestamp with time zone','integer','text','text','text'],'service_role',array[]::text[],'service role cannot invoke fulfillment RPC');
select function_privs_are('public','complete_campaign_closeout',array['uuid','uuid','uuid'],'service_role',array[]::text[],'service role cannot invoke completion RPC');
select is(pg_catalog.pg_get_function_result('public.record_campaign_fulfillment(uuid,uuid,uuid,text,timestamptz,integer,text,text,text)'::regprocedure),
  'TABLE(campaign_id uuid, previous_status campaign_status, current_status campaign_status, fulfillment_kind text, occurred_at timestamp with time zone, actual_quantity integer, confirmation_source text, evidence_reference text, discrepancy_note text, replayed boolean)',
  'fulfillment result omits internal evidence identifiers');
select is(pg_catalog.pg_get_function_result('public.complete_campaign_closeout(uuid,uuid,uuid)'::regprocedure),
  'TABLE(campaign_id uuid, previous_status campaign_status, current_status campaign_status, completed_at timestamp with time zone, completed_placement_count integer, replayed boolean)',
  'completion result omits internal evidence identifiers');
select is(pg_catalog.pg_get_function_result('public.get_campaign_production_closeout(uuid,uuid)'::regprocedure),
  'TABLE(campaign_id uuid, campaign_status campaign_status, package_integrity_verified boolean, submission_present boolean, fulfillment_present boolean, fulfillment_kind text, occurred_at timestamp with time zone, actual_quantity integer, confirmation_source text, evidence_reference text, discrepancy_note text, recorded_by_display_name text, completion_present boolean, completed_at timestamp with time zone, completed_by_display_name text, confirmed_placement_count integer, completed_placement_count integer)',
  'safe read columns and order are exact');
select is((select proconfig from pg_catalog.pg_proc where oid='public.record_campaign_fulfillment(uuid,uuid,uuid,text,timestamptz,integer,text,text,text)'::regprocedure),array['search_path=""']::text[],'fulfillment RPC has empty search path');
select is((select proconfig from pg_catalog.pg_proc where oid='public.complete_campaign_closeout(uuid,uuid,uuid)'::regprocedure),array['search_path=""']::text[],'completion RPC has empty search path');

-- Rolled-back tenant, identity, and exact production-lineage fixtures.
insert into public.organizations(id,name,status,timezone,timezone_confirmed) values
 ('f4000000-0000-4000-8000-000000000001','Closeout Primary','active','Pacific/Kiritimati',true),
 ('f4000000-0000-4000-8000-000000000002','Closeout Foreign','active','UTC',true);

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select ('f4100000-0000-4000-8000-'||pg_catalog.lpad(n::text,12,'0'))::uuid,
  'closeout-'||n||'@example.com','x','{}'::jsonb,now(),now()
from generate_series(1,7) as n;

insert into public.profiles(id,display_name,normalized_email,active_organization_id,status) values
 ('f4100000-0000-4000-8000-000000000001','Closeout Owner','closeout-1@example.com','f4000000-0000-4000-8000-000000000001','active'),
 ('f4100000-0000-4000-8000-000000000002','Closeout Administrator','closeout-2@example.com','f4000000-0000-4000-8000-000000000001','active'),
 ('f4100000-0000-4000-8000-000000000003','Closeout Designer','closeout-3@example.com','f4000000-0000-4000-8000-000000000001','active'),
 ('f4100000-0000-4000-8000-000000000004','Closeout Finance','closeout-4@example.com','f4000000-0000-4000-8000-000000000001','active'),
 ('f4100000-0000-4000-8000-000000000005','Closeout Sales','closeout-5@example.com','f4000000-0000-4000-8000-000000000001','active'),
 ('f4100000-0000-4000-8000-000000000006','Foreign Owner','closeout-6@example.com','f4000000-0000-4000-8000-000000000002','active'),
 ('f4100000-0000-4000-8000-000000000007','Wrong Selection','closeout-7@example.com','f4000000-0000-4000-8000-000000000002','active');

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
 ('f4200000-0000-4000-8000-000000000001','f4000000-0000-4000-8000-000000000001','f4100000-0000-4000-8000-000000000001','owner','active'),
 ('f4200000-0000-4000-8000-000000000002','f4000000-0000-4000-8000-000000000001','f4100000-0000-4000-8000-000000000002','administrator','active'),
 ('f4200000-0000-4000-8000-000000000003','f4000000-0000-4000-8000-000000000001','f4100000-0000-4000-8000-000000000003','designer','active'),
 ('f4200000-0000-4000-8000-000000000004','f4000000-0000-4000-8000-000000000001','f4100000-0000-4000-8000-000000000004','finance','active'),
 ('f4200000-0000-4000-8000-000000000005','f4000000-0000-4000-8000-000000000001','f4100000-0000-4000-8000-000000000005','sales_manager','active'),
 ('f4200000-0000-4000-8000-000000000006','f4000000-0000-4000-8000-000000000002','f4100000-0000-4000-8000-000000000006','owner','active'),
 ('f4200000-0000-4000-8000-000000000007','f4000000-0000-4000-8000-000000000001','f4100000-0000-4000-8000-000000000007','owner','active');

create temporary table pc_cases(
 label text primary key, organization_id uuid not null, campaign_id uuid not null,
 release_id uuid not null, package_id uuid not null, submission_id uuid not null,
 placement_id uuid not null, storage_object_id uuid not null,
 storage_object_version text not null
) on commit drop;
grant select on pg_temp.pc_cases to authenticated;

create function pg_temp.pc_make_case(
 p_label text,
 p_org_id uuid default 'f4000000-0000-4000-8000-000000000001',
 p_membership_id uuid default 'f4200000-0000-4000-8000-000000000001',
 p_publication_offset integer default 0
)
returns uuid language plpgsql set search_path='' as $$
declare
 v_campaign uuid:=gen_random_uuid(); v_release uuid:=gen_random_uuid();
 v_package uuid:=gen_random_uuid(); v_submission uuid:=gen_random_uuid();
 v_slot uuid:=gen_random_uuid(); v_advertiser uuid:=gen_random_uuid();
 v_opportunity uuid:=gen_random_uuid(); v_placement uuid:=gen_random_uuid();
 v_artwork_package uuid:=gen_random_uuid(); v_version uuid:=gen_random_uuid();
 v_review uuid:=gen_random_uuid(); v_asset uuid:=gen_random_uuid();
 v_object uuid:=gen_random_uuid(); v_object_version text:='v-'||gen_random_uuid()::text;
 v_path text:='closeout/'||gen_random_uuid()::text||'.pdf';
 v_publication date;
begin
 select ((pg_catalog.transaction_timestamp()-interval '1 hour') at time zone organization.timezone)::date+p_publication_offset
 into v_publication from public.organizations as organization where organization.id=p_org_id;
 insert into public.campaigns(id,organization_id,name,territory,product_type,currency,
  publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,
  mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,
  configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status)
 values(v_campaign,p_org_id,'Closeout '||p_label,'North','Postcard','USD',v_publication,
  v_publication-30,v_publication-20,v_publication-10,v_publication-5,
  1000,10000,5000,1,25000,false,'sent_to_printer');
 insert into public.advertisers(id,organization_id,name,normalized_name,category)
 values(v_advertiser,p_org_id,'Advertiser '||p_label,lower(v_advertiser::text),'services');
 insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency)
 values(v_slot,p_org_id,v_campaign,'Slot-1','Front','sold',25000,'USD');
 insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage,estimated_value_cents)
 values(v_opportunity,p_org_id,v_advertiser,v_campaign,p_membership_id,'won',25000);
 insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category,artwork_status)
 values(v_placement,p_org_id,v_campaign,v_slot,v_advertiser,v_opportunity,p_membership_id,'confirmed',25000,'USD','services','print_ready');
 insert into public.artwork_packages(id,organization_id,placement_id,requirement_summary,required_asset_count,due_at,requested_by_membership_id)
 values(v_artwork_package,p_org_id,v_placement,'Closeout artwork',1,now()+interval '1 day',p_membership_id);
 insert into public.artwork_versions(id,organization_id,artwork_package_id,version_number,submission_source,submitted_by_membership_id)
 values(v_version,p_org_id,v_artwork_package,1,'designer_created',p_membership_id);
 update public.artwork_packages set current_version_id=v_version where id=v_artwork_package;
 insert into public.artwork_review_decisions(id,organization_id,placement_id,artwork_package_id,artwork_version_id,reviewing_membership_id,decision)
 values(v_review,p_org_id,v_placement,v_artwork_package,v_version,p_membership_id,'approve');
 insert into public.artwork_assets(id,organization_id,artwork_version_id,asset_role,storage_bucket,storage_object_path,original_filename,mime_type,byte_size,metadata)
 values(v_asset,p_org_id,v_version,'front','artwork-assets',v_path,'source.pdf','application/pdf',1,'{}');
 insert into storage.objects(id,bucket_id,name,metadata,version)
 values(v_object,'artwork-assets',v_path,'{"size":"1","mimetype":"application/pdf"}',v_object_version);
 insert into public.artwork_print_ready_releases(organization_id,placement_id,artwork_package_id,artwork_version_id,approval_review_decision_id,releasing_membership_id)
 values(p_org_id,v_placement,v_artwork_package,v_version,v_review,p_membership_id);
 insert into public.campaign_production_releases(id,organization_id,campaign_id,operation_id,source_status,target_status,releasing_membership_id)
 values(v_release,p_org_id,v_campaign,gen_random_uuid(),'proofing','ready_for_print',p_membership_id);
 insert into public.campaign_production_packages(id,organization_id,campaign_id,campaign_production_release_id,operation_id,package_version,manifest_version,manifest_json,manifest_sha256_checksum,package_fingerprint_sha256_checksum,asset_count,total_asset_bytes,creating_membership_id)
 values(v_package,p_org_id,v_campaign,v_release,gen_random_uuid(),1,'atlas.production-manifest.v1',
  jsonb_build_object('slots',jsonb_build_array(jsonb_build_object('artwork',jsonb_build_array(jsonb_build_object('sequence',1,'path',v_path,'sha256',repeat('a',64),'media_type','application/pdf','bytes',1))))),repeat('a',64),repeat('b',64),1,1,p_membership_id);
 insert into public.campaign_production_package_assets(organization_id,campaign_production_package_id,source_artwork_asset_id,storage_object_id,storage_object_version,slot_sequence,asset_sequence,package_path,sha256_checksum)
 values(p_org_id,v_package,v_asset,v_object,v_object_version,1,1,v_path,repeat('a',64));
 insert into public.campaign_printer_submissions(id,organization_id,campaign_id,campaign_production_release_id,campaign_production_package_id,operation_id,source_status,target_status,submitted_at,submitting_membership_id,submission_method,printer_name,external_reference,request_fingerprint_sha256_checksum)
 values(v_submission,p_org_id,v_campaign,v_release,v_package,gen_random_uuid(),'ready_for_print','sent_to_printer',transaction_timestamp()-interval '2 hours',p_membership_id,'printer_portal','Closeout Printer','JOB-1',repeat('c',64));
 insert into pg_temp.pc_cases values(p_label,p_org_id,v_campaign,v_release,v_package,v_submission,v_placement,v_object,v_object_version);
 return v_campaign;
end $$;

select pg_temp.pc_make_case(label) from (values
 ('owner_success'),('admin_success'),('authorization'),('read_absent'),
 ('stale_sent'),('stale_mailed'),('direct_guard'),('cancel_first'),
 ('cancel_after'),('attention_mailed'),('date_mismatch'),('quantity_mismatch')
) as cases(label);
select pg_temp.pc_make_case('mailing_today',
 'f4000000-0000-4000-8000-000000000001',
 'f4200000-0000-4000-8000-000000000001',0);
select pg_temp.pc_make_case('foreign','f4000000-0000-4000-8000-000000000002','f4200000-0000-4000-8000-000000000006');
update public.campaigns set publication_date=(statement_timestamp() at time zone 'Pacific/Kiritimati')::date
where id=(select campaign_id from pc_cases where label='mailing_today');
update public.campaigns set publication_date=publication_date+1
where id=(select campaign_id from pc_cases where label='date_mismatch');

-- Safe read permits exactly the four operational roles and returns null evidence fields.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select lives_ok(format('select * from public.get_campaign_production_closeout(%L,%L)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='read_absent')),'owner can read closeout');
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000002',true);
select lives_ok(format('select * from public.get_campaign_production_closeout(%L,%L)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='read_absent')),'administrator can read closeout');
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000003',true);
select lives_ok(format('select * from public.get_campaign_production_closeout(%L,%L)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='read_absent')),'designer can read closeout');
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000004',true);
select lives_ok(format('select * from public.get_campaign_production_closeout(%L,%L)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='read_absent')),'finance can read closeout');
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000005',true);
select throws_ok(format('select * from public.get_campaign_production_closeout(%L,%L)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='read_absent')),'42501','CAMPAIGN_CLOSEOUT_NOT_AUTHORIZED','sales cannot read closeout');
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select is((select row_to_json(result)::jsonb - array['campaign_id','campaign_status','package_integrity_verified','submission_present','fulfillment_present','completion_present','confirmed_placement_count','completed_placement_count']::text[]
 from public.get_campaign_production_closeout('f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='read_absent')) result),
 '{"fulfillment_kind":null,"occurred_at":null,"actual_quantity":null,"confirmation_source":null,"evidence_reference":null,"discrepancy_note":null,"recorded_by_display_name":null,"completed_at":null,"completed_by_display_name":null}'::jsonb,
 'absent fulfillment and completion fields are consistently null');
reset role;

-- Mutation authorization and selected-Organization authority fail closed.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000003',true);
select throws_ok(format('select * from public.record_campaign_fulfillment(%L,%L,gen_random_uuid(),''mailed'',transaction_timestamp()-interval ''1 hour'',1000,''Carrier'',''JOB-1'',null)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='authorization')),'42501','CAMPAIGN_FULFILLMENT_NOT_AUTHORIZED','designer cannot record fulfillment');
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000004',true);
select throws_ok(format('select * from public.complete_campaign_closeout(%L,%L,gen_random_uuid())',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='authorization')),'42501','CAMPAIGN_CLOSEOUT_NOT_AUTHORIZED','finance cannot complete closeout');
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000007',true);
select throws_ok(format('select * from public.record_campaign_fulfillment(%L,%L,gen_random_uuid(),''mailed'',transaction_timestamp()-interval ''1 hour'',1000,''Carrier'',''JOB-1'',null)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='authorization')),'42501','CAMPAIGN_FULFILLMENT_TRUSTED_CONTEXT_INVALID','wrong selected Organization is denied');
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select throws_ok(format('select * from public.record_campaign_fulfillment(%L,%L,gen_random_uuid(),''mailed'',transaction_timestamp()-interval ''1 hour'',1000,''Carrier'',''JOB-1'',null)',
 'f4000000-0000-4000-8000-000000000002',(select campaign_id from pc_cases where label='foreign')),'42501','CAMPAIGN_FULFILLMENT_TRUSTED_CONTEXT_INVALID','cross-tenant mutation is denied without disclosing campaign state');
reset role;
select is((select count(*) from public.campaign_fulfillment_evidence where campaign_id=(select campaign_id from pc_cases where label='authorization')),0::bigint,'denials create no evidence');

-- Scheduled differences require a canonical annotation in Organization-local time.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select throws_ok(format('select * from public.record_campaign_fulfillment(%L,%L,gen_random_uuid(),''mailed'',transaction_timestamp()-interval ''1 hour'',1000,''Carrier'',''JOB-DATE'',null)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='date_mismatch')),
 '22023','CAMPAIGN_FULFILLMENT_INVALID','Organization-local fulfillment date mismatch requires discrepancy note');
select lives_ok(format('select * from public.record_campaign_fulfillment(%L,%L,gen_random_uuid(),''mailed'',transaction_timestamp()-interval ''1 hour'',1000,''Carrier'',''JOB-DATE'',''Fulfilled one local day early'')',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='date_mismatch')),
 'Organization-local date mismatch is accepted with discrepancy note');
select throws_ok(format('select * from public.record_campaign_fulfillment(%L,%L,gen_random_uuid(),''mailed'',transaction_timestamp()-interval ''1 hour'',999,''Carrier'',''JOB-QTY'',null)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='quantity_mismatch')),
 '22023','CAMPAIGN_FULFILLMENT_INVALID','actual quantity mismatch requires discrepancy note');
select lives_ok(format('select * from public.record_campaign_fulfillment(%L,%L,gen_random_uuid(),''mailed'',transaction_timestamp()-interval ''1 hour'',999,''Carrier'',''JOB-QTY'',''One item damaged'')',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='quantity_mismatch')),
 'actual quantity mismatch is accepted with discrepancy note');
reset role;
update public.organizations set timezone='Not/A_Zone'
where id='f4000000-0000-4000-8000-000000000002';
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000006',true);
select throws_ok(format('select * from public.record_campaign_fulfillment(%L,%L,gen_random_uuid(),''mailed'',transaction_timestamp()-interval ''1 hour'',1000,''Carrier'',''JOB-TZ'',''Supplied note'')',
 'f4000000-0000-4000-8000-000000000002',(select campaign_id from pc_cases where label='foreign')),
 '22023','CAMPAIGN_FULFILLMENT_INVALID','invalid Organization timezone fails closed without server-local fallback');
reset role;

-- Owner fulfillment normalizes input, links exact lineage, and advances once.
create temporary table pc_operations(label text primary key,operation_id uuid not null,occurred_at timestamptz) on commit drop;
insert into pc_operations values
 ('owner_fulfillment',gen_random_uuid(),transaction_timestamp()-interval '1 hour'),
 ('owner_completion',gen_random_uuid(),null),
 ('admin_fulfillment',gen_random_uuid(),transaction_timestamp()-interval '1 hour'),
 ('stale_mailed_fulfillment',gen_random_uuid(),transaction_timestamp()-interval '1 hour'),
 ('stale_mailed_completion',gen_random_uuid(),null),
 ('attention_fulfillment',gen_random_uuid(),transaction_timestamp()-interval '1 hour'),
 ('cancel_after_fulfillment',gen_random_uuid(),transaction_timestamp()-interval '1 hour');
grant select on pg_temp.pc_operations to authenticated;

set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
create temporary table pc_owner_fulfillment_result as
select * from public.record_campaign_fulfillment(
 'f4000000-0000-4000-8000-000000000001',
 (select campaign_id from pc_cases where label='owner_success'),
 (select operation_id from pc_operations where label='owner_fulfillment'),
 'mailed',(select occurred_at from pc_operations where label='owner_fulfillment'),1000,
 U&' \FF23arrier Desk ',U&' \FF2A\FF2F\FF22-42 ','   ');
reset role;
select is((select confirmation_source from pc_owner_fulfillment_result),'Carrier Desk','confirmation source is NFKC normalized and trimmed');
select is((select evidence_reference from pc_owner_fulfillment_result),'JOB-42','evidence reference is NFKC normalized and trimmed');
select is((select discrepancy_note from pc_owner_fulfillment_result),null::text,'blank optional discrepancy note becomes null');
select is((select previous_status::text||'|'||current_status::text||'|'||replayed::text from pc_owner_fulfillment_result),'sent_to_printer|mailed_or_published|false','first fulfillment result is exact');
select is((select status from public.campaigns where id=(select campaign_id from pc_cases where label='owner_success')),'mailed_or_published'::public.campaign_status,'fulfillment advances campaign to mailed');
select ok((select evidence.campaign_production_release_id=fixture.release_id and evidence.campaign_production_package_id=fixture.package_id and evidence.campaign_printer_submission_id=fixture.submission_id
 from public.campaign_fulfillment_evidence evidence join pc_cases fixture using(campaign_id) where fixture.label='owner_success'),'fulfillment links exact release package and submission');
select is((select count(*) from public.audit_events where event_type='campaign.fulfillment_recorded' and entity_id=(select campaign_id from pc_cases where label='owner_success')),1::bigint,'fulfillment creates one audit event');

-- Exact replay succeeds after progress; changed payload conflicts without duplication.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select is((select replayed from public.record_campaign_fulfillment(
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='owner_success'),
 (select operation_id from pc_operations where label='owner_fulfillment'),'mailed',
 (select occurred_at from pc_operations where label='owner_fulfillment'),1000,
 U&' \FF23arrier Desk ',U&' \FF2A\FF2F\FF22-42 ','   ')),true,'exact fulfillment replay succeeds');
select throws_ok(format('select * from public.record_campaign_fulfillment(%L,%L,%L,''mailed'',%L,999,''Carrier Desk'',''JOB-42'',null)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='owner_success'),
 (select operation_id from pc_operations where label='owner_fulfillment'),(select occurred_at from pc_operations where label='owner_fulfillment')),
 '55000','CAMPAIGN_FULFILLMENT_OPERATION_CONFLICT','changed fulfillment replay conflicts');
reset role;
select is((select count(*) from public.campaign_fulfillment_evidence where campaign_id=(select campaign_id from pc_cases where label='owner_success')),1::bigint,'replay and conflict retain one fulfillment row');

-- Administrator path is accepted independently.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000002',true);
select lives_ok(format('select * from public.record_campaign_fulfillment(%L,%L,%L,''published'',%L,null,''Publisher'',''Edition 8'',''Quantity supplied separately'')',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='admin_success'),
 (select operation_id from pc_operations where label='admin_fulfillment'),(select occurred_at from pc_operations where label='admin_fulfillment')),'administrator can record published fulfillment');
reset role;
select is((select fulfillment_kind from public.campaign_fulfillment_evidence where campaign_id=(select campaign_id from pc_cases where label='admin_success')),'published','published evidence is retained');

-- Unsafe evidence text and generic/direct bypasses are denied.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select throws_ok(format('select * from public.record_campaign_fulfillment(%L,%L,gen_random_uuid(),''mailed'',transaction_timestamp()-interval ''1 hour'',1000,''Carrier'',''https://secret.example/job'',null)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='direct_guard')),'22023','CAMPAIGN_FULFILLMENT_INVALID','URL-like evidence reference is rejected');
select throws_ok(format('select * from public.transition_campaign_status(%L,%L,''mailed_or_published'')',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='direct_guard')),'55000','CAMPAIGN_FULFILLMENT_RPC_REQUIRED','generic mailed edge is reserved');
select throws_ok(format('select * from public.transition_campaign_status(%L,%L,''completed'')',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='owner_success')),'55000','CAMPAIGN_CLOSEOUT_RPC_REQUIRED','generic completed edge is reserved');
reset role;
select throws_ok(format('update public.campaigns set status=''mailed_or_published'' where id=%L',
 (select campaign_id from pc_cases where label='direct_guard')),'55000','CAMPAIGN_FULFILLMENT_EVIDENCE_REQUIRED','direct Campaign mailed mutation requires evidence');
select set_config('atlas.production_closeout_completion_id',gen_random_uuid()::text,true);
select throws_ok(format('update public.placements set status=''completed'' where id=%L',
 (select placement_id from pc_cases where label='direct_guard')),'55000','CAMPAIGN_PRODUCTION_COMPOSITION_IMMUTABLE','forged local bypass cannot complete a placement');

-- Stale submitted package fails closed and becomes a non-actionable blocker.
update storage.objects set version='changed-after-submission'
where id=(select storage_object_id from pc_cases where label='stale_sent');
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select throws_ok(format('select * from public.record_campaign_fulfillment(%L,%L,gen_random_uuid(),''mailed'',transaction_timestamp()-interval ''1 hour'',1000,''Carrier'',''JOB-ST'',null)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='stale_sent')),'55000','CAMPAIGN_PRODUCTION_PACKAGE_STALE','stale submitted package blocks fulfillment');
select results_eq(format('select condition_code,action_code,can_act from public.get_command_center_operational_attention(%L,200) where campaign_id=%L',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='stale_sent')),
 $$select * from (values('campaign_production_blocked'::text,'campaign_production_review'::text,false)) as expected(condition_code,action_code,can_act)$$,
 'stale sent package is a non-actionable production blocker');
reset role;
select is((select status from public.campaigns where id=(select campaign_id from pc_cases where label='stale_sent')),'sent_to_printer'::public.campaign_status,'stale fulfillment leaves state unchanged');
select is((select count(*) from public.campaign_fulfillment_evidence where campaign_id=(select campaign_id from pc_cases where label='stale_sent')),0::bigint,'stale fulfillment creates no evidence');

-- Valid mailed evidence creates the dedicated actionable completion attention.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select * from public.record_campaign_fulfillment(
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='attention_mailed'),
 (select operation_id from pc_operations where label='attention_fulfillment'),'mailed',
 (select occurred_at from pc_operations where label='attention_fulfillment'),1000,'Carrier','JOB-ATT',null);
select results_eq(format('select condition_code,action_code,can_act from public.get_command_center_operational_attention(%L,200) where campaign_id=%L and condition_code=''campaign_completion_required''',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='attention_mailed')),
 $$select * from (values('campaign_completion_required'::text,'campaign_complete_closeout'::text,true)) as expected(condition_code,action_code,can_act)$$,
 'mailed campaign receives actionable completion attention');
select ok(exists(select 1 from public.get_command_center_operational_attention(
 'f4000000-0000-4000-8000-000000000001',200) where campaign_id=(select campaign_id from pc_cases where label='mailing_today')
 and condition_code='campaign_mailing_record_due_today'),'existing mailing attention still uses the Organization local date');
reset role;
update public.organizations set timezone_confirmed=false
where id='f4000000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select is((select count(*) from public.get_operational_attention(
  'f4000000-0000-4000-8000-000000000001'
) where campaign_id=(select campaign_id from pc_cases where label='mailing_today')
  and condition_code='campaign_mailing_record_due_today'),1::bigint,
  'raw workflow evidence remains authoritative while timezone is unconfirmed');
select is((select count(*) from public.get_command_center_operational_attention(
  'f4000000-0000-4000-8000-000000000001',200
) where campaign_id=(select campaign_id from pc_cases where label='mailing_today')
  and condition_code='campaign_mailing_record_due_today'),0::bigint,
  'Command Center suppresses date-relative workflow urgency while timezone is unconfirmed');
select is((select count(*) from public.get_command_center_operational_attention(
  'f4000000-0000-4000-8000-000000000001',200
) where condition_code='organization_timezone_unconfirmed'),1::bigint,
  'suppressed workflow urgency is replaced by one configuration blocker');
reset role;
update public.organizations set timezone_confirmed=true
where id='f4000000-0000-4000-8000-000000000001';

-- Completion fails closed if evidence goes stale after fulfillment.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select * from public.record_campaign_fulfillment(
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='stale_mailed'),
 (select operation_id from pc_operations where label='stale_mailed_fulfillment'),'mailed',
 (select occurred_at from pc_operations where label='stale_mailed_fulfillment'),1000,'Carrier','JOB-SM',null);
reset role;
update storage.objects set version='changed-after-fulfillment'
where id=(select storage_object_id from pc_cases where label='stale_mailed');
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select throws_ok(format('select * from public.complete_campaign_closeout(%L,%L,%L)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='stale_mailed'),
 (select operation_id from pc_operations where label='stale_mailed_completion')),'55000','CAMPAIGN_PRODUCTION_PACKAGE_STALE','stale package blocks completion');
reset role;
select is((select status from public.campaigns where id=(select campaign_id from pc_cases where label='stale_mailed')),'mailed_or_published'::public.campaign_status,'stale completion leaves Campaign mailed');
select is((select status from public.placements where id=(select placement_id from pc_cases where label='stale_mailed')),'confirmed'::public.placement_status,'stale completion leaves placement confirmed');
select is((select count(*) from public.campaign_closeout_completions where campaign_id=(select campaign_id from pc_cases where label='stale_mailed')),0::bigint,'stale completion creates no completion evidence');

-- Atomic closeout completes every confirmed placement and replays exactly.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
create temporary table pc_completion_result as select * from public.complete_campaign_closeout(
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='owner_success'),
 (select operation_id from pc_operations where label='owner_completion'));
select is((select replayed from public.complete_campaign_closeout(
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='owner_success'),
 (select operation_id from pc_operations where label='owner_completion'))),true,'exact completion replay succeeds after terminal progress');
select throws_ok(format('select * from public.complete_campaign_closeout(%L,%L,%L)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='attention_mailed'),
 (select operation_id from pc_operations where label='owner_completion')),'55000','CAMPAIGN_CLOSEOUT_OPERATION_CONFLICT','completion operation reuse for another Campaign conflicts');
reset role;
select is((select previous_status::text||'|'||current_status::text||'|'||completed_placement_count::text||'|'||replayed::text from pc_completion_result),'mailed_or_published|completed|1|false','first completion result is exact');
select is((select status from public.campaigns where id=(select campaign_id from pc_cases where label='owner_success')),'completed'::public.campaign_status,'closeout atomically completes Campaign');
select is((select status from public.placements where id=(select placement_id from pc_cases where label='owner_success')),'completed'::public.placement_status,'closeout atomically completes confirmed placement');
select is((select count(*) from public.campaign_closeout_completions where campaign_id=(select campaign_id from pc_cases where label='owner_success')),1::bigint,'completion and replay retain one immutable completion row');
select is((select count(*) from public.audit_events where event_type='campaign.closeout_completed' and entity_id=(select campaign_id from pc_cases where label='owner_success')),1::bigint,'completion creates one Campaign audit event');
select is((select count(*) from public.audit_events where event_type='placement.completed' and entity_id=(select placement_id from pc_cases where label='owner_success')),1::bigint,'completion creates one placement audit event');
select throws_ok(format('update public.campaign_fulfillment_evidence set evidence_reference=''Changed'' where campaign_id=%L',(select campaign_id from pc_cases where label='owner_success')),'55000','CAMPAIGN_FULFILLMENT_EVIDENCE_IMMUTABLE','fulfillment evidence is immutable');
select throws_ok(format('delete from public.campaign_closeout_completions where campaign_id=%L',(select campaign_id from pc_cases where label='owner_success')),'55000','CAMPAIGN_CLOSEOUT_COMPLETION_IMMUTABLE','completion evidence is immutable');

-- Completed projection remains safe, counts are exact, and attention is healthy.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000003',true);
select is((select fulfillment_present::text||'|'||completion_present::text||'|'||confirmed_placement_count::text||'|'||completed_placement_count::text
 from public.get_campaign_production_closeout('f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='owner_success'))),
 'true|true|0|1','safe read reports evidence and placement completion without internals');
select is((select recorded_by_display_name from public.get_campaign_production_closeout('f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='owner_success'))),'Closeout Owner','safe read projects the recorder display name');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select is((select count(*) from public.get_command_center_operational_attention('f4000000-0000-4000-8000-000000000001',200)
 where campaign_id=(select campaign_id from pc_cases where label='owner_success') and condition_code='campaign_completion_required'),0::bigint,'completed Campaign has no completion attention');
reset role;

-- Campaign cancellation serializes on the same row and preserves immutable history.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select * from public.cancel_campaign('f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='cancel_first'),'Operator canceled first');
select throws_ok(format('select * from public.record_campaign_fulfillment(%L,%L,gen_random_uuid(),''mailed'',transaction_timestamp()-interval ''1 hour'',1000,''Carrier'',''JOB-C1'',null)',
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='cancel_first')),'55000','CAMPAIGN_FULFILLMENT_SOURCE_STATUS_INVALID','cancellation that locks first prevents later fulfillment');
select * from public.record_campaign_fulfillment(
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='cancel_after'),
 (select operation_id from pc_operations where label='cancel_after_fulfillment'),'mailed',
 (select occurred_at from pc_operations where label='cancel_after_fulfillment'),1000,'Carrier','JOB-C2',null);
select * from public.cancel_campaign('f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='cancel_after'),'Operator canceled after evidence');
select is((select replayed from public.record_campaign_fulfillment(
 'f4000000-0000-4000-8000-000000000001',(select campaign_id from pc_cases where label='cancel_after'),
 (select operation_id from pc_operations where label='cancel_after_fulfillment'),'mailed',
 (select occurred_at from pc_operations where label='cancel_after_fulfillment'),1000,'Carrier','JOB-C2',null)),true,'exact fulfillment replay survives later cancellation');
reset role;
select is((select count(*) from public.campaign_fulfillment_evidence where campaign_id=(select campaign_id from pc_cases where label='cancel_first')),0::bigint,'cancel-first ordering creates no fulfillment evidence');
select is((select count(*) from public.campaign_fulfillment_evidence where campaign_id=(select campaign_id from pc_cases where label='cancel_after')),1::bigint,'fulfill-first ordering preserves immutable evidence');

-- Direct access remains denied even while authenticated.
set local role authenticated;
select set_config('request.jwt.claim.sub','f4100000-0000-4000-8000-000000000001',true);
select throws_ok('select * from public.campaign_fulfillment_evidence','42501',null,'authenticated cannot query raw fulfillment evidence');
select throws_ok('select * from public.campaign_closeout_completions','42501',null,'authenticated cannot query raw completion evidence');
reset role;

select * from finish();
rollback;
