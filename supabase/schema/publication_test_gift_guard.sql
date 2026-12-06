begin;
create function private.publication_test_gift_guard() returns trigger language plpgsql security invoker set search_path='' as $$
begin
if new.is_test then new.snapshot:=new.snapshot-'gift'; end if;
return new;
end $$;
revoke all on function private.publication_test_gift_guard() from public,anon,authenticated;
create trigger publication_test_gift_guard before insert or update on public.invitation_publications for each row execute function private.publication_test_gift_guard();
commit;