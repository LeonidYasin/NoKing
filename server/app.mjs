import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { URL } from 'node:url';
import {
  ALLOWED_CURRENCIES,
  ALLOWED_EXCHANGE_TYPES,
  ANNUAL_QV_BUDGET,
  APPEAL_WINDOW_HOURS,
  VALID_VERDICTS,
  calculateFee,
  checkStakeCeiling,
  computeBayesianRating,
  quadraticCost,
  tallyJuryVerdicts,
  toUsdEquivalent,
} from './protocol.mjs';
import {
  commitVoteHash,
  deriveIdentityId,
  generateInviteCode,
  randomToken,
  sha256Hex,
  verifySpkiSignature,
} from './crypto.mjs';
import { createDatabase, getPoolStats, inTx, resolveDataDir } from './db.mjs';
import { fetchMcpListingOrRoom, fetchPublicMcpFeed } from './mcpBridge.mjs';

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.md': 'text/markdown; charset=utf-8',
};

const STARTED_AT = Date.now();

class HttpError extends Error {
  constructor(status, code, message, extra = {}) {
    super(message);
    this.status = status;
    this.code = code;
    this.extra = extra;
  }
}

export function createNoKingServer({
  dbPath,
  staticRoot = path.resolve(import.meta.dirname, '..'),
  evidenceDir,
  mcpBridge = { fetchMcpListingOrRoom, fetchPublicMcpFeed },
} = {}) {
  const db = createDatabase(dbPath);
  const resolvedEvidenceDir = evidenceDir || path.join(resolveDataDir(), 'evidence');
  fs.mkdirSync(resolvedEvidenceDir, { recursive: true });
  const resolvedStaticRoot = path.resolve(staticRoot);

  /** @type {Set<http.ServerResponse>} */
  const sseClients = new Set();

  function broadcastEvent(eventName, payload) {
    const chunk = `event: ${eventName}\ndata: ${JSON.stringify(payload)}\n\n`;
    for (const res of sseClients) {
      try {
        res.write(chunk);
      } catch {
        sseClients.delete(res);
      }
    }
  }

  function sendJson(res, status, data) {
    const body = JSON.stringify(data);
    res.writeHead(status, {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
    });
    res.end(body);
  }

  function setSecurityHeaders(req, res) {
    const allowedOrigins = process.env.CORS_ALLOWED_ORIGINS || '*';
    const origin = req.headers.origin;
    if (allowedOrigins === '*') {
      res.setHeader('Access-Control-Allow-Origin', '*');
    } else if (origin && allowedOrigins.split(',').map((s) => s.trim()).includes(origin)) {
      res.setHeader('Access-Control-Allow-Origin', origin);
    }
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Referrer-Policy', 'no-referrer');
  }

  async function readJsonBody(req, maxBytes = 1024 * 1024) {
    const chunks = [];
    let total = 0;
    for await (const chunk of req) {
      total += chunk.length;
      if (total > maxBytes) {
        throw new HttpError(413, 'payload_too_large', 'Размер запроса превышает допустимый предел');
      }
      chunks.push(chunk);
    }
    if (chunks.length === 0) return {};
    try {
      return JSON.parse(Buffer.concat(chunks).toString('utf8'));
    } catch {
      throw new HttpError(400, 'invalid_json', 'Некорректный JSON в теле запроса');
    }
  }

  function authenticate(req, required = false) {
    const auth = req.headers.authorization || '';
    const m = auth.match(/^Bearer\s+(.+)$/i);
    if (!m) {
      if (required) throw new HttpError(401, 'unauthorized', 'Требуется Bearer-токен участника NoKing');
      return null;
    }
    const tokenHash = sha256Hex(m[1].trim());
    const identity = db.prepare('SELECT * FROM identities WHERE token_hash = ?').get(tokenHash);
    if (!identity) {
      if (required) throw new HttpError(401, 'unauthorized', 'Недействительный токен участника');
      return null;
    }
    return identity;
  }

  function sanitizeIdentity(row) {
    if (!row) return null;
    return {
      id: row.id,
      displayName: row.display_name,
      hasPublicKey: Boolean(row.public_key_spki),
      publicKeySpki: row.public_key_spki || null,
      isArbitrator: Boolean(row.is_arbitrator),
      arbitratorStakeUsdc: Number(row.arbitrator_stake || 0),
      completedCount: Number(row.completed_count || 0),
      totalVolumeUsdc: Number(row.total_volume_usdc || 0),
      reputationScore: Number(row.reputation_score || 0),
      honorAccepted: Boolean(row.honor_accepted),
      createdAt: Number(row.created_at),
    };
  }

  function formatAgreement(row, includeDetails = false) {
    const out = {
      id: row.id,
      title: row.title,
      exchangeType: row.exchange_type,
      currency: row.currency,
      amount: Number(row.amount || 0),
      fee: Number(row.fee || 0),
      valueA: row.value_a,
      valueB: row.value_b,
      description: row.description,
      deadlineDays: Number(row.deadline_days),
      deadlineAt: Number(row.deadline_at),
      partyAId: row.party_a_id,
      partyAName: row.party_a_name,
      partyBId: row.party_b_id || null,
      partyBName: row.party_b_name || null,
      inviteCode: row.invite_code,
      mcpRoomId: row.mcp_room_id || null,
      mcpListingId: row.mcp_listing_id || null,
      jurorPoolStakeUsdc: Number(row.juror_pool_stake || 5000),
      status: row.status,
      disputeReason: row.dispute_reason || null,
      juryTier: Number(row.jury_tier || 0),
      juryVerdict: row.jury_verdict || null,
      appealDeadlineAt: row.appeal_deadline_at ? Number(row.appeal_deadline_at) : null,
      signedByA: Boolean(row.signature_a),
      signedByB: Boolean(row.signature_b),
      createdAt: Number(row.created_at),
      updatedAt: Number(row.updated_at),
    };
    if (includeDetails) {
      out.events = db
        .prepare('SELECT id, actor_id, actor_name, event_type, text, attachment_url, signature, created_at FROM agreement_events WHERE agreement_id = ? ORDER BY created_at ASC')
        .all(row.id)
        .map((e) => ({
          id: e.id,
          actorId: e.actor_id,
          actorName: e.actor_name,
          eventType: e.event_type,
          text: e.text,
          attachmentUrl: e.attachment_url || null,
          signed: Boolean(e.signature),
          createdAt: Number(e.created_at),
        }));
      out.juryCommitsCount = db
        .prepare('SELECT COUNT(*) AS c FROM jury_votes WHERE agreement_id = ? AND tier = ?')
        .get(row.id, Math.max(1, Number(row.jury_tier || 1))).c;
      out.juryRevealsCount = db
        .prepare('SELECT COUNT(*) AS c FROM jury_votes WHERE agreement_id = ? AND tier = ? AND revealed_at IS NOT NULL')
        .get(row.id, Math.max(1, Number(row.jury_tier || 1))).c;
    }
    return out;
  }

  function addEvent(agreementId, actor, eventType, text, { attachmentUrl = null, signature = null } = {}) {
    const id = 'ev_' + sha256Hex(`${agreementId}:${Date.now()}:${Math.random()}`).slice(0, 12);
    const createdAt = Date.now();
    db.prepare(`
      INSERT INTO agreement_events (id, agreement_id, actor_id, actor_name, event_type, text, attachment_url, signature, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    `).run(id, agreementId, actor.id, actor.display_name, eventType, text, attachmentUrl, signature, createdAt);
    broadcastEvent('agreement_event', { agreementId, id, actorId: actor.id, eventType, text, createdAt });
    return id;
  }

  function checkOptionalCryptoSignature(identity, payloadText, signature) {
    if (!signature) return null;
    if (!identity.public_key_spki) {
      throw new HttpError(400, 'no_public_key', 'У профиля не зарегистрирован публичный ключ для проверки подписи');
    }
    const ok = verifySpkiSignature(identity.public_key_spki, payloadText, signature);
    if (!ok) {
      throw new HttpError(403, 'invalid_signature', 'Криптографическая подпись не прошла проверку');
    }
    return signature;
  }

  function serveStatic(res, reqPath, isHead = false) {
    let clean = reqPath === '/' ? 'index.html' : reqPath.replace(/^\/+/, '');
    if (clean.includes('..')) {
      sendJson(res, 403, { error: 'forbidden' });
      return;
    }
    // Only expose safe web paths
    const allowedTop = ['index.html', 'css/', 'js/', 'docs/'];
    if (!allowedTop.some((prefix) => clean === prefix || clean.startsWith(prefix))) {
      sendJson(res, 404, { error: 'not_found', message: 'Страница или маршрут не найдены' });
      return;
    }
    const abs = path.resolve(resolvedStaticRoot, clean);
    const rel = path.relative(resolvedStaticRoot, abs);
    if (rel.startsWith('..') || path.isAbsolute(rel) || !fs.existsSync(abs) || fs.statSync(abs).isDirectory()) {
      sendJson(res, 404, { error: 'not_found' });
      return;
    }
    const ext = path.extname(abs).toLowerCase();
    res.writeHead(200, { 'Content-Type': MIME_TYPES[ext] || 'application/octet-stream' });
    if (isHead) {
      res.end();
      return;
    }
    fs.createReadStream(abs).pipe(res);
  }

  async function handleRequest(req, res) {
    setSecurityHeaders(req, res);
    if (req.method === 'OPTIONS') {
      res.writeHead(204);
      res.end();
      return;
    }

    const urlObj = new URL(req.url || '/', 'http://localhost');
    const pathname = decodeURIComponent(urlObj.pathname);

    // ─── Health & Protocol Stats ─────────────────────────────────────────────
    if (req.method === 'GET' && pathname === '/api/health') {
      const stats = getPoolStats(db);
      return sendJson(res, 200, {
        status: 'ok',
        service: 'noking',
        protocolVersion: '0.2-mvp',
        uptimeSec: Math.floor((Date.now() - STARTED_AT) / 1000),
        mcpRoomsUrl: process.env.MCP_ROOMS_URL || 'https://leonid-mcp.duckdns.org',
        settlementMode: 'coordinated_p2p_with_cryptographic_audit',
        ...stats,
      });
    }

    if (req.method === 'GET' && pathname === '/api/stats') {
      return sendJson(res, 200, getPoolStats(db));
    }

    // ─── SSE Stream ──────────────────────────────────────────────────────────
    if (req.method === 'GET' && pathname === '/api/events/stream') {
      res.writeHead(200, {
        'Content-Type': 'text/event-stream; charset=utf-8',
        'Cache-Control': 'no-cache, no-transform',
        Connection: 'keep-alive',
      });
      res.write(`event: connected\ndata: ${JSON.stringify({ ok: true, ts: Date.now() })}\n\n`);
      sseClients.add(res);
      const hb = setInterval(() => {
        try {
          res.write(`: ping\n\n`);
        } catch {
          clearInterval(hb);
        }
      }, 25000);
      req.on('close', () => {
        clearInterval(hb);
        sseClients.delete(res);
      });
      return;
    }

    // ─── Identities & Cryptographic Onboarding ───────────────────────────────
    if (req.method === 'POST' && pathname === '/api/identities/register') {
      const body = await readJsonBody(req);
      const displayName = String(body.displayName || '').trim().slice(0, 60);
      if (displayName.length < 2) {
        throw new HttpError(400, 'invalid_name', 'Укажите имя или псевдоним (от 2 символов)');
      }
      const honorAccepted = body.honorAccepted !== false;
      const publicKeySpki = typeof body.publicKeySpki === 'string' && body.publicKeySpki.trim()
        ? body.publicKeySpki.trim()
        : null;

      let id = deriveIdentityId(publicKeySpki);
      const existing = db.prepare('SELECT * FROM identities WHERE id = ?').get(id);
      if (existing) {
        // Reclaiming an existing key requires proof of private key possession!
        const challenge = String(body.challenge || '');
        const signature = String(body.signature || '');
        if (!publicKeySpki || !challenge || !signature || !verifySpkiSignature(publicKeySpki, challenge, signature)) {
          throw new HttpError(409, 'identity_exists', 'Такой ключ уже зарегистрирован. Для входа нужна подпись challenge.');
        }
        const newToken = randomToken();
        db.prepare('UPDATE identities SET token_hash = ?, display_name = ?, honor_accepted = ? WHERE id = ?')
          .run(sha256Hex(newToken), displayName, honorAccepted ? 1 : 0, id);
        const refreshed = db.prepare('SELECT * FROM identities WHERE id = ?').get(id);
        return sendJson(res, 200, { token: newToken, identity: sanitizeIdentity(refreshed) });
      }

      // Ensure uniqueness even if random collision
      while (db.prepare('SELECT 1 FROM identities WHERE id = ?').get(id)) {
        id = deriveIdentityId(null);
      }
      const token = randomToken();
      const now = Date.now();
      db.prepare(`
        INSERT INTO identities (id, display_name, public_key_spki, token_hash, honor_accepted, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
      `).run(id, displayName, publicKeySpki, sha256Hex(token), honorAccepted ? 1 : 0, now);

      const created = db.prepare('SELECT * FROM identities WHERE id = ?').get(id);
      return sendJson(res, 201, { token, identity: sanitizeIdentity(created) });
    }

    if (req.method === 'GET' && pathname === '/api/identities/me') {
      const me = authenticate(req, true);
      return sendJson(res, 200, sanitizeIdentity(me));
    }

    if (req.method === 'POST' && pathname === '/api/identities/arbitrator') {
      const me = authenticate(req, true);
      const body = await readJsonBody(req);
      const enable = Boolean(body.isArbitrator);
      const stake = Math.max(0, Math.min(100000, Number(body.stakeUsdc || 0)));
      db.prepare('UPDATE identities SET is_arbitrator = ?, arbitrator_stake = ? WHERE id = ?')
        .run(enable ? 1 : 0, enable ? (stake || 500) : 0, me.id);
      const updated = db.prepare('SELECT * FROM identities WHERE id = ?').get(me.id);
      return sendJson(res, 200, { identity: sanitizeIdentity(updated), stats: getPoolStats(db) });
    }

    // ─── MCP-Rooms Live Feed & Import Bridge ─────────────────────────────────
    if (req.method === 'GET' && pathname === '/api/mcp-rooms/feed') {
      try {
        const items = await mcpBridge.fetchPublicMcpFeed(20);
        return sendJson(res, 200, { items, source: process.env.MCP_ROOMS_URL || 'https://leonid-mcp.duckdns.org' });
      } catch (err) {
        return sendJson(res, 502, { error: 'mcp_unavailable', message: err.message, items: [] });
      }
    }

    if (req.method === 'POST' && pathname === '/api/import/mcp-room') {
      authenticate(req, true);
      const body = await readJsonBody(req);
      const draft = await mcpBridge.fetchMcpListingOrRoom({
        roomId: body.roomId ? String(body.roomId).trim() : null,
        listingId: body.listingId ? String(body.listingId).trim() : null,
      });
      return sendJson(res, 200, draft);
    }

    // ─── Evidence Image Upload (Base64 JSON for simple Web + Android compat) ─
    if (req.method === 'POST' && pathname === '/api/uploads') {
      const me = authenticate(req, true);
      const body = await readJsonBody(req, 6 * 1024 * 1024);
      const mimeType = String(body.mimeType || 'image/jpeg').toLowerCase();
      const extMap = { 'image/jpeg': '.jpg', 'image/jpg': '.jpg', 'image/png': '.png', 'image/webp': '.webp' };
      const ext = extMap[mimeType];
      if (!ext) {
        throw new HttpError(400, 'unsupported_media', 'Поддерживаются только изображения JPG, PNG или WEBP');
      }
      const b64 = String(body.dataBase64 || '').replace(/^data:image\/\w+;base64,/, '');
      const buf = Buffer.from(b64, 'base64');
      if (buf.length < 16 || buf.length > 4 * 1024 * 1024) {
        throw new HttpError(400, 'invalid_file_size', 'Файл должен быть от 16 байт до 4 МБ');
      }
      const filename = `ev_${me.id}_${Date.now()}_${sha256Hex(buf).slice(0, 8)}${ext}`;
      fs.writeFileSync(path.join(resolvedEvidenceDir, filename), buf);
      return sendJson(res, 201, { url: `/evidence/${filename}`, bytes: buf.length });
    }

    if (req.method === 'GET' && pathname.startsWith('/evidence/')) {
      const filename = path.basename(pathname.slice('/evidence/'.length));
      const abs = path.resolve(resolvedEvidenceDir, filename);
      if (!abs.startsWith(path.resolve(resolvedEvidenceDir)) || !fs.existsSync(abs)) {
        return sendJson(res, 404, { error: 'not_found' });
      }
      const ext = path.extname(abs).toLowerCase();
      res.writeHead(200, { 'Content-Type': MIME_TYPES[ext] || 'application/octet-stream' });
      fs.createReadStream(abs).pipe(res);
      return;
    }

    // ─── Agreements CRUD & Protocol FSM ──────────────────────────────────────
    if (req.method === 'GET' && pathname === '/api/agreements') {
      const scope = urlObj.searchParams.get('scope') || 'mine';
      const me = authenticate(req, scope !== 'public');
      let rows;
      if (scope === 'public') {
        rows = db.prepare(`
          SELECT * FROM agreements
          WHERE status IN ('PENDING','DISPUTED','APPEALABLE')
          ORDER BY updated_at DESC LIMIT 50
        `).all();
      } else {
        rows = db.prepare(`
          SELECT * FROM agreements
          WHERE party_a_id = ? OR party_b_id = ?
          ORDER BY updated_at DESC LIMIT 100
        `).all(me.id, me.id);
      }
      return sendJson(res, 200, rows.map((r) => formatAgreement(r, false)));
    }

    if (req.method === 'GET' && pathname.startsWith('/api/agreements/invite/')) {
      const code = pathname.slice('/api/agreements/invite/'.length).trim().toUpperCase();
      const row = db.prepare('SELECT * FROM agreements WHERE invite_code = ?').get(code);
      if (!row) throw new HttpError(404, 'not_found', 'Сделка с таким кодом приглашения не найдена');
      return sendJson(res, 200, formatAgreement(row, true));
    }

    if (req.method === 'POST' && pathname === '/api/agreements/join') {
      const me = authenticate(req, true);
      const body = await readJsonBody(req);
      const code = String(body.inviteCode || '').trim().toUpperCase();
      const row = db.prepare('SELECT * FROM agreements WHERE invite_code = ?').get(code);
      if (!row) throw new HttpError(404, 'not_found', 'Сделка с таким кодом не найдена');
      return handleJoinAgreement(row, me, body, res);
    }

    if (req.method === 'POST' && pathname === '/api/agreements') {
      const me = authenticate(req, true);
      const body = await readJsonBody(req);
      const title = String(body.title || '').trim() || `${String(body.valueA || 'Обмен').trim()}`.slice(0, 80);
      const exchangeType = ALLOWED_EXCHANGE_TYPES.includes(body.exchangeType) ? body.exchangeType : 'GOODS';
      const currency = ALLOWED_CURRENCIES.includes(body.currency) ? body.currency : 'RUB';
      const amount = Math.max(0, Number(body.amount || 0));
      const valueA = String(body.valueA || '').trim();
      const valueB = String(body.valueB || '').trim() || (amount > 0 ? `${amount} ${currency === 'RUB' ? '₽' : currency}` : 'Встречное обязательство');
      const description = String(body.description || '').trim();
      const deadlineDays = Math.max(1, Math.min(365, parseInt(body.deadlineDays || '7', 10) || 7));

      if (valueA.length < 2) {
        throw new HttpError(400, 'invalid_terms', 'Опишите, что передаёте или делаете по сделке');
      }

      const pool = getPoolStats(db);
      const ceiling = checkStakeCeiling(amount, currency, pool.totalPoolStakeUsdc);
      if (!ceiling.allowed) {
        throw new HttpError(422, 'stake_ceiling_exceeded', ceiling.reason, { ceiling });
      }

      const fee = calculateFee(amount);
      const id = 'NK-' + sha256Hex(`${me.id}:${Date.now()}:${Math.random()}`).slice(0, 6).toUpperCase();
      let inviteCode = generateInviteCode();
      while (db.prepare('SELECT 1 FROM agreements WHERE invite_code = ?').get(inviteCode)) {
        inviteCode = generateInviteCode();
      }
      const now = Date.now();
      const deadlineAt = now + deadlineDays * 24 * 3600 * 1000;
      const partyBId = body.partyBId ? String(body.partyBId).trim() : null;
      let partyBName = body.partyBName ? String(body.partyBName).trim() : null;
      if (partyBId) {
        if (partyBId === me.id) throw new HttpError(400, 'same_party', 'Нельзя создать двустороннюю сделку с самим собой');
        const bRow = db.prepare('SELECT display_name FROM identities WHERE id = ?').get(partyBId);
        if (bRow) partyBName = bRow.display_name;
      }

      const sigA = checkOptionalCryptoSignature(me, `${id}:${valueA}:${valueB}:${amount}:${currency}`, body.signature);
      const initialStatus = partyBId ? 'ACTIVE' : 'PENDING';

      inTx(db, () => {
        db.prepare(`
          INSERT INTO agreements (
            id, title, exchange_type, currency, amount, fee, value_a, value_b, description,
            deadline_days, deadline_at, party_a_id, party_a_name, party_b_id, party_b_name,
            invite_code, mcp_room_id, mcp_listing_id, juror_pool_stake, status, signature_a,
            created_at, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        `).run(
          id,
          title,
          exchangeType,
          currency,
          amount,
          fee,
          valueA,
          valueB,
          description,
          deadlineDays,
          deadlineAt,
          me.id,
          me.display_name,
          partyBId,
          partyBName,
          inviteCode,
          body.mcpRoomId ? String(body.mcpRoomId).trim() : null,
          body.mcpListingId ? String(body.mcpListingId).trim() : null,
          pool.totalPoolStakeUsdc,
          initialStatus,
          sigA,
          now,
          now,
        );
        addEvent(
          id,
          me,
          'CREATED',
          `Сделка создана (${valueA} ↔ ${valueB}). Код приглашения для второй стороны: ${inviteCode}.`,
          { signature: sigA },
        );
      });

      const created = db.prepare('SELECT * FROM agreements WHERE id = ?').get(id);
      return sendJson(res, 201, { agreement: formatAgreement(created, true), ceiling });
    }

    // Sub-routes under /api/agreements/:id/...
    const agMatch = pathname.match(/^\/api\/agreements\/([^/]+)(?:\/(.+))?$/);
    if (agMatch) {
      const agId = agMatch[1];
      const action = agMatch[2] || '';
      const row = db.prepare('SELECT * FROM agreements WHERE id = ?').get(agId);
      if (!row) throw new HttpError(404, 'not_found', `Соглашение ${agId} не найдено`);

      if (req.method === 'GET' && !action) {
        return sendJson(res, 200, formatAgreement(row, true));
      }

      const me = authenticate(req, true);
      const body = await readJsonBody(req);

      if (req.method === 'POST' && action === 'join') {
        return handleJoinAgreement(row, me, body, res);
      }

      if (req.method === 'POST' && action === 'messages') {
        const text = String(body.text || '').trim();
        const attachmentUrl = body.attachmentUrl ? String(body.attachmentUrl).trim() : null;
        if (!text && !attachmentUrl) {
          throw new HttpError(400, 'empty_message', 'Введите текст сообщения или приложите фото');
        }
        const sig = checkOptionalCryptoSignature(me, `${row.id}:msg:${text}:${attachmentUrl || ''}`, body.signature);
        db.prepare('UPDATE agreements SET updated_at = ? WHERE id = ?').run(Date.now(), row.id);
        addEvent(row.id, me, attachmentUrl ? 'EVIDENCE' : 'MESSAGE', text || 'Загружено фото-доказательство', {
          attachmentUrl,
          signature: sig,
        });
        return sendJson(res, 201, formatAgreement(db.prepare('SELECT * FROM agreements WHERE id = ?').get(row.id), true));
      }

      if (req.method === 'POST' && action === 'fulfill') {
        if (row.party_a_id !== me.id) {
          throw new HttpError(403, 'forbidden', 'Отметить выполнение может только исполнитель (Сторона А)');
        }
        if (!['PENDING', 'ACTIVE'].includes(row.status)) {
          throw new HttpError(409, 'invalid_state', `Нельзя отметить выполнение в статусе ${row.status}`);
        }
        const sig = checkOptionalCryptoSignature(me, `${row.id}:FULFILLED`, body.signature);
        const now = Date.now();
        inTx(db, () => {
          db.prepare('UPDATE agreements SET status = ?, updated_at = ? WHERE id = ?').run('FULFILLED', now, row.id);
          addEvent(
            row.id,
            me,
            'FULFILLED',
            String(body.note || 'Сторона А отметила выполнение. Вторая сторона может подтвердить или открыть спор.'),
            { signature: sig },
          );
        });
        return sendJson(res, 200, formatAgreement(db.prepare('SELECT * FROM agreements WHERE id = ?').get(row.id), true));
      }

      if (req.method === 'POST' && action === 'confirm') {
        const isCounterparty = row.party_b_id ? row.party_b_id === me.id : row.party_a_id === me.id && Boolean(body.offlineCounterpartyConfirmed);
        if (!isCounterparty) {
          throw new HttpError(403, 'forbidden', 'Подтвердить завершение должна вторая сторона сделки (Сторона Б)');
        }
        if (!['ACTIVE', 'FULFILLED'].includes(row.status)) {
          throw new HttpError(409, 'invalid_state', `Нельзя подтвердить сделку в статусе ${row.status}`);
        }
        const now = Date.now();
        inTx(db, () => {
          db.prepare('UPDATE agreements SET status = ?, updated_at = ? WHERE id = ?').run('COMPLETED', now, row.id);
          // Update Bayesian reputation for both participants
          const volUsd = toUsdEquivalent(row.amount, row.currency);
          for (const pid of [row.party_a_id, row.party_b_id].filter(Boolean)) {
            const p = db.prepare('SELECT completed_count, total_volume_usdc FROM identities WHERE id = ?').get(pid);
            if (p) {
              const nextCnt = Number(p.completed_count || 0) + 1;
              const nextVol = Number(p.total_volume_usdc || 0) + volUsd;
              const score = computeBayesianRating(nextCnt, nextVol);
              db.prepare('UPDATE identities SET completed_count = ?, total_volume_usdc = ?, reputation_score = ? WHERE id = ?')
                .run(nextCnt, nextVol, score, pid);
            }
          }
          addEvent(
            row.id,
            me,
            'CONFIRMED',
            row.party_b_id
              ? 'Сторона Б подтвердила получение. Сделка завершена, репутация обновлена.'
              : 'Зафиксировано завершение прямого офлайн-обмена.',
          );
        });
        return sendJson(res, 200, formatAgreement(db.prepare('SELECT * FROM agreements WHERE id = ?').get(row.id), true));
      }

      if (req.method === 'POST' && action === 'dispute') {
        const isParty = row.party_a_id === me.id || row.party_b_id === me.id;
        if (!isParty) {
          throw new HttpError(403, 'forbidden', 'Открыть спор может только участник сделки');
        }
        if (!['ACTIVE', 'FULFILLED'].includes(row.status)) {
          throw new HttpError(409, 'invalid_state', `Нельзя открыть спор из статуса ${row.status}`);
        }
        const reason = String(body.reason || '').trim();
        if (reason.length < 4) {
          throw new HttpError(400, 'invalid_reason', 'Опишите причину спора (от 4 символов)');
        }
        const now = Date.now();
        inTx(db, () => {
          db.prepare(`
            UPDATE agreements
            SET status = 'DISPUTED', dispute_reason = ?, jury_tier = 1, jury_verdict = ?, updated_at = ?
            WHERE id = ?
          `).run(
            reason,
            'Открыт закрытый разбор (Commit-Reveal). Жюри судей ждёт запечатанных голосов.',
            now,
            row.id,
          );
          addEvent(row.id, me, 'DISPUTED', `Открыт спор: ${reason}`);
        });
        return sendJson(res, 200, formatAgreement(db.prepare('SELECT * FROM agreements WHERE id = ?').get(row.id), true));
      }

      if (req.method === 'POST' && action === 'jury/commit') {
        if (row.status !== 'DISPUTED') {
          throw new HttpError(409, 'not_disputed', 'Голосование жюри открыто только для спорных сделок');
        }
        if (me.id === row.party_a_id || me.id === row.party_b_id) {
          throw new HttpError(403, 'conflict_of_interest', 'Стороны сделки не могут голосовать в собственном споре');
        }
        const tier = Math.max(1, Number(row.jury_tier || 1));
        let commitHash = String(body.commitHash || '').trim().toLowerCase();
        if (!commitHash && body.verdict && body.salt) {
          if (!VALID_VERDICTS.includes(body.verdict)) {
            throw new HttpError(400, 'invalid_verdict', 'Недопустимый вариант вердикта');
          }
          commitHash = commitVoteHash(row.id, tier, me.id, body.verdict, String(body.salt));
        }
        if (!/^[0-9a-f]{64}$/.test(commitHash)) {
          throw new HttpError(400, 'invalid_commit', 'Нужен SHA-256 commitHash (или verdict + salt)');
        }
        const voteId = 'jv_' + sha256Hex(`${row.id}:${tier}:${me.id}`).slice(0, 12);
        const now = Date.now();
        db.prepare(`
          INSERT INTO jury_votes (id, agreement_id, tier, juror_id, juror_name, commit_hash, committed_at)
          VALUES (?, ?, ?, ?, ?, ?, ?)
          ON CONFLICT(agreement_id, tier, juror_id) DO UPDATE SET commit_hash = excluded.commit_hash, committed_at = excluded.committed_at, verdict = NULL, salt = NULL, revealed_at = NULL
        `).run(voteId, row.id, tier, me.id, me.display_name, commitHash, now);
        addEvent(row.id, me, 'JURY_COMMIT', `Судья ${me.display_name} опустил запечатанный бюллетень (уровень ${tier}).`);
        return sendJson(res, 201, {
          ok: true,
          commitHash,
          agreement: formatAgreement(db.prepare('SELECT * FROM agreements WHERE id = ?').get(row.id), true),
        });
      }

      if (req.method === 'POST' && action === 'jury/reveal') {
        if (row.status !== 'DISPUTED' && row.status !== 'APPEALABLE') {
          throw new HttpError(409, 'not_disputed', 'Раскрытие голосов доступно только для спора');
        }
        const tier = Math.max(1, Number(row.jury_tier || 1));
        const verdict = String(body.verdict || '').trim();
        const salt = String(body.salt || '');
        if (!VALID_VERDICTS.includes(verdict) || !salt) {
          throw new HttpError(400, 'invalid_reveal', 'Укажите verdict и salt для проверки закрытого голоса');
        }
        const stored = db
          .prepare('SELECT * FROM jury_votes WHERE agreement_id = ? AND tier = ? AND juror_id = ?')
          .get(row.id, tier, me.id);
        if (!stored) {
          throw new HttpError(404, 'no_commit', 'Сначала нужно отправить запечатанный голос (commit)');
        }
        const expected = commitVoteHash(row.id, tier, me.id, verdict, salt);
        if (expected !== stored.commit_hash) {
          throw new HttpError(400, 'commit_mismatch', 'Голос и соль не совпадают с ранее запечатанным хешем');
        }
        const now = Date.now();
        db.prepare('UPDATE jury_votes SET verdict = ?, salt = ?, revealed_at = ? WHERE id = ?')
          .run(verdict, salt, now, stored.id);

        const panelSize = Math.max(1, parseInt(process.env.JURY_PANEL_SIZE || (tier === 2 ? '17' : '5'), 10));
        const revealed = db
          .prepare('SELECT verdict FROM jury_votes WHERE agreement_id = ? AND tier = ? AND revealed_at IS NOT NULL')
          .all(row.id, tier)
          .map((v) => v.verdict);
        const tally = tallyJuryVerdicts(revealed, panelSize);

        inTx(db, () => {
          addEvent(row.id, me, 'JURY_REVEAL', `Судья ${me.display_name} раскрыл голос: ${verdict}.`);
          if (row.status === 'DISPUTED' && tally.decided) {
            const appealDeadline = now + APPEAL_WINDOW_HOURS * 3600 * 1000;
            db.prepare(`
              UPDATE agreements
              SET status = 'APPEALABLE', jury_verdict = ?, appeal_deadline_at = ?, updated_at = ?
              WHERE id = ?
            `).run(tally.summary, appealDeadline, now, row.id);
            addEvent(row.id, me, 'APPEALED', `Вердикт уровня ${tier}: ${tally.summary} Открыто окно апелляции 72ч.`);
          } else if (row.status === 'DISPUTED') {
            db.prepare('UPDATE agreements SET jury_verdict = ?, updated_at = ? WHERE id = ?')
              .run(tally.summary, now, row.id);
          }
        });
        return sendJson(res, 200, {
          tally,
          agreement: formatAgreement(db.prepare('SELECT * FROM agreements WHERE id = ?').get(row.id), true),
        });
      }

      if (req.method === 'POST' && action === 'appeal') {
        if (row.party_a_id !== me.id && row.party_b_id !== me.id) {
          throw new HttpError(403, 'forbidden', 'Подать апелляцию может только сторона сделки');
        }
        if (row.status !== 'APPEALABLE') {
          throw new HttpError(409, 'invalid_state', 'Апелляция возможна только после первичного вердикта');
        }
        const now = Date.now();
        inTx(db, () => {
          db.prepare(`
            UPDATE agreements
            SET status = 'DISPUTED', jury_tier = 2, appeal_deadline_at = NULL,
                jury_verdict = 'Апелляция: созыв расширенного жюри 2-го уровня (защита от подкупа).',
                updated_at = ?
            WHERE id = ?
          `).run(now, row.id);
          addEvent(row.id, me, 'APPEALED', String(body.reason || 'Подана апелляция во второй независимый пул судей.'));
        });
        return sendJson(res, 200, formatAgreement(db.prepare('SELECT * FROM agreements WHERE id = ?').get(row.id), true));
      }

      if (req.method === 'POST' && action === 'finalize') {
        if (row.party_a_id !== me.id && row.party_b_id !== me.id) {
          throw new HttpError(403, 'forbidden', 'Финализировать может сторона сделки');
        }
        if (row.status !== 'APPEALABLE') {
          throw new HttpError(409, 'invalid_state', 'Завершение после спора доступно в статусе APPEALABLE');
        }
        const now = Date.now();
        inTx(db, () => {
          db.prepare('UPDATE agreements SET status = ?, updated_at = ? WHERE id = ?').run('COMPLETED', now, row.id);
          addEvent(row.id, me, 'RESOLVED', 'Окно апелляции закрыто. Решение жюри окончательно исполнено.');
        });
        return sendJson(res, 200, formatAgreement(db.prepare('SELECT * FROM agreements WHERE id = ?').get(row.id), true));
      }

      if (req.method === 'POST' && action === 'cancel') {
        if (row.party_a_id !== me.id) {
          throw new HttpError(403, 'forbidden', 'Отменить непринятую сделку может инициатор');
        }
        if (row.status !== 'PENDING') {
          throw new HttpError(409, 'invalid_state', 'Нельзя в одностороннем порядке отменить уже активную сделку');
        }
        const now = Date.now();
        db.prepare('UPDATE agreements SET status = ?, updated_at = ? WHERE id = ?').run('CANCELLED', now, row.id);
        addEvent(row.id, me, 'CANCELLED', 'Инициатор отменил соглашение до вступления второй стороны.');
        return sendJson(res, 200, formatAgreement(db.prepare('SELECT * FROM agreements WHERE id = ?').get(row.id), true));
      }
    }

    // ─── Quadratic Community DAO Voting ──────────────────────────────────────
    if (req.method === 'GET' && pathname === '/api/dao/proposals') {
      const me = authenticate(req, false);
      const proposals = db.prepare('SELECT * FROM dao_proposals ORDER BY created_at ASC').all();
      const myMap = new Map();
      if (me) {
        for (const r of db.prepare('SELECT proposal_id, votes FROM dao_votes WHERE voter_id = ?').all(me.id)) {
          myMap.set(r.proposal_id, Number(r.votes || 0));
        }
      }
      const allTotals = new Map();
      for (const r of db.prepare('SELECT proposal_id, votes FROM dao_votes').all()) {
        const prev = allTotals.get(r.proposal_id) || { forV: 0, againstV: 0 };
        if (r.votes > 0) prev.forV += Number(r.votes);
        else if (r.votes < 0) prev.againstV += Math.abs(Number(r.votes));
        allTotals.set(r.proposal_id, prev);
      }

      const items = proposals.map((p) => {
        const dyn = allTotals.get(p.id) || { forV: 0, againstV: 0 };
        const myVotes = myMap.get(p.id) || 0;
        return {
          id: p.id,
          title: p.title,
          description: p.description,
          category: p.category,
          forVotes: Number(p.base_for) + dyn.forV,
          againstVotes: Number(p.base_against) + dyn.againstV,
          myVotes,
          myCost: quadraticCost(myVotes),
          daysLeft: Number(p.days_left),
        };
      });
      const creditsUsed = items.reduce((sum, x) => sum + x.myCost, 0);
      return sendJson(res, 200, { budget: ANNUAL_QV_BUDGET, creditsUsed, remaining: ANNUAL_QV_BUDGET - creditsUsed, proposals: items });
    }

    if (req.method === 'POST' && pathname === '/api/dao/vote') {
      const me = authenticate(req, true);
      const body = await readJsonBody(req);
      const proposalId = String(body.proposalId || '').trim();
      const votes = parseInt(body.votes, 10);
      if (!proposalId || !Number.isInteger(votes) || votes < -10 || votes > 10) {
        throw new HttpError(400, 'invalid_votes', 'Число голосов должно быть целым от -10 до +10');
      }
      const prop = db.prepare('SELECT id FROM dao_proposals WHERE id = ?').get(proposalId);
      if (!prop) throw new HttpError(404, 'not_found', 'Предложение DAO не найдено');

      const otherCost = db
        .prepare('SELECT COALESCE(SUM(votes * votes), 0) AS used FROM dao_votes WHERE voter_id = ? AND proposal_id != ?')
        .get(me.id, proposalId).used;
      const totalNext = Number(otherCost || 0) + quadraticCost(votes);
      if (totalNext > ANNUAL_QV_BUDGET) {
        throw new HttpError(422, 'qv_budget_exceeded', `Превышен бюджет ${ANNUAL_QV_BUDGET} кредитов (нужно ${totalNext})`);
      }
      db.prepare(`
        INSERT INTO dao_votes (proposal_id, voter_id, votes, updated_at)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(proposal_id, voter_id) DO UPDATE SET votes = excluded.votes, updated_at = excluded.updated_at
      `).run(proposalId, me.id, votes, Date.now());

      return sendJson(res, 200, { ok: true, proposalId, votes, creditsUsed: totalNext, remaining: ANNUAL_QV_BUDGET - totalNext });
    }

    // ─── Fallback to Web Static UI ───────────────────────────────────────────
    if ((req.method === 'GET' || req.method === 'HEAD') && !pathname.startsWith('/api/')) {
      return serveStatic(res, pathname, req.method === 'HEAD');
    }

    throw new HttpError(404, 'not_found', `Маршрут ${req.method} ${pathname} не найден`);
  }

  function handleJoinAgreement(row, me, body, res) {
    if (row.party_a_id === me.id) {
      throw new HttpError(400, 'same_party', 'Нельзя присоединиться к собственной сделке в роли второй стороны');
    }
    if (row.party_b_id && row.party_b_id !== me.id) {
      throw new HttpError(409, 'already_taken', 'К этой сделке уже присоединился другой участник');
    }
    if (!['PENDING', 'ACTIVE'].includes(row.status)) {
      throw new HttpError(409, 'invalid_state', `Сделка уже в статусе ${row.status}`);
    }
    const sigB = checkOptionalCryptoSignature(me, `${row.id}:JOIN:${row.value_a}:${row.value_b}`, body.signature);
    const now = Date.now();
    inTx(db, () => {
      db.prepare(`
        UPDATE agreements
        SET party_b_id = ?, party_b_name = ?, status = 'ACTIVE', signature_b = COALESCE(?, signature_b), updated_at = ?
        WHERE id = ?
      `).run(me.id, me.display_name, sigB, now, row.id);
      addEvent(row.id, me, 'JOINED', `${me.display_name} принял условия и вошёл в сделку.`, { signature: sigB });
    });
    return sendJson(res, 200, formatAgreement(db.prepare('SELECT * FROM agreements WHERE id = ?').get(row.id), true));
  }

  const server = http.createServer(async (req, res) => {
    try {
      await handleRequest(req, res);
    } catch (err) {
      if (err instanceof HttpError) {
        return sendJson(res, err.status, { error: err.code, message: err.message, ...err.extra });
      }
      console.error('[NoKing Server Error]', err);
      return sendJson(res, 500, { error: 'internal_error', message: 'Внутренняя ошибка сервера NoKing' });
    }
  });

  return {
    server,
    db,
    close: () =>
      new Promise((resolve) => {
        for (const client of sseClients) {
          try {
            client.end();
          } catch {}
        }
        sseClients.clear();
        server.close(() => {
          try {
            db.close();
          } catch {}
          resolve();
        });
      }),
  };
}
