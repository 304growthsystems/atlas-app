begin;
create extension if not exists pgtap;
select no_plan();

select results_eq(
  $$
    select p.oid::regprocedure::text
    from pg_catalog.pg_proc as p
    join pg_catalog.pg_namespace as namespace on namespace.oid = p.pronamespace
    where namespace.nspname = 'public'
      and p.provolatile <> 'v'
      and p.oid::regprocedure::text = any(array[
        'get_clients(uuid,text,integer)',
        'get_client(uuid,uuid)',
        'get_client_account_owner_options(uuid)',
        'get_client_contacts(uuid,uuid,integer)',
        'get_client_locations(uuid,uuid,integer)',
        'get_advertisers(uuid,text,integer)',
        'get_advertiser_detail(uuid,uuid)',
        'get_advertiser_edit_context(uuid,uuid)',
        'get_campaign_advertiser_options(uuid)',
        'get_campaign_placement_context(uuid,uuid)',
        'get_artwork_workspace_advertising_context(uuid)',
        'get_artwork_placement_context(uuid,uuid)',
        'get_advertising_report_metrics(uuid)',
        'get_service_definitions(uuid,text,integer)',
        'get_client_services(uuid,uuid,text,integer)',
        'get_client_service(uuid,uuid,uuid)',
        'get_client_service_owner_options(uuid)',
        'get_service_obligations(uuid,uuid,text,integer)',
        'get_service_obligation(uuid,uuid,uuid)',
        'get_service_obligation_occurrences(uuid,uuid,text,integer)',
        'get_service_operational_attention(uuid,integer)'
      ]::text[])
    order by 1
  $$,
  array[]::text[],
  'authenticated controlled read RPCs that lock actor context are PostgREST runtime compatible'
);

select * from finish();
rollback;
