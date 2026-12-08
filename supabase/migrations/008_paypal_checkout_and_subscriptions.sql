-- PayPal Sandbox Checkout (Orders API v2) and Shop Pro Subscriptions
-- (Subscriptions API v1), verified server-side by Supabase Edge Functions.
--
-- Fixes the two PayPal open items in docs/security-review.md:
-- 1. Online PayPal payments are captured server-side and marked paid right away
--    through a service-role-only database function (server-side pricing, never
--    trusting prices or payment refs sent by the phone).
-- 2. Users can no longer set profiles.plan = 'pro' directly from the app; the
--    paypal-subscription Edge Function verifies the subscription with PayPal
--    first and updates profiles via the service role.

-- 1. Subscription fields on profiles -----------------------------------------

alter table public.profiles
  add column if not exists paypal_subscription_id text,
  add column if not exists subscription_status text not null default 'none'
    check (subscription_status in ('none', 'pending', 'active', 'cancelled', 'suspended', 'expired')),
  add column if not exists subscription_updated_at timestamptz;

-- Only full_name can be updated directly by signed-in users.
-- plan, role, and PayPal subscription fields are controlled by the server.
revoke update on public.profiles from authenticated;
grant update (full_name) on public.profiles to authenticated;

-- 2. Server-only PayPal tables (RLS on, zero client policies, same pattern as
--    public.owner_emails; accessible only by Edge Functions via service_role) -

create table if not exists public.paypal_config (
  key text primary key,
  value text not null,
  updated_at timestamptz not null default now()
);

alter table public.paypal_config enable row level security;
revoke all on table public.paypal_config from public, anon, authenticated;
grant all on table public.paypal_config to service_role;

create table if not exists public.paypal_sessions (
  paypal_order_id text primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  items jsonb not null,
  delivery numeric(10, 2) not null check (delivery in (0, 15)),
  expected_total numeric(10, 2) not null check (expected_total > 0),
  currency text not null default 'MYR',
  status text not null default 'created'
    check (status in ('created', 'completed', 'cancelled', 'failed')),
  capture_id text,
  order_id text references public.orders (id) on delete set null,
  created_at timestamptz not null default now(),
  completed_at timestamptz
);

create index if not exists paypal_sessions_user_id_idx
  on public.paypal_sessions (user_id);

alter table public.paypal_sessions enable row level security;
revoke all on table public.paypal_sessions from public, anon, authenticated;
grant all on table public.paypal_sessions to service_role;

-- 3. Service-role-only function that creates a verified paid order -----------

create or replace function public.place_paid_order(
  p_user_id uuid,
  p_items jsonb,
  p_delivery numeric,
  p_payment_ref text
)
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
  if p_user_id is null then
    raise exception 'Missing customer id';
  end if;
  if v_ref is null then
    raise exception 'Missing PayPal capture reference';
  end if;

  -- Idempotency: if this PayPal capture already created an order, return it.
  select * into v_order
    from public.orders
   where payment_ref = v_ref and customer_id = p_user_id
   limit 1;
  if found then
    return v_order;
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
    select unit_price, name into v_price, v_product_name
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

  select full_name into v_name from public.profiles where id = p_user_id;

  insert into public.orders (
    customer_id, customer_name, title, subtotal, delivery, note, paid, payment_ref, paid_at
  )
  values (
    p_user_id,
    coalesce(nullif(v_name, ''), 'Customer'),
    v_title,
    round(v_subtotal, 2),
    p_delivery,
    'Paid via PayPal · verified',
    true,
    v_ref,
    now()
  )
  returning * into v_order;
  return v_order;
end;
$$;

-- Strictly callable ONLY by the service_role (Edge Functions), never by app clients.
revoke execute on function public.place_paid_order(uuid, jsonb, numeric, text)
  from public, anon, authenticated;
grant execute on function public.place_paid_order(uuid, jsonb, numeric, text)
  to service_role;
