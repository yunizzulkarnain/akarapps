// AkarKeluarga API (Cloudflare Worker "akarkeluarga-api", D1 binding "DB").
//
// Any Google account can sign in, but sees only the family trees it owns
// or was invited to (by email). Owners and invited editors can all add and
// change people; only the owner invites or removes members.
//
// Settings (Worker variables):
//   GOOGLE_CLIENT_IDS  comma-separated OAuth client IDs whose Google sign-in
//                      tokens are accepted (the "Web" client ID).
//
// Endpoints (all JSON, all but /health and /auth/google need
// "Authorization: Bearer <token>"):
//   GET    /health
//   POST   /auth/google              {idToken, device} -> {token, email}
//   POST   /auth/logout
//   GET    /trees                    -> {trees:[{id, name, role, owner}]}
//   POST   /trees                    {name} -> {id}
//   PUT    /trees/:id                {name}            (owner)
//   GET    /trees/:id/members        -> {members:[{email, role}]}
//   POST   /trees/:id/members        {email}           (owner) invite as editor
//   DELETE /trees/:id/members/:email                   (owner, or yourself to leave)
//   POST   /trees/:id/push           {items:[{kind,id,updated,deleted,data}]}
//   GET    /trees/:id/pull?since=N   -> {items, last, more}
//   POST   /trees/:id/photos         (body: the JPEG/PNG/WebP image) -> {url}
//   GET    /p/:tree/:file            the photo (public, cached; the name is
//                                    random so it cannot be guessed)
//
// Photos are kept in the R2 bucket "akarkeluarga-photos" (binding PHOTOS)
// and served through this Worker with Cloudflare's cache in front.
//
// Sync rule: newest "updated" wins. Every saved change gets the next "seq"
// number in its tree, so a device asks "what changed after seq N?".

const MAX_PUSH = 500;
const PULL_PAGE = 1000;
const MAX_OWNED_TREES = 5;
const KINDS = ['person', 'couple'];
const MAX_PHOTO = 2 * 1024 * 1024; // the app shrinks photos well below this
const PHOTO_TYPES = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' };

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
  const parts = url.pathname.split('/').filter(Boolean).map(decodeURIComponent);
  const method = request.method;

  if (url.pathname === '/health') return json({ ok: true });
  if (parts[0] === 'p' && parts.length === 3 && method === 'GET') return photo(request, env, parts);
  if (url.pathname === '/auth/google' && method === 'POST') return login(request, env);

  const auth = await session(request, env);
  const user = auth.user;

  if (url.pathname === '/auth/logout' && method === 'POST') {
    await env.DB.prepare('DELETE FROM sessions WHERE token_hash = ?').bind(auth.hash).run();
    return json({ ok: true });
  }

  if (parts[0] !== 'trees') throw new HttpError(404, 'not found');

  // /trees
  if (parts.length === 1 && method === 'GET') {
    const { results } = await env.DB.prepare(
      `SELECT t.id, t.name, t.owner, m.role FROM members m JOIN trees t ON t.id = m.tree
       WHERE m.email = ? ORDER BY t.created`,
    ).bind(user).all();
    return json({ trees: results });
  }
  if (parts.length === 1 && method === 'POST') {
    const name = cleanName((await request.json()).name);
    const owned = await env.DB.prepare('SELECT COUNT(*) AS n FROM trees WHERE owner = ?').bind(user).first();
    if (owned.n >= MAX_OWNED_TREES) throw new HttpError(400, `max ${MAX_OWNED_TREES} trees`);
    const id = hex(crypto.getRandomValues(new Uint8Array(12)));
    const now = Date.now();
    await env.DB.batch([
      env.DB.prepare('INSERT INTO trees (id, name, owner, created) VALUES (?, ?, ?, ?)').bind(id, name, user, now),
      env.DB.prepare('INSERT INTO members (tree, email, role, added) VALUES (?, ?, ?, ?)').bind(id, user, 'owner', now),
    ]);
    return json({ id });
  }

  const tree = parts[1];
  const role = await roleIn(env, tree, user); // throws 403 if not a member

  // /trees/:id
  if (parts.length === 2 && method === 'PUT') {
    if (role !== 'owner') throw new HttpError(403, 'only the owner can rename');
    const name = cleanName((await request.json()).name);
    await env.DB.prepare('UPDATE trees SET name = ? WHERE id = ?').bind(name, tree).run();
    return json({ ok: true });
  }

  // /trees/:id/members[/:email]
  if (parts[2] === 'members') {
    if (parts.length === 3 && method === 'GET') {
      const { results } = await env.DB.prepare(
        'SELECT email, role FROM members WHERE tree = ? ORDER BY added',
      ).bind(tree).all();
      return json({ members: results });
    }
    if (parts.length === 3 && method === 'POST') {
      if (role !== 'owner') throw new HttpError(403, 'only the owner can invite');
      const email = String((await request.json()).email || '').trim().toLowerCase();
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) throw new HttpError(400, 'bad email');
      await env.DB.prepare(
        `INSERT INTO members (tree, email, role, added) VALUES (?, ?, 'editor', ?)
         ON CONFLICT (tree, email) DO NOTHING`,
      ).bind(tree, email, Date.now()).run();
      return json({ ok: true });
    }
    if (parts.length === 4 && method === 'DELETE') {
      const email = parts[3].toLowerCase();
      if (role !== 'owner' && email !== user) throw new HttpError(403, 'only the owner can remove');
      if (email === (await env.DB.prepare('SELECT owner FROM trees WHERE id = ?').bind(tree).first()).owner) {
        throw new HttpError(400, 'the owner cannot be removed');
      }
      await env.DB.prepare('DELETE FROM members WHERE tree = ? AND email = ?').bind(tree, email).run();
      return json({ ok: true });
    }
  }

  // /trees/:id/push
  if (parts[2] === 'push' && method === 'POST') {
    const body = await request.json();
    const items = Array.isArray(body.items) ? body.items : [];
    if (items.length > MAX_PUSH) throw new HttpError(413, `max ${MAX_PUSH} items per push`);
    const stmt = env.DB.prepare(
      `INSERT INTO items (tree, kind, id, updated, deleted, by, data, seq)
       VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7,
               (SELECT COALESCE(MAX(seq), 0) + 1 FROM items WHERE tree = ?1))
       ON CONFLICT (tree, kind, id) DO UPDATE SET
         updated = excluded.updated, deleted = excluded.deleted, by = excluded.by,
         data = excluded.data, seq = excluded.seq
       WHERE excluded.updated >= items.updated`,
    );
    const batch = [];
    for (const it of items) {
      if (!KINDS.includes(it.kind)) throw new HttpError(400, 'bad kind');
      if (typeof it.id !== 'string' || !Number.isInteger(it.updated) || typeof it.data !== 'string') {
        throw new HttpError(400, 'bad item');
      }
      if (it.data.length > 20000) throw new HttpError(413, 'item too big');
      batch.push(stmt.bind(tree, it.kind, it.id, it.updated, it.deleted ? 1 : 0, user, it.data));
    }
    if (batch.length) await env.DB.batch(batch); // one transaction
    return json({ saved: batch.length });
  }

  // /trees/:id/photos
  if (parts[2] === 'photos' && parts.length === 3 && method === 'POST') {
    const type = (request.headers.get('content-type') || '').split(';')[0];
    const ext = PHOTO_TYPES[type];
    if (!ext) throw new HttpError(415, 'photo must be JPEG, PNG or WebP');
    const body = await request.arrayBuffer();
    if (body.byteLength > MAX_PHOTO) throw new HttpError(413, 'photo too big');
    const file = `${hex(crypto.getRandomValues(new Uint8Array(16)))}.${ext}`;
    await env.PHOTOS.put(`${tree}/${file}`, body, {
      httpMetadata: { contentType: type },
      customMetadata: { by: user },
    });
    return json({ url: `${url.origin}/p/${tree}/${file}` });
  }

  // /trees/:id/pull
  if (parts[2] === 'pull' && method === 'GET') {
    const since = parseInt(url.searchParams.get('since') || '0', 10) || 0;
    const { results } = await env.DB.prepare(
      `SELECT kind, id, updated, deleted, by, data, seq FROM items
       WHERE tree = ? AND seq > ? ORDER BY seq LIMIT ?`,
    ).bind(tree, since, PULL_PAGE + 1).all();
    const more = results.length > PULL_PAGE;
    const page = results.slice(0, PULL_PAGE);
    const last = page.length ? page[page.length - 1].seq : since;
    return json({ items: page, last, more });
  }

  throw new HttpError(404, 'not found');
}

// A photo from R2, through Cloudflare's edge cache. Files never change
// (a new photo gets a new name), so they can be cached for a year.
async function photo(request, env, parts) {
  const cache = caches.default;
  const hit = await cache.match(request);
  if (hit) return hit;
  const [, tree, file] = parts;
  if (!/^[0-9a-f]{32}\.(jpg|png|webp)$/.test(file) || !/^[0-9a-f]{24}$/.test(tree)) {
    throw new HttpError(404, 'not found');
  }
  const obj = await env.PHOTOS.get(`${tree}/${file}`);
  if (!obj) throw new HttpError(404, 'not found');
  const res = new Response(obj.body, {
    headers: {
      'content-type': obj.httpMetadata?.contentType || 'image/jpeg',
      'cache-control': 'public, max-age=31536000, immutable',
      'access-control-allow-origin': '*',
    },
  });
  await cache.put(request, res.clone());
  return res;
}

async function roleIn(env, tree, user) {
  const row = await env.DB.prepare('SELECT role FROM members WHERE tree = ? AND email = ?')
    .bind(tree || '', user).first();
  if (!row) throw new HttpError(403, 'not a member of this tree');
  return row.role;
}

function cleanName(v) {
  const name = String(v || '').trim().slice(0, 80);
  if (!name) throw new HttpError(400, 'name needed');
  return name;
}

// ---- Login with Google (any verified Google account) ----

async function login(request, env) {
  const { idToken, device } = await request.json();
  const claims = await verifyGoogleToken(idToken, env);
  const email = String(claims.email).toLowerCase();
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

// The web version runs on another address, so allow cross-site calls.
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
