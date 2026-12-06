begin;
create table public.templates (
 id uuid primary key default gen_random_uuid(), slug text unique not null,
 name text not null, category text not null, config jsonb not null default '{}'::jsonb,
 is_active boolean not null default false, created_at timestamptz not null default now()
);
create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 display_name text, created_at timestamptz not null default now()
);
create table public.invitations (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references auth.users(id) on delete cascade,
 template_id uuid references public.templates(id),
 slug text unique not null check (slug ~ '^[a-z0-9][a-z0-9-]{2,79}$'),
 title text not null check (char_length(title) between 1 and 150),
 event_data jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now()
);
create table public.businesses (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null references auth.users(id),
 name text not null, created_at timestamptz not null default now()
);
create table public.orders (
 id uuid primary key default gen_random_uuid(), buyer_id uuid not null references auth.users(id),
 invitation_id uuid references public.invitations(id), amount_idr bigint not null check(amount_idr>=0),
 status text not null default 'pending' check(status in ('pending','paid','cancelled','refunded')),
 created_at timestamptz not null default now()
);
create index invitations_owner_idx on public.invitations(owner_id);
create index invitations_template_idx on public.invitations(template_id);
create index businesses_owner_idx on public.businesses(owner_id);
create index orders_buyer_idx on public.orders(buyer_id);
create index orders_invitation_idx on public.orders(invitation_id);
alter table public.templates enable row level security;
alter table public.profiles enable row level security;
alter table public.invitations enable row level security;
alter table public.businesses enable row level security;
alter table public.orders enable row level security;
revoke all on public.templates,public.profiles,public.invitations,public.businesses,public.orders from public,anon,authenticated;
grant select on public.templates to anon,authenticated;
grant select,insert,update on public.profiles to authenticated;
grant select,insert,update,delete on public.invitations to authenticated;
grant select on public.businesses,public.orders to authenticated;
create policy templates_read on public.templates for select to anon,authenticated using (is_active);
create policy profile_read on public.profiles for select to authenticated using ((select auth.uid())=id);
create policy profile_insert on public.profiles for insert to authenticated with check ((select auth.uid())=id);
create policy profile_update on public.profiles for update to authenticated using ((select auth.uid())=id) with check ((select auth.uid())=id);
create policy invitation_read on public.invitations for select to authenticated using ((select auth.uid())=owner_id);
create policy invitation_insert on public.invitations for insert to authenticated with check ((select auth.uid())=owner_id);
create policy invitation_update on public.invitations for update to authenticated using ((select auth.uid())=owner_id) with check ((select auth.uid())=owner_id);
create policy invitation_delete on public.invitations for delete to authenticated using ((select auth.uid())=owner_id);
create policy business_read on public.businesses for select to authenticated using ((select auth.uid())=owner_id);
create policy order_read on public.orders for select to authenticated using ((select auth.uid())=buyer_id);
commit;