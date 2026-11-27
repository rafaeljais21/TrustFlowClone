-- Keep the role helpers out of the public API. Policies refer to functions by
-- id, so they keep working after the move.
create schema if not exists private;
grant usage on schema private to authenticated;

alter function public.is_owner() set schema private;
alter function public.my_role() set schema private;
alter function public.stage_note(text) set schema private;

revoke execute on all functions in schema private from public, anon;
grant execute on function private.is_owner(), private.my_role() to authenticated;
