begin;
create table public.invitation_test_access(invitation_id uuid primary key references public.invitations(id) on delete cascade, expires_at timestamptz not null, granted_by uuid not null references auth.users(id), created_at timestamptz not null default now());
alter table public.invitation_test_access enable row level security;
revoke all on public.invitation_test_access from public,anon,authenticated;
grant select on public.invitation_test_access to authenticated;
create policy test_access_owner_read on public.invitation_test_access for select to authenticated using(exists(select 1 from public.invitations i where i.id=invitation_id and i.owner_id=(select auth.uid())) or exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create table public.invitation_publications(invitation_id uuid primary key references public.invitations(id) on delete cascade, public_token uuid unique not null default gen_random_uuid(), snapshot jsonb not null, is_test boolean not null, is_published boolean not null default true, updated_at timestamptz not null default now());
alter table public.invitation_publications enable row level security;
revoke all on public.invitation_publications from public,anon,authenticated;
grant select(invitation_id,public_token,is_test,is_published,updated_at) on public.invitation_publications to authenticated;
create policy publication_owner_read on public.invitation_publications for select to authenticated using(exists(select 1 from public.invitations i where i.id=invitation_id and i.owner_id=(select auth.uid())));
alter table public.invitation_wishes add column guest_id uuid references public.invitation_guests(id) on delete set null;
create unique index invitation_wishes_guest_unique on public.invitation_wishes(guest_id) where guest_id is not null;
create function private.publication_live(p public.invitation_publications) returns boolean language sql stable security invoker set search_path='' as $$
select p.is_published and (case when p.is_test then exists(select 1 from public.invitation_test_access t where t.invitation_id=p.invitation_id and t.expires_at>now()) else exists(select 1 from public.invitation_entitlements e where e.invitation_id=p.invitation_id and e.starts_at<=now() and e.expires_at>now()) end)
$$;
revoke all on function private.publication_live(public.invitation_publications) from public,anon,authenticated;
create function private.grant_invitation_test(p_id uuid,p_enable boolean) returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
if u is null or not exists(select 1 from public.admin_members where user_id=u) then raise exception 'Unauthorized'; end if;
perform 1 from public.invitations where id=p_id for update;
if not found then return false; end if;
if p_enable then
insert into public.invitation_test_access(invitation_id,expires_at,granted_by) values(p_id,now()+interval '7 days',u) on conflict(invitation_id) do update set expires_at=excluded.expires_at,granted_by=u;
else
delete from public.invitation_test_access where invitation_id=p_id;
update public.invitation_publications set is_published=false where invitation_id=p_id and is_test;
end if;
return true;
end $$;
create function private.publish_invitation(p_id uuid,p_photo text,p_gift boolean) returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); i public.invitations%rowtype; t public.templates%rowtype; g public.invitation_gifts%rowtype; s jsonb; test boolean;
begin
if u is null then raise exception 'Unauthorized'; end if;
select * into i from public.invitations where id=p_id and owner_id=u for update;
if not found then return false; end if;
test:=not exists(select 1 from public.invitation_entitlements where invitation_id=p_id and starts_at<=now() and expires_at>now());
if test and not exists(select 1 from public.invitation_test_access where invitation_id=p_id and expires_at>now()) then return false; end if;
select * into t from public.templates where id=i.template_id;
if not found then return false; end if;
if coalesce(i.event_data->>'bride','')='' or coalesce(i.event_data->>'groom','')='' or coalesce(i.event_data->>'venue','')='' or coalesce(i.event_data->>'date','') !~ '^\d{4}-\d{2}-\d{2}$' or coalesce(i.event_data->>'time','') !~ '^\d{2}:\d{2}$' then return false; end if;
perform (i.event_data->>'date')::date,(i.event_data->>'time')::time;
if p_photo is not null and (char_length(p_photo)>940000 or p_photo !~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$') then return false; end if;
s:=jsonb_build_object('title',left(i.title,150),'fields',jsonb_build_object('bride',left(i.event_data->>'bride',60),'groom',left(i.event_data->>'groom',60),'date',i.event_data->>'date','time',i.event_data->>'time','venue',left(i.event_data->>'venue',200),'story',left(coalesce(i.event_data->>'story',''),1500),'map',case when i.event_data->>'map' ~ '^https://' then left(i.event_data->>'map',500) else '' end),'config',jsonb_build_object('renderer',t.config->>'renderer','theme',t.config->>'theme','background',t.config->>'background','foreground',t.config->>'foreground','font',t.config->>'font','ornament',t.config->>'ornament','heading',t.config->>'heading'),'photo',p_photo);
if p_gift then
select * into g from public.invitation_gifts where invitation_id=p_id and enabled;
if found then s:=s||jsonb_build_object('gift',jsonb_build_object('bank',g.bank_name,'number',g.account_number,'holder',g.account_holder)); end if;
end if;
insert into public.invitation_publications(invitation_id,snapshot,is_test) values(p_id,s,test) on conflict(invitation_id) do update set snapshot=excluded.snapshot,is_test=excluded.is_test,is_published=true,updated_at=now();
return true;
end $$;
create function private.unpublish_invitation(p_id uuid) returns boolean language plpgsql security definer set search_path='' as $$
begin
if auth.uid() is null then return false; end if;
update public.invitation_publications p set is_published=false,updated_at=now() where p.invitation_id=p_id and exists(select 1 from public.invitations i where i.id=p_id and i.owner_id=auth.uid());
return found;
end $$;
create function private.read_public_invitation(p_token uuid,p_guest uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare p public.invitation_publications%rowtype; g public.invitation_guests%rowtype; result jsonb;
begin
select * into p from public.invitation_publications where public_token=p_token;
if not found or not private.publication_live(p) then return null; end if;
result:=p.snapshot||jsonb_build_object('is_test',p.is_test);
if p_guest is not null then
select * into g from public.invitation_guests where id=p_guest and invitation_id=p.invitation_id;
if found then result:=result||jsonb_build_object('guest',jsonb_build_object('name',g.name,'attendance',g.attendance,'party_size',g.party_size)); end if;
end if;
return result;
end $$;
create function private.submit_invitation_guest(p_token uuid,p_guest uuid,p_attendance text,p_message text) returns boolean language plpgsql security definer set search_path='' as $$
declare p public.invitation_publications%rowtype; g public.invitation_guests%rowtype;
begin
if p_attendance not in ('attending','declined') or p_attendance is null or char_length(coalesce(p_message,''))>1000 then return false; end if;
select * into p from public.invitation_publications where public_token=p_token for share;
if not found or not private.publication_live(p) then return false; end if;
select * into g from public.invitation_guests where id=p_guest and invitation_id=p.invitation_id for update;
if not found then return false; end if;
update public.invitation_guests set attendance=p_attendance where id=g.id;
if length(btrim(coalesce(p_message,'')))>0 then
insert into public.invitation_wishes(invitation_id,guest_id,guest_name,message) values(p.invitation_id,g.id,g.name,btrim(p_message))
on conflict(guest_id) where guest_id is not null do nothing;
end if;
return true;
end $$;
create function private.clear_published_gift() returns trigger language plpgsql security definer set search_path='' as $$
begin
update public.invitation_publications set snapshot=snapshot-'gift' where invitation_id=old.invitation_id;
return old;
end $$;
revoke all on function private.clear_published_gift() from public,anon,authenticated;
create trigger clear_published_gift after update or delete on public.invitation_gifts for each row execute function private.clear_published_gift();
revoke all on function private.grant_invitation_test(uuid,boolean) from public,anon,authenticated;
grant execute on function private.grant_invitation_test(uuid,boolean) to authenticated;
create function public.grant_invitation_test(p_id uuid,p_enable boolean) returns boolean language sql security invoker set search_path='' as $$ select private.grant_invitation_test(p_id,p_enable) $$;
revoke all on function public.grant_invitation_test(uuid,boolean) from public,anon,authenticated;
grant execute on function public.grant_invitation_test(uuid,boolean) to authenticated;
revoke all on function private.publish_invitation(uuid,text,boolean) from public,anon,authenticated;
grant execute on function private.publish_invitation(uuid,text,boolean) to authenticated;
create function public.publish_invitation(p_id uuid,p_photo text,p_gift boolean) returns boolean language sql security invoker set search_path='' as $$ select private.publish_invitation(p_id,p_photo,p_gift) $$;
revoke all on function public.publish_invitation(uuid,text,boolean) from public,anon,authenticated;
grant execute on function public.publish_invitation(uuid,text,boolean) to authenticated;
revoke all on function private.unpublish_invitation(uuid) from public,anon,authenticated;
grant execute on function private.unpublish_invitation(uuid) to authenticated;
create function public.unpublish_invitation(p_id uuid) returns boolean language sql security invoker set search_path='' as $$ select private.unpublish_invitation(p_id) $$;
revoke all on function public.unpublish_invitation(uuid) from public,anon,authenticated;
grant execute on function public.unpublish_invitation(uuid) to authenticated;
revoke all on function private.read_public_invitation(uuid,uuid) from public,anon,authenticated;
grant execute on function private.read_public_invitation(uuid,uuid) to authenticated,anon;
create function public.read_public_invitation(p_token uuid,p_guest uuid) returns jsonb language sql security invoker set search_path='' as $$ select private.read_public_invitation(p_token,p_guest) $$;
revoke all on function public.read_public_invitation(uuid,uuid) from public,anon,authenticated;
grant execute on function public.read_public_invitation(uuid,uuid) to authenticated,anon;
revoke all on function private.submit_invitation_guest(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function private.submit_invitation_guest(uuid,uuid,text,text) to authenticated,anon;
create function public.submit_invitation_guest(p_token uuid,p_guest uuid,p_attendance text,p_message text) returns boolean language sql security invoker set search_path='' as $$ select private.submit_invitation_guest(p_token,p_guest,p_attendance,p_message) $$;
revoke all on function public.submit_invitation_guest(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.submit_invitation_guest(uuid,uuid,text,text) to authenticated,anon;
grant usage on schema private to anon;
commit;