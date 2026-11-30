// ============================================================
// js/api.js — Клиент боевого бэкенда NoKing + WebCrypto P-256
// ============================================================

const NoKingApi = {
  tokenKey: 'noking_bearer_token_v2',
  identityKey: 'noking_identity_v2',
  privKeyStorage: 'noking_ecdsa_jwk_v2',
  pubSpkiStorage: 'noking_ecdsa_spki_v2',
  saltsStorage: 'noking_jury_salts_v2',

  getToken() {
    return localStorage.getItem(this.tokenKey);
  },

  getIdentity() {
    try {
      const raw = localStorage.getItem(this.identityKey);
      return raw ? JSON.parse(raw) : null;
    } catch {
      return null;
    }
  },

  saveSession(token, identity) {
    if (token) localStorage.setItem(this.tokenKey, token);
    if (identity) localStorage.setItem(this.identityKey, JSON.stringify(identity));
  },

  clearSession() {
    localStorage.removeItem(this.tokenKey);
    localStorage.removeItem(this.identityKey);
  },

  async ensureCryptoKeys() {
    if (!window.crypto?.subtle) return { publicKeySpki: null };
    try {
      let spki = localStorage.getItem(this.pubSpkiStorage);
      let jwk = localStorage.getItem(this.privKeyStorage);
      if (spki && jwk) return { publicKeySpki: spki };

      const kp = await crypto.subtle.generateKey(
        { name: 'ECDSA', namedCurve: 'P-256' },
        true,
        ['sign', 'verify'],
      );
      const privJwk = await crypto.subtle.exportKey('jwk', kp.privateKey);
      const spkiBuf = await crypto.subtle.exportKey('spki', kp.publicKey);
      spki = this._bufToBase64(spkiBuf);
      localStorage.setItem(this.privKeyStorage, JSON.stringify(privJwk));
      localStorage.setItem(this.pubSpkiStorage, spki);
      return { publicKeySpki: spki };
    } catch {
      return { publicKeySpki: null };
    }
  },

  async signPayload(payloadText) {
    if (!window.crypto?.subtle) return null;
    try {
      const rawJwk = localStorage.getItem(this.privKeyStorage);
      if (!rawJwk) return null;
      const key = await crypto.subtle.importKey(
        'jwk',
        JSON.parse(rawJwk),
        { name: 'ECDSA', namedCurve: 'P-256' },
        false,
        ['sign'],
      );
      const sigBuf = await crypto.subtle.sign(
        { name: 'ECDSA', hash: 'SHA-256' },
        key,
        new TextEncoder().encode(payloadText),
      );
      return this._bufToBase64(sigBuf);
    } catch {
      return null;
    }
  },

  _bufToBase64(buf) {
    const bytes = new Uint8Array(buf);
    let bin = '';
    for (let i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
    return btoa(bin);
  },

  async request(method, url, body) {
    const headers = {};
    const token = this.getToken();
    if (token) headers.Authorization = `Bearer ${token}`;
    if (body !== undefined) headers['Content-Type'] = 'application/json';

    const res = await fetch(url, {
      method,
      headers,
      body: body !== undefined ? JSON.stringify(body) : undefined,
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      const err = new Error(data.message || `Ошибка HTTP ${res.status}`);
      err.status = res.status;
      err.code = data.error;
      throw err;
    }
    return data;
  },

  async health() {
    return this.request('GET', '/api/health');
  },

  async register(displayName) {
    const { publicKeySpki } = await this.ensureCryptoKeys();
    const challenge = `noking-register:${Date.now()}`;
    const signature = publicKeySpki ? await this.signPayload(challenge) : null;
    try {
      const data = await this.request('POST', '/api/identities/register', {
        displayName,
        publicKeySpki,
        honorAccepted: true,
        challenge,
        signature,
      });
      this.saveSession(data.token, data.identity);
      return data.identity;
    } catch (err) {
      if (err.status === 409) {
        // Fresh session keypair if cached key conflicted
        localStorage.removeItem(this.privKeyStorage);
        localStorage.removeItem(this.pubSpkiStorage);
        const fresh = await this.ensureCryptoKeys();
        const data = await this.request('POST', '/api/identities/register', {
          displayName,
          publicKeySpki: fresh.publicKeySpki,
          honorAccepted: true,
        });
        this.saveSession(data.token, data.identity);
        return data.identity;
      }
      throw err;
    }
  },

  async me() {
    const identity = await this.request('GET', '/api/identities/me');
    this.saveSession(null, identity);
    return identity;
  },

  async listAgreements(scope = 'mine') {
    return this.request('GET', `/api/agreements?scope=${encodeURIComponent(scope)}`);
  },

  async getAgreement(id) {
    return this.request('GET', `/api/agreements/${encodeURIComponent(id)}`);
  },

  async createAgreement(payload) {
    return this.request('POST', '/api/agreements', payload);
  },

  async joinByCode(inviteCode) {
    return this.request('POST', '/api/agreements/join', { inviteCode });
  },

  async postMessage(id, text, attachmentUrl = null) {
    return this.request('POST', `/api/agreements/${encodeURIComponent(id)}/messages`, {
      text,
      attachmentUrl,
    });
  },

  async fulfill(id, note) {
    const signature = await this.signPayload(`${id}:FULFILLED`);
    return this.request('POST', `/api/agreements/${encodeURIComponent(id)}/fulfill`, {
      note,
      signature,
    });
  },

  async confirm(id, offlineCounterpartyConfirmed = false) {
    return this.request('POST', `/api/agreements/${encodeURIComponent(id)}/confirm`, {
      offlineCounterpartyConfirmed,
    });
  },

  async dispute(id, reason) {
    return this.request('POST', `/api/agreements/${encodeURIComponent(id)}/dispute`, { reason });
  },

  saveLocalSalt(agreementId, tier, verdict, salt) {
    const map = this.getLocalSalts();
    map[`${agreementId}:${tier}`] = { verdict, salt };
    localStorage.setItem(this.saltsStorage, JSON.stringify(map));
  },

  getLocalSalts() {
    try {
      return JSON.parse(localStorage.getItem(this.saltsStorage) || '{}');
    } catch {
      return {};
    }
  },

  async juryCommit(id, tier, verdict) {
    const salt = Math.random().toString(36).slice(2) + Date.now().toString(36);
    const res = await this.request('POST', `/api/agreements/${encodeURIComponent(id)}/jury/commit`, {
      verdict,
      salt,
    });
    this.saveLocalSalt(id, tier, verdict, salt);
    return res;
  },

  async juryReveal(id, tier) {
    const entry = this.getLocalSalts()[`${id}:${tier}`];
    if (!entry) throw new Error('Не найден сохранённый секретный ключ голоса на этом устройстве');
    return this.request('POST', `/api/agreements/${encodeURIComponent(id)}/jury/reveal`, entry);
  },

  async appeal(id, reason) {
    return this.request('POST', `/api/agreements/${encodeURIComponent(id)}/appeal`, { reason });
  },

  async finalize(id) {
    return this.request('POST', `/api/agreements/${encodeURIComponent(id)}/finalize`, {});
  },

  async getMcpFeed() {
    return this.request('GET', '/api/mcp-rooms/feed');
  },

  async getDaoProposals() {
    return this.request('GET', '/api/dao/proposals');
  },

  async voteDao(proposalId, votes) {
    return this.request('POST', '/api/dao/vote', { proposalId, votes });
  },

  async uploadEvidenceFile(file) {
    const dataBase64 = await new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => resolve(reader.result);
      reader.onerror = () => reject(new Error('Не удалось прочитать файл'));
      reader.readAsDataURL(file);
    });
    return this.request('POST', '/api/uploads', {
      mimeType: file.type || 'image/jpeg',
      dataBase64,
    });
  },
};

window.NoKingApi = NoKingApi;
