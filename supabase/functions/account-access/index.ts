// JavaScript-compatible entrypoint: exercised by Node tests and deployed by Deno.
// @ts-nocheck
const ORIGIN = 'https://copa-pro.leckoo06.workers.dev';
const HOSTNAME = 'copa-pro.leckoo06.workers.dev';
const SITEVERIFY = 'https://challenges.cloudflare.com/turnstile/v0/siteverify';

export function createHandler({env, fetcher = fetch}) {
  return async request => {
    const origin = request.headers.get('origin');
    const headers = {
      'Content-Type': 'application/json', 'Cache-Control': 'no-store',
      'Vary': 'Origin', 'X-Content-Type-Options': 'nosniff',
      ...(origin === ORIGIN ? {'Access-Control-Allow-Origin': ORIGIN,
        'Access-Control-Allow-Headers': 'content-type, apikey, authorization, x-client-info',
        'Access-Control-Allow-Methods': 'POST, OPTIONS'} : {})
    };
    const reply = (status, body) => new Response(JSON.stringify(body), {status, headers});
    // CORS is not authentication. Every POST must also pass Siteverify.
    if (origin !== ORIGIN) return reply(403, {error: 'origin_denied'});
    if (request.method === 'OPTIONS') return new Response(null, {status: 204, headers});
    if (request.method !== 'POST') return reply(405, {error: 'method_not_allowed'});
    if (!/^application\/json(?:;|$)/i.test(request.headers.get('content-type') || ''))
      return reply(415, {error: 'invalid_request'});
    const secret = env('TURNSTILE_SECRET_KEY');
    const url = env('SUPABASE_URL');
    const serviceKey = env('SUPABASE_SERVICE_ROLE_KEY');
    if (!secret || !url || !serviceKey) return reply(503, {error: 'temporarily_unavailable'});

    let body;
    try {
      // Bound the actual streamed body, not just the caller-controlled length header.
      const reader = request.body?.getReader();
      if (!reader) return reply(400, {error: 'invalid_request'});
      let size = 0, chunks = [];
      while (true) {
        const {done, value} = await reader.read();
        if (done) break;
        size += value.byteLength;
        if (size > 8192) { await reader.cancel(); return reply(413, {error: 'invalid_request'}); }
        chunks.push(value);
      }
      const bytes = new Uint8Array(size); let offset = 0;
      for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.length; }
      body = JSON.parse(new TextDecoder().decode(bytes));
    } catch { return reply(400, {error: 'invalid_request'}); }
    if (!body || !['register', 'recover'].includes(body.action) ||
        typeof body.nick !== 'string' || !/^[a-z0-9_]{3,16}$/i.test(body.nick) ||
        typeof body.password !== 'string' || body.password.length < 8 || body.password.length > 40 ||
        new TextEncoder().encode(body.password).length > 72 ||
        typeof body.token !== 'string' || !body.token.length || body.token.length > 2048 ||
        (body.action === 'recover' && (typeof body.code !== 'string' || !/^[a-f0-9]{4}(?:-[a-f0-9]{4}){3}$/i.test(body.code))))
      return reply(400, {error: 'invalid_request'});

    try {
      const verification = await fetcher(SITEVERIFY, {
        method: 'POST', headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({secret, response: body.token}), signal: AbortSignal.timeout(10000)
      });
      if (!verification.ok) return reply(503, {error: 'temporarily_unavailable'});
      const verdict = await verification.json();
      if (verdict.success !== true || verdict.hostname !== HOSTNAME || verdict.action !== body.action)
        return reply(403, {error: 'verification_failed'});
      const rpc = async (name, args) => {
        const result = await fetcher(`${url}/rest/v1/rpc/${name}`, {
          method: 'POST', headers: {'Content-Type': 'application/json',
            apikey: serviceKey, Authorization: `Bearer ${serviceKey}`},
          body: JSON.stringify(args), signal: AbortSignal.timeout(15000)
        });
        return {ok: result.ok, data: await result.json()};
      };
      // Separate HTTP transaction: a later invalid recovery code cannot roll this back.
      const limit = await rpc('consume_account_access_attempt', {p_action: body.action, p_nick: body.nick.toLowerCase()});
      if (!limit.ok) return reply(503, {error: 'temporarily_unavailable'});
      if (limit.data !== true) return reply(429, {error: 'rate_limited'});
      const name = body.action === 'register' ? 'register_with_recovery' : 'reset_password_with_recovery';
      const args = body.action === 'register'
        ? {p_nick: body.nick, p_pass: body.password}
        : {p_nick: body.nick, p_code: body.code.toUpperCase(), p_new_pass: body.password};
      const result = await rpc(name, args);
      if (!result.ok) {
        const message = String(result.data?.message || '');
        if (body.action === 'recover') return reply(400, {error: 'recovery_invalid'});
        const error = /nick_existe|duplicate/i.test(message) ? 'nick_exists'
          : /nick_bloqueado/.test(message) ? 'nick_blocked' : 'registration_failed';
        return reply(400, {error});
      }
      if (typeof result.data !== 'string' || !/^[A-F0-9]{4}(?:-[A-F0-9]{4}){3}$/.test(result.data))
        return reply(503, {error: 'temporarily_unavailable'});
      return reply(200, {recoveryCode: result.data});
    } catch {
      // Never log tokens, passwords, recovery codes, service keys, or database errors.
      return reply(503, {error: 'temporarily_unavailable'});
    }
  };
}

if (typeof Deno !== 'undefined') Deno.serve(createHandler({env: name => Deno.env.get(name)}));
