// Shared PayPal Sandbox API + Supabase Auth helpers for TrustFlow Edge Functions.
// Secrets stay on the server (Supabase Secrets), never in the Flutter app.

import { createClient, type SupabaseClient, type User } from 'jsr:@supabase/supabase-js@2';

export const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
};

export const LAMINATION_PER_PIECE = 0.05;
export const PRO_PLAN_PRICE = '19.00';

export function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      'Content-Type': 'application/json; charset=utf-8',
    },
  });
}

export class HttpError extends Error {
  status: number;
  code: string;

  constructor(message: string, status = 400, code = 'BAD_REQUEST') {
    super(message);
    this.status = status;
    this.code = code;
  }
}

export function getPayPalApiBase(): string {
  return (Deno.env.get('PAYPAL_API_BASE') ?? 'https://api-m.sandbox.paypal.com').replace(/\/+$/, '');
}

export function getPayPalCurrency(): string {
  return (Deno.env.get('PAYPAL_CURRENCY') ?? 'MYR').trim().toUpperCase();
}

export function getSupabaseAdmin(): SupabaseClient {
  const url = Deno.env.get('SUPABASE_URL');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !serviceKey) {
    throw new HttpError('Supabase server environment variables are missing.', 500, 'SERVER_MISCONFIGURED');
  }
  return createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

/**
 * Verifies the signed-in Supabase user from the Authorization: Bearer <jwt>
 * header. Works with both legacy HS256 and new asymmetric ES256 sessions.
 */
export async function requireUser(req: Request): Promise<{ user: User; admin: SupabaseClient }> {
  const authHeader = req.headers.get('Authorization') ?? '';
  const token = authHeader.replace(/^Bearer\s+/i, '').trim();
  if (!token) {
    throw new HttpError('Please sign in first before making a PayPal payment.', 401, 'UNAUTHENTICATED');
  }

  const admin = getSupabaseAdmin();
  const { data, error } = await admin.auth.getUser(token);
  if (error || !data.user) {
    throw new HttpError('Your sign-in session expired. Please sign in again.', 401, 'UNAUTHENTICATED');
  }

  return { user: data.user, admin };
}

/**
 * Builds the HTTPS callback URL served by our paypal-return Edge Function.
 * PayPal REST APIs require https:// URLs; paypal-return bridges mobile users
 * back into TrustFlow via trustflow://paypal/return.
 */
export function buildReturnUrl(flow: 'checkout' | 'subscription', status: 'approved' | 'cancelled'): string {
  const supabaseUrl = (Deno.env.get('SUPABASE_URL') ?? '').replace(/\/+$/, '');
  if (!supabaseUrl) {
    throw new HttpError('SUPABASE_URL is not configured on the server.', 500, 'SERVER_MISCONFIGURED');
  }
  return `${supabaseUrl}/functions/v1/paypal-return?flow=${flow}&status=${status}`;
}

/**
 * Exchanges PAYPAL_CLIENT_ID + PAYPAL_CLIENT_SECRET for a Sandbox OAuth2 token.
 */
export async function getPayPalAccessToken(): Promise<string> {
  const clientId = (Deno.env.get('PAYPAL_CLIENT_ID') ?? '').trim();
  const clientSecret = (Deno.env.get('PAYPAL_CLIENT_SECRET') ?? '').trim();
  if (!clientId || !clientSecret) {
    throw new HttpError(
      'PayPal Sandbox keys are not set yet. Add PAYPAL_CLIENT_ID and PAYPAL_CLIENT_SECRET in Supabase Secrets.',
      500,
      'PAYPAL_NOT_CONFIGURED',
    );
  }

  const basic = btoa(`${clientId}:${clientSecret}`);
  const res = await fetch(`${getPayPalApiBase()}/v1/oauth2/token`, {
    method: 'POST',
    headers: {
      Authorization: `Basic ${basic}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: 'grant_type=client_credentials',
  });

  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data.access_token) {
    throw new HttpError(
      'PayPal Sandbox rejected the API credentials. Double-check PAYPAL_CLIENT_ID and PAYPAL_CLIENT_SECRET.',
      502,
      'PAYPAL_AUTH_FAILED',
    );
  }

  return data.access_token as string;
}

/**
 * Calls the PayPal REST API and turns common Sandbox issues (like using a US
 * business account with MYR) into plain-English error messages.
 */
export async function paypalRequest<T = Record<string, unknown>>(
  path: string,
  options: {
    method?: string;
    token: string;
    body?: unknown;
    requestId?: string;
    preferRepresentation?: boolean;
  },
): Promise<{ status: number; data: T }> {
  const headers: Record<string, string> = {
    Authorization: `Bearer ${options.token}`,
    'Content-Type': 'application/json',
  };
  if (options.requestId) {
    headers['PayPal-Request-Id'] = options.requestId;
  }
  if (options.preferRepresentation) {
    headers['Prefer'] = 'return=representation';
  }

  const res = await fetch(`${getPayPalApiBase()}${path}`, {
    method: options.method ?? 'GET',
    headers,
    body: options.body !== undefined ? JSON.stringify(options.body) : undefined,
  });

  if (res.status === 204) {
    return { status: 204, data: {} as T };
  }

  const data = (await res.json().catch(() => ({}))) as Record<string, unknown>;
  if (!res.ok) {
    const details = Array.isArray(data.details) ? (data.details as Array<Record<string, unknown>>) : [];
    const issue = String(details[0]?.issue ?? data.name ?? 'PAYPAL_ERROR');
    const description = String(details[0]?.description ?? data.message ?? 'PayPal request failed.');

    if (issue === 'CURRENCY_NOT_SUPPORTED' || issue === 'UNSUPPORTED_PAYEE_CURRENCY') {
      throw new HttpError(
        `Your PayPal Sandbox Business account does not support ${getPayPalCurrency()}. ` +
          'In PayPal Developer Dashboard > Sandbox Accounts, create a Business account with Country = Malaysia and attach your Sandbox app to it.',
        422,
        issue,
      );
    }

    throw new HttpError(`PayPal error (${issue}): ${description}`, res.status >= 400 && res.status < 500 ? 422 : 502, issue);
  }

  return { status: res.status, data: data as T };
}

export interface CartItemInput {
  product_id: string;
  qty: number;
  lamination: boolean;
}

export interface PricedCart {
  items: CartItemInput[];
  delivery: number;
  subtotal: number;
  total: number;
  description: string;
}

/**
 * Validates cart items and prices them from public.products on the server so
 * the mobile app can never tamper with the amount sent to PayPal.
 */
export async function priceCartOnServer(
  admin: SupabaseClient,
  rawItems: unknown,
  rawDelivery: unknown,
): Promise<PricedCart> {
  if (!Array.isArray(rawItems) || rawItems.length === 0 || rawItems.length > 50) {
    throw new HttpError('Cart is empty or has too many items (max 50).', 400, 'INVALID_CART');
  }

  const delivery = Number(rawDelivery ?? 0);
  if (delivery !== 0 && delivery !== 15) {
    throw new HttpError('Invalid delivery fee. Expected RM 0 or RM 15.', 400, 'INVALID_DELIVERY');
  }

  const items: CartItemInput[] = [];
  const productIds = new Set<string>();
  for (const entry of rawItems) {
    if (!entry || typeof entry !== 'object') {
      throw new HttpError('Invalid cart item.', 400, 'INVALID_CART');
    }
    const obj = entry as Record<string, unknown>;
    const productId = String(obj.product_id ?? '').trim();
    const qty = Number(obj.qty);
    const lamination = Boolean(obj.lamination);
    if (!productId || !Number.isInteger(qty) || qty <= 0 || qty > 100000) {
      throw new HttpError('Invalid product or quantity in cart.', 400, 'INVALID_CART');
    }
    items.push({ product_id: productId, qty, lamination });
    productIds.add(productId);
  }

  const { data: products, error } = await admin
    .from('products')
    .select('id, name, unit_price')
    .in('id', [...productIds]);

  if (error) {
    throw new HttpError('Could not load product prices from database.', 500, 'DB_ERROR');
  }

  const byId = new Map<string, { name: string; unitPrice: number }>();
  for (const row of products ?? []) {
    byId.set(String(row.id), {
      name: String(row.name),
      unitPrice: Number(row.unit_price),
    });
  }

  let subtotal = 0;
  let lastTitle = 'TrustFlow print order';
  for (const item of items) {
    const prod = byId.get(item.product_id);
    if (!prod) {
      throw new HttpError(`Product ${item.product_id} is no longer available.`, 400, 'UNKNOWN_PRODUCT');
    }
    subtotal += item.qty * (prod.unitPrice + (item.lamination ? LAMINATION_PER_PIECE : 0));
    lastTitle = `${prod.name} x ${item.qty}`;
  }

  const roundedSubtotal = Math.round(subtotal * 100) / 100;
  const roundedTotal = Math.round((roundedSubtotal + delivery) * 100) / 100;
  if (roundedTotal <= 0) {
    throw new HttpError('Order total must be above RM 0.00.', 400, 'INVALID_TOTAL');
  }

  const description =
    items.length === 1 ? `TrustFlow · ${lastTitle}` : `TrustFlow · ${items.length} print items`;

  return {
    items,
    delivery,
    subtotal: roundedSubtotal,
    total: roundedTotal,
    description: description.slice(0, 127),
  };
}

export function findApproveLink(links: unknown): string | null {
  if (!Array.isArray(links)) return null;
  for (const rel of ['payer-action', 'approve']) {
    const match = links.find(
      (l) => l && typeof l === 'object' && (l as Record<string, unknown>).rel === rel,
    ) as Record<string, unknown> | undefined;
    if (match?.href) return String(match.href);
  }
  return null;
}

export function handleError(err: unknown): Response {
  if (err instanceof HttpError) {
    return jsonResponse({ error: err.message, code: err.code }, err.status);
  }
  console.error('Unhandled PayPal Edge Function error:', err);
  return jsonResponse({ error: 'Unexpected payment server error. Please try again.', code: 'INTERNAL_ERROR' }, 500);
}
