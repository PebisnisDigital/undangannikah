begin;
insert into public.templates(slug,name,category,config,is_active) values
('sage-garden','Sage Garden','Pernikahan','{"theme":"sage"}',true),
('royal-gold','Royal Gold','Pernikahan','{"theme":"gold"}',true),
('rose-romance','Rose Romance','Pernikahan','{"theme":"rose"}',true)
on conflict(slug) do nothing;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values ('invitation-photos','invitation-photos',false,700000,array['image/jpeg','image/png','image/webp']) on conflict(id) do nothing;
create policy invitation_photo_insert on storage.objects for insert to authenticated with check(bucket_id='invitation-photos' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy invitation_photo_read on storage.objects for select to authenticated using(bucket_id='invitation-photos' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy invitation_photo_delete on storage.objects for delete to authenticated using(bucket_id='invitation-photos' and (storage.foldername(name))[1]=(select auth.uid())::text);
commit;