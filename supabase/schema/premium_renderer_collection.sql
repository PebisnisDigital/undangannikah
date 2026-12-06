begin;
alter table public.templates drop constraint templates_supported_active_theme;
alter table public.templates add constraint templates_supported_active_theme check(not is_active or (jsonb_typeof(config)='object' and coalesce(config->>'theme','') in ('sage','gold','rose','midnight','ivory','noor','emerald','desert') and coalesce(config->>'renderer','classic') in ('classic','chibi','cinematic','animated','interactive')));
insert into public.templates(slug,name,category,config,is_active) values
('little-bride-groom','Little Bride & Groom','Chibi 3D Wedding','{"renderer":"chibi","theme":"rose","background":"#F9E9E1","foreground":"#69473F","ornament":"floral"}',false),
('golden-entrance','Golden Entrance','Cinematic Wedding','{"renderer":"cinematic","theme":"midnight","background":"#1D2928","foreground":"#F3D9AA","ornament":"star"}',false),
('enchanted-bloom','Enchanted Bloom','Animated Wedding','{"renderer":"animated","theme":"sage","background":"#E7EDE0","foreground":"#435A48","ornament":"floral"}',false),
('wedding-village','Wedding Village','Interactive Wedding','{"renderer":"interactive","theme":"ivory","background":"#F8F0DD","foreground":"#485A3D","ornament":"heart"}',false)
on conflict(slug) do nothing;
commit;