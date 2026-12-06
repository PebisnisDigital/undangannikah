begin;
create table public.admin_members (
 user_id uuid primary key references auth.users(id) on delete cascade,
 created_at timestamptz not null default now()
);
alter table public.admin_members enable row level security;
revoke all on public.admin_members from public,anon,authenticated;
grant select on public.admin_members to authenticated;
create policy admin_members_self on public.admin_members for select to authenticated using (user_id=(select auth.uid()));
create table public.plans (
 id uuid primary key default gen_random_uuid(),
 slug text unique not null check(slug ~ '^[a-z0-9-]{2,40}$'),
 name text not null check(char_length(name) between 1 and 100),
 price_idr bigint not null check(price_idr between 0 and 1000000000),
 duration_days integer not null check(duration_days between 1 and 3650),
 is_active boolean not null default false,
 created_at timestamptz not null default now()
);
alter table public.plans enable row level security;
revoke all on public.plans from public,anon,authenticated;
grant select on public.plans to anon,authenticated;
grant insert,update on public.plans,public.templates to authenticated;
create policy plans_public_read on public.plans for select to anon,authenticated using(is_active);
create policy profiles_admin_read on public.profiles for select to authenticated using (exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy invitations_admin_read on public.invitations for select to authenticated using (exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy businesses_admin_read on public.businesses for select to authenticated using (exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy orders_admin_read on public.orders for select to authenticated using (exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy templates_admin_read on public.templates for select to authenticated using (exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy plans_admin_read on public.plans for select to authenticated using (exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy templates_admin_insert on public.templates for insert to authenticated with check (exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy templates_admin_update on public.templates for update to authenticated using (exists(select 1 from public.admin_members where user_id=(select auth.uid()))) with check (exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy plans_admin_insert on public.plans for insert to authenticated with check (exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy plans_admin_update on public.plans for update to authenticated using (exists(select 1 from public.admin_members where user_id=(select auth.uid()))) with check (exists(select 1 from public.admin_members where user_id=(select auth.uid())));
insert into public.plans(slug,name,price_idr,duration_days) values ('basic','Basic',49000,90),('premium','Premium',99000,365),('exclusive','Exclusive',199000,365);
commit;