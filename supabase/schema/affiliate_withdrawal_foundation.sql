begin;
create table public.affiliate_withdrawal_settings(id int primary key check(id=1),enabled boolean not null default false,min_idr bigint not null default 50000 check(min_idr between 1000 and 1000000000),hold_days int not null default 7 check(hold_days between 0 and 365));
insert into public.affiliate_withdrawal_settings(id) values(1);
create table public.affiliate_bank_accounts(affiliate_id uuid primary key references public.affiliates(user_id),bank_name text not null check(char_length(bank_name) between 2 and 60),account_number text not null check(account_number ~ '^[0-9]{5,30}$'),account_holder text not null check(char_length(account_holder) between 2 and 100),updated_at timestamptz not null default now());
create table public.affiliate_withdrawals(id uuid primary key default gen_random_uuid(),affiliate_id uuid not null references public.affiliates(user_id),amount_idr bigint not null check(amount_idr>0),bank_name text not null,account_number text not null,account_holder text not null,status text not null default 'pending' check(status in ('pending','approved','paid','rejected','review')),note text not null default '' check(char_length(note)<=500),transfer_ref text unique,refund_flag boolean not null default false,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),reviewed_by uuid references auth.users(id),paid_at timestamptz);
create unique index affiliate_one_open_withdrawal on public.affiliate_withdrawals(affiliate_id) where status in ('pending','approved','review');
create index affiliate_withdrawals_owner on public.affiliate_withdrawals(affiliate_id,created_at desc);
alter table public.affiliate_commissions add column withdrawal_id uuid references public.affiliate_withdrawals(id);
create index affiliate_commissions_withdrawal on public.affiliate_commissions(withdrawal_id);
create table private.affiliate_transfer_proofs(withdrawal_id uuid primary key references public.affiliate_withdrawals(id),image_data text not null check(char_length(image_data)<=540000 and image_data ~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$'));
alter table private.affiliate_transfer_proofs enable row level security;
revoke all on private.affiliate_transfer_proofs from public,anon,authenticated,service_role;
alter table public.affiliate_withdrawal_settings enable row level security; revoke all on public.affiliate_withdrawal_settings from public,anon,authenticated; grant select on public.affiliate_withdrawal_settings to authenticated; create policy affiliate_withdrawal_settings_read on public.affiliate_withdrawal_settings for select to authenticated using(true);
alter table public.affiliate_bank_accounts enable row level security; revoke all on public.affiliate_bank_accounts from public,anon,authenticated; grant select on public.affiliate_bank_accounts to authenticated; create policy affiliate_bank_accounts_read on public.affiliate_bank_accounts for select to authenticated using(affiliate_id=(select auth.uid()) or exists(select 1 from public.admin_members where user_id=(select auth.uid())));
alter table public.affiliate_withdrawals enable row level security; revoke all on public.affiliate_withdrawals from public,anon,authenticated; grant select on public.affiliate_withdrawals to authenticated; create policy affiliate_withdrawals_read on public.affiliate_withdrawals for select to authenticated using(affiliate_id=(select auth.uid()) or exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create function private.withdrawal_admin() returns boolean language sql stable security invoker set search_path='' as $$ select auth.uid() is not null and exists(select 1 from public.admin_members where user_id=auth.uid()) $$;
revoke all on function private.withdrawal_admin() from public,anon,authenticated;
create function private.withdrawal_rules(p_enabled boolean,p_min bigint,p_days int) returns boolean language plpgsql security definer set search_path='' as $$
begin
if not private.withdrawal_admin() then raise exception 'Unauthorized';end if;
if p_enabled is null or p_min is null or p_min not between 1000 and 1000000000 or p_days is null or p_days not between 0 and 365 then return false;end if;
update public.affiliate_withdrawal_settings set enabled=p_enabled,min_idr=p_min,hold_days=p_days where id=1;return true;
end $$;
create function private.withdrawal_bank(p_bank text,p_number text,p_holder text) returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
if u is null or not exists(select 1 from public.affiliates where user_id=u and active) then return false;end if;
if char_length(btrim(coalesce(p_bank,''))) not between 2 and 60 or coalesce(p_number,'') !~ '^[0-9]{5,30}$' or char_length(btrim(coalesce(p_holder,''))) not between 2 and 100 then return false;end if;
insert into public.affiliate_bank_accounts(affiliate_id,bank_name,account_number,account_holder) values(u,btrim(p_bank),p_number,btrim(p_holder)) on conflict(affiliate_id) do update set bank_name=excluded.bank_name,account_number=excluded.account_number,account_holder=excluded.account_holder,updated_at=now();
return true;
end $$;
create function private.withdrawal_release(p_order uuid) returns boolean language plpgsql security definer set search_path='' as $$
begin
if not private.withdrawal_admin() then raise exception 'Unauthorized';end if;
update public.affiliate_commissions c set status='available' where c.order_id=p_order and c.status='held' and c.withdrawal_id is null and exists(select 1 from public.orders o join public.buatqris_payments p on p.order_id=o.id cross join public.affiliate_withdrawal_settings s where o.id=c.order_id and o.status='paid' and p.status='paid' and not p.is_test and p.paid_at is not null and p.paid_at+make_interval(days=>s.hold_days)<=now() and s.id=1);
return found;
end $$;
create function private.withdrawal_balance() returns jsonb language sql stable security definer set search_path='' as $$
select jsonb_build_object('held',coalesce(sum(amount_idr) filter(where status='held'),0),'available',coalesce(sum(amount_idr) filter(where status='available' and withdrawal_id is null),0),'reserved',coalesce(sum(amount_idr) filter(where status='available' and withdrawal_id is not null),0),'paid',coalesce(sum(amount_idr) filter(where status='paid'),0)) from public.affiliate_commissions where affiliate_id=auth.uid() $$;
create function private.withdrawal_request() returns text language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); s public.affiliate_withdrawal_settings%rowtype; b public.affiliate_bank_accounts%rowtype; ids uuid[]; total bigint; wid uuid;
begin
if u is null then return 'denied';end if;
perform 1 from public.affiliates where user_id=u and active for update;if not found then return 'denied';end if;
select * into s from public.affiliate_withdrawal_settings where id=1 for share;if not s.enabled then return 'disabled';end if;
if exists(select 1 from public.affiliate_withdrawals where affiliate_id=u and (status in ('pending','approved','review') or refund_flag)) then return 'blocked';end if;
select * into b from public.affiliate_bank_accounts where affiliate_id=u;if not found then return 'bank';end if;
select array_agg(order_id),coalesce(sum(amount_idr),0) into ids,total from (select order_id,amount_idr from public.affiliate_commissions where affiliate_id=u and status='available' and withdrawal_id is null order by order_id for update) c;
if total<s.min_idr then return 'minimum';end if;
insert into public.affiliate_withdrawals(affiliate_id,amount_idr,bank_name,account_number,account_holder) values(u,total,b.bank_name,b.account_number,b.account_holder) returning id into wid;
update public.affiliate_commissions set withdrawal_id=wid where order_id=any(ids);
return 'saved';
end $$;
create function private.withdrawal_review(p_id uuid,p_action text,p_note text,p_ref text,p_proof text,p_confirm boolean) returns text language plpgsql security definer set search_path='' as $$
declare w public.affiliate_withdrawals%rowtype; total bigint; u uuid:=auth.uid();
begin
if not private.withdrawal_admin() then raise exception 'Unauthorized';end if;
if p_action not in ('approve','reject','paid') or p_confirm is not true or char_length(btrim(coalesce(p_note,'')))>500 then return 'invalid';end if;
perform 1 from public.affiliate_commissions where withdrawal_id=p_id order by order_id for update;
select * into w from public.affiliate_withdrawals where id=p_id for update;
if not found then return 'missing';end if;
if p_action='reject' then
if w.status not in ('pending','approved','review') or char_length(btrim(coalesce(p_note,'')))<3 then return 'invalid';end if;
update public.affiliate_commissions set withdrawal_id=null where withdrawal_id=p_id and status in ('available','void');
update public.affiliate_withdrawals set status='rejected',refund_flag=false,note=btrim(p_note),reviewed_by=u,updated_at=now() where id=p_id;
return 'saved';
end if;
select coalesce(sum(amount_idr),0) into total from public.affiliate_commissions where withdrawal_id=p_id and status='available';
if total<>w.amount_idr or w.refund_flag then return 'review';end if;
if p_action='approve' and w.status='pending' then
update public.affiliate_withdrawals set status='approved',note=btrim(coalesce(p_note,'')),reviewed_by=u,updated_at=now() where id=p_id;return 'saved';
end if;
if p_action='paid' and w.status='approved' then
if char_length(btrim(coalesce(p_ref,''))) not between 3 and 150 or char_length(coalesce(p_proof,''))>540000 or coalesce(p_proof,'') !~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$' then return 'invalid';end if;
insert into private.affiliate_transfer_proofs(withdrawal_id,image_data) values(p_id,p_proof);
update public.affiliate_commissions set status='paid' where withdrawal_id=p_id and status='available';
update public.affiliate_withdrawals set status='paid',transfer_ref=btrim(p_ref),note=btrim(coalesce(p_note,'')),paid_at=now(),reviewed_by=u,updated_at=now() where id=p_id;
return 'saved';
end if;
return 'invalid';
end $$;
create function private.withdrawal_proof(p_id uuid) returns text language sql stable security definer set search_path='' as $$
select p.image_data from private.affiliate_transfer_proofs p join public.affiliate_withdrawals w on w.id=p.withdrawal_id where w.id=p_id and auth.uid() is not null and (w.affiliate_id=auth.uid() or private.withdrawal_admin()) $$;
create function private.withdrawal_refund_guard() returns trigger language plpgsql security definer set search_path='' as $$
begin
if new.status='refunded' and old.status is distinct from 'refunded' then
update public.affiliate_withdrawals w set refund_flag=true,status=case when w.status in ('pending','approved') then 'review' else w.status end,updated_at=now() where w.id=(select withdrawal_id from public.affiliate_commissions where order_id=new.id) and w.status in ('pending','approved','review','paid');
end if;return new;
end $$;
revoke all on function private.withdrawal_refund_guard() from public,anon,authenticated;
create trigger withdrawal_refund_guard after update of status on public.orders for each row execute function private.withdrawal_refund_guard();
revoke all on function private.withdrawal_rules(boolean,bigint,int) from public,anon,authenticated;grant execute on function private.withdrawal_rules(boolean,bigint,int) to authenticated;create function public.withdrawal_rules(p_enabled boolean,p_min bigint,p_days int) returns boolean language sql security invoker set search_path='' as $$ select private.withdrawal_rules(p_enabled,p_min,p_days) $$;revoke all on function public.withdrawal_rules(boolean,bigint,int) from public,anon,authenticated;grant execute on function public.withdrawal_rules(boolean,bigint,int) to authenticated;
revoke all on function private.withdrawal_bank(text,text,text) from public,anon,authenticated;grant execute on function private.withdrawal_bank(text,text,text) to authenticated;create function public.withdrawal_bank(p_bank text,p_number text,p_holder text) returns boolean language sql security invoker set search_path='' as $$ select private.withdrawal_bank(p_bank,p_number,p_holder) $$;revoke all on function public.withdrawal_bank(text,text,text) from public,anon,authenticated;grant execute on function public.withdrawal_bank(text,text,text) to authenticated;
revoke all on function private.withdrawal_release(uuid) from public,anon,authenticated;grant execute on function private.withdrawal_release(uuid) to authenticated;create function public.withdrawal_release(p_order uuid) returns boolean language sql security invoker set search_path='' as $$ select private.withdrawal_release(p_order) $$;revoke all on function public.withdrawal_release(uuid) from public,anon,authenticated;grant execute on function public.withdrawal_release(uuid) to authenticated;
revoke all on function private.withdrawal_balance() from public,anon,authenticated;grant execute on function private.withdrawal_balance() to authenticated;create function public.withdrawal_balance() returns jsonb language sql security invoker set search_path='' as $$ select private.withdrawal_balance() $$;revoke all on function public.withdrawal_balance() from public,anon,authenticated;grant execute on function public.withdrawal_balance() to authenticated;
revoke all on function private.withdrawal_request() from public,anon,authenticated;grant execute on function private.withdrawal_request() to authenticated;create function public.withdrawal_request() returns text language sql security invoker set search_path='' as $$ select private.withdrawal_request() $$;revoke all on function public.withdrawal_request() from public,anon,authenticated;grant execute on function public.withdrawal_request() to authenticated;
revoke all on function private.withdrawal_review(uuid,text,text,text,text,boolean) from public,anon,authenticated;grant execute on function private.withdrawal_review(uuid,text,text,text,text,boolean) to authenticated;create function public.withdrawal_review(p_id uuid,p_action text,p_note text,p_ref text,p_proof text,p_confirm boolean) returns text language sql security invoker set search_path='' as $$ select private.withdrawal_review(p_id,p_action,p_note,p_ref,p_proof,p_confirm) $$;revoke all on function public.withdrawal_review(uuid,text,text,text,text,boolean) from public,anon,authenticated;grant execute on function public.withdrawal_review(uuid,text,text,text,text,boolean) to authenticated;
revoke all on function private.withdrawal_proof(uuid) from public,anon,authenticated;grant execute on function private.withdrawal_proof(uuid) to authenticated;create function public.withdrawal_proof(p_id uuid) returns text language sql security invoker set search_path='' as $$ select private.withdrawal_proof(p_id) $$;revoke all on function public.withdrawal_proof(uuid) from public,anon,authenticated;grant execute on function public.withdrawal_proof(uuid) to authenticated;
commit;