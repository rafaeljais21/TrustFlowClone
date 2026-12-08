// Supabase Edge Function: paypal-checkout
//
// Handles one-time PayPal Sandbox Checkout (Orders API v2):
//   1. action = "create"  -> prices the cart on the server, creates a PayPal
//                            Sandbox order, stores a private session, returns
//                            { paypal_order_id, approve_url, total, currency }.
//   2. action = "capture" -> verifies ownership, captures the approved PayPal
//                            order server-side, verifies COMPLETED + amount,
//                            calls public.place_paid_order(...) via service_role,
//                            returns { status: "completed", capture_id, order }.

import {
  buildReturnUrl,
  corsHeaders,
  findApproveLink,
  getPayPalAccessToken,
  getPayPalCurrency,
  handleError,
  HttpError,
  jsonResponse,
  paypalRequest,
  priceCartOnServer,
  requireUser,
} from '../_shared/paypal.ts';

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed' }, 405);
  }

  try {
    const { user, admin } = await requireUser(req);
    const body = (await req.json().catch(() => ({}))) as Record<string, unknown>;
    const action = String(body.action ?? '').trim();

    if (action === 'create') {
      const cart = await priceCartOnServer(admin, body.items, body.delivery_fee);
      const currency = getPayPalCurrency();
      const token = await getPayPalAccessToken();

      const { data: paypalOrder } = await paypalRequest<Record<string, unknown>>('/v2/checkout/orders', {
        method: 'POST',
        token,
        preferRepresentation: true,
        body: {
          intent: 'CAPTURE',
          purchase_units: [
            {
              description: cart.description,
              custom_id: user.id,
              amount: {
                currency_code: currency,
                value: cart.total.toFixed(2),
              },
            },
          ],
          payment_source: {
            paypal: {
              experience_context: {
                brand_name: 'TrustFlow · Kedai Cetak Maju',
                locale: 'en-MY',
                shipping_preference: 'NO_SHIPPING',
                user_action: 'PAY_NOW',
                return_url: buildReturnUrl('checkout', 'approved'),
                cancel_url: buildReturnUrl('checkout', 'cancelled'),
              },
            },
          },
        },
      });

      const paypalOrderId = String(paypalOrder.id ?? '');
      const approveUrl = findApproveLink(paypalOrder.links);
      if (!paypalOrderId || !approveUrl) {
        throw new HttpError('PayPal did not return an approval link. Please try again.', 502, 'PAYPAL_NO_APPROVE_LINK');
      }

      const { error: insertError } = await admin.from('paypal_sessions').insert({
        paypal_order_id: paypalOrderId,
        user_id: user.id,
        items: cart.items,
        delivery: cart.delivery,
        expected_total: cart.total,
        currency,
        status: 'created',
      });

      if (insertError) {
        console.error('Failed to store paypal_sessions row:', insertError);
        throw new HttpError(
          'Database is missing the PayPal migration (008_paypal_checkout_and_subscriptions.sql).',
          500,
          'MIGRATION_MISSING',
        );
      }

      return jsonResponse({
        paypal_order_id: paypalOrderId,
        approve_url: approveUrl,
        total: cart.total,
        currency,
      });
    }

    if (action === 'capture') {
      const paypalOrderId = String(body.paypal_order_id ?? '').trim();
      if (!paypalOrderId) {
        throw new HttpError('Missing paypal_order_id.', 400, 'MISSING_ORDER_ID');
      }

      // 1. Verify this PayPal checkout session belongs to the signed-in user.
      const { data: session, error: sessionError } = await admin
        .from('paypal_sessions')
        .select('*')
        .eq('paypal_order_id', paypalOrderId)
        .eq('user_id', user.id)
        .maybeSingle();

      if (sessionError) {
        throw new HttpError('Could not load PayPal checkout session.', 500, 'DB_ERROR');
      }
      if (!session) {
        throw new HttpError('PayPal checkout session was not found for your account.', 404, 'SESSION_NOT_FOUND');
      }

      // 2. Idempotency: if already captured earlier, return the existing order.
      if (session.status === 'completed' && session.order_id) {
        const { data: existingOrder } = await admin
          .from('orders')
          .select('*')
          .eq('id', session.order_id)
          .single();
        if (existingOrder) {
          return jsonResponse({
            status: 'completed',
            capture_id: session.capture_id,
            order: existingOrder,
          });
        }
      }

      const token = await getPayPalAccessToken();

      // 3. Check order status first so unapproved checkouts return a calm
      //    "pending_approval" response instead of an error.
      const { data: currentOrder } = await paypalRequest<Record<string, unknown>>(
        `/v2/checkout/orders/${encodeURIComponent(paypalOrderId)}`,
        { method: 'GET', token },
      );

      const currentStatus = String(currentOrder.status ?? '').toUpperCase();
      if (currentStatus === 'CREATED' || currentStatus === 'PAYER_ACTION_REQUIRED') {
        return jsonResponse({
          status: 'pending_approval',
          message: 'PayPal has not received your approval yet. Finish paying in PayPal, then try again.',
        });
      }

      let finalOrderData = currentOrder;
      if (currentStatus !== 'COMPLETED') {
        try {
          const { data: captured } = await paypalRequest<Record<string, unknown>>(
            `/v2/checkout/orders/${encodeURIComponent(paypalOrderId)}/capture`,
            {
              method: 'POST',
              token,
              requestId: `capture-${paypalOrderId}`,
              preferRepresentation: true,
              body: {},
            },
          );
          finalOrderData = captured;
        } catch (err) {
          // Concurrent tap / resume race: order was just captured by another request.
          if (err instanceof HttpError && err.code === 'ORDER_ALREADY_CAPTURED') {
            const { data: refreshed } = await paypalRequest<Record<string, unknown>>(
              `/v2/checkout/orders/${encodeURIComponent(paypalOrderId)}`,
              { method: 'GET', token },
            );
            finalOrderData = refreshed;
          } else {
            throw err;
          }
        }
      }

      const finalStatus = String(finalOrderData.status ?? '').toUpperCase();
      const units = Array.isArray(finalOrderData.purchase_units)
        ? (finalOrderData.purchase_units as Array<Record<string, unknown>>)
        : [];
      const payments = (units[0]?.payments ?? {}) as Record<string, unknown>;
      const captures = Array.isArray(payments.captures)
        ? (payments.captures as Array<Record<string, unknown>>)
        : [];
      const capture = captures[0] ?? {};
      const captureId = String(capture.id ?? paypalOrderId);
      const captureStatus = String(capture.status ?? finalStatus).toUpperCase();
      const capturedAmount = Number((capture.amount as Record<string, unknown> | undefined)?.value ?? 0);

      if (finalStatus !== 'COMPLETED' || captureStatus !== 'COMPLETED') {
        throw new HttpError(
          `PayPal payment was not completed (status: ${captureStatus || finalStatus}). Nothing was charged.`,
          422,
          'CAPTURE_INCOMPLETE',
        );
      }

      if (capturedAmount > 0 && Math.abs(capturedAmount - Number(session.expected_total)) >= 0.01) {
        throw new HttpError(
          'Captured PayPal amount did not match the server order total.',
          422,
          'AMOUNT_MISMATCH',
        );
      }

      // 4. Create the verified paid order in Postgres using the service-role RPC.
      const { data: orderRow, error: orderError } = await admin.rpc('place_paid_order', {
        p_user_id: user.id,
        p_items: session.items,
        p_delivery: Number(session.delivery),
        p_payment_ref: captureId,
      });

      if (orderError || !orderRow) {
        console.error('place_paid_order failed:', orderError);
        throw new HttpError('Payment was captured by PayPal, but saving the order failed.', 500, 'ORDER_SAVE_FAILED');
      }

      const orderId = String((orderRow as Record<string, unknown>).id ?? '');
      await admin
        .from('paypal_sessions')
        .update({
          status: 'completed',
          capture_id: captureId,
          order_id: orderId || null,
          completed_at: new Date().toISOString(),
        })
        .eq('paypal_order_id', paypalOrderId);

      return jsonResponse({
        status: 'completed',
        capture_id: captureId,
        order: orderRow,
      });
    }

    throw new HttpError('Unknown action. Expected "create" or "capture".', 400, 'UNKNOWN_ACTION');
  } catch (err) {
    return handleError(err);
  }
});
