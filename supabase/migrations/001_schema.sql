-- TrustFlow schema: profiles, products, orders, incidents and vendor data.

-- Profiles ------------------------------------------------------------------

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null default '',
  email text not null default '',
  role text not null default 'customer' check (role in ('customer', 'owner', 'vendor')),
  plan text not null default 'free' check (plan in ('free', 'pro')),
  created_at timestamptz not null default now()
);

-- Only these emails may hold the owner role. Anyone else asking for it at
-- sign-up becomes a customer.
create table public.owner_emails (
  email text primary key
);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  requested text := coalesce(new.raw_user_meta_data ->> 'role', 'customer');
  granted text;
begin
  granted := case
    when requested = 'vendor' then 'vendor'
    when requested = 'owner'
      and exists (select 1 from public.owner_emails o where lower(o.email) = lower(new.email)) then 'owner'
    else 'customer'
  end;
  insert into public.profiles (id, full_name, email, role)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''), coalesce(new.email, ''), granted);
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.my_role()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select role from public.profiles where id = auth.uid();
$$;

create or replace function public.is_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select role = 'owner' from public.profiles where id = auth.uid()), false);
$$;

-- Products ------------------------------------------------------------------

create table public.products (
  id text primary key default gen_random_uuid()::text,
  name text not null check (length(trim(name)) > 0),
  unit_price numeric(10, 2) not null check (unit_price >= 0),
  stock integer not null default 0 check (stock >= 0),
  reorder_at integer not null default 0 check (reorder_at >= 0),
  stock_unit text not null default 'sheets',
  updated_at timestamptz not null default now()
);

-- Orders --------------------------------------------------------------------

create sequence public.order_no start 152;

create table public.orders (
  id text primary key default 'TF-' || lpad(nextval('public.order_no')::text, 4, '0'),
  customer_id uuid not null references public.profiles (id),
  customer_name text not null,
  title text not null,
  stage text not null default 'pending'
    check (stage in ('pending', 'artwork', 'printing', 'ready', 'done')),
  subtotal numeric(10, 2) not null check (subtotal >= 0),
  delivery numeric(10, 2) not null default 0 check (delivery >= 0),
  tax numeric(10, 2) not null default 0 check (tax >= 0),
  note text not null default '',
  needs_approval boolean not null default false,
  paid boolean not null default false,
  payment_ref text,
  paid_at timestamptz,
  created_at timestamptz not null default now()
);

create index orders_customer_id_idx on public.orders (customer_id);
create index orders_created_at_idx on public.orders (created_at desc);

-- Incidents and receipt references ------------------------------------------

create table public.incidents (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  detail text not null default '',
  order_id text references public.orders (id) on delete set null,
  kind text not null check (kind in ('receipt', 'qr')),
  reported_by uuid references public.profiles (id) default auth.uid(),
  created_at timestamptz not null default now()
);

create index incidents_created_at_idx on public.incidents (created_at desc);
create index incidents_order_id_idx on public.incidents (order_id);
create index incidents_reported_by_idx on public.incidents (reported_by);

-- Every payment reference the AI check has seen, to catch reused receipts.
create table public.receipt_refs (
  reference text primary key,
  order_id text references public.orders (id) on delete set null,
  seen_at timestamptz not null default now()
);

create index receipt_refs_order_id_idx on public.receipt_refs (order_id);

-- Vendor --------------------------------------------------------------------

create table public.vendor_accounts (
  vendor_id uuid primary key references public.profiles (id) on delete cascade,
  company_name text not null,
  details_pending boolean not null default false
);

create table public.deliveries (
  id text primary key,
  vendor_id uuid not null references public.profiles (id) on delete cascade,
  description text not null,
  due_on date not null default current_date,
  confirmed boolean not null default false
);

create index deliveries_vendor_id_idx on public.deliveries (vendor_id);

create sequence public.vendor_invoice_no start 22;

create table public.vendor_invoices (
  id text primary key default 'INV-V-' || lpad(nextval('public.vendor_invoice_no')::text, 4, '0'),
  vendor_id uuid not null references public.profiles (id) on delete cascade default auth.uid(),
  amount numeric(10, 2) not null check (amount > 0),
  status text not null default 'Sent' check (status in ('Sent', 'Validated', 'Paid')),
  created_at timestamptz not null default now()
);

create index vendor_invoices_vendor_id_idx on public.vendor_invoices (vendor_id);
