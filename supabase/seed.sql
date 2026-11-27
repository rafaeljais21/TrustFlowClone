-- Demo data for the pilot shop. Run once on a fresh project.
-- Accounts (password for all three: TrustFlow2026!)
--   owner@trustflow.test      shop owner
--   harrish@example.com       customer
--   vendor@papersupplies.test vendor

insert into public.owner_emails (email) values ('owner@trustflow.test');

create or replace function pg_temp.add_user(p_email text, p_name text, p_role text)
returns uuid
language plpgsql
as $$
declare
  v_id uuid := gen_random_uuid();
begin
  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, recovery_token, email_change_token_new, email_change,
    email_change_token_current, phone_change, phone_change_token, reauthentication_token
  ) values (
    '00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', p_email,
    extensions.crypt('TrustFlow2026!', extensions.gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}',
    jsonb_build_object('full_name', p_name, 'role', p_role), now(), now(),
    '', '', '', '', '', '', '', ''
  );
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (
    gen_random_uuid(), v_id, v_id::text,
    jsonb_build_object('sub', v_id::text, 'email', p_email, 'email_verified', true),
    'email', now(), now(), now()
  );
  return v_id;
end;
$$;

do $$
declare
  v_owner uuid := pg_temp.add_user('owner@trustflow.test', 'Kedai Cetak Maju', 'owner');
  v_harrish uuid := pg_temp.add_user('harrish@example.com', 'Harrish Govind', 'customer');
  v_siti uuid := pg_temp.add_user('siti@example.com', 'Siti Aminah', 'customer');
  v_vendor uuid := pg_temp.add_user('vendor@papersupplies.test', 'Paper Supplies Sdn Bhd', 'vendor');
  today date := (now() at time zone 'Asia/Kuala_Lumpur')::date;
begin
  insert into public.products (id, name, unit_price, stock, reorder_at, stock_unit) values
    ('p-flyer', 'Business flyers A5', 0.43, 40, 100, 'sheets'),
    ('p-wedding', 'Wedding card A6', 1.70, 620, 100, 'sheets'),
    ('p-banner', 'Roll-up banner 85×200', 120.00, 3, 5, 'pcs'),
    ('p-bizcard', 'Business cards 300gsm', 0.25, 1800, 300, 'sheets');

  insert into public.orders
    (id, customer_id, customer_name, title, stage, subtotal, delivery, tax, note, needs_approval, paid, payment_ref, paid_at, created_at)
  values
    ('TF-0142', v_harrish, 'Harrish Govind', 'Wedding invite cards × 200', 'printing', 340, 15, 25,
     'Ready est. Thu, 26 Nov', false, true, 'PAYID-SBX-4F21A9', now() - interval '1 hour', now() - interval '5 days'),
    ('TF-0148', v_harrish, 'Harrish Govind', 'Business flyers A5 × 500', 'artwork', 215, 0, 0,
     'Artwork waiting for you', true, false, null, null, now() - interval '3 days'),
    ('TF-0139', v_harrish, 'Harrish Govind', 'Roll-up banner 85×200', 'ready', 120, 0, 0,
     'Pickup at shop · e-receipt ready', false, true, 'PAYID-SBX-91C0DE', now() - interval '6 days', now() - interval '7 days'),
    ('TF-0131', v_harrish, 'Harrish Govind', 'Business cards 300gsm × 500', 'done', 125, 0, 0,
     'Collected', false, true, 'PAYID-SBX-77B210', now() - interval '12 days', now() - interval '12 days');

  -- One collected order per earlier day, so the sales chart has a week of history.
  insert into public.orders
    (id, customer_id, customer_name, title, stage, subtotal, note, paid, payment_ref, paid_at, created_at)
  select
    'TF-' || lpad((120 + d)::text, 4, '0'), v_siti, 'Siti Aminah', 'Walk-in print job', 'done',
    amount, 'Collected', true, 'COUNTER-' || d,
    ((today - d) + time '11:00') at time zone 'Asia/Kuala_Lumpur',
    ((today - d) + time '10:00') at time zone 'Asia/Kuala_Lumpur'
  from (values (6, 620), (5, 780), (4, 540), (3, 900), (2, 760), (1, 720)) as h (d, amount);

  insert into public.incidents (title, detail, order_id, kind, reported_by, created_at) values
    ('Receipt reused', 'Reference DN2611220931 appeared on an earlier receipt.', 'TF-0148', 'receipt', v_owner,
     (today + time '10:42') at time zone 'Asia/Kuala_Lumpur'),
    ('QR mismatch', 'Scanned payee DN-7731-0042 is not the registered shop.', null, 'qr', v_owner,
     (today + time '09:15') at time zone 'Asia/Kuala_Lumpur');

  insert into public.receipt_refs (reference, order_id) values ('DN2611220931', 'TF-0148');

  insert into public.vendor_accounts (vendor_id, company_name) values (v_vendor, 'Paper Supplies Sdn Bhd');
  insert into public.deliveries (id, vendor_id, description, due_on, confirmed) values
    ('D-031', v_vendor, '10 reams A4 300gsm', today, false),
    ('D-030', v_vendor, '4 rolls banner vinyl', today - 3, true);
  insert into public.vendor_invoices (id, vendor_id, amount, status, created_at) values
    ('INV-V-0021', v_vendor, 640, 'Validated', now() - interval '2 days'),
    ('INV-V-0020', v_vendor, 1120, 'Paid', now() - interval '9 days');
end;
$$;
