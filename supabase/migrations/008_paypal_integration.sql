-- PayPal Sandbox integration for TrustFlow (Orders API v2).
-- Run this once in Supabase SQL Editor after migrations 001..007.
--
-- Fixes the two open PayPal items in docs/security-review.md:
-- 1. Online PayPal payments are captured server-side by the Edge Function and
--    verified before marking an order paid (never trusting client payment_ref).
-- 2. Users can no longer set profiles.plan = 'pro' directly from the app;
--    upgrading to Shop Pro requires a verified PayPal capture via Edge Function.

-- 1. Link orders to their PayPal order ID to prevent duplicate captures.
alter table public.orders
  add column if not exists paypal_order_id text unique;

-- 2. Track PayPal checkout sessions created and captured by Edge Functions.
--    Only the server (service_role) inserts/updates here; users read their own.
create table if not exists public.paypal_transactions (
  id uuid primary key default gen_random_uuid(),
  paypal_order_id text unique not null,
  user_id uuid not null references public.profiles (id) on delete cascade,
  purpose text not null check (purpose in ('order', 'existing_order', 'pro_plan')),
  order_id text references public.orders (id) on delete set null,
  cart_items jsonb,
  delivery numeric(10, 2) not null default 0 check (delivery in (0, 15)),
  amount numeric(10, 2) not null check (amount > 0),
  currency text not null default 'MYR',
  capture_id text,
  status text not null default 'CREATED' check (status in ('CREATED', 'COMPLETED')),
  created_at timestamptz not null default now(),
  captured_at timestamptz
);

create index if not exists paypal_transactions_user_id_idx
  on public.paypal_transactions (user_id);

alter table public.paypal_transactions enable row level security;
revoke all on table public.paypal_transactions from public, anon, authenticated;
grant select on table public.paypal_transactions to authenticated;
grant all on table public.paypal_transactions to service_role;

drop policy if exists "paypal_transactions: own or owner" on public.paypal_transactions;
create policy "paypal_transactions: own or owner" on public.paypal_transactions
  for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_owner()));

-- 3. Close the Pro plan bypass: users may only update full_name directly.
--    Downgrading to Free uses cancel_pro_plan(); upgrading to Pro requires
--    a verified PayPal capture via Edge Function (service_role).
revoke update on public.profiles from authenticated;
grant update (full_name) on public.profiles to authenticated;

create or replace function public.cancel_pro_plan()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  update public.profiles set plan = 'free' where id = auth.uid();
end;
$$;

revoke execute on function public.cancel_pro_plan() from public, anon;
grant execute on function public.cancel_pro_plan() to authenticated;

-- 4. Compute authoritative cart totals from public.products on the server.
create or replace function private.compute_cart_order(p_items jsonb)
returns table (subtotal numeric, title text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  lamination_per_piece constant numeric := 0.05;
  v_subtotal numeric := 0;
  v_title text := '';
  v_count integer;
  item jsonb;
  v_price numeric;
  v_product_name text;
  v_qty integer;
begin
  v_count := jsonb_array_length(p_items);
  if v_count is null or v_count = 0 or v_count > 50 then
    raise exception 'Cart is empty or too large';
  end if;

  for item in select * from jsonb_array_elements(p_items) loop
    v_qty := (item ->> 'qty')::integer;
    if v_qty is null or v_qty <= 0 or v_qty > 100000 then
      raise exception 'Invalid quantity';
    end if;
    select unit_price, name
      into v_price, v_product_name
      from public.products
     where id = item ->> 'product_id';
    if v_price is null then
      raise exception 'Unknown product %', item ->> 'product_id';
    end if;
    v_subtotal := v_subtotal + v_qty * (
      v_price + case when coalesce((item ->> 'lamination')::boolean, false) then lamination_per_piece else 0 end
    );
    v_title := v_product_name || ' × ' || v_qty;
  end loop;
  if v_count > 1 then
    v_title := v_count || ' print items';
  end if;

  return query select round(v_subtotal, 2), v_title;
end;
$$;

-- 5. Server-only (service_role) helper called by paypal-capture-order after
--    PayPal confirms COMPLETED capture.
grant usage on schema private to service_role;

create or replace function private.finalize_paypal_transaction(
  p_paypal_order_id text,
  p_capture_id text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tx public.paypal_transactions;
  v_order public.orders;
  v_name text;
  v_calc record;
begin
  select * into v_tx
    from public.paypal_transactions
   where paypal_order_id = p_paypal_order_id
   for update;

  if not found then
    raise exception 'Unknown PayPal transaction %', p_paypal_order_id;
  end if;

  if v_tx.status = 'COMPLETED' then
    if v_tx.order_id is not null then
      select * into v_order from public.orders where id = v_tx.order_id;
      return jsonb_build_object(
        'purpose', v_tx.purpose,
        'reference', coalesce(v_tx.capture_id, p_capture_id),
        'order', to_jsonb(v_order)
      );
    end if;
    return jsonb_build_object(
      'purpose', v_tx.purpose,
      'pro_plan', true,
      'reference', coalesce(v_tx.capture_id, p_capture_id)
    );
  end if;

  if v_tx.purpose = 'pro_plan' then
    update public.profiles set plan = 'pro' where id = v_tx.user_id;
    update public.paypal_transactions
       set status = 'COMPLETED', capture_id = p_capture_id, captured_at = now()
     where id = v_tx.id;
    return jsonb_build_object('purpose', 'pro_plan', 'pro_plan', true, 'reference', p_capture_id);
  elsif v_tx.purpose = 'existing_order' then
    update public.orders
       set paid = true,
           paid_at = now(),
           payment_ref = p_capture_id,
           paypal_order_id = p_paypal_order_id,
           note = 'Paid via PayPal · verified'
     where id = v_tx.order_id and not paid
     returning * into v_order;
    if not found then
      select * into v_order from public.orders where id = v_tx.order_id;
    end if;
    update public.paypal_transactions
       set status = 'COMPLETED', capture_id = p_capture_id, captured_at = now()
     where id = v_tx.id;
    return jsonb_build_object('purpose', 'existing_order', 'reference', p_capture_id, 'order', to_jsonb(v_order));
  else
    select * into v_calc from private.compute_cart_order(v_tx.cart_items);
    select full_name into v_name from public.profiles where id = v_tx.user_id;

    insert into public.orders (
      customer_id, customer_name, title, subtotal, delivery, note,
      paid, payment_ref, paid_at, paypal_order_id
    )
    values (
      v_tx.user_id,
      coalesce(nullif(v_name, ''), 'Customer'),
      v_calc.title,
      v_calc.subtotal,
      v_tx.delivery,
      'Paid via PayPal · verified',
      true,
      p_capture_id,
      now(),
      p_paypal_order_id
    )
    returning * into v_order;

    update public.paypal_transactions
       set status = 'COMPLETED', capture_id = p_capture_id, order_id = v_order.id, captured_at = now()
     where id = v_tx.id;

    return jsonb_build_object('purpose', 'order', 'reference', p_capture_id, 'order', to_jsonb(v_order));
  end if;
end;
$$;

revoke execute on function private.finalize_paypal_transaction(text, text) from public, anon, authenticated;
grant execute on function private.finalize_paypal_transaction(text, text) to service_role;

-- Safe RPC wrapper in public callable ONLY by service_role (Edge Functions).
create or replace function public.finalize_paypal_transaction(
  p_paypal_order_id text,
  p_capture_id text
)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select private.finalize_paypal_transaction(p_paypal_order_id, p_capture_id);
$$;

revoke execute on function public.finalize_paypal_transaction(text, text) from public, anon, authenticated;
grant execute on function public.finalize_paypal_transaction(text, text) to service_role;

-- 6. Keep mark_order_paid accurate when confirming reported online payments.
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
     set paid = true,
         paid_at = now(),
         note = case
           when payment_ref is not null then 'Paid online · confirmed'
           else 'Paid at counter · checked'
         end
   where id = p_order_id and not paid;
end;
$$;
