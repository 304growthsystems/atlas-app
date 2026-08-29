-- Hosted-preview release validation exposes only a fixed schema contract to
-- server-side service-role callers. It contains no tenant or secret data.

create function public.get_hosted_preview_release_contract()
returns table(
  release_id text,
  schema_version text,
  contract_complete boolean,
  trusted_intake_available boolean,
  notifications_in_app_only boolean,
  production_configuration_complete boolean
)
language sql stable security definer set search_path = '' as $$
  select
    'atlas-controlled-pilot-preview-v1'::text,
    '202609120001'::text,
    pg_catalog.to_regprocedure(
      'public.get_controlled_pilot_readiness()'
    ) is not null
      and pg_catalog.to_regprocedure(
        'public.get_client_action_notifications(uuid,integer)'
      ) is not null
      and pg_catalog.to_regclass(
        'public.client_action_notification_receipts'
      ) is not null,
    pg_catalog.to_regprocedure(
      'public.get_trusted_website_lead_source_verification(text)'
    ) is not null
      and pg_catalog.to_regclass(
        'public.trusted_website_lead_sources'
      ) is not null,
    true,
    false
$$;

alter function public.get_hosted_preview_release_contract() owner to postgres;
revoke all on function public.get_hosted_preview_release_contract()
from public, anon, authenticated, service_role;
grant execute on function public.get_hosted_preview_release_contract()
to service_role;

comment on function public.get_hosted_preview_release_contract() is
  'Fixed service-role-only schema evidence for the private Controlled Pilot hosted preview; contains no tenant or secret data.';
