import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { computeBayesianRating } from './protocol.mjs';
import { sha256Hex, randomToken } from './crypto.mjs';

export function resolveDataDir() {
  const customPath = process.env.DATABASE_PATH;
  if (customPath) {
    return path.dirname(path.resolve(customPath));
  }
  return path.resolve(process.cwd(), 'data');
}

export function createDatabase(dbFilePath) {
  const targetPath = dbFilePath || process.env.DATABASE_PATH || path.join(resolveDataDir(), 'noking.db');
  if (targetPath !== ':memory:') {
    fs.mkdirSync(path.dirname(targetPath), { recursive: true });
  }
  const db = new DatabaseSync(targetPath);
  db.exec('PRAGMA journal_mode = WAL;');
  db.exec('PRAGMA foreign_keys = ON;');

  db.exec(`
    CREATE TABLE IF NOT EXISTS identities (
      id TEXT PRIMARY KEY,
      display_name TEXT NOT NULL,
      public_key_spki TEXT,
      token_hash TEXT UNIQUE NOT NULL,
      is_arbitrator INTEGER NOT NULL DEFAULT 0,
      arbitrator_stake REAL NOT NULL DEFAULT 0,
      completed_count INTEGER NOT NULL DEFAULT 0,
      total_volume_usdc REAL NOT NULL DEFAULT 0,
      reputation_score REAL NOT NULL DEFAULT 0,
      honor_accepted INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS agreements (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      exchange_type TEXT NOT NULL,
      currency TEXT NOT NULL DEFAULT 'RUB',
      amount REAL NOT NULL DEFAULT 0,
      fee REAL NOT NULL DEFAULT 0,
      value_a TEXT NOT NULL,
      value_b TEXT NOT NULL,
      description TEXT NOT NULL DEFAULT '',
      deadline_days INTEGER NOT NULL DEFAULT 7,
      deadline_at INTEGER NOT NULL,
      party_a_id TEXT NOT NULL,
      party_a_name TEXT NOT NULL,
      party_b_id TEXT,
      party_b_name TEXT,
      invite_code TEXT UNIQUE NOT NULL,
      mcp_room_id TEXT,
      mcp_listing_id TEXT,
      juror_pool_stake REAL NOT NULL DEFAULT 5000,
      status TEXT NOT NULL DEFAULT 'PENDING',
      dispute_reason TEXT,
      jury_tier INTEGER NOT NULL DEFAULT 0,
      jury_verdict TEXT,
      appeal_deadline_at INTEGER,
      signature_a TEXT,
      signature_b TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      FOREIGN KEY(party_a_id) REFERENCES identities(id)
    );

    CREATE INDEX IF NOT EXISTS idx_agreements_status ON agreements(status);
    CREATE INDEX IF NOT EXISTS idx_agreements_invite ON agreements(invite_code);

    CREATE TABLE IF NOT EXISTS agreement_events (
      id TEXT PRIMARY KEY,
      agreement_id TEXT NOT NULL,
      actor_id TEXT NOT NULL,
      actor_name TEXT NOT NULL,
      event_type TEXT NOT NULL,
      text TEXT NOT NULL,
      attachment_url TEXT,
      signature TEXT,
      created_at INTEGER NOT NULL,
      FOREIGN KEY(agreement_id) REFERENCES agreements(id) ON DELETE CASCADE
    );

    CREATE INDEX IF NOT EXISTS idx_events_agreement ON agreement_events(agreement_id, created_at);

    CREATE TABLE IF NOT EXISTS jury_votes (
      id TEXT PRIMARY KEY,
      agreement_id TEXT NOT NULL,
      tier INTEGER NOT NULL DEFAULT 1,
      juror_id TEXT NOT NULL,
      juror_name TEXT NOT NULL,
      commit_hash TEXT NOT NULL,
      verdict TEXT,
      salt TEXT,
      committed_at INTEGER NOT NULL,
      revealed_at INTEGER,
      UNIQUE(agreement_id, tier, juror_id),
      FOREIGN KEY(agreement_id) REFERENCES agreements(id) ON DELETE CASCADE
    );

    CREATE TABLE IF NOT EXISTS dao_proposals (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      description TEXT NOT NULL,
      category TEXT NOT NULL DEFAULT 'Протокол',
      base_for INTEGER NOT NULL DEFAULT 0,
      base_against INTEGER NOT NULL DEFAULT 0,
      days_left INTEGER NOT NULL DEFAULT 7,
      created_at INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS dao_votes (
      proposal_id TEXT NOT NULL,
      voter_id TEXT NOT NULL,
      votes INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      PRIMARY KEY(proposal_id, voter_id),
      FOREIGN KEY(proposal_id) REFERENCES dao_proposals(id) ON DELETE CASCADE
    );
  `);

  seedInitialData(db);
  return db;
}

export function inTx(db, fn) {
  db.exec('BEGIN IMMEDIATE');
  try {
    const result = fn();
    db.exec('COMMIT');
    return result;
  } catch (err) {
    db.exec('ROLLBACK');
    throw err;
  }
}

function seedInitialData(db) {
  const now = Date.now();
  const idCount = db.prepare('SELECT COUNT(*) AS c FROM identities').get().c;
  if (idCount === 0) {
    const seedArbitrators = [
      ['nk_pool_01', 'Арбитр-1 (ЖК Союз)', 2500, 18, 4200],
      ['nk_pool_02', 'Арбитр-2 (Инженер)', 2500, 14, 3100],
      ['nk_pool_03', 'Арбитр-3 (Юрист)', 3000, 22, 6100],
      ['nk_pool_04', 'Арбитр-4 (Логист)', 2000, 11, 1950],
      ['nk_pool_05', 'Арбитр-5 (Медиатор)', 2500, 16, 3800],
    ];
    const insertId = db.prepare(`
      INSERT INTO identities (
        id, display_name, public_key_spki, token_hash, is_arbitrator,
        arbitrator_stake, completed_count, total_volume_usdc, reputation_score, honor_accepted, created_at
      ) VALUES (?, ?, NULL, ?, 1, ?, ?, ?, ?, 1, ?)
    `);
    for (const [id, name, stake, cnt, vol] of seedArbitrators) {
      const score = computeBayesianRating(cnt, vol);
      insertId.run(id, name, sha256Hex(randomToken('seed')), stake, cnt, vol, score, now);
    }
  }

  const propCount = db.prepare('SELECT COUNT(*) AS c FROM dao_proposals').get().c;
  if (propCount === 0) {
    const insertProp = db.prepare(`
      INSERT INTO dao_proposals (id, title, description, category, base_for, base_against, days_left, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    `);
    insertProp.run(
      'NK-DAO-01',
      'Потолок сделки привязан к залогу судей (87.5%)',
      'Не принимать в арбитраж сделки дороже цены подкупа большинства судейского пула.',
      'Безопасность',
      84,
      11,
      6,
      now,
    );
    insertProp.run(
      'NK-DAO-02',
      'Обязательная закрытая урна (Commit-Reveal + ZK) в спорах',
      'Скрывать голоса судей до окончания окна голосования, чтобы исключить стадный эффект и подкуп p+ε.',
      'Суд присяжных',
      92,
      7,
      5,
      now,
    );
    insertProp.run(
      'NK-DAO-03',
      'Отзывное делегирование в сотах Данбара (~150 человек)',
      'Разрешить жителям передавать голос профильному соседу с мгновенным отзывом в два клика.',
      'Сообщество',
      69,
      19,
      9,
      now,
    );
  }
}

export function getPoolStats(db) {
  const poolRow = db.prepare(`
    SELECT COUNT(*) AS arbitratorsCount,
           COALESCE(SUM(arbitrator_stake), 0) AS totalStake
    FROM identities
    WHERE is_arbitrator = 1 AND arbitrator_stake > 0
  `).get();
  const agRow = db.prepare(`
    SELECT
      COUNT(*) AS totalAgreements,
      SUM(CASE WHEN status IN ('PENDING','ACTIVE','FULFILLED') THEN 1 ELSE 0 END) AS activeCount,
      SUM(CASE WHEN status IN ('DISPUTED','APPEALABLE') THEN 1 ELSE 0 END) AS disputeCount,
      SUM(CASE WHEN status = 'COMPLETED' THEN 1 ELSE 0 END) AS completedCount
    FROM agreements
  `).get();

  const totalStake = Math.max(5000, Number(poolRow?.totalStake || 0));
  return {
    arbitratorsCount: Number(poolRow?.arbitratorsCount || 0),
    totalPoolStakeUsdc: totalStake,
    maxSafeDealUsdc: Math.round(totalStake * 0.875 * 100) / 100,
    totalAgreements: Number(agRow?.totalAgreements || 0),
    activeCount: Number(agRow?.activeCount || 0),
    disputeCount: Number(agRow?.disputeCount || 0),
    completedCount: Number(agRow?.completedCount || 0),
  };
}
