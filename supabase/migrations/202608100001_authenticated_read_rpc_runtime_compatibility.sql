-- PostgREST executes STABLE RPCs in read-only transactions. These controlled
-- projections deliberately reuse actor resolvers that take FOR SHARE locks so
-- authorization cannot race membership/Profile/Organization state. Mark the
-- projections VOLATILE so those existing locks remain valid at runtime without
-- reopening any underlying table to authenticated direct SELECT.

alter function public.get_clients(uuid, text, integer) volatile;
alter function public.get_client(uuid, uuid) volatile;
alter function public.get_client_account_owner_options(uuid) volatile;
alter function public.get_client_contacts(uuid, uuid, integer) volatile;
alter function public.get_client_locations(uuid, uuid, integer) volatile;

alter function public.get_advertisers(uuid, text, integer) volatile;
alter function public.get_advertiser_detail(uuid, uuid) volatile;
alter function public.get_advertiser_edit_context(uuid, uuid) volatile;
alter function public.get_campaign_advertiser_options(uuid) volatile;
alter function public.get_campaign_placement_context(uuid, uuid) volatile;
alter function public.get_artwork_workspace_advertising_context(uuid) volatile;
alter function public.get_artwork_placement_context(uuid, uuid) volatile;
alter function public.get_advertising_report_metrics(uuid) volatile;

alter function public.get_service_definitions(uuid, text, integer) volatile;
alter function public.get_client_services(uuid, uuid, text, integer) volatile;
alter function public.get_client_service(uuid, uuid, uuid) volatile;
alter function public.get_client_service_owner_options(uuid) volatile;
alter function public.get_service_obligations(uuid, uuid, text, integer) volatile;
alter function public.get_service_obligation(uuid, uuid, uuid) volatile;
alter function public.get_service_obligation_occurrences(uuid, uuid, text, integer) volatile;
