begin;
alter table public.plans add column description text not null default '' check(char_length(description)<=240);
alter table public.reseller_packages add column description text not null default '' check(char_length(description)<=240);
alter table public.plans add constraint plans_active_positive_price check(not is_active or price_idr>0);
alter table public.reseller_packages add constraint reseller_active_positive_price check(not is_active or price_idr>0);
create table public.white_label_offers(id uuid primary key default gen_random_uuid(),name text not null check(char_length(btrim(name)) between 2 and 100),setup_fee_idr bigint check(setup_fee_idr between 0 and 1000000000),description text not null default '' check(char_length(description)<=500),is_active boolean not null default false,created_at timestamptz not null default now());
alter table public.white_label_offers enable row level security;
revoke all on public.white_label_offers from public,anon,authenticated;
grant select on public.white_label_offers to anon,authenticated;
grant insert,update on public.white_label_offers to authenticated;
create policy white_label_offer_public on public.white_label_offers for select to anon,authenticated using(is_active);
create policy white_label_offer_admin_read on public.white_label_offers for select to authenticated using(exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy white_label_offer_admin_insert on public.white_label_offers for insert to authenticated with check(exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy white_label_offer_admin_update on public.white_label_offers for update to authenticated using(exists(select 1 from public.admin_members where user_id=(select auth.uid()))) with check(exists(select 1 from public.admin_members where user_id=(select auth.uid())));
insert into public.white_label_offers(name,description) values('White Label Studio','Etalase brand sendiri, logo, warna, katalog template pusat dan WhatsApp bisnis. Publikasi brand melalui persetujuan admin. Custom domain belum tersedia.');
alter table public.buatqris_payments add column commission_affiliate_id uuid references public.affiliates(user_id),add column commission_bps_snapshot int check(commission_bps_snapshot between 0 and 10000);
create function private.snapshot_order_commission() returns trigger language plpgsql security definer set search_path='' as $$
declare a uuid; bps int;
begin
new.commission_affiliate_id:=null; new.commission_bps_snapshot:=0;
if new.is_test then return new; end if;
select commission_bps into bps from public.affiliate_settings where id=1 and enabled;
select r.affiliate_id into a from public.affiliate_referrals r join public.affiliates af on af.user_id=r.affiliate_id and af.active where r.buyer_id=new.buyer_id;
if a is not null and coalesce(bps,0)>0 then new.commission_affiliate_id:=a;new.commission_bps_snapshot:=bps;end if;
return new;
end $$;
revoke all on function private.snapshot_order_commission() from public,anon,authenticated;
create trigger snapshot_order_commission before insert on public.buatqris_payments for each row execute function private.snapshot_order_commission();
create or replace function private.record_affiliate_commission() returns trigger language plpgsql security definer set search_path='' as $$
declare a uuid; bps integer; base bigint;
begin
if new.status='refunded' then update public.affiliate_commissions set status='void' where order_id=new.id and status in ('held','available');return new;end if;
if new.status<>'paid' or old.status='paid' then return new;end if;
select commission_affiliate_id,commission_bps_snapshot into a,bps from public.buatqris_payments p where p.order_id=new.id and p.status='paid' and not p.is_test and p.amount_idr=new.amount_idr and p.buyer_id=new.buyer_id;
if not found then return new;end if;
if bps is null then
select commission_bps into bps from public.affiliate_settings where id=1 and enabled;
select r.affiliate_id into a from public.affiliate_referrals r join public.affiliates af on af.user_id=r.affiliate_id and af.active where r.buyer_id=new.buyer_id;
end if;
if a is null or coalesce(bps,0)=0 then return new;end if;
base:=floor(new.amount_idr::numeric*bps/10000);
if base>0 then insert into public.affiliate_commissions(order_id,affiliate_id,amount_idr,commission_bps) values(new.id,a,base,bps) on conflict(order_id) do nothing;end if;
return new;
end $$;
commit;