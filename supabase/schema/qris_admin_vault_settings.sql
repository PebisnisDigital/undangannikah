begin;
create table private.qris_merchant_versions(id uuid primary key default gen_random_uuid(),vault_id uuid not null unique,account_hint text not null,created_at timestamptz not null default now(),created_by uuid not null references auth.users(id));
create table private.qris_control(id int primary key check(id=1),version_id uuid references private.qris_merchant_versions(id),mode text not null default 'disabled' check(mode in ('disabled','test','live')),updated_at timestamptz not null default now(),updated_by uuid references auth.users(id));
insert into private.qris_control(id) values(1);
alter table private.qris_merchant_versions enable row level security;
alter table private.qris_control enable row level security;
revoke all on private.qris_merchant_versions,private.qris_control from public,anon,authenticated,service_role;
alter table public.buatqris_payments add column merchant_version uuid references private.qris_merchant_versions(id);
alter table public.buatqris_payments add column signed_callback_at timestamptz;
create function private.qris_admin_status() returns jsonb language plpgsql security definer set search_path='' as $$
declare c private.qris_control%rowtype; hint text; verified boolean;
begin
if auth.uid() is null or not exists(select 1 from public.admin_members where user_id=auth.uid()) then raise exception 'Unauthorized';end if;
select * into c from private.qris_control where id=1;
select account_hint into hint from private.qris_merchant_versions where id=c.version_id;
select exists(select 1 from public.buatqris_payments where merchant_version=c.version_id and is_test and status='paid' and signed_callback_at is not null) into verified;
return jsonb_build_object('configured',c.version_id is not null,'account_hint',hint,'mode',c.mode,'sandbox_verified',verified,'updated_at',c.updated_at);
end $$;
create function private.qris_admin_save(p_account text,p_secret text,p_signing text,p_mode text,p_confirm boolean) returns text language plpgsql security definer set search_path='' as $$
declare c private.qris_control%rowtype; v uuid; k uuid; u uuid:=auth.uid();
begin
if u is null or not exists(select 1 from public.admin_members where user_id=u) then raise exception 'Unauthorized';end if;
if p_mode is null or p_mode not in ('disabled','test','live') then return 'invalid';end if;
select * into c from private.qris_control where id=1 for update;
v:=c.version_id;
if coalesce(p_account,'')<>'' or coalesce(p_secret,'')<>'' or coalesce(p_signing,'')<>'' then
if p_mode='live' or length(btrim(coalesce(p_account,''))) not between 1 and 250 or length(btrim(coalesce(p_secret,''))) not between 8 and 1000 or length(btrim(coalesce(p_signing,''))) not between 8 and 1000 then return 'invalid_credentials';end if;
k:=vault.create_secret(jsonb_build_object('account',btrim(p_account),'secret',btrim(p_secret),'signing',btrim(p_signing))::text);
insert into private.qris_merchant_versions(vault_id,account_hint,created_by) values(k,'••••'||right(btrim(p_account),4),u) returning id into v;
end if;
if p_mode<>'disabled' and v is null then return 'missing_credentials';end if;
if p_mode='live' and (p_confirm is not true or not exists(select 1 from public.buatqris_payments where merchant_version=v and is_test and status='paid' and signed_callback_at is not null)) then return 'sandbox_required';end if;
update private.qris_control set version_id=v,mode=p_mode,updated_at=now(),updated_by=u where id=1;
return 'saved';
end $$;
create function private.qris_server_config(p_version uuid default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare v uuid; m text; credentials jsonb;
begin
select version_id,mode into v,m from private.qris_control where id=1;
if p_version is not null then v:=p_version;end if;
select s.decrypted_secret::jsonb into credentials from private.qris_merchant_versions mv join vault.decrypted_secrets s on s.id=mv.vault_id where mv.id=v;
return jsonb_build_object('version',v,'mode',m,'credentials',credentials);
end $$;
create function private.qris_reserve(p_buyer uuid,p_invitation uuid,p_plan uuid,p_version uuid,p_mode text) returns uuid language plpgsql security definer set search_path='' as $$
declare c private.qris_control%rowtype; o uuid; oldversion uuid; oldtest boolean;
begin
select * into c from private.qris_control where id=1 for share;
if c.version_id is distinct from p_version or c.mode is distinct from p_mode or p_version is null or p_mode not in ('test','live') then raise exception 'Gateway configuration changed';end if;
o:=public.reserve_buatqris(p_buyer,p_invitation,p_plan,p_mode='test');
select merchant_version,is_test into oldversion,oldtest from public.buatqris_payments where order_id=o for update;
if oldtest is distinct from (p_mode='test') or (oldversion is not null and oldversion<>p_version) then raise exception 'Outstanding payment from another configuration';end if;
update public.buatqris_payments set merchant_version=p_version where order_id=o and merchant_version is null;
return o;
end $$;
revoke all on function private.qris_admin_status() from public,anon,authenticated,service_role;
grant execute on function private.qris_admin_status() to authenticated;
create function public.qris_admin_status() returns jsonb language sql security invoker set search_path='' as $$ select private.qris_admin_status() $$;
revoke all on function public.qris_admin_status() from public,anon,authenticated,service_role;
grant execute on function public.qris_admin_status() to authenticated;
revoke all on function private.qris_admin_save(text,text,text,text,boolean) from public,anon,authenticated,service_role;
grant execute on function private.qris_admin_save(text,text,text,text,boolean) to authenticated;
create function public.qris_admin_save(p_account text,p_secret text,p_signing text,p_mode text,p_confirm boolean) returns text language sql security invoker set search_path='' as $$ select private.qris_admin_save(p_account,p_secret,p_signing,p_mode,p_confirm) $$;
revoke all on function public.qris_admin_save(text,text,text,text,boolean) from public,anon,authenticated,service_role;
grant execute on function public.qris_admin_save(text,text,text,text,boolean) to authenticated;
revoke all on function private.qris_server_config(uuid) from public,anon,authenticated,service_role;
grant execute on function private.qris_server_config(uuid) to service_role;
create function public.qris_server_config(p_version uuid) returns jsonb language sql security invoker set search_path='' as $$ select private.qris_server_config(p_version) $$;
revoke all on function public.qris_server_config(uuid) from public,anon,authenticated,service_role;
grant execute on function public.qris_server_config(uuid) to service_role;
revoke all on function private.qris_reserve(uuid,uuid,uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function private.qris_reserve(uuid,uuid,uuid,uuid,text) to service_role;
create function public.qris_reserve(p_buyer uuid,p_invitation uuid,p_plan uuid,p_version uuid,p_mode text) returns uuid language sql security invoker set search_path='' as $$ select private.qris_reserve(p_buyer,p_invitation,p_plan,p_version,p_mode) $$;
revoke all on function public.qris_reserve(uuid,uuid,uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.qris_reserve(uuid,uuid,uuid,uuid,text) to service_role;
grant usage on schema private to service_role;
commit;