begin;
create table public.brand_drafts(
 reseller_id uuid primary key references public.reseller_accounts(user_id),
 slug text unique not null check(slug ~ '^[a-z0-9][a-z0-9-]{2,39}$'),
 brand_name text not null check(char_length(btrim(brand_name)) between 2 and 80),
 tagline text not null default '' check(char_length(tagline)<=180),
 accent text not null default '#294D3B' check(accent ~ '^#[0-9A-Fa-f]{6}$'),
 whatsapp text not null default '' check(whatsapp='' or whatsapp ~ '^62[0-9]{8,13}$'),
 logo_path text check(logo_path is null or (logo_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(png|jpg|webp)$' and split_part(logo_path,'/',1)=reseller_id::text)),
 review_status text not null default 'draft' check(review_status in ('draft','pending','approved','rejected')),
 updated_at timestamptz not null default now()
);
create table public.brand_sites(
 slug text primary key,
 brand_name text not null,
 tagline text not null,
 accent text not null,
 whatsapp text not null,
 logo_path text,
 published_at timestamptz not null default now()
);
alter table public.brand_drafts enable row level security;
alter table public.brand_sites enable row level security;
revoke all on public.brand_drafts,public.brand_sites from public,anon,authenticated;
grant select on public.brand_drafts to authenticated;
grant select on public.brand_sites to anon,authenticated;
create policy brand_draft_owner on public.brand_drafts for select to authenticated using(reseller_id=(select auth.uid()) or exists(select 1 from public.admin_members where user_id=(select auth.uid())));
create policy brand_site_public on public.brand_sites for select to anon,authenticated using(true);
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('brand-logos','brand-logos',false,400000,array['image/jpeg','image/png','image/webp']) on conflict(id) do nothing;
create policy brand_logo_upload on storage.objects for insert to authenticated with check(bucket_id='brand-logos' and (storage.foldername(name))[1]=(select auth.uid())::text and exists(select 1 from public.reseller_accounts where user_id=(select auth.uid()) and status='active'));
create policy brand_logo_owner_read on storage.objects for select to authenticated using(bucket_id='brand-logos' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy brand_logo_published_read on storage.objects for select to anon,authenticated using(bucket_id='brand-logos' and exists(select 1 from public.brand_sites b where b.logo_path=name));
create function private.save_brand(p_slug text,p_name text,p_tagline text,p_accent text,p_wa text,p_logo text,p_submit boolean) returns boolean language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); oldslug text;
begin
if u is null then raise exception 'Unauthorized'; end if;
perform 1 from public.reseller_accounts where user_id=u and status='active' for update;
if not found then raise exception 'Reseller not active'; end if;
if p_slug in ('admin','api','www','dashboard','builder','templates','checkout','affiliate','reseller','white-label','login','support','undangan-digital') then raise exception 'Reserved slug'; end if;
select slug into oldslug from public.brand_drafts where reseller_id=u;
if oldslug is not null and oldslug<>p_slug and exists(select 1 from public.brand_sites where slug=oldslug) then raise exception 'Unpublish before changing slug'; end if;
if p_logo is not null and not exists(select 1 from storage.objects where bucket_id='brand-logos' and name=p_logo and split_part(name,'/',1)=u::text) then raise exception 'Logo not owned'; end if;
insert into public.brand_drafts(reseller_id,slug,brand_name,tagline,accent,whatsapp,logo_path,review_status) values(u,p_slug,p_name,p_tagline,p_accent,p_wa,p_logo,case when p_submit then 'pending' else 'draft' end)
on conflict(reseller_id) do update set slug=excluded.slug,brand_name=excluded.brand_name,tagline=excluded.tagline,accent=excluded.accent,whatsapp=excluded.whatsapp,logo_path=excluded.logo_path,review_status=excluded.review_status,updated_at=now();
return true;
end $$;
create function private.review_brand(p_reseller uuid,p_action text) returns boolean language plpgsql security definer set search_path='' as $$
declare d public.brand_drafts%rowtype; a text;
begin
if auth.uid() is null or not exists(select 1 from public.admin_members where user_id=auth.uid()) then raise exception 'Unauthorized'; end if;
select status into a from public.reseller_accounts where user_id=p_reseller for update;
select * into d from public.brand_drafts where reseller_id=p_reseller for update;
if not found then return false; end if;
if p_action='approve' then
if a<>'active' or d.review_status<>'pending' then return false; end if;
insert into public.brand_sites(slug,brand_name,tagline,accent,whatsapp,logo_path) values(d.slug,d.brand_name,d.tagline,d.accent,d.whatsapp,d.logo_path)
on conflict(slug) do update set brand_name=excluded.brand_name,tagline=excluded.tagline,accent=excluded.accent,whatsapp=excluded.whatsapp,logo_path=excluded.logo_path,published_at=now();
update public.brand_drafts set review_status='approved' where reseller_id=p_reseller;
elsif p_action in ('reject','unpublish') then
delete from public.brand_sites where slug=d.slug;
update public.brand_drafts set review_status=case when p_action='reject' then 'rejected' else 'draft' end where reseller_id=p_reseller;
else return false;
end if;
return true;
end $$;
create function private.brand_suspend_cleanup() returns trigger language plpgsql security definer set search_path='' as $$
begin
if new.status<>'active' then
delete from public.brand_sites where slug in(select slug from public.brand_drafts where reseller_id=new.user_id);
update public.brand_drafts set review_status='draft' where reseller_id=new.user_id;
end if;
return new;
end $$;
revoke all on function private.brand_suspend_cleanup() from public,anon,authenticated;
create trigger brand_suspend_cleanup after update of status on public.reseller_accounts for each row execute function private.brand_suspend_cleanup();
revoke all on function private.save_brand(text,text,text,text,text,text,boolean) from public,anon;
grant execute on function private.save_brand(text,text,text,text,text,text,boolean) to authenticated;
create function public.save_brand(p_slug text,p_name text,p_tagline text,p_accent text,p_wa text,p_logo text,p_submit boolean) returns boolean language sql security invoker set search_path='' as $$ select private.save_brand(p_slug,p_name,p_tagline,p_accent,p_wa,p_logo,p_submit) $$;
revoke all on function public.save_brand(text,text,text,text,text,text,boolean) from public,anon;
grant execute on function public.save_brand(text,text,text,text,text,text,boolean) to authenticated;
revoke all on function private.review_brand(uuid,text) from public,anon;
grant execute on function private.review_brand(uuid,text) to authenticated;
create function public.review_brand(p_reseller uuid,p_action text) returns boolean language sql security invoker set search_path='' as $$ select private.review_brand(p_reseller,p_action) $$;
revoke all on function public.review_brand(uuid,text) from public,anon;
grant execute on function public.review_brand(uuid,text) to authenticated;
commit;