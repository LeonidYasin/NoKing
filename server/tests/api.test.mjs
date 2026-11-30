import test from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createNoKingServer } from '../app.mjs';

function makeEcIdentity() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
  const spkiB64 = publicKey.export({ format: 'der', type: 'spki' }).toString('base64');
  const sign = (payload) => crypto.sign('sha256', Buffer.from(payload, 'utf8'), privateKey).toString('base64');
  return { spkiB64, sign };
}

async function reqJson(baseUrl, method, route, { token, body } = {}) {
  const headers = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(`${baseUrl}${route}`, {
    method,
    headers,
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const json = await res.json().catch(() => null);
  return { status: res.status, json };
}

test('NoKing Server full bilateral lifecycle, stake ceiling, commit-reveal jury and quadratic DAO', async () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'noking-test-'));
  const srv = createNoKingServer({
    dbPath: path.join(tmpDir, 'test.db'),
    evidenceDir: path.join(tmpDir, 'evidence'),
    mcpBridge: {
      fetchPublicMcpFeed: async () => [{ id: 'L-1', title: 'Test Offer', priceRubles: 1500 }],
      fetchMcpListingOrRoom: async ({ roomId }) => ({
        source: 'mcp-rooms',
        mcpRoomId: roomId,
        title: 'Макбук из комнаты',
        valueA: 'Доставка ноутбука',
        valueB: '40000 ₽',
        currency: 'RUB',
        amount: 40000,
        exchangeType: 'GOODS',
        deadlineDays: 5,
        description: 'Тестовый импорт',
      }),
    },
  });

  await new Promise((resolve) => srv.server.listen(0, '127.0.0.1', resolve));
  const port = srv.server.address().port;
  const baseUrl = `http://127.0.0.1:${port}`;

  try {
    // 1. Static web UI + Health & stats
    const homeRes = await fetch(`${baseUrl}/`);
    assert.equal(homeRes.status, 200);
    const homeHtml = await homeRes.text();
    assert.ok(homeHtml.includes('NoKing'));

    const health = await reqJson(baseUrl, 'GET', '/api/health');
    assert.equal(health.status, 200);
    assert.equal(health.json.status, 'ok');
    assert.ok(health.json.totalPoolStakeUsdc >= 12500);

    // 2. Register Alice (with ECDSA key) & Bob
    const aliceKeys = makeEcIdentity();
    const aliceReg = await reqJson(baseUrl, 'POST', '/api/identities/register', {
      body: { displayName: 'Алиса', publicKeySpki: aliceKeys.spkiB64 },
    });
    assert.equal(aliceReg.status, 201);
    const aliceToken = aliceReg.json.token;

    const bobReg = await reqJson(baseUrl, 'POST', '/api/identities/register', {
      body: { displayName: 'Борис' },
    });
    assert.equal(bobReg.status, 201);
    const bobToken = bobReg.json.token;

    // 3. Enforce stake ceiling on absurd deal
    const tooBig = await reqJson(baseUrl, 'POST', '/api/agreements', {
      token: aliceToken,
      body: {
        exchangeType: 'GOODS',
        currency: 'USDC',
        amount: 500000,
        valueA: 'Яхта',
        valueB: '500000 USDC',
      },
    });
    assert.equal(tooBig.status, 422);
    assert.equal(tooBig.json.error, 'stake_ceiling_exceeded');

    // 4. Create normal deal -> Bob joins by inviteCode -> fulfill -> confirm
    const dealRes = await reqJson(baseUrl, 'POST', '/api/agreements', {
      token: aliceToken,
      body: {
        title: 'Верстка сайта',
        exchangeType: 'SERVICE',
        currency: 'RUB',
        amount: 12000,
        valueA: 'Лендинг на адаптивной вёрстке',
        valueB: '12000 ₽',
        deadlineDays: 5,
      },
    });
    assert.equal(dealRes.status, 201);
    const agId = dealRes.json.agreement.id;
    const inviteCode = dealRes.json.agreement.inviteCode;
    assert.equal(dealRes.json.agreement.status, 'PENDING');
    assert.equal(dealRes.json.agreement.fee, 60); // 0.5%

    const joinRes = await reqJson(baseUrl, 'POST', '/api/agreements/join', {
      token: bobToken,
      body: { inviteCode },
    });
    assert.equal(joinRes.status, 200);
    assert.equal(joinRes.json.status, 'ACTIVE');

    // Verify invalid crypto signature is rejected when signing fulfill
    const badSig = await reqJson(baseUrl, 'POST', `/api/agreements/${agId}/fulfill`, {
      token: aliceToken,
      body: { signature: Buffer.from('bad-sig').toString('base64') },
    });
    assert.equal(badSig.status, 403);

    // Valid ECDSA signature succeeds
    const fulfillRes = await reqJson(baseUrl, 'POST', `/api/agreements/${agId}/fulfill`, {
      token: aliceToken,
      body: { signature: aliceKeys.sign(`${agId}:FULFILLED`) },
    });
    assert.equal(fulfillRes.status, 200);
    assert.equal(fulfillRes.json.status, 'FULFILLED');

    const confirmRes = await reqJson(baseUrl, 'POST', `/api/agreements/${agId}/confirm`, {
      token: bobToken,
      body: {},
    });
    assert.equal(confirmRes.status, 200);
    assert.equal(confirmRes.json.status, 'COMPLETED');

    const aliceMe = await reqJson(baseUrl, 'GET', '/api/identities/me', { token: aliceToken });
    assert.equal(aliceMe.json.completedCount, 1);
    assert.ok(aliceMe.json.reputationScore > 3.5 && aliceMe.json.reputationScore < 4.5);

    // 5. Dispute + Commit-Reveal Jury + Appeal
    const disputeDeal = await reqJson(baseUrl, 'POST', '/api/agreements', {
      token: aliceToken,
      body: {
        exchangeType: 'GOODS',
        currency: 'RUB',
        amount: 8000,
        valueA: 'Планшет б/у',
        valueB: '8000 ₽',
      },
    });
    const dId = disputeDeal.json.agreement.id;
    await reqJson(baseUrl, 'POST', '/api/agreements/join', {
      token: bobToken,
      body: { inviteCode: disputeDeal.json.agreement.inviteCode },
    });

    const opened = await reqJson(baseUrl, 'POST', `/api/agreements/${dId}/dispute`, {
      token: bobToken,
      body: { reason: 'Треснул экран при доставке' },
    });
    assert.equal(opened.status, 200);
    assert.equal(opened.json.status, 'DISPUTED');

    // Parties cannot vote on their own dispute
    const selfVote = await reqJson(baseUrl, 'POST', `/api/agreements/${dId}/jury/commit`, {
      token: aliceToken,
      body: { verdict: 'FOR_A', salt: 's1' },
    });
    assert.equal(selfVote.status, 403);

    // 3 independent jurors commit & reveal
    const jurors = [];
    for (let i = 1; i <= 3; i++) {
      const jr = await reqJson(baseUrl, 'POST', '/api/identities/register', {
        body: { displayName: `Судья-${i}` },
      });
      jurors.push({ token: jr.json.token, verdict: 'FOR_B', salt: `salt_${i}` });
    }
    for (const j of jurors) {
      const c = await reqJson(baseUrl, 'POST', `/api/agreements/${dId}/jury/commit`, {
        token: j.token,
        body: { verdict: j.verdict, salt: j.salt },
      });
      assert.equal(c.status, 201);
    }
    // Wrong salt must fail reveal
    const wrongReveal = await reqJson(baseUrl, 'POST', `/api/agreements/${dId}/jury/reveal`, {
      token: jurors[0].token,
      body: { verdict: 'FOR_B', salt: 'wrong' },
    });
    assert.equal(wrongReveal.status, 400);

    let lastReveal;
    for (const j of jurors) {
      lastReveal = await reqJson(baseUrl, 'POST', `/api/agreements/${dId}/jury/reveal`, {
        token: j.token,
        body: { verdict: j.verdict, salt: j.salt },
      });
      assert.equal(lastReveal.status, 200);
    }
    assert.equal(lastReveal.json.agreement.status, 'APPEALABLE');

    const appeal = await reqJson(baseUrl, 'POST', `/api/agreements/${dId}/appeal`, {
      token: aliceToken,
      body: { reason: 'Требую пересмотр в 2-м пуле' },
    });
    assert.equal(appeal.status, 200);
    assert.equal(appeal.json.juryTier, 2);

    // 6. Quadratic DAO budget enforcement
    const daoVoteOk = await reqJson(baseUrl, 'POST', '/api/dao/vote', {
      token: aliceToken,
      body: { proposalId: 'NK-DAO-01', votes: 9 }, // cost 81
    });
    assert.equal(daoVoteOk.status, 200);
    assert.equal(daoVoteOk.json.remaining, 19);

    const daoVoteExceed = await reqJson(baseUrl, 'POST', '/api/dao/vote', {
      token: aliceToken,
      body: { proposalId: 'NK-DAO-02', votes: 5 }, // +25 -> 106 > 100
    });
    assert.equal(daoVoteExceed.status, 422);

    // 7. MCP import bridge
    const imported = await reqJson(baseUrl, 'POST', '/api/import/mcp-room', {
      token: aliceToken,
      body: { roomId: 'room-abc' },
    });
    assert.equal(imported.status, 200);
    assert.equal(imported.json.mcpRoomId, 'room-abc');
  } finally {
    await srv.close();
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});
