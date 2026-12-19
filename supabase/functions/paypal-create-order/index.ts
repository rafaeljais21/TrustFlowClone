import {
  corsHeaders,
  findApproveLink,
  formatPayPalError,
  getPayPalAccessToken,
  jsonResponse,
  paypalBaseUrl,
  paypalCurrencyConfig,
  requireUser,
} from '../_shared/paypal.ts';

interface CartItemInput {
  product_id: string;
  qty: number;
  lamination?: boolean;
}

const LAMINATION_PER_PIECE = 0.05;
const RETURN_URL = 'https://trustflow.local/paypal-return';
const CANCEL_URL = 'https://trustflow.local/paypal-cancel';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed' }, 405);
  }

  try {
    const { user, adminClient } = await requireUser(req);
    if (!user) {
      return jsonResponse({ error: 'Please sign in first before making a PayPal payment.' }, 401);
    }

    const body = (await req.json().catch(() => ({}))) as Record<string, unknown>;
    const purpose = String(body.purpose ?? 'order').trim();

    let amountMyr = 0;
    let description = 'TrustFlow payment';
    let orderId: string | null = null;
    let cartItems: CartItemInput[] | null = null;
    let deliveryFee = 0;

    if (purpose === 'pro_plan') {
      amountMyr = 19.0;
      description = 'TrustFlow Shop Pro (monthly)';
    } else if (purpose === 'existing_order') {
      orderId = String(body.order_id ?? '').trim();
      if (!orderId) {
        return jsonResponse({ error: 'Missing order_id.' }, 400);
      }
      const { data: order, error: orderErr } = await adminClient
        .from('orders')
        .select('id, customer_id, title, subtotal, delivery, tax, paid')
        .eq('id', orderId)
        .single();

      if (orderErr || !order) {
        return jsonResponse({ error: 'Order not found.' }, 404);
      }
      if (order.customer_id !== user.id) {
        return jsonResponse({ error: 'You can only pay for your own orders.' }, 403);
      }
      if (order.paid) {
        return jsonResponse({ error: 'This order is already paid.' }, 400);
      }
      amountMyr = Number(order.subtotal) + Number(order.delivery) + Number(order.tax);
      description = `TrustFlow #${order.id} · ${order.title}`.slice(0, 127);
    } else if (purpose === 'order') {
      const rawItems = Array.isArray(body.items) ? body.items : [];
      if (rawItems.length === 0 || rawItems.length > 50) {
        return jsonResponse({ error: 'Your cart is empty or too large.' }, 400);
      }
      deliveryFee = Number(body.delivery_fee ?? 0);
      if (deliveryFee !== 0 && deliveryFee !== 15) {
        return jsonResponse({ error: 'Invalid delivery fee.' }, 400);
      }

      const items: CartItemInput[] = [];
      const productIds = new Set<string>();
      for (const entry of rawItems) {
        if (!entry || typeof entry !== 'object') {
          return jsonResponse({ error: 'Invalid cart item.' }, 400);
        }
        const obj = entry as Record<string, unknown>;
        const productId = String(obj.product_id ?? '').trim();
        const qty = Number(obj.qty);
        const lamination = Boolean(obj.lamination);
        if (!productId || !Number.isInteger(qty) || qty <= 0 || qty > 100000) {
          return jsonResponse({ error: 'Invalid item quantity.' }, 400);
        }
        items.push({ product_id: productId, qty, lamination });
        productIds.add(productId);
      }

      const { data: products, error: prodErr } = await adminClient
        .from('products')
        .select('id, name, unit_price')
        .in('id', [...productIds]);

      if (prodErr || !products) {
        return jsonResponse({ error: 'Could not read product prices.' }, 500);
      }
      const byId = new Map(products.map((p) => [String(p.id), p]));

      let subtotal = 0;
      for (const item of items) {
        const product = byId.get(item.product_id);
        if (!product) {
          return jsonResponse({ error: `Unknown product ${item.product_id}` }, 400);
        }
        const unit = Number(product.unit_price) + (item.lamination ? LAMINATION_PER_PIECE : 0);
        subtotal += item.qty * unit;
      }

      amountMyr = Math.round((subtotal + deliveryFee) * 100) / 100;
      cartItems = items;
      description = items.length === 1
        ? `TrustFlow · ${byId.get(items[0].product_id)?.name ?? 'Print order'} × ${items[0].qty}`.slice(0, 127)
        : `TrustFlow · ${items.length} print items`;
    } else {
      return jsonResponse({ error: `Unsupported purpose: ${purpose}` }, 400);
    }

    if (amountMyr <= 0) {
      return jsonResponse({ error: 'Order total must be greater than zero.' }, 400);
    }

    const { currency, myrAmountToCharge } = paypalCurrencyConfig();
    const chargeValue = myrAmountToCharge(amountMyr);
    const accessToken = await getPayPalAccessToken();

    const ppRes = await fetch(`${paypalBaseUrl()}/v2/checkout/orders`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
        Prefer: 'return=representation',
      },
      body: JSON.stringify({
        intent: 'CAPTURE',
        purchase_units: [
          {
            description,
            custom_id: user.id,
            amount: {
              currency_code: currency,
              value: chargeValue,
            },
          },
        ],
        payment_source: {
          paypal: {
            experience_context: {
              brand_name: 'Kedai Cetak Maju · TrustFlow',
              locale: 'en-MY',
              shipping_preference: 'NO_SHIPPING',
              user_action: 'PAY_NOW',
              return_url: RETURN_URL,
              cancel_url: CANCEL_URL,
            },
          },
        },
      }),
    });

    const ppData = (await ppRes.json().catch(() => ({}))) as Record<string, unknown>;
    if (!ppRes.ok || !ppData.id) {
      return jsonResponse(
        { error: formatPayPalError(ppData, 'PayPal could not create the order.', currency) },
        400,
      );
    }

    const approveUrl = findApproveLink(ppData.links);
    if (!approveUrl) {
      return jsonResponse({ error: 'PayPal did not return an approval link.' }, 502);
    }

    const { error: insertErr } = await adminClient.from('paypal_transactions').insert({
      paypal_order_id: String(ppData.id),
      user_id: user.id,
      purpose,
      order_id: orderId,
      cart_items: cartItems,
      delivery: deliveryFee,
      amount: Number(chargeValue),
      currency,
      status: 'CREATED',
    });

    if (insertErr) {
      return jsonResponse(
        {
          error: `Could not record payment session (did you run 008_paypal_integration.sql?): ${insertErr.message}`,
        },
        500,
      );
    }

    return jsonResponse({
      paypal_order_id: String(ppData.id),
      approve_url: approveUrl,
      return_url: RETURN_URL,
      cancel_url: CANCEL_URL,
      amount: chargeValue,
      currency,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : 'Unexpected server error.';
    return jsonResponse({ error: message }, 500);
  }
});
