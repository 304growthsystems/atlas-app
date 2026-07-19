-- Correct Phase A artwork authorization so assigned salespeople include the
-- placement assignee or the assignee of the placement's linked opportunity.

create or replace function public.transition_artwork_status(org_id uuid, placement_id uuid, new_status public.artwork_status)
returns table(authoritative_placement_id uuid,campaign_id uuid,artwork_status public.artwork_status)
language plpgsql security definer set search_path='' as $$
declare
 uid uuid:=auth.uid();
 placement_row public.placements;
 actor_role public.organization_role;
 actor_membership_id uuid;
 opportunity_assigned_membership_id uuid;
 is_assigned boolean:=false;
begin
 if uid is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;

 select m.role, m.id
 into actor_role, actor_membership_id
 from public.organization_memberships m
 join public.organizations o on o.id=m.organization_id and o.status='active'
 join public.profiles pr on pr.id=m.user_id and pr.status='active' and pr.active_organization_id=m.organization_id
 where m.organization_id=transition_artwork_status.org_id and m.user_id=uid and m.status='active';

 if actor_role is null then raise exception using errcode='42501',message='NOT_AUTHORIZED'; end if;

 select p.* into placement_row
 from public.placements p
 where p.id=transition_artwork_status.placement_id
   and p.organization_id=transition_artwork_status.org_id
 for update;

 if not found then raise exception using errcode='22023',message='INVALID_PLACEMENT'; end if;

 select o.assigned_membership_id into opportunity_assigned_membership_id
 from public.opportunities o
 where o.id=placement_row.opportunity_id
   and o.organization_id=placement_row.organization_id;

 if not found then raise exception using errcode='22023',message='INVALID_PLACEMENT'; end if;

 is_assigned:=actor_membership_id=placement_row.assigned_membership_id or actor_membership_id=opportunity_assigned_membership_id;

 if placement_row.status='canceled' then raise exception using errcode='55000',message='PLACEMENT_ALREADY_CANCELED'; end if;
 if placement_row.artwork_status='print_ready' then raise exception using errcode='55000',message='ARTWORK_ALREADY_TERMINAL'; end if;

 if not (
   (placement_row.artwork_status='not_requested' and new_status='requested') or
   (placement_row.artwork_status='requested' and new_status='received') or
   (placement_row.artwork_status='received' and new_status in ('revision_required','approved')) or
   (placement_row.artwork_status='revision_required' and new_status='received') or
   (placement_row.artwork_status='approved' and new_status='print_ready')
 ) then
  raise exception using errcode='55000',message='INVALID_ARTWORK_TRANSITION';
 end if;

 if not (
   actor_role in ('owner','administrator') or
   actor_role='sales_manager' and new_status in ('requested','received','revision_required') or
   actor_role='designer' and new_status in ('requested','received','revision_required','print_ready') or
   actor_role='salesperson' and is_assigned and new_status in ('requested','received','revision_required')
 ) then
  raise exception using errcode='42501',message='ARTWORK_TRANSITION_NOT_AUTHORIZED';
 end if;

 update public.placements p
 set artwork_status=new_status
 where p.id=transition_artwork_status.placement_id;

 insert into public.audit_events(organization_id,actor_user_id,event_type,entity_type,entity_id,details)
 values(
   org_id,
   uid,
   'placement.artwork_status_changed',
   'placement',
   placement_id,
   jsonb_build_object(
     'campaign_id',placement_row.campaign_id,
     'old_artwork_status',placement_row.artwork_status,
     'new_artwork_status',new_status
   )
 );

 return query select transition_artwork_status.placement_id,placement_row.campaign_id,new_status;
end $$;

revoke execute on function public.transition_artwork_status(uuid,uuid,public.artwork_status) from public,anon;
grant execute on function public.transition_artwork_status(uuid,uuid,public.artwork_status) to authenticated;