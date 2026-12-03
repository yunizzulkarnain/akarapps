// AkarCash API (Cloudflare Worker "akarcash-api", D1 binding "DB").
//
// Settings (Worker variables):
//   GOOGLE_CLIENT_IDS  comma-separated OAuth client IDs whose Google sign-in
//                      tokens are accepted (the "Web" client ID).
//   ALLOWED_EMAILS     comma-separated Google emails allowed to use AkarCash.
//
// Endpoints (all JSON):
//   GET  /health
//   POST /auth/google   {idToken, device}  -> {token, email}
//   POST /auth/logout                       (Authorization: Bearer <token>)
//   POST /sync/push     {items:[{kind,id,updated,deleted,data}]} -> {saved}
//   GET  /sync/pull?since=N                -> {items, last, more}
//   GET  /meta                              -> {key: value, ...}
//   PUT  /meta          {key, value}
//   PUT  /files/<name>  body = encrypted receipt bytes (max 20 MB)
//   GET  /files/<name>  -> the encrypted bytes
//   DELETE /files/<name>
//
// Receipts live in the R2 bucket "akarcash-receipts" (binding RECEIPTS)
// under "<user>/<name>". They are encrypted on the phone with the notes
// key, so R2 only ever holds unreadable bytes.
//
// Sync rule: newest "updated" wins. Every saved change gets the next "seq"
// number, so a device asks "give me everything after seq N".

const MAX_PUSH = 500;
const PULL_PAGE = 1000;

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') return cors(new Response(null, { status: 204 }));
    try {
      return cors(await route(request, env));
    } catch (e) {
      const status = e instanceof HttpError ? e.status : 500;
      return cors(json({ error: e.message || 'error' }, status));
    }
  },
};

async function route(request, env) {
  const url = new URL(request.url);
  const path = url.pathname;
  const method = request.method;

  if (path === '/health') return json({ ok: true });
  if (path === '/auth/google' && method === 'POST') return login(request, env);

  // Everything below needs a logged-in device.
  const auth = await session(request, env);
  const user = auth.user;

  if (path === '/auth/logout' && method === 'POST') {
    await env.DB.prepare('DELETE FROM sessions WHERE token_hash = ?').bind(auth.hash).run();
    return json({ ok: true });
  }

  // Crash reports from the app (our own small Crashlytics).
  if (path === '/crash' && method === 'POST') {
    const body = await request.json();
    const reports = Array.isArray(body.reports) ? body.reports.slice(0, 30) : [];
    const now = Date.now();
    const stmt = env.DB.prepare(
      'INSERT INTO crashes (user, time, kind, version, device, text, received) VALUES (?, ?, ?, ?, ?, ?, ?)',
    );
    const batch = reports
      .filter((r) => r && typeof r.text === 'string')
      .map((r) => stmt.bind(
        user,
        Number.isInteger(r.time) ? r.time : now,
        String(r.kind || 'unknown').slice(0, 40),
        String(r.version || '').slice(0, 40),
        String(r.device || '').slice(0, 100),
        r.text.slice(0, 30000),
        now,
      ));
    // Keep 90 days.
    batch.push(env.DB.prepare('DELETE FROM crashes WHERE received < ?').bind(now - 90 * 86400000));
    await env.DB.batch(batch);
    return json({ ok: true, saved: batch.length - 1 });
  }

  if (path === '/sync/push' && method === 'POST') {
    const body = await request.json();
    const items = Array.isArray(body.items) ? body.items : [];
    if (items.length > MAX_PUSH) throw new HttpError(413, `max ${MAX_PUSH} items per push`);
    const stmt = env.DB.prepare(
      `INSERT INTO items (user, kind, id, updated, deleted, data, seq)
       VALUES (?1, ?2, ?3, ?4, ?5, ?6,
               (SELECT COALESCE(MAX(seq), 0) + 1 FROM items WHERE user = ?1))
       ON CONFLICT (user, kind, id) DO UPDATE SET
         updated = excluded.updated, deleted = excluded.deleted,
         data = excluded.data, seq = excluded.seq
       WHERE excluded.updated >= items.updated`,
    );
    const batch = [];
    for (const it of items) {
      if (!['account', 'category', 'entry', 'bill'].includes(it.kind)) throw new HttpError(400, 'bad kind');
      if (typeof it.id !== 'string' || !Number.isInteger(it.updated) || typeof it.data !== 'string') {
        throw new HttpError(400, 'bad item');
      }
      batch.push(stmt.bind(user, it.kind, it.id, it.updated, it.deleted ? 1 : 0, it.data));
    }
    if (batch.length) await env.DB.batch(batch); // one transaction
    return json({ saved: batch.length });
  }

  if (path === '/sync/pull' && method === 'GET') {
    const since = parseInt(url.searchParams.get('since') || '0', 10) || 0;
    const { results } = await env.DB.prepare(
      `SELECT kind, id, updated, deleted, data, seq FROM items
       WHERE user = ? AND seq > ? ORDER BY seq LIMIT ?`,
    ).bind(user, since, PULL_PAGE + 1).all();
    const more = results.length > PULL_PAGE;
    const items = results.slice(0, PULL_PAGE);
    const last = items.length ? items[items.length - 1].seq : since;
    return json({ items, last, more });
  }

  if (path.startsWith('/files/')) {
    const name = decodeURIComponent(path.slice('/files/'.length));
    // Our file names: "<entry id>_<time>_<original name>"; keep them simple.
    if (!/^[A-Za-z0-9._ ()-]{1,200}$/.test(name)) throw new HttpError(400, 'bad file name');
    const key = `${user}/${name}`;
    if (method === 'PUT') {
      const size = parseInt(request.headers.get('content-length') || '0', 10);
      if (size > 20 * 1024 * 1024) throw new HttpError(413, 'file too big (20 MB max)');
      await env.RECEIPTS.put(key, request.body, {
        httpMetadata: { contentType: 'application/octet-stream' },
      });
      return json({ ok: true });
    }
    if (method === 'GET') {
      const obj = await env.RECEIPTS.get(key);
      if (!obj) throw new HttpError(404, 'no such file');
      return new Response(obj.body, {
        headers: { 'content-type': 'application/octet-stream' },
      });
    }
    if (method === 'DELETE') {
      await env.RECEIPTS.delete(key);
      return json({ ok: true });
    }
  }

  if (path === '/meta' && method === 'GET') {
    const { results } = await env.DB.prepare('SELECT key, value FROM meta WHERE user = ?').bind(user).all();
    return json(Object.fromEntries(results.map((r) => [r.key, r.value])));
  }

  if (path === '/meta' && method === 'PUT') {
    const { key, value } = await request.json();
    if (typeof key !== 'string' || typeof value !== 'string') throw new HttpError(400, 'bad meta');
    await env.DB.prepare(
      'INSERT INTO meta (user, key, value) VALUES (?, ?, ?) ON CONFLICT (user, key) DO UPDATE SET value = excluded.value',
    ).bind(user, key, value).run();
    return json({ ok: true });
  }

  throw new HttpError(404, 'not found');
}

// ---- Login with Google ----

// Checks the Google sign-in token, then gives the device its own long-lived
// token (only the hash is stored).
async function login(request, env) {
  const { idToken, device } = await request.json();
  const claims = await verifyGoogleToken(idToken, env);
  const email = String(claims.email).toLowerCase();
  const allowed = list(env.ALLOWED_EMAILS).map((x) => x.toLowerCase());
  if (!allowed.includes(email)) throw new HttpError(403, 'this Google account is not allowed');

  const token = hex(crypto.getRandomValues(new Uint8Array(32)));
  await env.DB.prepare('INSERT INTO sessions (token_hash, user, device, created) VALUES (?, ?, ?, ?)')
    .bind(await sha256(token), email, String(device || '').slice(0, 100), Date.now())
    .run();
  return json({ token, email });
}

async function session(request, env) {
  const header = request.headers.get('Authorization') || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : '';
  if (!token) throw new HttpError(401, 'not logged in');
  const hash = await sha256(token);
  const row = await env.DB.prepare('SELECT user FROM sessions WHERE token_hash = ?').bind(hash).first();
  if (!row) throw new HttpError(401, 'not logged in');
  return { user: row.user, hash };
}

let jwksCache = null; // Google's public keys, kept while this Worker instance lives

async function verifyGoogleToken(idToken, env) {
  if (typeof idToken !== 'string') throw new HttpError(400, 'missing idToken');
  const [h, p, s] = idToken.split('.');
  if (!s) throw new HttpError(401, 'bad token');
  let header, claims;
  try {
    header = JSON.parse(b64urlText(h));
    claims = JSON.parse(b64urlText(p));
  } catch {
    throw new HttpError(401, 'bad token');
  }
  if (header.alg !== 'RS256') throw new HttpError(401, 'bad token');

  if (!jwksCache || jwksCache.expires < Date.now()) {
    const res = await fetch('https://www.googleapis.com/oauth2/v3/certs');
    jwksCache = { keys: (await res.json()).keys, expires: Date.now() + 3600_000 };
  }
  const jwk = jwksCache.keys.find((k) => k.kid === header.kid);
  if (!jwk) throw new HttpError(401, 'unknown key');
  const key = await crypto.subtle.importKey(
    'jwk', jwk, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify'],
  );
  const ok = await crypto.subtle.verify(
    'RSASSA-PKCS1-v1_5', key, b64urlBytes(s), new TextEncoder().encode(`${h}.${p}`),
  ).catch(() => false);
  if (!ok) throw new HttpError(401, 'bad signature');

  const now = Date.now() / 1000;
  if (!['accounts.google.com', 'https://accounts.google.com'].includes(claims.iss)) throw new HttpError(401, 'bad issuer');
  if (!list(env.GOOGLE_CLIENT_IDS).includes(claims.aud)) throw new HttpError(401, 'wrong app');
  if (!(claims.exp > now)) throw new HttpError(401, 'token expired');
  if (claims.email_verified !== true) throw new HttpError(401, 'email not verified');
  return claims;
}

// ---- Small helpers ----

class HttpError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status, headers: { 'content-type': 'application/json' },
  });
}

// The web view (later) runs on another address, so allow cross-site calls.
// Safe: access needs the Bearer token, there are no cookies.
function cors(res) {
  const h = new Headers(res.headers);
  h.set('Access-Control-Allow-Origin', '*');
  h.set('Access-Control-Allow-Headers', 'Authorization, Content-Type');
  h.set('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
  return new Response(res.body, { status: res.status, headers: h });
}

function list(v) {
  return String(v || '').split(',').map((x) => x.trim()).filter(Boolean);
}

function b64urlBytes(s) {
  const b = atob(s.replace(/-/g, '+').replace(/_/g, '/').padEnd(Math.ceil(s.length / 4) * 4, '='));
  return Uint8Array.from(b, (c) => c.charCodeAt(0));
}
function b64urlText(s) { return new TextDecoder().decode(b64urlBytes(s)); }
function hex(bytes) { return [...bytes].map((b) => b.toString(16).padStart(2, '0')).join(''); }
async function sha256(text) {
  return hex(new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text))));
}
