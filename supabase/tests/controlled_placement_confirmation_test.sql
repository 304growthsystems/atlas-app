begin;
create extension if not exists pgtap;
select no_plan();

-- Exact catalog contract.
select has_table('public', 'placement_confirmations', 'confirmation evidence table exists');
select columns_are(
  'public',
  'placement_confirmations',
  array[
    'id',
    'organization_id',
    'placement_id',
    'campaign_id',
    'campaign_slot_id',
    'operation_id',
    'source_placement_status',
    'target_placement_status',
    'source_slot_status',
    'target_slot_status',
    'confirmed_at',
    'confirming_membership_id'
  ],
  'confirmation evidence columns are exact'
);
select col_type_is('public', 'placement_confirmations', 'id', 'uuid', 'evidence id is uuid');
select col_type_is('public', 'placement_confirmations', 'organization_id', 'uuid', 'organization id is uuid');
select col_type_is('public', 'placement_confirmations', 'placement_id', 'uuid', 'placement id is uuid');
select col_type_is('public', 'placement_confirmations', 'campaign_id', 'uuid', 'campaign id is uuid');
select col_type_is('public', 'placement_confirmations', 'campaign_slot_id', 'uuid', 'slot id is uuid');
select col_type_is('public', 'placement_confirmations', 'operation_id', 'uuid', 'operation id is uuid');
select col_type_is('public', 'placement_confirmations', 'source_placement_status', 'placement_status', 'source Placement status uses enum');
select col_type_is('public', 'placement_confirmations', 'target_placement_status', 'placement_status', 'target Placement status uses enum');
select col_type_is('public', 'placement_confirmations', 'source_slot_status', 'slot_status', 'source slot status uses existing enum');
select col_type_is('public', 'placement_confirmations', 'target_slot_status', 'slot_status', 'target slot status uses existing enum');
select col_type_is('public', 'placement_confirmations', 'confirmed_at', 'timestamp with time zone', 'confirmation time is timestamptz');
select col_type_is('public', 'placement_confirmations', 'confirming_membership_id', 'uuid', 'confirming membership is uuid');
select has_pk('public', 'placement_confirmations', 'confirmation evidence has a primary key');
select has_index('public', 'placements', 'one_active_placement_per_slot', 'one active Placement per slot index remains present');
select index_is_unique('public', 'placements', 'one_active_placement_per_slot', 'active Placement ambiguity remains uniquely prevented');
select is(
  (select array_agg(conname::text order by conname) from pg_catalog.pg_constraint where conrelid='public.placement_confirmations'::regclass and contype='f'),
  array[
    'placement_confirmations_campaign_fk',
    'placement_confirmations_membership_fk',
    'placement_confirmations_organization_id_fkey',
    'placement_confirmations_placement_fk',
    'placement_confirmations_slot_fk'
  ]::text[],
  'same-tenant confirmation foreign keys are exact'
);
select is(
  (select array_agg(conname::text order by conname) from pg_catalog.pg_constraint where conrelid='public.placement_confirmations'::regclass and contype='u'),
  array[
    'placement_confirmations_operation_key',
    'placement_confirmations_org_id_key',
    'placement_confirmations_placement_key',
    'placement_confirmations_slot_key'
  ]::text[],
  'confirmation uniqueness constraints are exact'
);
select is(
  (select array_agg(conname::text order by conname) from pg_catalog.pg_constraint where conrelid='public.placement_confirmations'::regclass and contype='c'),
  array[
    'placement_confirmations_source_placement_check',
    'placement_confirmations_source_slot_check',
    'placement_confirmations_target_placement_check',
    'placement_confirmations_target_slot_check'
  ]::text[],
  'fixed source and target checks are exact'
);
select trigger_is('public', 'placement_confirmations', 'placement_confirmations_reject_mutation', 'public', 'reject_placement_confirmation_mutation', 'confirmation evidence has immutable trigger');
select ok((select relrowsecurity from pg_catalog.pg_class where oid='public.placement_confirmations'::regclass), 'confirmation evidence has RLS enabled');
select policies_are('public', 'placement_confirmations', array[]::text[], 'confirmation evidence has zero policies');
select ok(not pg_catalog.has_table_privilege('public', 'public.placement_confirmations', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'), 'PUBLIC has no confirmation table privileges');
select table_privs_are('public', 'placement_confirmations', 'anon', array[]::text[], 'anon has no confirmation table privileges');
select table_privs_are('public', 'placement_confirmations', 'authenticated', array[]::text[], 'authenticated has no confirmation table privileges');
select table_privs_are('public', 'placement_confirmations', 'service_role', array[]::text[], 'service role has no confirmation table privileges');

select has_function('public', 'confirm_reserved_placement', array['uuid','uuid','uuid'], 'confirmation RPC exists');
select is_definer('public', 'confirm_reserved_placement', array['uuid','uuid','uuid'], 'confirmation RPC is SECURITY DEFINER');
select is(
  (select pg_catalog.pg_get_userbyid(proowner) from pg_catalog.pg_proc where oid='public.confirm_reserved_placement(uuid,uuid,uuid)'::regprocedure),
  'postgres',
  'confirmation RPC owner is postgres'
);
select is(
  (select proconfig from pg_catalog.pg_proc where oid='public.confirm_reserved_placement(uuid,uuid,uuid)'::regprocedure),
  array['search_path=""']::text[],
  'confirmation RPC has empty search path'
);
select is(
  pg_catalog.pg_get_function_identity_arguments('public.confirm_reserved_placement(uuid,uuid,uuid)'::regprocedure),
  'p_org_id uuid, p_placement_id uuid, p_operation_id uuid',
  'confirmation RPC accepts only organization, Placement, and operation IDs'
);
select is(
  pg_catalog.pg_get_function_result('public.confirm_reserved_placement(uuid,uuid,uuid)'::regprocedure),
  'TABLE(placement_id uuid, campaign_id uuid, campaign_slot_id uuid, previous_placement_status placement_status, current_placement_status placement_status, previous_slot_status slot_status, current_slot_status slot_status, placement_confirmation_id uuid, confirmed_at timestamp with time zone, replayed boolean)',
  'confirmation RPC result schema is exact'
);
select is(
  (select count(*)::integer from pg_catalog.pg_proc where pronamespace='public'::regnamespace and proname='confirm_reserved_placement'),
  1,
  'confirmation RPC has exactly one overload'
);
select function_privs_are('public', 'confirm_reserved_placement', array['uuid','uuid','uuid'], 'authenticated', array['EXECUTE'], 'authenticated alone may execute confirmation RPC');
select function_privs_are('public', 'confirm_reserved_placement', array['uuid','uuid','uuid'], 'anon', array[]::text[], 'anon cannot execute confirmation RPC');
select function_privs_are('public', 'confirm_reserved_placement', array['uuid','uuid','uuid'], 'service_role', array[]::text[], 'service role cannot execute confirmation RPC');
select ok(not pg_catalog.has_function_privilege('public', 'public.confirm_reserved_placement(uuid,uuid,uuid)', 'EXECUTE'), 'PUBLIC cannot execute confirmation RPC');
select table_privs_are('public', 'placements', 'authenticated', array[]::text[], 'authenticated has no direct Placement privileges after G1B');
select table_privs_are('public', 'campaign_slots', 'authenticated', array['SELECT'], 'authenticated cannot directly update slot status');
select table_privs_are('public', 'placements', 'service_role', array[]::text[], 'service role has no direct Placement table path');
select table_privs_are('public', 'campaign_slots', 'service_role', array[]::text[], 'service role has no direct slot table path');
select ok(
  not exists(
    select 1
    from pg_catalog.pg_proc
    where pronamespace='public'::regnamespace
      and proname <> 'confirm_reserved_placement'
      and pg_catalog.pg_get_functiondef(oid) ~* 'set[[:space:]]+status[[:space:]]*=[[:space:]]*''confirmed'''
  ),
  'no generic function can set a Placement to confirmed'
);
select ok(
  not exists(
    select 1
    from pg_catalog.pg_proc
    where pronamespace='public'::regnamespace
      and proname <> 'confirm_reserved_placement'
      and pg_catalog.pg_get_functiondef(oid) ~* 'set[[:space:]]+status[[:space:]]*=[[:space:]]*''sold'''
  ),
  'no generic function can set a slot to sold'
);
select policies_are('storage', 'objects', array['artwork_asset_intakes_exact_insert'], 'D3B0 preserves the Storage policy inventory');

-- Trusted actors and reusable domain fixtures.
insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
select
  ('d3b00000-0000-0000-0000-' || lpad(user_no::text,12,'0'))::uuid,
  'd3b0-user-' || user_no || '@example.com',
  'x',
  '{}'::jsonb,
  now(),
  now()
from generate_series(1,15) as user_no;

insert into public.organizations(id,name,status) values
  ('d3b01000-0000-0000-0000-000000000001','D3B0 Primary','active'),
  ('d3b01000-0000-0000-0000-000000000002','D3B0 Foreign','active'),
  ('d3b01000-0000-0000-0000-000000000003','D3B0 Inactive','archived');

insert into public.organization_memberships(id,organization_id,user_id,role,status) values
  ('d3b02000-0000-0000-0000-000000000001','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000001','owner','active'),
  ('d3b02000-0000-0000-0000-000000000002','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000002','administrator','active'),
  ('d3b02000-0000-0000-0000-000000000003','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000003','sales_manager','active'),
  ('d3b02000-0000-0000-0000-000000000004','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000004','salesperson','active'),
  ('d3b02000-0000-0000-0000-000000000005','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000005','salesperson','active'),
  ('d3b02000-0000-0000-0000-000000000006','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000006','salesperson','active'),
  ('d3b02000-0000-0000-0000-000000000007','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000007','finance','active'),
  ('d3b02000-0000-0000-0000-000000000008','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000008','designer','active'),
  ('d3b02000-0000-0000-0000-000000000009','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000009','advertiser','active'),
  ('d3b02000-0000-0000-0000-000000000010','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000010','owner','archived'),
  ('d3b02000-0000-0000-0000-000000000011','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000011','owner','active'),
  ('d3b02000-0000-0000-0000-000000000012','d3b01000-0000-0000-0000-000000000001','d3b00000-0000-0000-0000-000000000012','owner','active'),
  ('d3b02000-0000-0000-0000-000000000013','d3b01000-0000-0000-0000-000000000002','d3b00000-0000-0000-0000-000000000013','owner','active'),
  ('d3b02000-0000-0000-0000-000000000014','d3b01000-0000-0000-0000-000000000003','d3b00000-0000-0000-0000-000000000014','owner','active'),
  ('d3b02000-0000-0000-0000-000000000015','d3b01000-0000-0000-0000-000000000002','d3b00000-0000-0000-0000-000000000012','owner','active');

insert into public.profiles(id,normalized_email,active_organization_id,status)
select
  ('d3b00000-0000-0000-0000-' || lpad(user_no::text,12,'0'))::uuid,
  'd3b0-user-' || user_no || '@example.com',
  case when user_no=13 then 'd3b01000-0000-0000-0000-000000000002'::uuid
       when user_no=12 or user_no=13 then 'd3b01000-0000-0000-0000-000000000002'::uuid
       when user_no=14 then 'd3b01000-0000-0000-0000-000000000003'::uuid
       else 'd3b01000-0000-0000-0000-000000000001'::uuid end,
  case when user_no=11 then 'archived'::public.record_status else 'active'::public.record_status end
from generate_series(1,14) as user_no
on conflict(id) do update set
  active_organization_id=excluded.active_organization_id,
  status=excluded.status;

create function pg_temp.d3b_uuid(p_prefix text, p_case integer)
returns uuid language sql immutable as $$
  select (p_prefix || '-0000-0000-0000-' || lpad(p_case::text,12,'0'))::uuid
$$;

create function pg_temp.d3b_make_case(
  p_case integer,
  p_campaign_status public.campaign_status default 'selling',
  p_placement_status public.placement_status default 'reserved',
  p_slot_status public.slot_status default 'reserved',
  p_financial_mode text default 'satisfied',
  p_placement_assigned uuid default 'd3b02000-0000-0000-0000-000000000001',
  p_opportunity_assigned uuid default 'd3b02000-0000-0000-0000-000000000001',
  p_opportunity_stage public.opportunity_stage default 'reserved'
)
returns uuid
language plpgsql
as $$
declare
  v_org constant uuid := 'd3b01000-0000-0000-0000-000000000001';
  v_actor constant uuid := 'd3b02000-0000-0000-0000-000000000001';
  v_advertiser uuid := pg_temp.d3b_uuid('d3b04000',p_case);
  v_campaign uuid := pg_temp.d3b_uuid('d3b05000',p_case);
  v_slot uuid := pg_temp.d3b_uuid('d3b06000',p_case);
  v_opportunity uuid := pg_temp.d3b_uuid('d3b07000',p_case);
  v_placement uuid := pg_temp.d3b_uuid('d3b08000',p_case);
  v_requirement uuid := pg_temp.d3b_uuid('d3b09000',p_case);
  v_receipt uuid := pg_temp.d3b_uuid('d3ba0000',p_case);
  v_clearance uuid := pg_temp.d3b_uuid('d3bb0000',p_case);
  v_allocation uuid := pg_temp.d3b_uuid('d3bc0000',p_case);
begin
  insert into public.advertisers(id,organization_id,name,normalized_name,category)
  values(v_advertiser,v_org,'D3B0 Advertiser '||p_case,'d3b0 advertiser '||p_case,'Services');
  insert into public.campaigns(id,organization_id,name,territory,product_type,currency,publication_date,sales_deadline,artwork_deadline,proof_deadline,print_deadline,mailing_quantity,estimated_printing_cost_cents,estimated_postage_cost_cents,configured_slot_count,standard_slot_price_cents,category_exclusivity_enabled,status)
  values(v_campaign,v_org,'D3B0 Campaign '||p_case,'A','Postcard','USD','2028-05-05','2028-05-01','2028-05-02','2028-05-03','2028-05-04',100,0,0,1,10000,false,p_campaign_status);
  insert into public.campaign_slots(id,organization_id,campaign_id,identifier,side_or_section,status,standard_price_cents,currency)
  values(v_slot,v_org,v_campaign,'Slot 1','Front',p_slot_status,10000,'USD');
  insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage,estimated_value_cents)
  values(v_opportunity,v_org,v_advertiser,v_campaign,p_opportunity_assigned,p_opportunity_stage,10000);
  insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category)
  values(v_placement,v_org,v_campaign,v_slot,v_advertiser,v_opportunity,p_placement_assigned,p_placement_status,10000,'USD','Services');

  if p_financial_mode <> 'missing' then
    insert into public.placement_payment_requirements(id,organization_id,placement_id,advertiser_id,campaign_id,required_amount_cents,currency,requirement_basis,created_by_membership_id)
    values(v_requirement,v_org,v_placement,v_advertiser,v_campaign,10000,'USD','full_sale_price',v_actor);
  end if;

  if p_financial_mode in ('satisfied','overpaid','partial','uncleared','reversed','conflict') then
    insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id)
    values(v_receipt,v_org,v_advertiser,case when p_financial_mode='overpaid' then 15000 else 10000 end,'USD','2026-01-01','ach',v_actor);
    if p_financial_mode <> 'uncleared' then
      insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at)
      values(v_clearance,v_org,v_receipt,v_actor,'2026-01-02');
    end if;
    insert into public.payment_allocations(id,organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id)
    values(v_allocation,v_org,v_receipt,v_requirement,v_placement,v_advertiser,
      case when p_financial_mode='partial' then 5000 when p_financial_mode='overpaid' then 15000 else 10000 end,v_actor);
    if p_financial_mode='reversed' then
      insert into public.payment_allocation_reversals(id,organization_id,payment_allocation_id,reversal_type,reversal_amount_cents,reason,recorded_by_membership_id,effective_at)
      values(pg_temp.d3b_uuid('d3bd0000',p_case),v_org,v_allocation,'refund',1,'test reversal',v_actor,'2026-01-03');
    end if;
    if p_financial_mode='conflict' then
      alter table public.payment_allocation_reversals
        disable trigger payment_allocation_reversals_validate;
      insert into public.payment_allocation_reversals(id,organization_id,payment_allocation_id,reversal_type,reversal_amount_cents,reason,recorded_by_membership_id,effective_at)
      values(pg_temp.d3b_uuid('d3bd0000',p_case),v_org,v_allocation,'refund',10001,'malformed over-reversal',v_actor,'2026-01-03');
      alter table public.payment_allocation_reversals
        enable trigger payment_allocation_reversals_validate;
    end if;
  elsif p_financial_mode='unallocated' then
    insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id)
    values(v_receipt,v_org,v_advertiser,10000,'USD','2026-01-01','ach',v_actor);
    insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at)
    values(v_clearance,v_org,v_receipt,v_actor,'2026-01-02');
  elsif p_financial_mode='waiver' then
    insert into public.placement_payment_waivers(id,organization_id,payment_requirement_id,placement_id,advertiser_id,waiving_membership_id,reason)
    values(pg_temp.d3b_uuid('d3be0000',p_case),v_org,v_requirement,v_placement,v_advertiser,v_actor,'full waiver');
  end if;

  return v_placement;
end
$$;

-- Success across authorization and eligible campaign states.
select pg_temp.d3b_make_case(1,'selling','reserved','reserved','satisfied');
select pg_temp.d3b_make_case(2,'artwork_collection','reserved','reserved','overpaid');
select pg_temp.d3b_make_case(3,'proofing','reserved','reserved','waiver');
select pg_temp.d3b_make_case(4,'selling','reserved','reserved','satisfied','d3b02000-0000-0000-0000-000000000004','d3b02000-0000-0000-0000-000000000001');
select pg_temp.d3b_make_case(5,'selling','reserved','reserved','satisfied','d3b02000-0000-0000-0000-000000000001','d3b02000-0000-0000-0000-000000000005');

set local role authenticated;
select results_eq($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000001',true)) select previous_placement_status::text||'|'||current_placement_status||'|'||previous_slot_status||'|'||current_slot_status||'|'||replayed from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000001','d3bf0000-0000-0000-0000-000000000001')$$,array['reserved|confirmed|reserved|sold|false'],'Owner confirms in selling');
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000002',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000002','d3bf0000-0000-0000-0000-000000000002')$$,'Administrator confirms overpayment in artwork collection');
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000003',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000003','d3bf0000-0000-0000-0000-000000000003')$$,'Sales Manager confirms full waiver in proofing');
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000004',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000004','d3bf0000-0000-0000-0000-000000000004')$$,'Placement-assigned Salesperson confirms');
select lives_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000005',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000005','d3bf0000-0000-0000-0000-000000000005')$$,'linked-Opportunity-assigned Salesperson confirms');
reset role;

select results_eq($$select status from public.placements where id in ('d3b08000-0000-0000-0000-000000000001','d3b08000-0000-0000-0000-000000000002','d3b08000-0000-0000-0000-000000000003','d3b08000-0000-0000-0000-000000000004','d3b08000-0000-0000-0000-000000000005') order by id$$,array['confirmed','confirmed','confirmed','confirmed','confirmed']::public.placement_status[],'successful Placements are confirmed');
select results_eq($$select status from public.campaign_slots where id in ('d3b06000-0000-0000-0000-000000000001','d3b06000-0000-0000-0000-000000000002','d3b06000-0000-0000-0000-000000000003','d3b06000-0000-0000-0000-000000000004','d3b06000-0000-0000-0000-000000000005') order by id$$,array['sold','sold','sold','sold','sold']::public.slot_status[],'successful slots are sold');
select results_eq($$select stage from public.opportunities where id in ('d3b07000-0000-0000-0000-000000000001','d3b07000-0000-0000-0000-000000000002','d3b07000-0000-0000-0000-000000000003','d3b07000-0000-0000-0000-000000000004','d3b07000-0000-0000-0000-000000000005') order by id$$,array['won','won','won','won','won']::public.opportunity_stage[],'linked Opportunities atomically become won');
select is((select count(*) from public.placement_confirmations),5::bigint,'one immutable evidence row per success');
select is((select count(*) from public.audit_events where event_type='placement.confirmed'),5::bigint,'one placement.confirmed audit per success');
select ok(not exists(select 1 from public.audit_events where event_type='placement.confirmed' and details ?| array['operation_id','payment_requirement_id','receipt_id','allocation_id','waiver_status','waiver_reason','membership_id']),'confirmation audit excludes forbidden financial and actor metadata');
select results_eq($$select source_placement_status::text||'|'||target_placement_status||'|'||source_slot_status||'|'||target_slot_status from public.placement_confirmations order by placement_id$$,array_fill('reserved|confirmed|reserved|sold'::text,array[5]),'confirmation evidence fixes exact source and target states');
select results_eq($$select organization_id::text||'|'||placement_id||'|'||campaign_id||'|'||campaign_slot_id||'|'||operation_id||'|'||confirming_membership_id||'|'||(confirmed_at is not null) from public.placement_confirmations where placement_id='d3b08000-0000-0000-0000-000000000001'$$,array['d3b01000-0000-0000-0000-000000000001|d3b08000-0000-0000-0000-000000000001|d3b05000-0000-0000-0000-000000000001|d3b06000-0000-0000-0000-000000000001|d3bf0000-0000-0000-0000-000000000001|d3b02000-0000-0000-0000-000000000001|true'],'confirmation evidence records exact trusted identities and server time');
select is((select count(*) from public.audit_events where event_type='opportunity.status_changed' and entity_id between 'd3b07000-0000-0000-0000-000000000001' and 'd3b07000-0000-0000-0000-000000000005'),0::bigint,'confirmation emits only the required aggregate audit event');

-- Authorization denials use one valid untouched reservation.
select pg_temp.d3b_make_case(10,'selling','reserved','reserved','satisfied','d3b02000-0000-0000-0000-000000000004','d3b02000-0000-0000-0000-000000000005');
set local role authenticated;
select throws_ok(format($q$with c as (select set_config('request.jwt.claim.sub',%L,true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000010',%L)$q$,uid,op),'42501','PLACEMENT_CONFIRMATION_NOT_AUTHORIZED',label) from (values
 ('d3b00000-0000-0000-0000-000000000006','d3bf1000-0000-0000-0000-000000000001','unassigned Salesperson denied'),
 ('d3b00000-0000-0000-0000-000000000007','d3bf1000-0000-0000-0000-000000000002','Finance denied'),
 ('d3b00000-0000-0000-0000-000000000008','d3bf1000-0000-0000-0000-000000000003','Designer denied'),
 ('d3b00000-0000-0000-0000-000000000009','d3bf1000-0000-0000-0000-000000000004','Advertiser denied')) a(uid,op,label);
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000010',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000010','d3bf1000-0000-0000-0000-000000000005')$$,'42501','PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID','inactive membership denied');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000011',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000010','d3bf1000-0000-0000-0000-000000000006')$$,'42501','PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID','inactive profile denied');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000014',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000003'::uuid from c),'d3b08000-0000-0000-0000-000000000010','d3bf1000-0000-0000-0000-000000000007')$$,'42501','PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID','inactive organization denied');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000013',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000010','d3bf1000-0000-0000-0000-000000000008')$$,'42501','PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID','foreign organization denied');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000012',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000010','d3bf1000-0000-0000-0000-000000000009')$$,'42501','PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID','wrong selected organization denied');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000010','d3bf1000-0000-0000-0000-000000000010')$$,'28000','AUTH_REQUIRED','unauthenticated caller denied');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000001',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000002'::uuid from c),'d3b08000-0000-0000-0000-000000000010','d3bf1000-0000-0000-0000-000000000011')$$,'42501','PLACEMENT_CONFIRMATION_TRUSTED_CONTEXT_INVALID','non-selected organization denied');
reset role;
select is((select status from public.placements where id='d3b08000-0000-0000-0000-000000000010'),'reserved'::public.placement_status,'authorization failures leave Placement reserved');
select is((select status from public.campaign_slots where id='d3b06000-0000-0000-0000-000000000010'),'reserved'::public.slot_status,'authorization failures leave slot reserved');

-- Financial failures preserve the retryable operation namespace.
select pg_temp.d3b_make_case(20,'selling','reserved','reserved','missing');
select pg_temp.d3b_make_case(21,'selling','reserved','reserved','uncleared');
select pg_temp.d3b_make_case(22,'selling','reserved','reserved','unallocated');
select pg_temp.d3b_make_case(23,'selling','reserved','reserved','partial');
select pg_temp.d3b_make_case(24,'selling','reserved','reserved','reversed');
select pg_temp.d3b_make_case(25,'selling','reserved','reserved','conflict');
select pg_temp.d3b_make_case(26,'selling','reserved','reserved','satisfied');
select pg_temp.d3b_make_case(27,'selling','reserved','reserved','satisfied');
select pg_temp.d3b_make_case(28,'selling','reserved','reserved','waiver');
select pg_temp.d3b_make_case(29,'selling','reserved','reserved','unallocated');
alter table public.placement_payment_requirements
  disable trigger placement_payment_requirements_reject_mutation;
update public.placement_payment_requirements set required_amount_cents=9999 where placement_id='d3b08000-0000-0000-0000-000000000026';
update public.placement_payment_requirements set currency='EUR' where placement_id='d3b08000-0000-0000-0000-000000000027';
alter table public.placement_payment_requirements
  enable trigger placement_payment_requirements_reject_mutation;
alter table public.placement_payment_waivers
  drop constraint placement_payment_waivers_requirement_key;
insert into public.placement_payment_waivers(id,organization_id,payment_requirement_id,placement_id,advertiser_id,waiving_membership_id,reason)
values('d3be0001-0000-0000-0000-000000000028','d3b01000-0000-0000-0000-000000000001','d3b09000-0000-0000-0000-000000000028','d3b08000-0000-0000-0000-000000000028','d3b04000-0000-0000-0000-000000000028','d3b02000-0000-0000-0000-000000000001','malformed duplicate waiver');
insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id) values
 ('d3ba0001-0000-0000-0000-000000000029','d3b01000-0000-0000-0000-000000000001','d3b04000-0000-0000-0000-000000000029',9223372036854775807,'USD','2026-01-01','ach','d3b02000-0000-0000-0000-000000000001'),
 ('d3ba0002-0000-0000-0000-000000000029','d3b01000-0000-0000-0000-000000000001','d3b04000-0000-0000-0000-000000000029',9223372036854775807,'USD','2026-01-01','ach','d3b02000-0000-0000-0000-000000000001');
insert into public.payment_allocations(id,organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id) values
 ('d3bc0001-0000-0000-0000-000000000029','d3b01000-0000-0000-0000-000000000001','d3ba0001-0000-0000-0000-000000000029','d3b09000-0000-0000-0000-000000000029','d3b08000-0000-0000-0000-000000000029','d3b04000-0000-0000-0000-000000000029',9223372036854775807,'d3b02000-0000-0000-0000-000000000001'),
 ('d3bc0002-0000-0000-0000-000000000029','d3b01000-0000-0000-0000-000000000001','d3ba0002-0000-0000-0000-000000000029','d3b09000-0000-0000-0000-000000000029','d3b08000-0000-0000-0000-000000000029','d3b04000-0000-0000-0000-000000000029',9223372036854775807,'d3b02000-0000-0000-0000-000000000001');
insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at) values
 ('d3bb0001-0000-0000-0000-000000000029','d3b01000-0000-0000-0000-000000000001','d3ba0001-0000-0000-0000-000000000029','d3b02000-0000-0000-0000-000000000001','2026-01-02'),
 ('d3bb0002-0000-0000-0000-000000000029','d3b01000-0000-0000-0000-000000000001','d3ba0002-0000-0000-0000-000000000029','d3b02000-0000-0000-0000-000000000001','2026-01-02');
set local role authenticated;
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000001',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000020','d3bf2000-0000-0000-0000-000000000001')$$,'55000','PLACEMENT_CONFIRMATION_PAYMENT_REQUIREMENT_MISSING','missing payment requirement denied');
select throws_ok(format($q$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000001',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),%L,%L)$q$,placement_id,operation_id),'55000',expected,label) from (values
 ('d3b08000-0000-0000-0000-000000000021','d3bf2000-0000-0000-0000-000000000002','PLACEMENT_CONFIRMATION_PAYMENT_NOT_SATISFIED','uncleared allocated receipt denied'),
 ('d3b08000-0000-0000-0000-000000000022','d3bf2000-0000-0000-0000-000000000003','PLACEMENT_CONFIRMATION_PAYMENT_NOT_SATISFIED','unallocated cleared receipt denied'),
 ('d3b08000-0000-0000-0000-000000000023','d3bf2000-0000-0000-0000-000000000004','PLACEMENT_CONFIRMATION_PAYMENT_NOT_SATISFIED','partial payment denied'),
 ('d3b08000-0000-0000-0000-000000000024','d3bf2000-0000-0000-0000-000000000005','PLACEMENT_CONFIRMATION_PAYMENT_NOT_SATISFIED','reversal below requirement denied'),
 ('d3b08000-0000-0000-0000-000000000025','d3bf2000-0000-0000-0000-000000000006','PLACEMENT_CONFIRMATION_FINANCIAL_EVIDENCE_CONFLICT','conflicting allocation evidence denied'),
 ('d3b08000-0000-0000-0000-000000000026','d3bf2000-0000-0000-0000-000000000007','PLACEMENT_CONFIRMATION_FINANCIAL_EVIDENCE_CONFLICT','requirement amount mismatch denied'),
 ('d3b08000-0000-0000-0000-000000000027','d3bf2000-0000-0000-0000-000000000008','PLACEMENT_CONFIRMATION_FINANCIAL_EVIDENCE_CONFLICT','requirement currency mismatch denied'),
 ('d3b08000-0000-0000-0000-000000000028','d3bf2000-0000-0000-0000-000000000009','PLACEMENT_CONFIRMATION_FINANCIAL_EVIDENCE_CONFLICT','malformed duplicate waiver denied'),
 ('d3b08000-0000-0000-0000-000000000029','d3bf2000-0000-0000-0000-000000000010','PLACEMENT_CONFIRMATION_FINANCIAL_EVIDENCE_CONFLICT','bigint aggregate overflow denied safely')) a(placement_id,operation_id,expected,label);
reset role;
select is((select count(*) from public.placement_confirmations where placement_id between 'd3b08000-0000-0000-0000-000000000020' and 'd3b08000-0000-0000-0000-000000000027'),0::bigint,'financial failures leave no confirmation evidence');
select is((select count(*) from public.audit_events where event_type='placement.confirmed' and entity_id between 'd3b08000-0000-0000-0000-000000000020' and 'd3b08000-0000-0000-0000-000000000027'),0::bigint,'financial failures leave no audit residue');

-- State and relationship failures.
select pg_temp.d3b_make_case(30,'selling','held','reserved','satisfied');
select pg_temp.d3b_make_case(31,'selling','confirmed','sold','satisfied','d3b02000-0000-0000-0000-000000000001','d3b02000-0000-0000-0000-000000000001','won');
select pg_temp.d3b_make_case(32,'selling','completed','reserved','satisfied');
select pg_temp.d3b_make_case(33,'selling','canceled','reserved','satisfied');
select pg_temp.d3b_make_case(34,'selling','reserved','available','satisfied');
select pg_temp.d3b_make_case(35,'selling','reserved','held','satisfied');
select pg_temp.d3b_make_case(36,'selling','reserved','sold','satisfied');
select pg_temp.d3b_make_case(37,'selling','reserved','unavailable','satisfied');
select pg_temp.d3b_make_case(38,'selling','reserved','house_ad','satisfied');
select pg_temp.d3b_make_case(39,'draft','reserved','reserved','satisfied');
select pg_temp.d3b_make_case(40,'ready_for_print','reserved','reserved','satisfied');
select pg_temp.d3b_make_case(41,'sent_to_printer','reserved','reserved','satisfied');
select pg_temp.d3b_make_case(42,'mailed_or_published','reserved','reserved','satisfied');
select pg_temp.d3b_make_case(43,'completed','reserved','reserved','satisfied');
select pg_temp.d3b_make_case(44,'canceled','reserved','reserved','satisfied');
select pg_temp.d3b_make_case(45,'selling','reserved','reserved','satisfied','d3b02000-0000-0000-0000-000000000001','d3b02000-0000-0000-0000-000000000001','follow_up');
select pg_temp.d3b_make_case(46,'selling','reserved','reserved','satisfied');
insert into public.advertisers(id,organization_id,name,normalized_name,category)
values('d3b04001-0000-0000-0000-000000000046','d3b01000-0000-0000-0000-000000000001','D3B0 Mismatched Advertiser','d3b0 mismatched advertiser','Services');
update public.opportunities set advertiser_id='d3b04001-0000-0000-0000-000000000046' where id='d3b07000-0000-0000-0000-000000000046';
select pg_temp.d3b_make_case(47,'selling','reserved','reserved','satisfied');
insert into public.opportunities(id,organization_id,advertiser_id,campaign_id,assigned_membership_id,stage,estimated_value_cents)
values('d3b07111-0000-0000-0000-000000000047','d3b01000-0000-0000-0000-000000000001','d3b04000-0000-0000-0000-000000000047','d3b05000-0000-0000-0000-000000000047','d3b02000-0000-0000-0000-000000000001','lost',10000);
insert into public.placements(id,organization_id,campaign_id,campaign_slot_id,advertiser_id,opportunity_id,assigned_membership_id,status,sale_price_cents,currency,category)
values('d3b08111-0000-0000-0000-000000000047','d3b01000-0000-0000-0000-000000000001','d3b05000-0000-0000-0000-000000000047','d3b06000-0000-0000-0000-000000000047','d3b04000-0000-0000-0000-000000000047','d3b07111-0000-0000-0000-000000000047','d3b02000-0000-0000-0000-000000000001','canceled',10000,'USD','Services');
insert into public.placement_confirmations(organization_id,placement_id,campaign_id,campaign_slot_id,operation_id,source_placement_status,target_placement_status,source_slot_status,target_slot_status,confirming_membership_id)
values('d3b01000-0000-0000-0000-000000000001','d3b08111-0000-0000-0000-000000000047','d3b05000-0000-0000-0000-000000000047','d3b06000-0000-0000-0000-000000000047','d3bf3111-0000-0000-0000-000000000047','reserved','confirmed','reserved','sold','d3b02000-0000-0000-0000-000000000001');
set local role authenticated;
select throws_ok(format($q$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000001',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),%L,%L)$q$,placement_id,operation_id),'55000',expected,label) from (values
 ('d3b08000-0000-0000-0000-000000000030','d3bf3000-0000-0000-0000-000000000030','PLACEMENT_CONFIRMATION_SOURCE_STATUS_INVALID','held Placement denied'),
 ('d3b08000-0000-0000-0000-000000000031','d3bf3000-0000-0000-0000-000000000031','PLACEMENT_CONFIRMATION_SOURCE_STATUS_INVALID','confirmed Placement without replay denied'),
 ('d3b08000-0000-0000-0000-000000000032','d3bf3000-0000-0000-0000-000000000032','PLACEMENT_CONFIRMATION_SOURCE_STATUS_INVALID','completed Placement denied'),
 ('d3b08000-0000-0000-0000-000000000033','d3bf3000-0000-0000-0000-000000000033','PLACEMENT_CONFIRMATION_SOURCE_STATUS_INVALID','canceled Placement denied'),
 ('d3b08000-0000-0000-0000-000000000034','d3bf3000-0000-0000-0000-000000000034','PLACEMENT_CONFIRMATION_SLOT_STATUS_INVALID','available slot denied'),
 ('d3b08000-0000-0000-0000-000000000035','d3bf3000-0000-0000-0000-000000000035','PLACEMENT_CONFIRMATION_SLOT_STATUS_INVALID','held slot denied'),
 ('d3b08000-0000-0000-0000-000000000036','d3bf3000-0000-0000-0000-000000000036','PLACEMENT_CONFIRMATION_SLOT_STATUS_INVALID','sold slot denied'),
 ('d3b08000-0000-0000-0000-000000000037','d3bf3000-0000-0000-0000-000000000037','PLACEMENT_CONFIRMATION_SLOT_STATUS_INVALID','unavailable slot denied'),
 ('d3b08000-0000-0000-0000-000000000038','d3bf3000-0000-0000-0000-000000000038','PLACEMENT_CONFIRMATION_SLOT_STATUS_INVALID','House Ad slot denied'),
 ('d3b08000-0000-0000-0000-000000000039','d3bf3000-0000-0000-0000-000000000039','PLACEMENT_CONFIRMATION_CAMPAIGN_STATUS_INVALID','draft campaign denied'),
 ('d3b08000-0000-0000-0000-000000000040','d3bf3000-0000-0000-0000-000000000040','PLACEMENT_CONFIRMATION_CAMPAIGN_STATUS_INVALID','ready-for-print campaign denied'),
 ('d3b08000-0000-0000-0000-000000000041','d3bf3000-0000-0000-0000-000000000041','PLACEMENT_CONFIRMATION_CAMPAIGN_STATUS_INVALID','sent-to-printer campaign denied'),
 ('d3b08000-0000-0000-0000-000000000042','d3bf3000-0000-0000-0000-000000000042','PLACEMENT_CONFIRMATION_CAMPAIGN_STATUS_INVALID','mailed-or-published campaign denied'),
 ('d3b08000-0000-0000-0000-000000000043','d3bf3000-0000-0000-0000-000000000043','PLACEMENT_CONFIRMATION_CAMPAIGN_STATUS_INVALID','completed campaign denied'),
 ('d3b08000-0000-0000-0000-000000000044','d3bf3000-0000-0000-0000-000000000044','PLACEMENT_CONFIRMATION_CAMPAIGN_STATUS_INVALID','canceled campaign denied'),
 ('d3b08000-0000-0000-0000-000000000045','d3bf3000-0000-0000-0000-000000000045','PLACEMENT_CONFIRMATION_RELATIONSHIP_CONFLICT','Opportunity state mismatch denied'),
 ('d3b08000-0000-0000-0000-000000000046','d3bf3000-0000-0000-0000-000000000046','PLACEMENT_CONFIRMATION_RELATIONSHIP_CONFLICT','Opportunity advertiser mismatch denied'),
 ('d3b08000-0000-0000-0000-000000000047','d3bf3000-0000-0000-0000-000000000047','PLACEMENT_CONFIRMATION_RELATIONSHIP_CONFLICT','conflicting historical slot confirmation denied')) a(placement_id,operation_id,expected,label);
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000001',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000999999','d3bf3000-0000-0000-0000-000000999999')$$,'22023','PLACEMENT_NOT_FOUND','missing and organization-mismatched Placement is hidden');
reset role;

-- Replay, conflicts, correction, and immutable evidence.
select pg_temp.d3b_make_case(50,'selling','reserved','reserved','partial');
set local role authenticated;
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000001',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000050','d3bf5000-0000-0000-0000-000000000001')$$,'55000','PLACEMENT_CONFIRMATION_PAYMENT_NOT_SATISFIED','failed operation can be corrected');
reset role;
insert into public.payment_receipts(id,organization_id,advertiser_id,gross_amount_cents,currency,received_at,payment_method,recorded_by_membership_id)
values('d3ba0001-0000-0000-0000-000000000050','d3b01000-0000-0000-0000-000000000001','d3b04000-0000-0000-0000-000000000050',5000,'USD','2026-01-01','ach','d3b02000-0000-0000-0000-000000000001');
insert into public.payment_receipt_clearances(id,organization_id,receipt_id,cleared_by_membership_id,cleared_at)
values('d3bb0001-0000-0000-0000-000000000050','d3b01000-0000-0000-0000-000000000001','d3ba0001-0000-0000-0000-000000000050','d3b02000-0000-0000-0000-000000000001','2026-01-02');
insert into public.payment_allocations(id,organization_id,receipt_id,payment_requirement_id,placement_id,advertiser_id,allocated_amount_cents,allocated_by_membership_id)
values('d3bc0001-0000-0000-0000-000000000050','d3b01000-0000-0000-0000-000000000001','d3ba0001-0000-0000-0000-000000000050','d3b09000-0000-0000-0000-000000000050','d3b08000-0000-0000-0000-000000000050','d3b04000-0000-0000-0000-000000000050',5000,'d3b02000-0000-0000-0000-000000000001');
set local role authenticated;
select results_eq($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000001',true)) select replayed from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000050','d3bf5000-0000-0000-0000-000000000001')$$,array[false],'corrected evidence retries the same operation successfully');
select results_eq($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000002',true)) select placement_id::text||'|'||previous_placement_status||'|'||current_placement_status||'|'||previous_slot_status||'|'||current_slot_status||'|'||replayed from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000050','d3bf5000-0000-0000-0000-000000000001')$$,array['d3b08000-0000-0000-0000-000000000050|reserved|confirmed|reserved|sold|true'],'exact replay returns recorded result');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000001',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000001','d3bf5000-0000-0000-0000-000000000001')$$,'55000','PLACEMENT_CONFIRMATION_OPERATION_CONFLICT','same operation for different Placement conflicts');
select throws_ok($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000001',true)) select * from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000050','d3bf5000-0000-0000-0000-000000000002')$$,'55000','PLACEMENT_ALREADY_CONFIRMED','same Placement with another operation is already confirmed');
reset role;
update public.campaigns set status='ready_for_print' where id='d3b05000-0000-0000-0000-000000000050';
set local role authenticated;
select results_eq($$with c as (select set_config('request.jwt.claim.sub','d3b00000-0000-0000-0000-000000000001',true)) select replayed from public.confirm_reserved_placement((select 'd3b01000-0000-0000-0000-000000000001'::uuid from c),'d3b08000-0000-0000-0000-000000000050','d3bf5000-0000-0000-0000-000000000001')$$,array[true],'exact replay survives later campaign progression');
select throws_ok($$update public.placement_confirmations set confirmed_at=now() where placement_id='d3b08000-0000-0000-0000-000000000050'$$,'42501',null,'browser cannot update confirmation evidence');
select throws_ok($$delete from public.placement_confirmations where placement_id='d3b08000-0000-0000-0000-000000000050'$$,'42501',null,'browser cannot delete confirmation evidence');
select throws_ok($$select * from public.placement_confirmations$$,'42501',null,'browser cannot read confirmation evidence');
select throws_ok($$update public.placements set status='confirmed' where id='d3b08000-0000-0000-0000-000000000010'$$,'42501',null,'browser cannot directly confirm Placement');
select throws_ok($$update public.campaign_slots set status='sold' where id='d3b06000-0000-0000-0000-000000000010'$$,'42501',null,'browser cannot directly sell slot');
reset role;
select throws_ok($$update public.placement_confirmations set confirmed_at=now() where placement_id='d3b08000-0000-0000-0000-000000000050'$$,'55000','PLACEMENT_CONFIRMATION_IMMUTABLE','confirmation UPDATE is immutably rejected even to postgres');
select throws_ok($$delete from public.placement_confirmations where placement_id='d3b08000-0000-0000-0000-000000000050'$$,'55000','PLACEMENT_CONFIRMATION_IMMUTABLE','confirmation DELETE is immutably rejected even to postgres');
select is((select count(*) from public.placement_confirmations where placement_id='d3b08000-0000-0000-0000-000000000050'),1::bigint,'replay leaves one confirmation row');
select is((select count(*) from public.audit_events where event_type='placement.confirmed' and entity_id='d3b08000-0000-0000-0000-000000000050'),1::bigint,'replay leaves one confirmation audit');

set local role service_role;
select throws_ok($$select * from public.confirm_reserved_placement('d3b01000-0000-0000-0000-000000000001','d3b08000-0000-0000-0000-000000000010','d3bf5000-0000-0000-0000-000000000099')$$,'42501',null,'service role cannot invoke confirmation RPC');
select throws_ok($$select * from public.placement_confirmations$$,'42501',null,'service role cannot read confirmation evidence');
select throws_ok($$update public.placements set status='confirmed' where id='d3b08000-0000-0000-0000-000000000010'$$,'42501',null,'service role cannot directly confirm Placement');
select throws_ok($$update public.campaign_slots set status='sold' where id='d3b06000-0000-0000-0000-000000000010'$$,'42501',null,'service role cannot directly sell slot');
reset role;

select * from finish();
rollback;
