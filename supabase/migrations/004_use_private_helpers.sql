-- Point the owner-only actions at the helpers in the private schema.

create or replace function public.advance_order(p_order_id text)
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
   where id = p_order_id and not needs_approval;
  if v_next is null then
    raise exception 'Order cannot move to the next stage';
  end if;
  update public.orders
     set stage = v_next, needs_approval = (v_next = 'artwork'), note = private.stage_note(v_next)
   where id = p_order_id;
end;
$$;

create or replace function public.mark_order_paid(p_order_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.is_owner() then
    raise exception 'Only the shop owner can mark orders paid';
  end if;
  update public.orders
     set paid = true, paid_at = now(), note = 'Paid at counter · checked'
   where id = p_order_id and not paid;
end;
$$;

create or replace function public.confirm_vendor_details(p_vendor_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.is_owner() then
    raise exception 'Only the shop owner can confirm vendor details';
  end if;
  update public.vendor_accounts set details_pending = false where vendor_id = p_vendor_id;
end;
$$;
