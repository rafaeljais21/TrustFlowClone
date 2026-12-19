import { createClient, type SupabaseClient, type User } from 'jsr:@supabase/supabase-js@2';

export const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

export function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json; charset=utf-8' },
  });
}

export function getAdminClient(): SupabaseClient {
  const supabaseUrl = (Deno.env.get('SUPABASE_URL') ?? '').trim();
  const serviceRoleKey = (Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '').trim();
  if (!supabaseUrl || !serviceRoleKey) {
    throw new Error('Missing SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY in Edge Function environment.');
  }
  return createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

/**
 * Verifies the caller's Supabase session JWT explicitly using the admin client.
 * Works with both legacy HS256 and new asymmetric ES256 tokens.
 */
export async function requireUser(req: Request): Promise<{ user: User | null; adminClient: SupabaseClient }> {
  const adminClient = getAdminClient();
  const authHeader = req.headers.get('Authorization') ?? '';
  const token = authHeader.replace(/^Bearer\s+/i, '').trim();
  if (!token) {
    return { user: null, adminClient };
  }
  const { data, error } = await adminClient.auth.getUser(token);
  if (error || !data.user) {
    return { user: null, adminClient };
  }
  return { user: data.user, adminClient };
}

export function paypalBaseUrl(): string {
  return (Deno.env.get('PAYPAL_BASE_URL') ?? 'https://api-m.sandbox.paypal.com').replace(/\/+$/, '');
}

export function paypalCurrencyConfig(): { currency: string; myrAmountToCharge: (myr: number) => string } {
  const currency = (Deno.env.get('PAYPAL_CURRENCY') ?? 'MYR').trim().toUpperCase();
  const rate = Number(Deno.env.get('PAYPAL_MYR_TO_USD') ?? '0.22');
  return {
    currency,
    myrAmountToCharge: (myr: number) => {
      const val = currency === 'MYR' ? myr : myr * (Number.isFinite(rate) && rate > 0 ? rate : 0.22);
      return Math.max(0.01, val).toFixed(2);
    },
  };
}

export async function getPayPalAccessToken(): Promise<string> {
  const clientId = (Deno.env.get('PAYPAL_CLIENT_ID') ?? '').trim();
  const clientSecret = (Deno.env.get('PAYPAL_CLIENT_SECRET') ?? '').trim();
  if (!clientId || !clientSecret) {
    throw new Error(
      'PayPal Sandbox credentials are not set yet. Add PAYPAL_CLIENT_ID and PAYPAL_CLIENT_SECRET in Supabase Secrets.',
    );
  }

  const auth = btoa(`${clientId}:${clientSecret}`);
  const res = await fetch(`${paypalBaseUrl()}/v1/oauth2/token`, {
    method: 'POST',
    headers: {
      Authorization: `Basic ${auth}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: 'grant_type=client_credentials',
  });

  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data.access_token) {
    throw new Error(
      `PayPal authentication failed: ${data.error_description ?? data.error ?? res.status}. Check PAYPAL_CLIENT_ID and PAYPAL_CLIENT_SECRET.`,
    );
  }
  return data.access_token as string;
}

export function findApproveLink(links: unknown): string | null {
  if (!Array.isArray(links)) return null;
  for (const rel of ['payer-action', 'approve']) {
    const match = links.find(
      (l) => l && typeof l === 'object' && (l as Record<string, unknown>).rel === rel,
    ) as Record<string, unknown> | undefined;
    if (typeof match?.href === 'string' && match.href.length > 0) {
      return match.href;
    }
  }
  return null;
}

export function formatPayPalError(ppData: Record<string, unknown>, fallback: string, currency: string): string {
  const details = Array.isArray(ppData.details) ? (ppData.details as Array<Record<string, unknown>>) : [];
  const issue = String(details[0]?.issue ?? ppData.name ?? '');
  const description = String(details[0]?.description ?? ppData.message ?? fallback);
  if (issue === 'CURRENCY_NOT_SUPPORTED' || issue === 'UNSUPPORTED_PAYEE_CURRENCY') {
    return (
      `Your PayPal Sandbox Business account does not support ${currency}. ` +
      'Create a Malaysia (MY) Sandbox Business & Personal account in PayPal Developer Dashboard, or set Supabase secret PAYPAL_CURRENCY=USD.'
    );
  }
  return issue ? `${issue}: ${description}` : description;
}
