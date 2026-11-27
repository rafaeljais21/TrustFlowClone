-- Row Level Security and the server-side actions the app calls.
--
-- Orders are never written directly by the app. Customers and owners call the
-- functions below, which check the caller's role and work out prices from the
-- products table, so a customer cannot set their own price or stage.

alter table public.profiles enable row level security;
alter table public.owner_emails enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.incidents enable row level security;
alter table public.receipt_refs enable row level security;
alter table public.vendor_accounts enable row level security;
alter table public.deliveries enable row level security;
alter table public.vendor_invoices enable row level security;

revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage on all sequences in schema public to authenticated;

-- Users may change their own name and plan, never their role.
revoke update on public.profiles from authenticated;
grant update (full_name, plan) on public.profiles to authenticated;

create policy "profiles: own row or owner" on public.profiles
  for select to authenticated using (id = (select auth.uid()) or (select public.is_owner()));
create policy "profiles: update own row" on public.profiles
  for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- owner_emails has RLS on and no policies: nobody reads it through the API.

create policy "products: everyone signed in can read" on public.products
  for select to authenticated using (true);
create policy "products: owner adds" on public.products
  for insert to authenticated with check ((select public.is_owner()));
create policy "products: owner edits" on public.products
  for update to authenticated using ((select public.is_owner())) with check ((select public.is_owner()));
create policy "products: owner deletes" on public.products
  for delete to authenticated using ((select public.is_owner()));

create policy "orders: customer sees own, owner sees all" on public.orders
  for select to authenticated using (customer_id = (select auth.uid()) or (select public.is_owner()));

create policy "incidents: owner reads" on public.incidents
  for select to authenticated using ((select public.is_owner()));
create policy "incidents: anyone signed in reports" on public.incidents
  for insert to authenticated with check (reported_by = (select auth.uid()));

create policy "receipt refs: owner reads" on public.receipt_refs
  for select to authenticated using ((select public.is_owner()));
create policy "receipt refs: owner records" on public.receipt_refs
  for insert to authenticated with check ((select public.is_owner()));

create policy "vendor accounts: own or owner" on public.vendor_accounts
  for select to authenticated using (vendor_id = (select auth.uid()) or (select public.is_owner()));

create policy "deliveries: own or owner" on public.deliveries
  for select to authenticated using (vendor_id = (select auth.uid()) or (select public.is_owner()));
create policy "deliveries: owner adds" on public.deliveries
  for insert to authenticated with check ((select public.is_owner()));

create policy "vendor invoices: own or owner" on public.vendor_invoices
  for select to authenticated using (vendor_id = (select auth.uid()) or (select public.is_owner()));
create policy "vendor invoices: vendor sends" on public.vendor_invoices
  for insert to authenticated
  with check (vendor_id = (select auth.uid()) and status = 'Sent' and (select public.my_role()) = 'vendor');
create policy "vendor invoices: owner updates status" on public.vendor_invoices
  for update to authenticated using ((select public.is_owner())) with check ((select public.is_owner()));

-- Server-side actions -------------------------------------------------------

create or replace function public.stage_note(p_stage text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_stage
    when 'pending' then 'Order received'
    when 'artwork' then 'Artwork waiting for approval'
    when 'printing' then 'Printing in progress'
    when 'ready' then 'Ready for pickup'
    else 'Collected'
  end;
$$;

-- p_items: [{"product_id": "p-wedding", "qty": 200, "lamination": false, "spec": "300gsm"}]
-- p_payment_ref is set when the customer paid online. The PayPal Edge
-- Function will call this after capturing the payment.
create or replace function public.place_order(p_items jsonb, p_delivery numeric, p_payment_ref text default null)
returns public.orders
language plpgsql
security definer
set search_path = ''
as $$
declare
  lamination_per_piece constant numeric := 0.05;
  v_name text;
  v_subtotal numeric := 0;
  v_title text;
  v_count integer;
  v_order public.orders;
  item jsonb;
  v_price numeric;
  v_product_name text;
  v_qty integer;
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  v_count := jsonb_array_length(p_items);
  if v_count = 0 then
    raise exception 'Cart is empty';
  end if;
  if p_delivery not in (0, 15) then
    raise exception 'Invalid delivery fee';
  end if;

  for item in select * from jsonb_array_elements(p_items) loop
    v_qty := (item ->> 'qty')::integer;
    if v_qty is null or v_qty <= 0 then
      raise exception 'Invalid quantity';
    end if;
    select unit_price, name into v_price, v_product_name from public.products where id = item ->> 'product_id';
    if v_price is null then
      raise exception 'Unknown product %', item ->> 'product_id';
    end if;
    v_subtotal := v_subtotal + v_qty * (v_price + case when (item ->> 'lamination')::boolean then lamination_per_piece else 0 end);
    v_title := v_product_name || ' × ' || v_qty;
  end loop;
  if v_count > 1 then
    v_title := v_count || ' print items';
  end if;

  select full_name into v_name from public.profiles where id = auth.uid();

  insert into public.orders (customer_id, customer_name, title, subtotal, delivery, note, paid, payment_ref, paid_at)
  values (
    auth.uid(), coalesce(nullif(v_name, ''), 'Customer'), v_title, round(v_subtotal, 2), p_delivery,
    case when p_payment_ref is null then 'Pay at shop on pickup' else 'Paid · shop will send artwork' end,
    p_payment_ref is not null, p_payment_ref, case when p_payment_ref is null then null else now() end
  )
  returning * into v_order;
  return v_order;
end;
$$;

create or replace function public.request_quote(p_product_id text, p_qty integer, p_lamination boolean)
returns public.orders
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders;
  v_price numeric;
  v_product_name text;
  v_name text;
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  if p_qty is null or p_qty <= 0 then
    raise exception 'Invalid quantity';
  end if;
  select unit_price, name into v_price, v_product_name from public.products where id = p_product_id;
  if v_price is null then
    raise exception 'Unknown product';
  end if;
  select full_name into v_name from public.profiles where id = auth.uid();

  insert into public.orders (customer_id, customer_name, title, subtotal, note)
  values (
    auth.uid(), coalesce(nullif(v_name, ''), 'Customer'), v_product_name || ' × ' || p_qty,
    round(p_qty * (v_price + case when p_lamination then 0.05 else 0 end), 2),
    'Quote requested · shop will reply'
  )
  returning * into v_order;
  return v_order;
end;
$$;

create or replace function public.approve_artwork(p_order_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.orders
     set stage = 'printing', needs_approval = false, note = 'Artwork approved · printing next'
   where id = p_order_id and customer_id = auth.uid() and stage = 'artwork' and needs_approval;
  if not found then
    raise exception 'This order is not waiting for your approval';
  end if;
end;
$$;

create or replace function public.advance_order(p_order_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_next text;
begin
  if not public.is_owner() then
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
     set stage = v_next, needs_approval = (v_next = 'artwork'), note = public.stage_note(v_next)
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
  if not public.is_owner() then
    raise exception 'Only the shop owner can mark orders paid';
  end if;
  update public.orders
     set paid = true, paid_at = now(), note = 'Paid at counter · checked'
   where id = p_order_id and not paid;
end;
$$;

create or replace function public.confirm_delivery(p_delivery_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.deliveries set confirmed = true
   where id = p_delivery_id and vendor_id = auth.uid();
  if not found then
    raise exception 'Delivery not found';
  end if;
end;
$$;

create or replace function public.request_vendor_details_change()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.vendor_accounts set details_pending = true where vendor_id = auth.uid();
  if not found then
    raise exception 'No vendor account';
  end if;
end;
$$;

create or replace function public.confirm_vendor_details(p_vendor_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_owner() then
    raise exception 'Only the shop owner can confirm vendor details';
  end if;
  update public.vendor_accounts set details_pending = false where vendor_id = p_vendor_id;
end;
$$;

-- Only signed-in users may call the actions; nobody calls the helpers directly.
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.place_order(jsonb, numeric, text),
  public.request_quote(text, integer, boolean),
  public.approve_artwork(text),
  public.advance_order(text),
  public.mark_order_paid(text),
  public.confirm_delivery(text),
  public.request_vendor_details_change(),
  public.confirm_vendor_details(uuid),
  public.is_owner(),
  public.my_role()
to authenticated;
revoke execute on function public.handle_new_user() from authenticated;

-- Live updates in the app.
alter publication supabase_realtime add table
  public.orders, public.products, public.incidents, public.receipt_refs,
  public.deliveries, public.vendor_invoices, public.vendor_accounts;
