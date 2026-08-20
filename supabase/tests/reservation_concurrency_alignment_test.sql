begin;
create extension if not exists pgtap;
select plan(7);

select has_function(
  'public', 'transition_campaign_status',
  array['uuid', 'uuid', 'campaign_status'],
  'Campaign transition function remains available'
);
select is_definer(
  'public', 'transition_campaign_status',
  array['uuid', 'uuid', 'campaign_status'],
  'Campaign transition remains security definer'
);
select is(
  (
    select routine.proconfig
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure
  ),
  array['search_path=""']::text[],
  'Campaign transition keeps an empty search path'
);
select function_privs_are(
  'public', 'transition_campaign_status',
  array['uuid', 'uuid', 'campaign_status'],
  'authenticated', array['EXECUTE'],
  'authenticated remains the only application executor'
);
select function_privs_are(
  'public', 'transition_campaign_status',
  array['uuid', 'uuid', 'campaign_status'],
  'anon', array[]::text[],
  'anonymous execution remains denied'
);
select ok(
  (
    select pg_catalog.btrim(pg_catalog.regexp_replace(
      routine.prosrc, E'\\s+', ' ', 'g'
    )) ~ E'exception when serialization_failure or deadlock_detected then raise exception using errcode = ''40001'', message = ''RESERVATION_CONCURRENT_STATE_CHANGE''; end$'
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure
  ),
  'only transaction-race victims enter the exact terminal safe conflict handler'
);
select is(
  (
    select position('when others' in pg_catalog.lower(routine.prosrc))
    from pg_catalog.pg_proc as routine
    where routine.oid =
      'public.transition_campaign_status(uuid,uuid,public.campaign_status)'::regprocedure
  ),
  0,
  'Campaign transition has no broad exception redaction handler'
);

select * from finish();
rollback;
