// Supabase Edge Function: paypal-return
//
// PayPal requires https:// URLs for return_url and cancel_url.
// After the customer approves or cancels in PayPal Sandbox:
// - On Android / iOS browsers: issues a 302 redirect to
//   trustflow://paypal/return?... so the phone switches straight back to
//   TrustFlow (where the approval sheet automatically completes capture/sync).
// - On desktop / web browsers: displays a clean plain-text message telling the
//   user to close the tab and return to TrustFlow (Supabase rewrites text/html
//   to text/plain on *.supabase.co, so plain text avoids showing raw HTML).

const MOBILE_UA = /Android|iPhone|iPad|iPod|Mobile/i;

Deno.serve((req: Request) => {
  const url = new URL(req.url);
  const flow = url.searchParams.get('flow') === 'subscription' ? 'subscription' : 'checkout';
  const status = url.searchParams.get('status') === 'cancelled' ? 'cancelled' : 'approved';
  const token = (url.searchParams.get('token') ?? '').replace(/[^A-Za-z0-9_-]/g, '');
  const subscriptionId = (url.searchParams.get('subscription_id') ?? '').replace(/[^A-Za-z0-9_-]/g, '');

  const userAgent = req.headers.get('user-agent') ?? '';
  if (MOBILE_UA.test(userAgent)) {
    const params = new URLSearchParams({ flow, status });
    if (token) params.set('token', token);
    if (subscriptionId) params.set('subscription_id', subscriptionId);
    const deepLink = `trustflow://paypal/return?${params.toString()}`;
    return new Response(null, {
      status: 302,
      headers: {
        Location: deepLink,
        'Cache-Control': 'no-store',
      },
    });
  }

  const label = flow === 'subscription' ? 'Shop Pro subscription' : 'PayPal Sandbox payment';
  const message =
    status === 'approved'
      ? `TrustFlow — ${label} approved!\n\nYou can close this browser tab and return to TrustFlow to finish.`
      : `TrustFlow — ${label} cancelled.\n\nNo money was charged. You can close this tab and return to TrustFlow.`;

  return new Response(message, {
    status: 200,
    headers: {
      'Content-Type': 'text/plain; charset=utf-8',
      'Cache-Control': 'no-store',
    },
  });
});
