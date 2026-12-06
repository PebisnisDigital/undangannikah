begin;
alter table public.templates add constraint templates_supported_active_theme check (not is_active or (jsonb_typeof(config)='object' and coalesce(config->>'theme','') in ('sage','gold','rose','midnight','ivory','noor','emerald','desert') and coalesce(config->>'renderer','classic')='classic'));
alter table public.templates add constraint templates_optional_design_fields check (
(jsonb_typeof(config)='object') and
(not config ? 'background' or coalesce(config->>'background','') ~ '^#[0-9A-Fa-f]{6}$') and
(not config ? 'foreground' or coalesce(config->>'foreground','') ~ '^#[0-9A-Fa-f]{6}$') and
(not config ? 'font' or coalesce(config->>'font','') in ('serif','sans')) and
(not config ? 'ornament' or coalesce(config->>'ornament','') in ('auto','floral','star','moon','crown','heart','none')) and
(not config ? 'heading' or (jsonb_typeof(config->'heading')='string' and char_length(config->>'heading') between 1 and 80))
);
create policy templates_existing_owner_read on public.templates for select to authenticated using(exists(select 1 from public.invitations i where i.template_id=templates.id and i.owner_id=(select auth.uid())));
create function private.validate_invitation_template() returns trigger language plpgsql security invoker set search_path='' as $$
begin
if new.template_id is null then return new; end if;
if tg_op='UPDATE' then if new.template_id is not distinct from old.template_id then return new; end if; end if;
if not exists(select 1 from public.templates where id=new.template_id and is_active) then raise exception 'Template not available for new selection'; end if;
return new;
end $$;
revoke all on function private.validate_invitation_template() from public,anon,authenticated;
create trigger validate_invitation_template before insert or update of template_id on public.invitations for each row execute function private.validate_invitation_template();
commit;