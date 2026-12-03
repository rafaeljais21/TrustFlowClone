-- Security review, 3 Dec 2026.
--
-- 1. place_order used to mark an order paid whenever the phone sent a payment
--    reference. Anyone calling the API directly could invent one. Until a
--    Cloud Function captures the PayPal payment server-side, an online
--    payment is only *reported*: the reference is stored, and the order stays
--    unpaid until the owner confirms it (mark_order_paid, owner only).
--
-- 2. Any signed-in user could file a receipt incident against any order,
--    which flags its payment and blocks its handover. Customers may now only
--    report QR problems, on no order or on their own orders.

create or replace function public.place_order(p_items jsonb, p_delivery numeric, p_payment_ref text default null)
returns public.orders
language plpgsql
security definer
set search_path = ''
as $$
declare
  lamination_per_piece constant numeric := 0.05;
  v_subtotal numeric := 0;
  v_title text;
  v_name text;
  v_count integer;
  v_order public.orders;
  item jsonb;
  v_price numeric;
  v_product_name text;
  v_qty integer;
  v_ref text := nullif(left(trim(coalesce(p_payment_ref, '')), 64), '');
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  v_count := jsonb_array_length(p_items);
  if v_count = 0 or v_count > 50 then
    raise exception 'Cart is empty or too large';
  end if;
  if p_delivery not in (0, 15) then
    raise exception 'Invalid delivery fee';
  end if;

  for item in select * from jsonb_array_elements(p_items) loop
    v_qty := (item ->> 'qty')::integer;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then
      raise exception 'Invalid quantity';
    end if;
    select unit_price, name into v_price, v_product_name from public.products where id = item ->> 'product_id';
    if v_price is null then
      raise exception 'Unknown product %', item ->> 'product_id';
    end if;
    v_subtotal := v_subtotal + v_qty * (v_price + case when coalesce((item ->> 'lamination')::boolean, false) then lamination_per_piece else 0 end);
    v_title := v_product_name || ' × ' || v_qty;
  end loop;
  if v_count > 1 then
    v_title := v_count || ' print items';
  end if;

  select full_name into v_name from public.profiles where id = auth.uid();

  insert into public.orders (customer_id, customer_name, title, subtotal, delivery, note, paid, payment_ref, paid_at)
  values (
    auth.uid(), coalesce(nullif(v_name, ''), 'Customer'), v_title, round(v_subtotal, 2), p_delivery,
    case when v_ref is null then 'Pay at shop on pickup' else 'Paid online · shop is confirming' end,
    false, v_ref, null
  )
  returning * into v_order;
  return v_order;
end;
$$;

revoke execute on function public.place_order(jsonb, numeric, text) from public, anon;
grant execute on function public.place_order(jsonb, numeric, text) to authenticated;

drop policy if exists "incidents: anyone signed in reports" on public.incidents;
create policy "incidents: owner reports anything, customers report QR on own orders"
  on public.incidents for insert to authenticated
  with check (
    reported_by = (select auth.uid())
    and (
      (select private.is_owner())
      or (
        kind = 'qr'
        and (
          order_id is null
          or exists (select 1 from public.orders o where o.id = order_id and o.customer_id = (select auth.uid()))
        )
      )
    )
  );
