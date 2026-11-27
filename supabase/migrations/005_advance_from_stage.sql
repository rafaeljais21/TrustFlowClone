-- The owner passes the stage they can see. If the order has already moved on
-- (a double tap, or a second staff phone), the request is refused instead of
-- skipping a stage.

drop function public.advance_order(text);

create or replace function public.advance_order(p_order_id text, p_from_stage text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_next text;
begin
  if not private.is_owner() then
    raise exception 'Only the shop owner can update orders';
  end if;
  select case stage
           when 'pending' then 'artwork'
           when 'artwork' then 'printing'
           when 'printing' then 'ready'
           when 'ready' then 'done'
         end
    into v_next
    from public.orders
   where id = p_order_id and stage = p_from_stage and not needs_approval;
  if v_next is null then
    raise exception 'This order was already updated by someone else. The screen now shows its latest stage.';
  end if;
  update public.orders
     set stage = v_next, needs_approval = (v_next = 'artwork'), note = private.stage_note(v_next)
   where id = p_order_id;
end;
$$;

revoke execute on function public.advance_order(text, text) from public, anon;
grant execute on function public.advance_order(text, text) to authenticated;
