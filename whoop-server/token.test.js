import assert from 'node:assert/strict';
import { afterEach, beforeEach, test } from 'node:test';
import { GET } from './api/callback.js';
import { POST } from './api/token.js';

const post = (body) => POST(new Request('https://x.test/api/token', { method: 'POST', body }));
const realFetch = globalThis.fetch;
let sent;
beforeEach(() => {
  Object.assign(process.env, { WHOOP_CLIENT_ID: 'id', WHOOP_CLIENT_SECRET: 'test-secret', WHOOP_REDIRECT_URI: 'https://x.test/api/callback' });
  globalThis.fetch = async (url, init) => {
    sent = Object.fromEntries(init.body);
    return Response.json({ access_token: 'a', refresh_token: 'r', expires_in: 3600, scope: 'offline' });
  };
});
afterEach(() => { globalThis.fetch = realFetch; });

test('exchanges a code and never returns the secret', async () => {
  const r = await post(JSON.stringify({ code: 'c' }));
  assert.deepEqual(sent, { client_id: 'id', client_secret: 'test-secret', grant_type: 'authorization_code', code: 'c', redirect_uri: 'https://x.test/api/callback' });
  assert.deepEqual(await r.json(), { access_token: 'a', refresh_token: 'r', expires_in: 3600 });
});
test('refreshes', async () => {
  await post(JSON.stringify({ refresh_token: 'old' }));
  assert.equal(sent.grant_type, 'refresh_token');
  assert.equal(sent.refresh_token, 'old');
});
test('rejects bad input and passes on refusals', async () => {
  assert.equal((await post('nope')).status, 400);
  assert.equal((await post('{}')).status, 400);
  assert.equal((await post('null')).status, 400);
  globalThis.fetch = async () => new Response('{}', { status: 400 });
  assert.equal((await post(JSON.stringify({ code: 'c' }))).status, 401);
  delete process.env.WHOOP_CLIENT_SECRET;
  assert.equal((await post(JSON.stringify({ code: 'c' }))).status, 500);
});
test('callback only forwards the sign-in values', () => {
  const r = GET(new Request('https://x.test/api/callback?code=a%26b&state=s&other=1'));
  assert.equal(r.headers.get('Location'), 'headroom://whoop?code=a%26b&state=s');
});
