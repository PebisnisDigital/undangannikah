begin;
create table public.invitation_guests (
 id uuid primary key default gen_random_uuid(),
 invitation_id uuid not null references public.invitations(id) on delete cascade,
 name text not null check(char_length(btrim(name)) between 1 and 100),
 party_size integer not null default 1 check(party_size between 1 and 20),
 attendance text not null default 'pending' check(attendance in ('pending','attending','declined')),
 created_at timestamptz not null default now()
);
create index invitation_guests_invitation_idx on public.invitation_guests(invitation_id);
alter table public.invitation_guests enable row level security;
revoke all on public.invitation_guests from public,anon,authenticated;
grant select,insert,update,delete on public.invitation_guests to authenticated;
create policy guests_owner on public.invitation_guests for all to authenticated using (exists(select 1 from public.invitations i where i.id=invitation_id and i.owner_id=(select auth.uid()))) with check (exists(select 1 from public.invitations i where i.id=invitation_id and i.owner_id=(select auth.uid())));
create table public.invitation_gifts (
 invitation_id uuid primary key references public.invitations(id) on delete cascade,
 bank_name text not null check(char_length(btrim(bank_name)) between 1 and 60),
 account_number text not null check(account_number ~ '^[0-9]{5,30}$'),
 account_holder text not null check(char_length(btrim(account_holder)) between 1 and 100),
 enabled boolean not null default false
);
alter table public.invitation_gifts enable row level security;
revoke all on public.invitation_gifts from public,anon,authenticated;
grant select,insert,update,delete on public.invitation_gifts to authenticated;
create policy gifts_owner on public.invitation_gifts for all to authenticated using (exists(select 1 from public.invitations i where i.id=invitation_id and i.owner_id=(select auth.uid()))) with check (exists(select 1 from public.invitations i where i.id=invitation_id and i.owner_id=(select auth.uid())));
create table public.invitation_wishes (
 id uuid primary key default gen_random_uuid(),
 invitation_id uuid not null references public.invitations(id) on delete cascade,
 guest_name text not null check(char_length(btrim(guest_name)) between 1 and 100),
 message text not null check(char_length(btrim(message)) between 1 and 1000),
 created_at timestamptz not null default now()
);
create index invitation_wishes_invitation_idx on public.invitation_wishes(invitation_id);
alter table public.invitation_wishes enable row level security;
revoke all on public.invitation_wishes from public,anon,authenticated;
grant select,delete on public.invitation_wishes to authenticated;
create policy wishes_owner_read on public.invitation_wishes for select to authenticated using (exists(select 1 from public.invitations i where i.id=invitation_id and i.owner_id=(select auth.uid())));
create policy wishes_owner_delete on public.invitation_wishes for delete to authenticated using (exists(select 1 from public.invitations i where i.id=invitation_id and i.owner_id=(select auth.uid())));
create table public.invitation_entitlements (
 invitation_id uuid primary key references public.invitations(id) on delete cascade,
 starts_at timestamptz not null,
 expires_at timestamptz not null check(expires_at>starts_at),
 created_at timestamptz not null default now()
);
alter table public.invitation_entitlements enable row level security;
revoke all on public.invitation_entitlements from public,anon,authenticated;
grant select on public.invitation_entitlements to authenticated;
create policy entitlement_owner_read on public.invitation_entitlements for select to authenticated using (exists(select 1 from public.invitations i where i.id=invitation_id and i.owner_id=(select auth.uid())));
commit;