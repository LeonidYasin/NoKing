export const PROTOCOL_FEE_RATE = 0.005; // 0.5%
export const ANNUAL_QV_BUDGET = 100;
export const APPEAL_WINDOW_HOURS = 72;

export const ALLOWED_EXCHANGE_TYPES = [
  'GOODS',
  'SERVICE',
  'RENTAL',
  'SUBSCRIPTION',
  'BARTER',
  'OTHER',
];

export const ALLOWED_CURRENCIES = ['RUB', 'USDC', 'BARTER'];

export const ALLOWED_STATUSES = [
  'PENDING',
  'ACTIVE',
  'FULFILLED',
  'DISPUTED',
  'APPEALABLE',
  'COMPLETED',
  'CANCELLED',
];

export const VALID_VERDICTS = ['FOR_A', 'FOR_B', 'SPLIT', 'ABSTAIN'];

export function round2(value) {
  return Math.round((Number(value) || 0) * 100) / 100;
}

export function calculateFee(amount) {
  const num = Number(amount) || 0;
  if (num <= 0) return 0;
  return round2(num * PROTOCOL_FEE_RATE);
}

/**
 * Normalizes a monetary amount roughly to USDC-equivalent solely for the
 * formal-verification stake-ceiling & Bayesian-volume guard.
 */
export function toUsdEquivalent(amount, currency = 'RUB') {
  const value = Math.max(0, Number(amount) || 0);
  if (currency === 'BARTER' || value === 0) return 0;
  if (currency === 'USDC') return value;
  // Conservative fixed parity estimate for safety-ceiling calculation (100 RUB ≈ 1 USDC)
  return round2(value / 100);
}

/**
 * Enforces the NoKing game-theory ceiling:
 * Safe deal threshold = 87.5% of backing arbitrator pool stake.
 */
export function checkStakeCeiling(amount, currency, jurorPoolStakeUsdc) {
  const usdEq = toUsdEquivalent(amount, currency);
  const poolStake = Math.max(0, Number(jurorPoolStakeUsdc) || 0);
  const maxSafeUsdc = round2(poolStake * 0.875);

  if (usdEq <= 0) {
    return {
      allowed: true,
      maxSafeUsdc,
      dealUsdcEquivalent: 0,
      reason: 'Безденежный / бартерный обмен допустим без залогового потолка.',
    };
  }
  if (usdEq <= maxSafeUsdc) {
    return {
      allowed: true,
      maxSafeUsdc,
      dealUsdcEquivalent: usdEq,
      reason: `Сумма (~$${usdEq}) укладывается в порог защиты жюри (до $${maxSafeUsdc}).`,
    };
  }
  return {
    allowed: false,
    maxSafeUsdc,
    dealUsdcEquivalent: usdEq,
    reason: `Сумма (~$${usdEq}) превышает безопасный потолок текущего пула судей ($${maxSafeUsdc}). Разбейте сделку на этапы или выберите пул с большим залогом.`,
  };
}

/**
 * Bayesian reputation resistant to micro-trade Sybil inflation (§6.2 fix).
 */
export function computeBayesianRating(completedCount, totalVolumeUsdc) {
  const n = Math.max(0, Number(completedCount) || 0);
  if (n <= 0) return 0;
  const vol = Math.max(0, Number(totalVolumeUsdc) || 0);
  const effectiveWeight = (n * Math.log(1 + vol)) / 5;
  const priorWeight = 4;
  const priorScore = 3.5;
  const raw = (priorWeight * priorScore + effectiveWeight * 5) / (priorWeight + effectiveWeight);
  return Math.round(Math.min(5, raw) * 10) / 10;
}

/**
 * Counts a jury reveal tally ignoring ABSTAIN-trap votes (§5.4 fix in REPORT.md):
 * a decision requires votesA + votesB > panelQuorum, not merely plurality against abstentions.
 */
export function tallyJuryVerdicts(verdicts, panelSize = 5) {
  const counts = { FOR_A: 0, FOR_B: 0, SPLIT: 0, ABSTAIN: 0 };
  for (const v of verdicts) {
    if (v && counts[v] !== undefined) counts[v]++;
  }
  const decisiveTotal = counts.FOR_A + counts.FOR_B + counts.SPLIT;
  const neededQuorum = Math.floor(panelSize / 2) + 1;

  if (decisiveTotal < neededQuorum) {
    return {
      decided: false,
      outcome: 'NO_QUORUM',
      counts,
      summary: `Недостаточно решающих голосов (${decisiveTotal}/${neededQuorum}, воздержались: ${counts.ABSTAIN}). Нужен перевыбор жюри.`,
    };
  }

  if (counts.FOR_A > counts.FOR_B && counts.FOR_A >= counts.SPLIT) {
    return {
      decided: true,
      outcome: 'FOR_A',
      counts,
      summary: `Большинство жюри (${counts.FOR_A} из ${decisiveTotal}) поддержало сторону А (исполнителя).`,
    };
  }
  if (counts.FOR_B > counts.FOR_A && counts.FOR_B >= counts.SPLIT) {
    return {
      decided: true,
      outcome: 'FOR_B',
      counts,
      summary: `Большинство жюри (${counts.FOR_B} из ${decisiveTotal}) поддержало сторону Б (заказчика).`,
    };
  }
  return {
    decided: true,
    outcome: 'SPLIT',
    counts,
    summary: `Компромиссное решение (50/50 / возврат по договорённости). Голоса: А=${counts.FOR_A}, Б=${counts.FOR_B}, компромисс=${counts.SPLIT}.`,
  };
}

export function quadraticCost(votes) {
  const v = Number(votes) || 0;
  return v * v;
}
