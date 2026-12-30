// WHOOP sends the browser here after sign-in. This hands the one-time code back to the app.
export function GET(request) {
  const from = new URL(request.url).searchParams;
  const to = new URL('headroom://whoop');
  for (const key of ['code', 'state', 'error']) {
    if (from.has(key)) to.searchParams.set(key, from.get(key));
  }
  return new Response(null, { status: 302, headers: { Location: to.toString(), 'Cache-Control': 'no-store' } });
}
