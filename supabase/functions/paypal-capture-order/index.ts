import {
  corsHeaders,
  formatPayPalError,
  getPayPalAccessToken,
  jsonResponse,
  paypalBaseUrl,
  requireUser,
} from '../_shared/paypal.ts';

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
      return jsonResponse({ error: 'Please sign in first.' }, 401);
    }

    const body = (await req.json().catch(() => ({}))) as Record<string, unknown>;
    const paypalOrderId = String(body.paypal_order_id ?? '').trim();
    if (!paypalOrderId) {
      return jsonResponse({ error: 'Missing paypal_order_id.' }, 400);
    }

    const { data: tx, error: txErr } = await adminClient
      .from('paypal_transactions')
      .select('*')
      .eq('paypal_order_id', paypalOrderId)
      .single();

    if (txErr || !tx) {
      return jsonResponse({ error: 'PayPal payment session not found.' }, 404);
    }
    if (tx.user_id !== user.id) {
      return jsonResponse({ error: 'This payment belongs to another account.' }, 403);
    }

    // Idempotent fast-path if already captured earlier.
    if (tx.status === 'COMPLETED') {
      const { data: existingResult, error: existingErr } = await adminClient.rpc('finalize_paypal_transaction', {
        p_paypal_order_id: paypalOrderId,
        p_capture_id: tx.capture_id ?? paypalOrderId,
      });
      if (existingErr) {
        return jsonResponse({ error: existingErr.message }, 500);
      }
      return jsonResponse({
        success: true,
        reference: tx.capture_id ?? paypalOrderId,
        ...((existingResult as Record<string, unknown>) ?? {}),
      });
    }

    const accessToken = await getPayPalAccessToken();
    const orderUrl = `${paypalBaseUrl()}/v2/checkout/orders/${encodeURIComponent(paypalOrderId)}`;

    // Check current order state first so unapproved browser tabs return a calm
    // pending_approval status instead of an API capture error.
    const statusRes = await fetch(orderUrl, {
      method: 'GET',
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    const statusData = (await statusRes.json().catch(() => ({}))) as Record<string, unknown>;
    if (!statusRes.ok) {
      return jsonResponse(
        { error: formatPayPalError(statusData, 'Could not check PayPal order status.', String(tx.currency)) },
        400,
      );
    }

    const currentStatus = String(statusData.status ?? '').toUpperCase();
    if (currentStatus === 'CREATED' || currentStatus === 'PAYER_ACTION_REQUIRED' || currentStatus === 'SAVED') {
      return jsonResponse({
        success: false,
        pending_approval: true,
        message: 'PayPal is still waiting for your approval. Finish paying in PayPal, then tap confirm.',
      });
    }
    if (currentStatus === 'VOIDED') {
      return jsonResponse({ error: 'This PayPal checkout expired. Please start payment again.' }, 400);
    }

    let finalOrderData = statusData;
    if (currentStatus !== 'COMPLETED') {
      const capRes = await fetch(`${orderUrl}/capture`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${accessToken}`,
          'Content-Type': 'application/json',
          'PayPal-Request-Id': `capture-${paypalOrderId}`,
          Prefer: 'return=representation',
        },
        body: '{}',
      });
      const capData = (await capRes.json().catch(() => ({}))) as Record<string, unknown>;

      if (!capRes.ok) {
        const details = Array.isArray(capData.details) ? (capData.details as Array<Record<string, unknown>>) : [];
        const issue = String(details[0]?.issue ?? '');
        if (issue === 'ORDER_ALREADY_CAPTURED') {
          const retryRes = await fetch(orderUrl, {
            method: 'GET',
            headers: { Authorization: `Bearer ${accessToken}` },
          });
          finalOrderData = (await retryRes.json().catch(() => ({}))) as Record<string, unknown>;
        } else {
          return jsonResponse(
            { error: formatPayPalError(capData, 'PayPal capture failed.', String(tx.currency)) },
            400,
          );
        }
      } else {
        finalOrderData = capData;
      }
    }

    const units = Array.isArray(finalOrderData.purchase_units)
      ? (finalOrderData.purchase_units as Array<Record<string, unknown>>)
      : [];
    const payments = (units[0]?.payments ?? {}) as Record<string, unknown>;
    const captures = Array.isArray(payments.captures) ? (payments.captures as Array<Record<string, unknown>>) : [];
    const capture = captures[0] ?? {};
    const captureId = String(capture.id ?? finalOrderData.id ?? paypalOrderId);
    const captureStatus = String(capture.status ?? finalOrderData.status ?? '').toUpperCase();

    if (String(finalOrderData.status ?? '').toUpperCase() !== 'COMPLETED' || captureStatus !== 'COMPLETED') {
      return jsonResponse(
        { error: `PayPal payment status is ${captureStatus || String(finalOrderData.status)}, not completed.` },
        400,
      );
    }

    const amountObj = (capture.amount ?? {}) as Record<string, unknown>;
    const paidAmount = Number(amountObj.value ?? 0);
    const paidCurrency = String(amountObj.currency_code ?? '').toUpperCase();
    if (paidCurrency !== String(tx.currency).toUpperCase() || Math.abs(paidAmount - Number(tx.amount)) > 0.01) {
      return jsonResponse({ error: 'Captured PayPal amount did not match the order total.' }, 400);
    }

    const { data: finalized, error: finErr } = await adminClient.rpc('finalize_paypal_transaction', {
      p_paypal_order_id: paypalOrderId,
      p_capture_id: captureId,
    });

    if (finErr) {
      return jsonResponse({ error: `Could not finalize order after capture: ${finErr.message}` }, 500);
    }

    return jsonResponse({
      success: true,
      reference: captureId,
      ...((finalized as Record<string, unknown>) ?? {}),
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : 'Unexpected server error.';
    return jsonResponse({ error: message }, 500);
  }
});
