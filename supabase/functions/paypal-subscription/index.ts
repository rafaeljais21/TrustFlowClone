// Supabase Edge Function: paypal-subscription
//
// Handles recurring Shop Pro subscriptions (RM 19 / month) via PayPal Sandbox
// Subscriptions API v1:
//   1. action = "create"  -> ensures a Sandbox Product + Billing Plan exist
//                            (reusing PAYPAL_PRO_PLAN_ID or auto-creating &
//                            caching one in private.paypal_config), creates a
//                            PayPal subscription, returns { subscription_id,
//                            approve_url }.
//   2. action = "confirm" -> queries PayPal GET /v1/billing/subscriptions/{id},
//                            verifies ownership + ACTIVE status, and updates
//                            public.profiles server-side (plan = 'pro').
//   3. action = "sync"    -> refreshes the user's current subscription status
//                            directly from PayPal.
//   4. action = "cancel"  -> cancels the active subscription in PayPal Sandbox
//                            and switches public.profiles back to plan = 'free'.

import type { SupabaseClient } from 'jsr:@supabase/supabase-js@2';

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
  PRO_PLAN_PRICE,
  requireUser,
} from '../_shared/paypal.ts';

/**
 * Returns the PayPal Billing Plan ID for Shop Pro (RM 19 / month).
 * Uses PAYPAL_PRO_PLAN_ID if configured, otherwise automatically creates a
 * Sandbox Product + Active Billing Plan once and caches it in private.paypal_config.
 */
async function ensureProPlanId(admin: SupabaseClient, token: string): Promise<string> {
  const fromEnv = (Deno.env.get('PAYPAL_PRO_PLAN_ID') ?? '').trim();
  if (fromEnv) return fromEnv;

  const currency = getPayPalCurrency();
  const configKey = `pro_plan_id_${currency.toLowerCase()}`;

  const { data: cached, error: readError } = await admin
    .from('paypal_config')
    .select('value')
    .eq('key', configKey)
    .maybeSingle();

  if (readError) {
    console.error('Failed to read public.paypal_config:', readError);
    throw new HttpError(
      'Database is missing the PayPal migration (008_paypal_checkout_and_subscriptions.sql).',
      500,
      'MIGRATION_MISSING',
    );
  }

  if (cached?.value) {
    return String(cached.value);
  }

  // Step 1: Create Catalog Product in PayPal Sandbox.
  const { data: product } = await paypalRequest<Record<string, unknown>>('/v1/catalogs/products', {
    method: 'POST',
    token,
    preferRepresentation: true,
    body: {
      name: 'TrustFlow Shop Pro',
      description: 'Ad-free experience and unlimited AI receipt checks on TrustFlow.',
      type: 'SERVICE',
      category: 'SOFTWARE',
    },
  });

  const productId = String(product.id ?? '');
  if (!productId) {
    throw new HttpError('PayPal did not return a catalog product ID.', 502, 'PAYPAL_PRODUCT_FAILED');
  }

  // Step 2: Create Active monthly Billing Plan (RM 19.00 / month).
  const { data: plan } = await paypalRequest<Record<string, unknown>>('/v1/billing/plans', {
    method: 'POST',
    token,
    preferRepresentation: true,
    body: {
      product_id: productId,
      name: 'TrustFlow Shop Pro Monthly',
      description: `RM ${PRO_PLAN_PRICE} / month recurring plan (no ads, unlimited AI receipt checks).`,
      status: 'ACTIVE',
      billing_cycles: [
        {
          frequency: {
            interval_unit: 'MONTH',
            interval_count: 1,
          },
          tenure_type: 'REGULAR',
          sequence: 1,
          total_cycles: 0,
          pricing_scheme: {
            fixed_price: {
              value: PRO_PLAN_PRICE,
              currency_code: currency,
            },
          },
        },
      ],
      payment_preferences: {
        auto_bill_outstanding: true,
        setup_fee_failure_action: 'CONTINUE',
        payment_failure_threshold: 3,
      },
    },
  });

  const planId = String(plan.id ?? '');
  if (!planId) {
    throw new HttpError('PayPal did not return a billing plan ID.', 502, 'PAYPAL_PLAN_FAILED');
  }

  await admin.from('paypal_config').upsert({
    key: configKey,
    value: planId,
    updated_at: new Date().toISOString(),
  });

  return planId;
}

function mapPayPalStatus(raw: string): { status: string; isActive: boolean; isPending: boolean } {
  const upper = raw.toUpperCase();
  if (upper === 'ACTIVE' || upper === 'APPROVED') {
    return { status: 'active', isActive: true, isPending: false };
  }
  if (upper === 'APPROVAL_PENDING') {
    return { status: 'pending', isActive: false, isPending: true };
  }
  if (upper === 'SUSPENDED') {
    return { status: 'suspended', isActive: false, isPending: false };
  }
  if (upper === 'EXPIRED') {
    return { status: 'expired', isActive: false, isPending: false };
  }
  return { status: 'cancelled', isActive: false, isPending: false };
}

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
      const { data: existingProfile } = await admin
        .from('profiles')
        .select('plan, subscription_status')
        .eq('id', user.id)
        .maybeSingle();
      if (existingProfile?.plan === 'pro' && existingProfile?.subscription_status === 'active') {
        throw new HttpError('You already have an active Shop Pro subscription.', 409, 'ALREADY_SUBSCRIBED');
      }

      const token = await getPayPalAccessToken();
      const planId = await ensureProPlanId(admin, token);

      const { data: sub } = await paypalRequest<Record<string, unknown>>('/v1/billing/subscriptions', {
        method: 'POST',
        token,
        preferRepresentation: true,
        body: {
          plan_id: planId,
          custom_id: user.id,
          application_context: {
            brand_name: 'TrustFlow',
            locale: 'en-MY',
            shipping_preference: 'NO_SHIPPING',
            user_action: 'SUBSCRIBE_NOW',
            return_url: buildReturnUrl('subscription', 'approved'),
            cancel_url: buildReturnUrl('subscription', 'cancelled'),
          },
        },
      });

      const subscriptionId = String(sub.id ?? '');
      const approveUrl = findApproveLink(sub.links);
      if (!subscriptionId || !approveUrl) {
        throw new HttpError('PayPal did not return a subscription approval link.', 502, 'PAYPAL_NO_APPROVE_LINK');
      }

      // Record pending subscription ID (do NOT grant Pro until PayPal confirms ACTIVE).
      await admin
        .from('profiles')
        .update({
          paypal_subscription_id: subscriptionId,
          subscription_status: 'pending',
          subscription_updated_at: new Date().toISOString(),
        })
        .eq('id', user.id);

      return jsonResponse({
        subscription_id: subscriptionId,
        approve_url: approveUrl,
        plan_id: planId,
      });
    }

    if (action === 'confirm' || action === 'sync') {
      const { data: profile, error: profileError } = await admin
        .from('profiles')
        .select('plan, paypal_subscription_id, subscription_status')
        .eq('id', user.id)
        .single();

      if (profileError || !profile) {
        throw new HttpError('Could not load your profile.', 500, 'PROFILE_NOT_FOUND');
      }

      const subscriptionId = String(body.subscription_id ?? profile.paypal_subscription_id ?? '').trim();
      if (!subscriptionId) {
        return jsonResponse({
          pro_plan: profile.plan === 'pro',
          status: profile.subscription_status ?? 'none',
          subscription_id: null,
          pending_approval: false,
        });
      }

      const token = await getPayPalAccessToken();
      const { data: sub } = await paypalRequest<Record<string, unknown>>(
        `/v1/billing/subscriptions/${encodeURIComponent(subscriptionId)}`,
        { method: 'GET', token },
      );

      // Prevent a user from claiming someone else's PayPal subscription ID.
      const customId = String(sub.custom_id ?? '');
      const ownedByUser = customId === user.id || profile.paypal_subscription_id === subscriptionId;
      if (!ownedByUser) {
        throw new HttpError('This PayPal subscription does not belong to your account.', 403, 'FORBIDDEN');
      }

      const mapped = mapPayPalStatus(String(sub.status ?? ''));
      if (mapped.isPending) {
        return jsonResponse({
          pro_plan: false,
          status: 'pending',
          subscription_id: subscriptionId,
          pending_approval: true,
          message: 'PayPal is still waiting for your subscription approval. Finish approving in PayPal, then try again.',
        });
      }

      await admin
        .from('profiles')
        .update({
          plan: mapped.isActive ? 'pro' : 'free',
          paypal_subscription_id: subscriptionId,
          subscription_status: mapped.status,
          subscription_updated_at: new Date().toISOString(),
        })
        .eq('id', user.id);

      return jsonResponse({
        pro_plan: mapped.isActive,
        status: mapped.status,
        subscription_id: subscriptionId,
        pending_approval: false,
      });
    }

    if (action === 'cancel') {
      const { data: profile, error: profileError } = await admin
        .from('profiles')
        .select('paypal_subscription_id')
        .eq('id', user.id)
        .single();

      if (profileError || !profile) {
        throw new HttpError('Could not load your profile.', 500, 'PROFILE_NOT_FOUND');
      }

      const subscriptionId = String(profile.paypal_subscription_id ?? '').trim();
      if (subscriptionId) {
        const token = await getPayPalAccessToken();
        try {
          await paypalRequest(`/v1/billing/subscriptions/${encodeURIComponent(subscriptionId)}/cancel`, {
            method: 'POST',
            token,
            body: { reason: 'Cancelled by user in TrustFlow' },
          });
        } catch (err) {
          // If PayPal reports it is already cancelled/inactive, still downgrade cleanly.
          if (!(err instanceof HttpError) || err.code !== 'SUBSCRIPTION_STATUS_INVALID') {
            throw err;
          }
        }
      }

      await admin
        .from('profiles')
        .update({
          plan: 'free',
          subscription_status: 'cancelled',
          subscription_updated_at: new Date().toISOString(),
        })
        .eq('id', user.id);

      return jsonResponse({
        pro_plan: false,
        status: 'cancelled',
        subscription_id: subscriptionId || null,
        pending_approval: false,
      });
    }

    throw new HttpError('Unknown action. Expected "create", "confirm", "sync", or "cancel".', 400, 'UNKNOWN_ACTION');
  } catch (err) {
    return handleError(err);
  }
});
