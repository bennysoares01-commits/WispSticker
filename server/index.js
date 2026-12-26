// WispSticker servidor - Node puro, sem Firebase.
// Contas, pacotes publicados, curtidas, downloads e painel do dono.
const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const PORT = process.env.PORT || 8791;
const OWNER_EMAIL = (process.env.OWNER_EMAIL || 'benilsonmartins662@gmail.com').toLowerCase();
const OWNER_PASSWORD = process.env.OWNER_PASSWORD || '';
const DATA = path.join(__dirname, 'data.json');

let db = { users: [], tokens: {}, packs: [], stats: {}, likes: {} };
try { db = Object.assign(db, JSON.parse(fs.readFileSync(DATA, 'utf8'))); } catch (e) {}
function save() { fs.writeFileSync(DATA, JSON.stringify(db, null, 2)); }
function hash(pw, salt) { return crypto.scryptSync(pw, salt, 64).toString('hex'); }
function makeUser(email, pw) {
  const salt = crypto.randomBytes(16).toString('hex');
  return { email, salt, hash: hash(pw, salt), createdAt: Date.now() };
}
if (OWNER_PASSWORD && !db.users.find(u => u.email === OWNER_EMAIL)) {
  db.users.push(makeUser(OWNER_EMAIL, OWNER_PASSWORD)); save();
}
function tokenFor(email) {
  const t = crypto.randomBytes(32).toString('hex');
  db.tokens[crypto.createHash('sha256').update(t).digest('hex')] = email; save();
  return t;
}
function auth(req) {
  const h = req.headers.authorization || '';
  const t = h.replace('Bearer ', '');
  if (!t) return null;
  return db.tokens[crypto.createHash('sha256').update(t).digest('hex')] || null;
}
function send(res, code, obj) {
  res.writeHead(code, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify(obj));
}
function body(req) {
  return new Promise(resolve => {
    let d = '';
    req.on('data', c => { d += c; if (d.length > 12 * 1024 * 1024) req.destroy(); });
    req.on('end', () => { try { resolve(JSON.parse(d || '{}')); } catch (e) { resolve({}); } });
  });
}
function packView(p, email) {
  const st = db.stats[p.id] || { likes: 0, downloads: 0 };
  return Object.assign({}, p, {
    likes: st.likes, downloads: st.downloads,
    liked: !!(email && db.likes[p.id + '|' + email]),
  });
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  const p = url.pathname;
  const email = auth(req);
  try {
    if (p === '/api/info') return send(res, 200, { app: 'WispSticker', version: '0.2.3', packs: db.packs.length });
    if (p === '/api/register' && req.method === 'POST') {
      const b = await body(req);
      const em = String(b.email || '').trim().toLowerCase();
      if (!em.includes('@') || String(b.password || '').length < 4) return send(res, 400, { error: 'E-mail ou senha invalidos.' });
      if (em === OWNER_EMAIL) return send(res, 403, { error: 'Esse e-mail e do dono.' });
      if (db.users.find(u => u.email === em)) return send(res, 409, { error: 'Conta ja existe. Entra com sua senha.' });
      db.users.push(makeUser(em, b.password)); save();
      return send(res, 200, { token: tokenFor(em), email: em, isOwner: false });
    }
    if (p === '/api/login' && req.method === 'POST') {
      const b = await body(req);
      const em = String(b.email || '').trim().toLowerCase();
      const u = db.users.find(x => x.email === em);
      if (!u || hash(String(b.password || ''), u.salt) !== u.hash) return send(res, 401, { error: 'E-mail ou senha errados.' });
      return send(res, 200, { token: tokenFor(em), email: em, isOwner: em === OWNER_EMAIL });
    }
    if (p === '/api/packs' && req.method === 'GET') {
      const stats = {};
      for (const id of Object.keys(db.stats)) {
        stats[id] = {
          likes: db.stats[id].likes, downloads: db.stats[id].downloads,
          liked: !!(email && db.likes[id + '|' + email]),
        };
      }
      return send(res, 200, { packs: db.packs.map(x => packView(x, email)), stats });
    }
    const likeM = p.match(/^\/api\/packs\/([\w-]+)\/like$/);
    if (likeM && req.method === 'POST') {
      if (!email) return send(res, 401, { error: 'Entra na conta primeiro.' });
      const id = likeM[1];
      db.stats[id] = db.stats[id] || { likes: 0, downloads: 0 };
      const b = await body(req);
      const key = id + '|' + email;
      const want = typeof b.liked === 'boolean' ? b.liked : !db.likes[key];
      if (want && !db.likes[key]) { db.likes[key] = 1; db.stats[id].likes++; }
      if (!want && db.likes[key]) { delete db.likes[key]; db.stats[id].likes = Math.max(0, db.stats[id].likes - 1); }
      save();
      return send(res, 200, { likes: db.stats[id].likes, liked: !!db.likes[key] });
    }
    const dlM = p.match(/^\/api\/packs\/([\w-]+)\/download$/);
    if (dlM && req.method === 'POST') {
      const id = dlM[1];
      db.stats[id] = db.stats[id] || { likes: 0, downloads: 0 };
      db.stats[id].downloads++; save();
      return send(res, 200, { downloads: db.stats[id].downloads });
    }
    if (p === '/api/packs' && req.method === 'POST') {
      if (!email) return send(res, 401, { error: 'Entra na conta primeiro.' });
      const b = await body(req);
      const name = String(b.name || '').trim();
      if (!name) return send(res, 400, { error: 'Coloca o nome do pacote.' });
      const phrases = Array.isArray(b.phrases) ? b.phrases.map(String).filter(Boolean).slice(0, 30) : [];
      const images = Array.isArray(b.images) ? b.images.map(String).slice(0, 30) : [];
      if (phrases.length < 3 && images.length < 3) return send(res, 400, { error: 'Pacote precisa de pelo menos 3 figurinhas.' });
      const pack = {
        id: 'pub-' + crypto.randomBytes(6).toString('hex'),
        name, category: String(b.category || 'Da galera'),
        motif: String(b.motif || 'star'),
        colors: Array.isArray(b.colors) ? b.colors.slice(0, 2) : [0xFF7C3AED, 0xFF06B6D4],
        phrases, images, author: email === OWNER_EMAIL ? 'Benny' : String(b.author || email.split('@')[0]),
        owner: email, createdAt: Date.now(),
      };
      db.packs.unshift(pack); save();
      return send(res, 200, { pack: packView(pack, email) });
    }
    if (p === '/api/owner/overview') {
      if (email !== OWNER_EMAIL) return send(res, 403, { error: 'So o dono.' });
      return send(res, 200, {
        users: db.users.length,
        packs: db.packs.map(x => packView(x, email)),
        stats: db.stats,
      });
    }
    const delM = p.match(/^\/api\/owner\/packs\/([\w-]+)$/);
    if (delM && req.method === 'DELETE') {
      if (email !== OWNER_EMAIL) return send(res, 403, { error: 'So o dono.' });
      db.packs = db.packs.filter(x => x.id !== delM[1]); save();
      return send(res, 200, { ok: true });
    }
    return send(res, 404, { error: 'Nao achei.' });
  } catch (e) {
    return send(res, 500, { error: 'Erro no servidor: ' + e.message });
  }
});
server.listen(PORT, () => console.log('WispSticker servidor na porta ' + PORT));
