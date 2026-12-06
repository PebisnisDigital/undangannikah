begin;
create policy buatqris_admin_read on public.buatqris_payments for select to authenticated using(exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create or replace function public.settle_buatqris(p_provider text,p_amount bigint,p_total bigint,p_test boolean) returns text
language plpgsql security invoker set search_path='' as $$
declare v public.buatqris_payments%rowtype; i uuid; n integer;
begin
select invitation_id into i from public.buatqris_payments where provider_id=p_provider;
if not found then return 'unknown'; end if;
perform 1 from public.invitations where id=i for update;
select * into v from public.buatqris_payments where provider_id=p_provider for update;
if v.amount_idr is distinct from p_amount or v.total_idr is distinct from p_total or v.is_test is distinct from p_test then return 'mismatch'; end if;
if v.status='paid' then return 'paid'; end if;
if v.status not in ('pending','expired','review','failed') then return 'invalid'; end if;
update public.buatqris_payments set status='paid',paid_at=now(),qr_image=null where order_id=v.order_id;
if not v.is_test then
update public.orders set status='paid' where id=v.order_id and status in ('pending','cancelled') and buyer_id=v.buyer_id and invitation_id=v.invitation_id and amount_idr=v.amount_idr;
get diagnostics n=row_count;
if n<>1 then raise exception 'Order reconciliation required'; end if;
insert into public.invitation_entitlements(invitation_id,starts_at,expires_at) values(v.invitation_id,now(),now()+make_interval(days=>v.duration_days))
on conflict(invitation_id) do update set starts_at=case when public.invitation_entitlements.expires_at<=now() then now() else public.invitation_entitlements.starts_at end,expires_at=greatest(public.invitation_entitlements.expires_at,now())+make_interval(days=>v.duration_days);
else
update public.orders set status='cancelled' where id=v.order_id and status='pending';
end if;
return 'paid';
end $$;
create function public.close_buatqris(p_order uuid,p_status text) returns boolean language plpgsql security invoker set search_path='' as $$
declare i uuid;
begin
if p_status not in ('expired','failed') then return false; end if;
select invitation_id into i from public.buatqris_payments where order_id=p_order;
if not found then return false; end if;
perform 1 from public.invitations where id=i for update;
update public.buatqris_payments set status=p_status,qr_image=null where order_id=p_order and status='pending';
if not found then return false; end if;
update public.orders set status='cancelled' where id=p_order and status='pending';
return true;
end $$;
revoke all on function public.close_buatqris(uuid,text) from public,anon,authenticated;
grant execute on function public.close_buatqris(uuid,text) to service_role;
commit;