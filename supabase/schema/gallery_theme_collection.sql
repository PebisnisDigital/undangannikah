begin;
update public.templates set category='Elegant Wedding' where slug in ('sage-garden','royal-gold','rose-romance');
insert into public.templates(slug,name,category,config,is_active) values
('midnight-vows','Midnight Vows','Elegant Wedding','{"theme":"midnight"}',true),
('ivory-letter','Ivory Letter','Elegant Wedding','{"theme":"ivory"}',true),
('noor-nikah','Noor Nikah','Islamic Wedding','{"theme":"noor"}',true),
('emerald-nikah','Emerald Nikah','Islamic Wedding','{"theme":"emerald"}',true),
('desert-blessing','Desert Blessing','Islamic Wedding','{"theme":"desert"}',true)
on conflict(slug) do nothing;
commit;