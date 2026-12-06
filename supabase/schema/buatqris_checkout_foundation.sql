begin;
create table public.buatqris_payments (
 order_id uuid primary key references public.orders(id) on delete restrict,
 invitation_id uuid not null references public.invitations(id) on delete restrict,
 buyer_id uuid not null references auth.users(id),
 plan_id uuid not null references public.plans(id),
 plan_name text not null, duration_days integer not null check(duration_days between 1 and 3650),
 amount_idr bigint not null check(amount_idr>0),
 total_idr bigint check(total_idr>=amount_idr),
 provider_id text unique, qr_image text, expires_at timestamptz,
 status text not null default 'creating' check(status in ('creating','pending','paid','expired','failed','review')),
 is_test boolean not null default true,
 last_check_at timestamptz, paid_at timestamptz, created_at timestamptz not null default now()
);
create unique index buatqris_one_open on public.buatqris_payments(invitation_id) where status in ('creating','pending','review');
create index buatqris_buyer_idx on public.buatqris_payments(buyer_id);
alter table public.buatqris_payments enable row level security;
revoke all on public.buatqris_payments from public,anon,authenticated;
grant select on public.buatqris_payments to authenticated;
grant all on public.buatqris_payments to service_role;
grant select,insert,update on public.orders,public.invitation_entitlements to service_role;
grant select on public.plans,public.invitations to service_role;
create policy buatqris_own_read on public.buatqris_payments for select to authenticated using(buyer_id=(select auth.uid()));
create function public.reserve_buatqris(p_buyer uuid,p_invitation uuid,p_plan uuid,p_test boolean) returns uuid
language plpgsql security invoker set search_path='' as $$
declare v_plan public.plans%rowtype; v_id uuid;
begin
 perform 1 from public.invitations where id=p_invitation and owner_id=p_buyer for update;
 if not found then raise exception 'Invitation not available'; end if;
 if exists(select 1 from public.invitation_entitlements where invitation_id=p_invitation and expires_at>now()) then raise exception 'Invitation already active'; end if;
 select order_id into v_id from public.buatqris_payments where invitation_id=p_invitation and status in ('creating','pending','review');
 if v_id is not null then return v_id; end if;
 select * into v_plan from public.plans where id=p_plan and is_active and price_idr>0;
 if not found then raise exception 'Plan not available'; end if;
 insert into public.orders(buyer_id,invitation_id,amount_idr,status) values(p_buyer,p_invitation,v_plan.price_idr,'pending') returning id into v_id;
 insert into public.buatqris_payments(order_id,invitation_id,buyer_id,plan_id,plan_name,duration_days,amount_idr,is_test)
 values(v_id,p_invitation,p_buyer,p_plan,v_plan.name,v_plan.duration_days,v_plan.price_idr,p_test);
 return v_id;
end $$;
create function public.settle_buatqris(p_provider text,p_amount bigint,p_total bigint,p_test boolean) returns text
language plpgsql security invoker set search_path='' as $$
declare v public.buatqris_payments%rowtype;
begin
 select * into v from public.buatqris_payments where provider_id=p_provider for update;
 if not found then return 'unknown'; end if;
 if v.amount_idr is distinct from p_amount or v.total_idr is distinct from p_total or v.is_test is distinct from p_test then return 'mismatch'; end if;
 if v.status='paid' then return 'paid'; end if;
 if v.status not in ('pending','expired','review') then return 'invalid'; end if;
 update public.buatqris_payments set status='paid',paid_at=now() where order_id=v.order_id;
 if not v.is_test then
 update public.orders set status='paid' where id=v.order_id and status='pending';
 insert into public.invitation_entitlements(invitation_id,starts_at,expires_at) values(v.invitation_id,now(),now()+make_interval(days=>v.duration_days))
 on conflict(invitation_id) do update set expires_at=greatest(public.invitation_entitlements.expires_at,now())+make_interval(days=>v.duration_days);
 else
 update public.orders set status='cancelled' where id=v.order_id and status='pending';
 end if;
 return 'paid';
end $$;
revoke all on function public.reserve_buatqris(uuid,uuid,uuid,boolean),public.settle_buatqris(text,bigint,bigint,boolean) from public,anon,authenticated;
grant execute on function public.reserve_buatqris(uuid,uuid,uuid,boolean),public.settle_buatqris(text,bigint,bigint,boolean) to service_role;
commit;