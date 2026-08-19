begin;
create extension if not exists pgtap;
select no_plan();

select has_function('public', 'resolve_command_center_payment_navigation',
  array['uuid', 'text'], 'focused payment navigation resolver exists');
select has_function('public', 'update_selected_organization_timezone',
  array['uuid', 'text', 'text', 'text'], 'selected-Organization timezone command exists');
select has_function('public', 'get_selected_organization_timezone_settings',
  array['uuid'], 'selected-Organization timezone settings read exists');
select function_privs_are('public', 'resolve_command_center_payment_navigation',
  array['uuid', 'text'], 'authenticated', array['EXECUTE'],
  'only authenticated callers can execute payment focus resolution');
select function_privs_are('public', 'update_selected_organization_timezone',
  array['uuid', 'text', 'text', 'text'], 'authenticated', array['EXECUTE'],
  'only authenticated callers can execute timezone correction');
select function_privs_are('public', 'get_selected_organization_timezone_settings',
  array['uuid'], 'authenticated', array['EXECUTE'],
  'only authenticated callers can read timezone settings');

insert into auth.users(
  id, email, encrypted_password, raw_user_meta_data, created_at, updated_at
) values
  ('ad100000-0000-4000-8000-000000000001', 'owner-ad@example.com', 'x', '{}', now(), now()),
  ('ad100000-0000-4000-8000-000000000002', 'manager-ad@example.com', 'x', '{}', now(), now()),
  ('ad100000-0000-4000-8000-000000000003', 'foreign-ad@example.com', 'x', '{}', now(), now());

insert into public.organizations(id, name, status, timezone) values
  ('ad200000-0000-4000-8000-000000000001', 'Resolution Primary', 'active', 'Invalid/Primary'),
  ('ad200000-0000-4000-8000-000000000002', 'Resolution Foreign', 'active', 'UTC');

insert into public.profiles(
  id, display_name, normalized_email, active_organization_id, status
) values
  ('ad100000-0000-4000-8000-000000000001', 'Resolution Owner', 'owner-ad@example.com', 'ad200000-0000-4000-8000-000000000001', 'active'),
  ('ad100000-0000-4000-8000-000000000002', 'Resolution Manager', 'manager-ad@example.com', 'ad200000-0000-4000-8000-000000000001', 'active'),
  ('ad100000-0000-4000-8000-000000000003', 'Resolution Foreign', 'foreign-ad@example.com', 'ad200000-0000-4000-8000-000000000002', 'active');

insert into public.organization_memberships(
  id, organization_id, user_id, role, status
) values
  ('ad300000-0000-4000-8000-000000000001', 'ad200000-0000-4000-8000-000000000001', 'ad100000-0000-4000-8000-000000000001', 'owner', 'active'),
  ('ad300000-0000-4000-8000-000000000002', 'ad200000-0000-4000-8000-000000000001', 'ad100000-0000-4000-8000-000000000002', 'sales_manager', 'active'),
  ('ad300000-0000-4000-8000-000000000003', 'ad200000-0000-4000-8000-000000000002', 'ad100000-0000-4000-8000-000000000003', 'owner', 'active'),
  ('ad300000-0000-4000-8000-000000000004', 'ad200000-0000-4000-8000-000000000002', 'ad100000-0000-4000-8000-000000000001', 'owner', 'active');

insert into public.advertisers(
  id, organization_id, name, normalized_name, category, status
) values
  ('ad400000-0000-4000-8000-000000000001', 'ad200000-0000-4000-8000-000000000001', 'Primary Advertiser', 'primary advertiser', 'Home', 'active'),
  ('ad400000-0000-4000-8000-000000000002', 'ad200000-0000-4000-8000-000000000002', 'Foreign Advertiser', 'foreign advertiser', 'Home', 'active');

insert into public.campaigns(
  id, organization_id, name, territory, product_type, currency,
  publication_date, sales_deadline, artwork_deadline, proof_deadline, print_deadline,
  mailing_quantity, estimated_printing_cost_cents, estimated_postage_cost_cents,
  configured_slot_count, standard_slot_price_cents,
  category_exclusivity_enabled, status
) values
  ('ad500000-0000-4000-8000-000000000001', 'ad200000-0000-4000-8000-000000000001', 'Primary Campaign', 'North', 'Postcard', 'USD', current_date + 60, current_date - 20, current_date - 10, current_date + 20, current_date + 30, 1000, 100, 100, 1, 10000, false, 'selling'),
  ('ad500000-0000-4000-8000-000000000002', 'ad200000-0000-4000-8000-000000000002', 'Foreign Campaign', 'South', 'Postcard', 'USD', current_date + 60, current_date - 20, current_date - 10, current_date + 20, current_date + 30, 1000, 100, 100, 1, 10000, false, 'selling');

insert into public.campaign_slots(
  id, organization_id, campaign_id, identifier, side_or_section,
  status, standard_price_cents, currency
) values
  ('ad600000-0000-4000-8000-000000000001', 'ad200000-0000-4000-8000-000000000001', 'ad500000-0000-4000-8000-000000000001', 'A-1', 'Front', 'reserved', 10000, 'USD'),
  ('ad600000-0000-4000-8000-000000000002', 'ad200000-0000-4000-8000-000000000002', 'ad500000-0000-4000-8000-000000000002', 'B-1', 'Front', 'reserved', 10000, 'USD');

insert into public.opportunities(
  id, organization_id, advertiser_id, campaign_id,
  assigned_membership_id, stage, estimated_value_cents
) values
  ('ad700000-0000-4000-8000-000000000001', 'ad200000-0000-4000-8000-000000000001', 'ad400000-0000-4000-8000-000000000001', 'ad500000-0000-4000-8000-000000000001', 'ad300000-0000-4000-8000-000000000001', 'reserved', 10000),
  ('ad700000-0000-4000-8000-000000000002', 'ad200000-0000-4000-8000-000000000002', 'ad400000-0000-4000-8000-000000000002', 'ad500000-0000-4000-8000-000000000002', 'ad300000-0000-4000-8000-000000000003', 'reserved', 10000);

insert into public.placements(
  id, organization_id, campaign_id, campaign_slot_id, advertiser_id,
  opportunity_id, assigned_membership_id, status, sale_price_cents,
  currency, artwork_status
) values
  ('ad800000-0000-4000-8000-000000000001', 'ad200000-0000-4000-8000-000000000001', 'ad500000-0000-4000-8000-000000000001', 'ad600000-0000-4000-8000-000000000001', 'ad400000-0000-4000-8000-000000000001', 'ad700000-0000-4000-8000-000000000001', 'ad300000-0000-4000-8000-000000000001', 'reserved', 10000, 'USD', 'not_requested'),
  ('ad800000-0000-4000-8000-000000000002', 'ad200000-0000-4000-8000-000000000002', 'ad500000-0000-4000-8000-000000000002', 'ad600000-0000-4000-8000-000000000002', 'ad400000-0000-4000-8000-000000000002', 'ad700000-0000-4000-8000-000000000002', 'ad300000-0000-4000-8000-000000000003', 'reserved', 10000, 'USD', 'not_requested');

insert into public.placement_payment_requirements(
  id, organization_id, placement_id, advertiser_id, campaign_id,
  required_amount_cents, currency, requirement_basis,
  created_by_membership_id
) values
  ('ad900000-0000-4000-8000-000000000001', 'ad200000-0000-4000-8000-000000000001', 'ad800000-0000-4000-8000-000000000001', 'ad400000-0000-4000-8000-000000000001', 'ad500000-0000-4000-8000-000000000001', 10000, 'USD', 'full_sale_price', 'ad300000-0000-4000-8000-000000000001'),
  ('ad900000-0000-4000-8000-000000000002', 'ad200000-0000-4000-8000-000000000002', 'ad800000-0000-4000-8000-000000000002', 'ad400000-0000-4000-8000-000000000002', 'ad500000-0000-4000-8000-000000000002', 10000, 'USD', 'full_sale_price', 'ad300000-0000-4000-8000-000000000003');

insert into public.payment_receipts(
  id, organization_id, advertiser_id, gross_amount_cents, currency,
  received_at, payment_method, recorded_by_membership_id
) values
  ('ada00000-0000-4000-8000-000000000001', 'ad200000-0000-4000-8000-000000000001', 'ad400000-0000-4000-8000-000000000001', 6000, 'USD', statement_timestamp() - interval '2 hours', 'ach', 'ad300000-0000-4000-8000-000000000001'),
  ('ada00000-0000-4000-8000-000000000002', 'ad200000-0000-4000-8000-000000000001', 'ad400000-0000-4000-8000-000000000001', 5000, 'USD', statement_timestamp() - interval '1 hour', 'check', 'ad300000-0000-4000-8000-000000000001'),
  ('ada00000-0000-4000-8000-000000000003', 'ad200000-0000-4000-8000-000000000002', 'ad400000-0000-4000-8000-000000000002', 10000, 'USD', statement_timestamp() - interval '1 hour', 'ach', 'ad300000-0000-4000-8000-000000000003');

create temporary table resolution_navigation_keys(
  primary_key text not null,
  foreign_key text not null,
  primary_org_key text not null,
  foreign_org_key text not null
);
insert into resolution_navigation_keys(
  primary_key, foreign_key, primary_org_key, foreign_org_key
) values (
  public.command_center_navigation_key(
    'ad200000-0000-4000-8000-000000000001', 'placement',
    'ad800000-0000-4000-8000-000000000001'
  ),
  public.command_center_navigation_key(
    'ad200000-0000-4000-8000-000000000002', 'placement',
    'ad800000-0000-4000-8000-000000000002'
  ),
  public.command_center_navigation_key(
    'ad200000-0000-4000-8000-000000000001',
    'organization_configuration', 'ad200000-0000-4000-8000-000000000001'
  ),
  public.command_center_navigation_key(
    'ad200000-0000-4000-8000-000000000002',
    'organization_configuration', 'ad200000-0000-4000-8000-000000000002'
  )
);
grant select on resolution_navigation_keys to authenticated;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'ad100000-0000-4000-8000-000000000001', true);

select matches((select context_key
  from public.get_selected_organization_timezone_settings(
    'ad200000-0000-4000-8000-000000000001'
  )), '^ccn1_[0-9a-f]{64}$',
  'timezone settings expose only an opaque render-time Organization context');

select throws_ok($$select * from public.resolve_command_center_payment_navigation(
  'ad200000-0000-4000-8000-000000000001', 'forged'
)$$, '22023', 'COMMAND_CENTER_NAVIGATION_INVALID',
  'malformed payment focus references fail closed');

select is((select count(*) from public.resolve_command_center_payment_navigation(
  'ad200000-0000-4000-8000-000000000001', 'ccn1_' || repeat('f', 64)
)), 0::bigint, 'well-formed forged payment focus resolves nothing');

select is((select count(*) from public.resolve_command_center_payment_navigation(
  'ad200000-0000-4000-8000-000000000001',
  (select primary_key from resolution_navigation_keys)
)), 2::bigint, 'clearance focus returns every authoritative candidate receipt');

select is((select count(distinct placement_id) from public.resolve_command_center_payment_navigation(
  'ad200000-0000-4000-8000-000000000001',
  (select primary_key from resolution_navigation_keys)
) where action_code = 'financial_receipt_clear'), 1::bigint,
  'clearance focus remains scoped to its authoritative Placement');

select throws_ok($$select * from public.resolve_command_center_payment_navigation(
  'ad200000-0000-4000-8000-000000000002',
  (select foreign_key from resolution_navigation_keys)
)$$, '42501', 'NOT_AUTHORIZED',
  'multi-membership actor cannot override the selected Organization');

select is((select count(*) from public.resolve_command_center_payment_navigation(
  'ad200000-0000-4000-8000-000000000001',
  (select foreign_key from resolution_navigation_keys)
)), 0::bigint, 'foreign opaque references resolve nothing in the selected Organization');

reset role;
insert into public.payment_receipt_clearances(
  id, organization_id, receipt_id, cleared_by_membership_id, cleared_at
) values
  ('adb00000-0000-4000-8000-000000000001', 'ad200000-0000-4000-8000-000000000001', 'ada00000-0000-4000-8000-000000000001', 'ad300000-0000-4000-8000-000000000001', statement_timestamp()),
  ('adb00000-0000-4000-8000-000000000002', 'ad200000-0000-4000-8000-000000000001', 'ada00000-0000-4000-8000-000000000002', 'ad300000-0000-4000-8000-000000000001', statement_timestamp());
set local role authenticated;
select set_config('request.jwt.claim.sub', 'ad100000-0000-4000-8000-000000000001', true);

select is((select count(*) from public.resolve_command_center_payment_navigation(
  'ad200000-0000-4000-8000-000000000001',
  (select primary_key from resolution_navigation_keys)
) where action_code = 'financial_receipt_allocate'), 2::bigint,
  'the stable focus reference follows clearance into allocation');

reset role;
insert into public.payment_allocations(
  id, organization_id, receipt_id, payment_requirement_id, placement_id,
  advertiser_id, allocated_amount_cents, allocated_by_membership_id
) values (
  'adc00000-0000-4000-8000-000000000001', 'ad200000-0000-4000-8000-000000000001',
  'ada00000-0000-4000-8000-000000000001', 'ad900000-0000-4000-8000-000000000001',
  'ad800000-0000-4000-8000-000000000001', 'ad400000-0000-4000-8000-000000000001',
  6000, 'ad300000-0000-4000-8000-000000000001'
), (
  'adc00000-0000-4000-8000-000000000002', 'ad200000-0000-4000-8000-000000000001',
  'ada00000-0000-4000-8000-000000000002', 'ad900000-0000-4000-8000-000000000001',
  'ad800000-0000-4000-8000-000000000001', 'ad400000-0000-4000-8000-000000000001',
  4000, 'ad300000-0000-4000-8000-000000000001'
);
set local role authenticated;
select set_config('request.jwt.claim.sub', 'ad100000-0000-4000-8000-000000000001', true);

select is((select count(*) from public.resolve_command_center_payment_navigation(
  'ad200000-0000-4000-8000-000000000001',
  (select primary_key from resolution_navigation_keys)
)), 0::bigint, 'resolved payment attention leaves a stale reference unavailable');

select is((select changed from public.update_selected_organization_timezone(
  'ad200000-0000-4000-8000-000000000001',
  (select primary_org_key from resolution_navigation_keys), 'Invalid/Primary', 'UTC'
)), true, 'Owner corrects the selected Organization timezone');
select is((select replayed from public.update_selected_organization_timezone(
  'ad200000-0000-4000-8000-000000000001',
  (select primary_org_key from resolution_navigation_keys), 'Invalid/Primary', 'UTC'
)), true, 'exact timezone retry is an idempotent replay');
select is((select count(*) from public.audit_events
  where organization_id = 'ad200000-0000-4000-8000-000000000001'
    and event_type = 'organization.timezone_updated'), 1::bigint,
  'timezone replay does not duplicate audit evidence');

select throws_ok($$select * from public.update_selected_organization_timezone(
  'ad200000-0000-4000-8000-000000000001',
  (select primary_org_key from resolution_navigation_keys),
  'Invalid/Primary', 'America/New_York'
)$$, '40001', 'ORGANIZATION_TIMEZONE_STALE',
  'stale timezone writes fail without overwriting newer configuration');
select throws_ok($$select * from public.update_selected_organization_timezone(
  'ad200000-0000-4000-8000-000000000001',
  (select primary_org_key from resolution_navigation_keys), 'UTC', 'Not/A_Timezone'
)$$, '22023', 'ORGANIZATION_TIMEZONE_INVALID',
  'PostgreSQL timezone names remain authoritative');
select throws_ok($$select * from public.update_selected_organization_timezone(
  'ad200000-0000-4000-8000-000000000002',
  (select foreign_org_key from resolution_navigation_keys), 'UTC', 'America/New_York'
)$$, '42501', 'NOT_AUTHORIZED',
  'timezone command rejects selected-Organization override attempts');

reset role;
update public.profiles
set active_organization_id = 'ad200000-0000-4000-8000-000000000002'
where id = 'ad100000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'ad100000-0000-4000-8000-000000000001', true);
select throws_ok($$select * from public.update_selected_organization_timezone(
  'ad200000-0000-4000-8000-000000000002',
  (select primary_org_key from resolution_navigation_keys), 'UTC', 'America/Chicago'
)$$, '40001', 'ORGANIZATION_CONTEXT_STALE',
  'a stale tab cannot apply its former Organization context to the new selection');
select is((select timezone from public.organizations
  where id = 'ad200000-0000-4000-8000-000000000002'), 'UTC',
  'stale cross-tab submission leaves the newly selected Organization unchanged');

reset role;
update public.profiles
set active_organization_id = 'ad200000-0000-4000-8000-000000000001'
where id = 'ad100000-0000-4000-8000-000000000001';
set local role authenticated;

select set_config('request.jwt.claim.sub', 'ad100000-0000-4000-8000-000000000002', true);
select throws_ok($$select * from public.get_selected_organization_timezone_settings(
  'ad200000-0000-4000-8000-000000000001'
)$$, '42501', 'NOT_AUTHORIZED',
  'unauthorized roles cannot read timezone settings');
select throws_ok($$select * from public.resolve_command_center_payment_navigation(
  'ad200000-0000-4000-8000-000000000001', 'ccn1_' || repeat('f', 64)
)$$, '42501', 'NOT_AUTHORIZED',
  'unauthorized roles cannot resolve payment focus');
select throws_ok($$select * from public.update_selected_organization_timezone(
  'ad200000-0000-4000-8000-000000000001',
  (select primary_org_key from resolution_navigation_keys), 'UTC', 'America/New_York'
)$$, '42501', 'NOT_AUTHORIZED',
  'unauthorized roles cannot change timezone configuration');

select * from finish();
rollback;
