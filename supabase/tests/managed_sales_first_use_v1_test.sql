begin;
create extension if not exists pgtap;
select no_plan();

select has_function(
  'public', 'get_managed_sales_first_use', array['uuid'],
  'managed Sales first-use projection exists'
);
select function_lang_is(
  'public', 'get_managed_sales_first_use', array['uuid'], 'plpgsql',
  'managed Sales first-use projection uses plpgsql'
);
select is_definer(
  'public', 'get_managed_sales_first_use', array['uuid'],
  'managed Sales first-use projection is security definer'
);
select volatility_is(
  'public', 'get_managed_sales_first_use', array['uuid'], 'volatile',
  'managed Sales first-use projection can resolve current managed context'
);
select is(
  (
    select pg_catalog.array_to_string(procedure.proargnames, '|')
    from pg_catalog.pg_proc as procedure
    join pg_catalog.pg_namespace as namespace on namespace.oid = procedure.pronamespace
    where namespace.nspname = 'public'
      and procedure.proname = 'get_managed_sales_first_use'
  ),
  'p_org_id|sales_scope_state|eligible_owner_state|manual_intake_state|trusted_intake_state|service_delivery_scope_state|lead_received_state|contact_recorded_state|qualification_state|opportunity_conversion_state|client_linkage_state|onboarding_decision_state|service_handoff_state|current_step|focus_kind|focus_key|evaluation_complete',
  'managed Sales first-use result columns are exact'
);
select function_privs_are(
  'public', 'get_managed_sales_first_use', array['uuid'],
  'authenticated', array['EXECUTE'],
  'only authenticated application actors can execute first-use projection'
);
select ok(
  not pg_catalog.has_function_privilege(
    'anon', 'public.get_managed_sales_first_use(uuid)', 'EXECUTE'
  ),
  'anonymous callers cannot execute first-use projection'
);
select ok(
  not pg_catalog.has_function_privilege(
    'service_role', 'public.get_managed_sales_first_use(uuid)', 'EXECUTE'
  ),
  'service role cannot bypass actor-bound first-use projection'
);
select ok(
  pg_catalog.strpos(
    pg_catalog.upper(pg_catalog.pg_get_functiondef(
      'public.get_managed_sales_first_use(uuid)'::pg_catalog.regprocedure
    )), 'INSERT INTO'
  ) = 0,
  'first-use projection contains no insert'
);
select ok(
  pg_catalog.strpos(
    pg_catalog.upper(pg_catalog.pg_get_functiondef(
      'public.get_managed_sales_first_use(uuid)'::pg_catalog.regprocedure
    )), 'UPDATE '
  ) = 0,
  'first-use projection contains no update'
);
select ok(
  pg_catalog.strpos(
    pg_catalog.upper(pg_catalog.pg_get_functiondef(
      'public.get_managed_sales_first_use(uuid)'::pg_catalog.regprocedure
    )), 'DELETE FROM'
  ) = 0,
  'first-use projection contains no delete'
);

insert into auth.users(id,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
values (
  'ef100000-0000-4000-8000-000000000001',
  'sales-first-use@test.invalid','x','{}',now(),now()
);
insert into public.organizations(id,name,timezone,timezone_confirmed,status) values
  ('ef200000-0000-4000-8000-000000000001','First Use Provider','America/New_York',true,'active'),
  ('ef200000-0000-4000-8000-000000000002','First Use Client','America/New_York',true,'active'),
  ('ef200000-0000-4000-8000-000000000003','Unrelated Client','America/New_York',true,'active');
insert into public.organization_memberships(
  id,organization_id,user_id,role,status
) values
  ('ef300000-0000-4000-8000-000000000001',
    'ef200000-0000-4000-8000-000000000001',
    'ef100000-0000-4000-8000-000000000001','owner','active'),
  ('ef300000-0000-4000-8000-000000000002',
    'ef200000-0000-4000-8000-000000000002',
    'ef100000-0000-4000-8000-000000000001','administrator','archived');
insert into public.profiles(
  id,display_name,normalized_email,active_organization_id,
  status
) values (
  'ef100000-0000-4000-8000-000000000001','First Use Operator',
  'sales-first-use@test.invalid','ef200000-0000-4000-8000-000000000002',
  'active'
);
insert into public.managed_service_relationships(
  id,provider_organization_id,client_organization_id,scopes,status
) values (
  'ef400000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000002',
  array['sales','service_delivery']::public.managed_service_scope[],
  'active'
);
insert into public.managed_service_operator_assignments(
  id,relationship_id,provider_organization_id,client_organization_id,
  operator_user_id,provider_membership_id,execution_membership_id,
  effective_role,scopes,status
) values (
  'ef500000-0000-4000-8000-000000000001',
  'ef400000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000002',
  'ef100000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  'administrator',
  array['sales','service_delivery']::public.managed_service_scope[],
  'active'
);
update public.profiles
set active_managed_service_assignment_id =
  'ef500000-0000-4000-8000-000000000001'
where id = 'ef100000-0000-4000-8000-000000000001';
insert into public.clients(id,organization_id,name,normalized_name,status)
values (
  'ef600000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000002',
  'Fictional First Use Client','fictional first use client','active'
);
insert into public.service_definitions(id,organization_id,code,name,status)
values
  (
    'ef700000-0000-4000-8000-000000000001',
    'ef200000-0000-4000-8000-000000000002',
    'first_use_service','First Use Service','active'
  ),
  (
    'ef700000-0000-4000-8000-000000000002',
    'ef200000-0000-4000-8000-000000000002',
    'second_first_use_service','Second First Use Service','active'
  );

select pg_catalog.set_config(
  'request.jwt.claim.sub', 'ef100000-0000-4000-8000-000000000001', true
);
select pg_catalog.set_config('request.jwt.claim.role', 'authenticated', true);
set local role authenticated;

select is(
  (
    select pg_catalog.concat_ws('|',
      sales_scope_state, eligible_owner_state, manual_intake_state,
      trusted_intake_state, service_delivery_scope_state,
      lead_received_state, service_handoff_state, current_step,
      coalesce(focus_kind,'null'), coalesce(focus_key,'null'),
      evaluation_complete::text
    )
    from public.get_managed_sales_first_use(
      'ef200000-0000-4000-8000-000000000002'
    )
  ),
  'active|ready|ready|awaiting_platform_provisioning|active|pending|locked|add_first_lead|lead_intake|null|true',
  'empty authorized workspace is manually ready without a false website claim'
);
select throws_ok(
  $$select * from public.get_managed_sales_first_use(
    'ef200000-0000-4000-8000-000000000003'
  )$$,
  '42501', 'NOT_AUTHORIZED',
  'another Organization cannot be evaluated through the selected managed context'
);
reset role;

insert into public.trusted_website_lead_sources(
  id,source_key,organization_id,client_id,provider_organization_id,
  managed_relationship_id,routing_assignment_id,external_system_reference,
  external_site_reference,external_form_reference,source_label,
  verification_public_key,status
) values (
  'ef800000-0000-4000-8000-000000000001',
  'wli1_' || pg_catalog.repeat('f',64),
  'ef200000-0000-4000-8000-000000000002',
  'ef600000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000001',
  'ef400000-0000-4000-8000-000000000001',
  'ef500000-0000-4000-8000-000000000001',
  'atlas-sites-studio','fictional-first-use-site','contact',
  'Website inquiry',pg_catalog.decode(pg_catalog.repeat('11',32),'hex'),'active'
);
insert into public.managed_leads(
  id,organization_id,provider_organization_id,managed_relationship_id,
  created_by_assignment_id,assigned_assignment_id,business_name,
  contact_name,contact_email,source_label,stage,next_follow_up_on
) values (
  'ef900000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000002',
  'ef200000-0000-4000-8000-000000000001',
  'ef400000-0000-4000-8000-000000000001',
  'ef500000-0000-4000-8000-000000000001',
  'ef500000-0000-4000-8000-000000000001',
  'Fictional First Lead','Avery Example','avery@example.test',
  'Manual intake','new',current_date
);

set local role authenticated;
select is(
  (
    select pg_catalog.concat_ws('|',
      trusted_intake_state, lead_received_state, contact_recorded_state,
      current_step, focus_kind, focus_key ~ '^msp1_[0-9a-f]{64}$'
    )
    from public.get_managed_sales_first_use(
      'ef200000-0000-4000-8000-000000000002'
    )
  ),
  'configured|complete|pending|record_first_contact|lead|t',
  'active source and first Lead produce coarse readiness plus opaque Lead focus'
);
reset role;

set local session_replication_role = replica;
update public.managed_leads
set stage = 'follow_up', version = 2
where id = 'ef900000-0000-4000-8000-000000000001';
set local session_replication_role = origin;
insert into public.managed_lead_contact_attempts(
  id,organization_id,managed_lead_id,actor_membership_id,actor_assignment_id,
  channel,outcome,summary,resulting_stage,next_follow_up_on,lead_version
) values (
  'efa00000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000002',
  'ef900000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  'ef500000-0000-4000-8000-000000000001',
  'email','email_sent','Fictional first contact','follow_up',current_date + 1,2
);

set local role authenticated;
select is(
  (
    select pg_catalog.concat_ws('|',
      contact_recorded_state, qualification_state, current_step,
      focus_kind, focus_key ~ '^msp1_[0-9a-f]{64}$'
    )
    from public.get_managed_sales_first_use(
      'ef200000-0000-4000-8000-000000000002'
    )
  ),
  'complete|pending|qualify_first_lead|lead|t',
  'first immutable contact advances guidance to qualification'
);
reset role;

set local session_replication_role = replica;
update public.managed_leads
set stage = 'qualified', version = 3
where id = 'ef900000-0000-4000-8000-000000000001';
set local session_replication_role = origin;
insert into public.managed_lead_contact_attempts(
  id,organization_id,managed_lead_id,actor_membership_id,actor_assignment_id,
  channel,outcome,summary,resulting_stage,next_follow_up_on,lead_version
) values (
  'efa00000-0000-4000-8000-000000000002',
  'ef200000-0000-4000-8000-000000000002',
  'ef900000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  'ef500000-0000-4000-8000-000000000001',
  'phone','connected','Fictional qualification','qualified',current_date + 2,3
);

set local role authenticated;
select is(
  (
    select pg_catalog.concat_ws('|',
      qualification_state, opportunity_conversion_state,
      current_step, focus_kind
    )
    from public.get_managed_sales_first_use(
      'ef200000-0000-4000-8000-000000000002'
    )
  ),
  'complete|pending|convert_first_lead|lead',
  'qualification advances guidance to exact Lead conversion'
);
reset role;

set local session_replication_role = replica;
update public.managed_leads
set stage = 'converted', next_follow_up_on = null, version = 4
where id = 'ef900000-0000-4000-8000-000000000001';
set local session_replication_role = origin;
insert into public.general_sales_opportunities(
  id,organization_id,title,source_type,prospect_name,
  owner_assignment_id,owner_relationship_id,owner_provider_organization_id,
  created_by_membership_id,created_by_assignment_id,
  created_by_relationship_id,created_by_provider_organization_id,
  stage,next_action,next_action_due_at,source_managed_lead_id
) values (
  'efb00000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000002',
  'Fictional First Opportunity','managed_lead','Fictional Prospect',
  'ef500000-0000-4000-8000-000000000001',
  'ef400000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  'ef500000-0000-4000-8000-000000000001',
  'ef400000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000001',
  'new','Prepare fictional proposal',now() + interval '1 day',
  'ef900000-0000-4000-8000-000000000001'
);
insert into public.general_sales_opportunity_events(
  id,organization_id,opportunity_id,actor_user_id,actor_membership_id,
  actor_assignment_id,event_type,resulting_stage,resulting_owner_name,
  resulting_next_action,resulting_next_action_due_at,opportunity_version
) values (
  'efc00000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000002',
  'efb00000-0000-4000-8000-000000000001',
  'ef100000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  'ef500000-0000-4000-8000-000000000001',
  'created','new','First Use Operator',
  'Prepare fictional proposal',now() + interval '1 day',1
);
insert into public.managed_lead_conversion_events(
  id,organization_id,managed_lead_id,opportunity_id,
  actor_user_id,actor_membership_id,actor_assignment_id,
  provider_organization_id,managed_relationship_id,
  resulting_lead_stage,resulting_lead_version,
  resulting_opportunity_stage,resulting_opportunity_version
) values (
  'efd00000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000002',
  'ef900000-0000-4000-8000-000000000001',
  'efb00000-0000-4000-8000-000000000001',
  'ef100000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  'ef500000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000001',
  'ef400000-0000-4000-8000-000000000001',
  'converted',4,'new',1
);

set local role authenticated;
select is(
  (
    select pg_catalog.concat_ws('|',
      opportunity_conversion_state, client_linkage_state,
      current_step, focus_kind, focus_key ~ '^msp1_[0-9a-f]{64}$'
    )
    from public.get_managed_sales_first_use(
      'ef200000-0000-4000-8000-000000000002'
    )
  ),
  'complete|pending|advance_first_opportunity|opportunity|t',
  'conversion advances guidance to the exact actor-bound Opportunity'
);
reset role;

set local session_replication_role = replica;
update public.general_sales_opportunities
set client_id = 'ef600000-0000-4000-8000-000000000001',
    prospect_name = null, stage = 'won', next_action = null,
    next_action_due_at = null, version = 2
where id = 'efb00000-0000-4000-8000-000000000001';
set local session_replication_role = origin;
insert into public.general_sales_opportunity_events(
  id,organization_id,opportunity_id,actor_user_id,actor_membership_id,
  actor_assignment_id,event_type,resulting_stage,resulting_owner_name,
  opportunity_version,resulting_client_id,client_resolution,
  create_separate_confirmed
) values (
  'efc00000-0000-4000-8000-000000000002',
  'ef200000-0000-4000-8000-000000000002',
  'efb00000-0000-4000-8000-000000000001',
  'ef100000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  'ef500000-0000-4000-8000-000000000001',
  'won_client_linked','won','First Use Operator',2,
  'ef600000-0000-4000-8000-000000000001',
  'existing_client',false
);
insert into public.general_sales_won_client_linkages(
  id,organization_id,opportunity_id,client_id,source_managed_lead_id,
  actor_user_id,actor_membership_id,actor_assignment_id,
  resolution,duplicate_candidate_count,create_separate_confirmed,
  client_created,opportunity_event_id
) values (
  'efe00000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000002',
  'efb00000-0000-4000-8000-000000000001',
  'ef600000-0000-4000-8000-000000000001',
  'ef900000-0000-4000-8000-000000000001',
  'ef100000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  'ef500000-0000-4000-8000-000000000001',
  'existing_client',0,false,false,
  'efc00000-0000-4000-8000-000000000002'
);

set local role authenticated;
select is(
  (
    select pg_catalog.concat_ws('|',
      client_linkage_state, onboarding_decision_state,
      service_handoff_state, current_step, focus_kind
    )
    from public.get_managed_sales_first_use(
      'ef200000-0000-4000-8000-000000000002'
    )
  ),
  'complete|pending|locked|record_first_onboarding_decision|opportunity',
  'Won Client linkage unlocks the exact onboarding decision'
);
reset role;

insert into public.won_sale_onboarding_decisions(
  id,organization_id,opportunity_id,won_client_linkage_id,client_id,
  outcome,sold_service_count,won_opportunity_version,
  actor_user_id,actor_membership_id,actor_assignment_id,
  actor_relationship_id,actor_provider_organization_id
) values (
  'eff00000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000002',
  'efb00000-0000-4000-8000-000000000001',
  'efe00000-0000-4000-8000-000000000001',
  'ef600000-0000-4000-8000-000000000001',
  'no_onboarding',0,2,
  'ef100000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  'ef500000-0000-4000-8000-000000000001',
  'ef400000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000001'
);

set local role authenticated;
select is(
  (
    select pg_catalog.concat_ws('|',
      onboarding_decision_state, service_handoff_state,
      current_step, coalesce(focus_kind,'null'), coalesce(focus_key,'null')
    )
    from public.get_managed_sales_first_use(
      'ef200000-0000-4000-8000-000000000002'
    )
  ),
  'complete|not_applicable|complete|null|null',
  'explicit no-onboarding is a healthy first-use terminal outcome'
);
reset role;

set local session_replication_role = replica;
update public.won_sale_onboarding_decisions
set outcome = 'services_confirmed', sold_service_count = 1
where id = 'eff00000-0000-4000-8000-000000000001';
set local session_replication_role = origin;
insert into public.won_sale_onboarding_decision_services(
  organization_id,decision_id,opportunity_id,client_id,
  service_definition_id,service_code_snapshot,service_name_snapshot,was_suggested
) values (
  'ef200000-0000-4000-8000-000000000002',
  'eff00000-0000-4000-8000-000000000001',
  'efb00000-0000-4000-8000-000000000001',
  'ef600000-0000-4000-8000-000000000001',
  'ef700000-0000-4000-8000-000000000001',
  'first_use_service','First Use Service',true
);

set local role authenticated;
select is(
  (
    select pg_catalog.concat_ws('|',
      service_handoff_state, current_step, focus_kind,
      focus_key ~ '^msp1_[0-9a-f]{64}$'
    )
    from public.get_managed_sales_first_use(
      'ef200000-0000-4000-8000-000000000002'
    )
  ),
  'pending|complete_first_service_handoff|opportunity|t',
  'an unresolved sold Service produces one exact handoff step'
);
reset role;

set local session_replication_role = replica;
insert into public.won_sale_service_handoffs(
  id,organization_id,opportunity_id,decision_id,service_definition_id,
  client_id,playbook_id,playbook_version_id,playbook_application_id,
  client_service_id,primary_owner_membership_id,first_due_on,
  completed_by_user_id,completed_by_membership_id,
  completed_by_assignment_id,completed_by_relationship_id,
  completed_by_provider_organization_id
) values (
  'ef010000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000002',
  'efb00000-0000-4000-8000-000000000001',
  'eff00000-0000-4000-8000-000000000001',
  'ef700000-0000-4000-8000-000000000001',
  'ef600000-0000-4000-8000-000000000001',
  'ef020000-0000-4000-8000-000000000001',
  'ef030000-0000-4000-8000-000000000001',
  'ef040000-0000-4000-8000-000000000001',
  'ef050000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  current_date,
  'ef100000-0000-4000-8000-000000000001',
  'ef300000-0000-4000-8000-000000000002',
  'ef500000-0000-4000-8000-000000000001',
  'ef400000-0000-4000-8000-000000000001',
  'ef200000-0000-4000-8000-000000000001'
);
set local session_replication_role = origin;

set local role authenticated;
select is(
  (
    select pg_catalog.concat_ws('|',
      service_handoff_state, current_step,
      coalesce(focus_kind,'null'), coalesce(focus_key,'null')
    )
    from public.get_managed_sales_first_use(
      'ef200000-0000-4000-8000-000000000002'
    )
  ),
  'complete|complete|null|null',
  'first immutable Service handoff completes the guided launch path'
);
reset role;

set local session_replication_role = replica;
update public.won_sale_onboarding_decisions
set sold_service_count = 2
where id = 'eff00000-0000-4000-8000-000000000001';
insert into public.won_sale_onboarding_decision_services(
  organization_id,decision_id,opportunity_id,client_id,
  service_definition_id,service_code_snapshot,service_name_snapshot,was_suggested
) values (
  'ef200000-0000-4000-8000-000000000002',
  'eff00000-0000-4000-8000-000000000001',
  'efb00000-0000-4000-8000-000000000001',
  'ef600000-0000-4000-8000-000000000001',
  'ef700000-0000-4000-8000-000000000002',
  'second_first_use_service','Second First Use Service',false
);
set local session_replication_role = origin;

set local role authenticated;
select is(
  (
    select pg_catalog.concat_ws('|',
      service_handoff_state, current_step, focus_kind,
      focus_key ~ '^msp1_[0-9a-f]{64}$'
    )
    from public.get_managed_sales_first_use(
      'ef200000-0000-4000-8000-000000000002'
    )
  ),
  'pending|complete_first_service_handoff|opportunity|t',
  'one completed handoff cannot hide another unresolved sold Service'
);

select * from finish();
rollback;
