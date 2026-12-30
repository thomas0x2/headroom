// Adds the client secret to the app's token requests, because WHOOP doesn't allow the secret inside an app.
// Nothing is stored or logged here.
const TOKEN_URL = 'https://api.prod.whoop.com/oauth/oauth2/token';

const reply = (status, body) => Response.json(body, { status, headers: { 'Cache-Control': 'no-store' } });

export async function POST(request) {
  const { WHOOP_CLIENT_ID: id, WHOOP_CLIENT_SECRET: secret, WHOOP_REDIRECT_URI: redirect } = process.env;
  if (!id || !secret || !redirect) return reply(500, { error: 'not_configured' });

  let input;
  try { input = await request.json(); } catch { return reply(400, { error: 'invalid_request' }); }
  const form = new URLSearchParams({ client_id: id, client_secret: secret });
  if (typeof input?.code === 'string') {
    form.set('grant_type', 'authorization_code');
    form.set('code', input.code);
    form.set('redirect_uri', redirect);
  } else if (typeof input?.refresh_token === 'string') {
    form.set('grant_type', 'refresh_token');
    form.set('refresh_token', input.refresh_token);
    form.set('scope', 'offline');
  } else {
    return reply(400, { error: 'invalid_request' });
  }

  let answer;
  try { answer = await fetch(TOKEN_URL, { method: 'POST', body: form }); } catch { return reply(502, { error: 'whoop_unreachable' }); }
  if (!answer.ok) return reply(answer.status < 500 ? 401 : 502, { error: 'whoop_refused' });
  const { access_token, refresh_token, expires_in } = await answer.json();
  return reply(200, { access_token, refresh_token, expires_in });
}
