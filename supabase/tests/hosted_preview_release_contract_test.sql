begin;
create extension if not exists pgtap;
select no_plan();

select has_function('public', 'get_hosted_preview_release_contract', array[]::text[],
  'hosted-preview schema evidence has one fixed server boundary');
select volatility_is('public', 'get_hosted_preview_release_contract', array[]::text[],
  'stable', 'hosted-preview schema evidence is read-only');
select function_privs_are('public', 'get_hosted_preview_release_contract', array[]::text[],
  'service_role', array['EXECUTE'], 'service role alone can verify the release schema');
select function_privs_are('public', 'get_hosted_preview_release_contract', array[]::text[],
  'authenticated', array[]::text[], 'authenticated users cannot inspect release schema evidence');
select function_privs_are('public', 'get_hosted_preview_release_contract', array[]::text[],
  'anon', array[]::text[], 'anonymous users cannot inspect release schema evidence');

set local role service_role;
select results_eq(
  $$select release_id,schema_version,contract_complete,trusted_intake_available,
      notifications_in_app_only,production_configuration_complete
    from public.get_hosted_preview_release_contract()$$,
  $$values ('atlas-controlled-pilot-preview-v1'::text,'202609120001'::text,
    true,true,true,false)$$,
  'service role receives exact release evidence without a production claim');
reset role;

select ok(
  pg_catalog.pg_get_function_result(
    'public.get_hosted_preview_release_contract()'::regprocedure
  ) !~* '(uuid|key|secret|token|url|organization|membership|operation)',
  'release schema result exposes no tenant, credential, or infrastructure identifiers');

select * from finish();
rollback;
