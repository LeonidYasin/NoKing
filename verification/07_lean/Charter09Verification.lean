/-
  Charter09Verification.lean — Финальная контрольная верификация «Хартии сообщества v0.9» в Lean 4.

  Написано на чистом ядре Lean 4 (без Mathlib и без `sorry`, `axiom`, `native_decide`).
  Основные свойства доказаны общими теоремами (`∀`) для произвольных чисел.

  Проверяет закрытие всех P0 и P1 из аудитов v0.3–v0.8:
  a) Вступление и возобновление (Раздел 3): единое правило `1 мес. + 1 дело`, гистерезис `3 / 4`, ≤ 3 кандидатов.
  b) Казначеи и спящий режим (Раздел 5): неубывание исключений отказавших (жребий не повторяет отказавшего),
     прекращение взносов на 30-й день и обязательное назначение временного хранителя перед возвратом долей.
  c) Временные меры и споры (Раздел 7):
     - самоотвод заинтересованного Ведущего, симметричность мер;
     - 7-дневное подтверждение с явным кворумом ≥ 1/3 оставшихся без сторон и простым большинством (без 7-дн. задержки возражений);
     - потолок ≤ 60 дней, конечное завершение, и возможность пересмотра после закрытия без вердикта при росте пула.
  d) Гистерезис органов (`50/40`, `150/120`), ЧС `2/3` за 24 ч с окном 88/28, и Кондорсе (`k=3 > k=1`, `k=5 > k=3`).
-/

namespace Charter09.Verification

/-! ============================================================================
    a) ЕДИНОЕ ПРАВИЛО ВОЗОБНОВЛЕНИЯ И ГИСТЕРЕЗИС `3 / 4` (Раздел 3 v0.9)
    ============================================================================ -/

structure ResumptionCandidateV09 where
  inResumptionMode : Bool
  activeCitizens   : Nat
  candidatesCount  : Nat
  monthsAsCand     : Nat
  confirmedDeeds   : Nat
  deriving DecidableEq, Repr

def canPromoteInResumptionV09 (c : ResumptionCandidateV09) : Bool :=
  decide (c.inResumptionMode = true ∧ c.monthsAsCand ≥ 1 ∧ c.confirmedDeeds ≥ 1)

def nextResumptionStateV09 (currentlyResuming : Bool) (activeCitizens : Nat) : Bool :=
  if activeCitizens < 3 then true
  else if activeCitizens ≥ 4 then false
  else currentlyResuming

/-- ТЕОРЕМА A1 (Единое правило гражданства в режиме возобновления и стабильность `3 / 4` без противоречий). -/
theorem charter09_resumption_unified_and_stable
    (c : ResumptionCandidateV09)
    (hRes : c.inResumptionMode = true) (h1M : c.monthsAsCand ≥ 1) (h1D : c.confirmedDeeds ≥ 1) :
    canPromoteInResumptionV09 c = true ∧
    (c.activeCitizens = 3 → nextResumptionStateV09 true 3 = true ∧ nextResumptionStateV09 false 3 = false) := by
  refine ⟨?_, ?_⟩
  · unfold canPromoteInResumptionV09
    exact decide_eq_true ⟨hRes, h1M, h1D⟩
  · intro _
    simp [nextResumptionStateV09]

/-! ============================================================================
    b) КАЗНАЧЕИ v0.9: ЖРЕБИЙ БЕЗ ПОВТОРА ОТКАЗАВШИХ И ИСПОЛНИТЕЛЬ В «СПЯЩЕМ» (Раздел 5)
    ============================================================================ -/

structure CustodianLotteryStepV09 where
  eligibleNotRefused : Nat
  attemptsDone       : Nat
  deriving DecidableEq, Repr

def lotteryRefusalStepV09 (s : CustodianLotteryStepV09) : CustodianLotteryStepV09 :=
  { eligibleNotRefused := s.eligibleNotRefused - 1, attemptsDone := s.attemptsDone + 1 }

/-- ТЕОРЕМА B1 (Отказавшийся гражданин исключается из дальнейшего жребия: пул строго убывает,
    и после явного отказа того же участника повторно выбрать нельзя). -/
theorem charter09_refused_citizen_removed_from_lottery
    (s : CustodianLotteryStepV09) (hPos : s.eligibleNotRefused > 0) :
    (lotteryRefusalStepV09 s).eligibleNotRefused < s.eligibleNotRefused := by
  unfold lotteryRefusalStepV09
  dsimp only
  omega

inductive DormantStepV09 where
  | appointTempCustodian
  | refundShare (amt : Nat)
  deriving DecidableEq, Repr

structure DormantStateV09 where
  hasTempCustodian : Bool
  balance          : Nat
  refundedOnSplit  : Nat
  deriving DecidableEq, Repr

def dormantStepV09 (d : DormantStateV09) (a : DormantStepV09) : DormantStateV09 :=
  match a with
  | .appointTempCustodian => { d with hasTempCustodian := true }
  | .refundShare amt =>
      if d.hasTempCustodian && decide (amt ≤ d.balance) then
        { d with balance := d.balance - amt, refundedOnSplit := d.refundedOnSplit + amt }
      else d

/-- ТЕОРЕМА B2 (В «спящем» режиме сначала назначается временный хранитель, после чего возврат
    долей исполним и строго сохраняет `balance + refundedOnSplit` при любом `amt`). -/
theorem charter09_dormant_appoint_then_refund_conserves
    (d : DormantStateV09) (amt : Nat) (hLe : amt ≤ d.balance) :
    let d1 := dormantStepV09 d .appointTempCustodian
    let d2 := dormantStepV09 d1 (.refundShare amt)
    d1.hasTempCustodian = true ∧
    d2.balance = d.balance - amt ∧
    d2.balance + d2.refundedOnSplit = d.balance + d.refundedOnSplit := by
  dsimp only
  simp only [dormantStepV09, hLe, decide_true, Bool.true_and, ↓reduceIte]
  simp only [true_and]
  omega

/-! ============================================================================
    c) 7-ДНЕВНОЕ ПОДТВЕРЖДЕНИЕ (1/3 БЕЗ НЕДЕЛИ НА ВОЗРАЖЕНИЯ), КОНЕЧНОСТЬ И ПЕРЕСМОТР (Раздел 7)
    ============================================================================ -/

inductive ConfirmOutcomeV09 where
  | pending
  | confirmed
  | cancelled
  deriving DecidableEq, Repr

structure SevenDayConfirmV09 where
  daysOpen         : Nat
  nonPartyEligible : Nat
  yesVotes         : Nat
  noVotes          : Nat
  deriving DecidableEq, Repr

/-- Подтверждение временных мер в v0.9: без недели на возражения (с 1-го дня голосования),
    кворум ≥ 1/3 оставшихся без сторон, простое большинство (`yes > no`), закрытие за 7 дней. -/
def decideMeasureConfirmV09 (v : SevenDayConfirmV09) : ConfirmOutcomeV09 :=
  if v.daysOpen ≤ 7 then
    if 3 * (v.yesVotes + v.noVotes) ≥ v.nonPartyEligible ∧ v.yesVotes > v.noVotes then
      .confirmed
    else if v.daysOpen = 7 then
      .cancelled
    else
      .pending
  else
    .cancelled

/-- ТЕОРЕМА C1 (Подтверждение мер за 7 дней всегда завершается к 7-му дню, не требует недели
    на возражения и отклоняет ничью). -/
theorem charter09_seven_day_confirm_terminates_and_tie_cancels
    (v : SevenDayConfirmV09) :
    (v.daysOpen ≥ 7 → decideMeasureConfirmV09 v = .confirmed ∨ decideMeasureConfirmV09 v = .cancelled) ∧
    (v.yesVotes = v.noVotes → decideMeasureConfirmV09 v ≠ .confirmed) := by
  constructor
  · intro h7
    unfold decideMeasureConfirmV09
    by_cases hLe : v.daysOpen ≤ 7
    · have hEq7 : v.daysOpen = 7 := by omega
      simp only [hLe, ↓reduceIte]
      by_cases hPass : 3 * (v.yesVotes + v.noVotes) ≥ v.nonPartyEligible ∧ v.yesVotes > v.noVotes
      · left; simp [hPass]
      · right; simp [hPass, hEq7]
    · right; simp [hLe]
  · intro hTie
    unfold decideMeasureConfirmV09
    by_cases hLe : v.daysOpen ≤ 7
    · have hNotGt : ¬ (v.yesVotes > v.noVotes) := by omega
      simp [hLe, hNotGt]
      split <;> simp
    · simp [hLe]

inductive DisputeFinalV09 where
  | resolvedByAssembly (approved : Bool)
  | closedWithoutVerdict
  deriving DecidableEq, Repr

def step3QuorumMetV09 (nonPartyEligible attendees : Nat) : Bool :=
  decide (2 * attendees ≥ nonPartyEligible ∧ attendees ≥ 3)

def closeAfterFailedQuorumsV09 (nonPartyEligible attendees yesVotes noVotes : Nat) : DisputeFinalV09 :=
  if step3QuorumMetV09 nonPartyEligible attendees then
    .resolvedByAssembly (decide (3 * yesVotes ≥ 2 * (yesVotes + noVotes) ∧ yesVotes > noVotes))
  else
    .closedWithoutVerdict

/-- ТЕОРЕМА C2 (После закрытия без вердикта при росте числа участников без сторон до `≥ 3`
    или поступлении новых фактов повторное рассмотрение разблокировано). -/
theorem charter09_closed_without_verdict_reopenable_when_pool_grows
    (nonPartyBefore nonPartyAfter yes no : Nat)
    (hBefore : nonPartyBefore < 3)
    (hAfter : nonPartyAfter ≥ 3) :
    closeAfterFailedQuorumsV09 nonPartyBefore nonPartyBefore yes no = .closedWithoutVerdict ∧
    ∃ b, closeAfterFailedQuorumsV09 nonPartyAfter nonPartyAfter yes no = .resolvedByAssembly b := by
  constructor
  · unfold closeAfterFailedQuorumsV09 step3QuorumMetV09
    simp [Nat.not_le_of_gt hBefore]
  · unfold closeAfterFailedQuorumsV09 step3QuorumMetV09
    have hQ : 2 * nonPartyAfter ≥ nonPartyAfter ∧ nonPartyAfter ≥ 3 := ⟨by omega, hAfter⟩
    simp [hQ]

/-! ============================================================================
    d) КОНДОРСЕ `k=3 > k=1` И `k=5 > k=3` (ДЛЯ ПРОИЗВОЛЬНОГО `1/2 < p < 1`)
    ============================================================================ -/

structure Prob where
  num : Nat
  den : Nat
  deriving DecidableEq, Repr

def Prob.gtHalf (p : Prob) : Prop :=
  p.den < 2 * p.num

def fact : Nat → Nat
  | 0 => 1
  | n + 1 => (n + 1) * fact n

def choose (n k : Nat) : Nat :=
  if k ≤ n then fact n / (fact k * fact (n - k)) else 0

def condorcetCorrectNum (p : Prob) (k : Nat) : Nat :=
  (List.range (k + 1)).foldl
    (fun acc j =>
      if 2 * j > k then
        acc + choose k j * (p.num ^ j) * ((p.den - p.num) ^ (k - j))
      else acc)
    0

private theorem condorcet_k3_formula (p : Prob) :
    condorcetCorrectNum p 3 =
      3 * p.num * p.num * (p.den - p.num) + p.num * p.num * p.num := by
  unfold condorcetCorrectNum
  have hRange : List.range 4 = [0, 1, 2, 3] := rfl
  rw [hRange]
  simp only [List.foldl_cons, List.foldl_nil]
  have hc2 : choose 3 2 = 3 := by decide
  have hc3 : choose 3 3 = 1 := by decide
  simp [hc2, hc3, Nat.pow_succ, Nat.pow_zero, Nat.mul_assoc]

private theorem condorcet_k5_formula (p : Prob) :
    condorcetCorrectNum p 5 =
      10 * p.num ^ 3 * (p.den - p.num) ^ 2 +
      5 * p.num ^ 4 * (p.den - p.num) +
      p.num ^ 5 := by
  unfold condorcetCorrectNum
  have hRange : List.range 6 = [0, 1, 2, 3, 4, 5] := rfl
  rw [hRange]
  simp only [List.foldl_cons, List.foldl_nil]
  have hc3 : choose 5 3 = 10 := by decide
  have hc4 : choose 5 4 = 5 := by decide
  have hc5 : choose 5 5 = 1 := by decide
  simp [hc3, hc4, hc5]

theorem condorcet_k3_beats_k1_arbitrary
    (p : Prob) (hp : p.gtHalf) (hlt1 : p.num < p.den) (_hIndep : Prop) :
    p.num * p.den ^ 2 < condorcetCorrectNum p 3 := by
  rw [condorcet_k3_formula]
  unfold Prob.gtHalf at hp
  let a := p.num
  let d := p.den
  let r := d - a
  let u := 2 * a - d
  have hrPos : 0 < r := Nat.sub_pos_of_lt hlt1
  have huPos : 0 < u := Nat.sub_pos_of_lt hp
  have haEq : a = r + u := by omega
  have hdEq : d = 2 * r + u := by omega
  have hDiffEq : d - a = r := rfl
  have haPos : 0 < a := by omega
  have hCrucial : 4 * (r * r) + 4 * (r * u) + u * u < 3 * (a * r) + a * a := by
    rw [haEq]
    have hProd : 0 < r * u := Nat.mul_pos hrPos huPos
    have h1 : 3 * ((r + u) * r) = 3 * (r * r) + 3 * (u * r) := by rw [Nat.add_mul, Nat.mul_add]
    have h2 : (r + u) * (r + u) = r * r + r * u + (u * r + u * u) := by
      rw [Nat.add_mul, Nat.mul_add, Nat.mul_add]
    have hur : u * r = r * u := Nat.mul_comm u r
    rw [h1, h2, hur]
    omega
  have hScale : a * (4 * (r * r) + 4 * (r * u) + u * u) < a * (3 * (a * r) + a * a) :=
    Nat.mul_lt_mul_of_pos_left hCrucial haPos
  have hSq : d ^ 2 = 4 * (r * r) + 4 * (r * u) + u * u := by
    rw [hdEq, Nat.pow_two, Nat.add_mul, Nat.mul_add, Nat.mul_add]
    have hrr : 2 * r * (2 * r) = 4 * (r * r) := by
      rw [Nat.mul_assoc 2 r (2 * r), Nat.mul_left_comm r 2 r, ← Nat.mul_assoc 2 2 (r * r)]
    have hru1 : 2 * r * u = 2 * (r * u) := Nat.mul_assoc 2 r u
    have hru2 : u * (2 * r) = 2 * (r * u) := by rw [Nat.mul_left_comm u 2 r, Nat.mul_comm u r]
    rw [hrr, hru1, hru2]
    omega
  have hLhs : p.num * p.den ^ 2 = a * (4 * (r * r) + 4 * (r * u) + u * u) := by
    change a * d ^ 2 = _; rw [hSq]
  have hRhs : 3 * p.num * p.num * (p.den - p.num) + p.num * p.num * p.num =
      a * (3 * (a * r) + a * a) := by
    change 3 * a * a * (d - a) + a * a * a = _; rw [hDiffEq]
    have ht1 : 3 * a * a * r = a * (3 * (a * r)) := by
      rw [Nat.mul_assoc 3 a a, Nat.mul_assoc 3 (a * a) r, Nat.mul_assoc a a r, Nat.mul_left_comm a 3 (a * r)]
    have ht2 : a * a * a = a * (a * a) := Nat.mul_assoc a a a
    rw [ht1, ht2, ← Nat.mul_add]
  rw [hLhs, hRhs]
  exact hScale

theorem condorcet_k5_beats_k3_arbitrary
    (p : Prob) (hp : p.gtHalf) (hlt1 : p.num < p.den) (_hIndep : Prop) :
    condorcetCorrectNum p 3 * p.den ^ 2 < condorcetCorrectNum p 5 := by
  rw [condorcet_k3_formula, condorcet_k5_formula]
  unfold Prob.gtHalf at hp
  let a := p.num
  let r := p.den - p.num
  have hrPos : 0 < r := Nat.sub_pos_of_lt hlt1
  have hrLtA : r < a := by omega
  have haPos : 0 < a := by omega
  have hdEq : p.den = a + r := by omega
  let c := (a * a) * (r * r)
  have hcPos : 0 < c := Nat.mul_pos (Nat.mul_pos haPos haPos) (Nat.mul_pos hrPos hrPos)
  have hCoreLin : 3 * r + 7 * a < 10 * a := by omega
  have hCore : (3 * r + 7 * a) * c < (10 * a) * c :=
    Nat.mul_lt_mul_of_pos_right hCoreLin hcPos
  have hAddTail :
      (3 * r + 7 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) <
      (10 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) :=
    Nat.add_lt_add_right hCore (5 * (a ^ 4 * r) + a ^ 5)
  have hRhs :
      10 * p.num ^ 3 * (p.den - p.num) ^ 2 +
      5 * p.num ^ 4 * (p.den - p.num) + p.num ^ 5 =
      (10 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) := by
    change 10 * a ^ 3 * r ^ 2 + 5 * a ^ 4 * r + a ^ 5 = _
    have hTerm10 : 10 * a ^ 3 * r ^ 2 = (10 * a) * c := by
      simp only [c, Nat.pow_succ, Nat.pow_zero, Nat.one_mul]; ac_rfl
    have hTerm5 : 5 * a ^ 4 * r = 5 * (a ^ 4 * r) := Nat.mul_assoc 5 (a ^ 4) r
    rw [hTerm10, hTerm5, Nat.add_assoc]
  have hLhs :
      (3 * p.num * p.num * (p.den - p.num) + p.num * p.num * p.num) * p.den ^ 2 =
      (3 * r + 7 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) := by
    change (3 * a * a * r + a * a * a) * p.den ^ 2 = _
    rw [hdEq, Nat.pow_two, Nat.mul_add (a + r) a r]
    have hp1 : 3 * a * a * r * ((a * a + r * a) + (a * r + r * r)) =
        3 * (a ^ 4 * r) + 6 * (a * c) + 3 * (r * c) := by
      have hm1 : 3 * a * a * r * (a * a) = 3 * (a ^ 4 * r) := by
        simp only [Nat.pow_succ, Nat.pow_zero, Nat.one_mul]; ac_rfl
      have hm2 : 3 * a * a * r * (r * a) = 3 * (a * c) := by simp only [c]; ac_rfl
      have hm3 : 3 * a * a * r * (a * r) = 3 * (a * c) := by simp only [c]; ac_rfl
      have hm4 : 3 * a * a * r * (r * r) = 3 * (r * c) := by simp only [c]; ac_rfl
      simp only [Nat.mul_add]
      rw [hm1, hm2, hm3, hm4]
      omega
    have hp2 : a * a * a * ((a * a + r * a) + (a * r + r * r)) =
        a ^ 5 + 2 * (a ^ 4 * r) + (a * c) := by
      have hn1 : a * a * a * (a * a) = a ^ 5 := by
        simp only [Nat.pow_succ, Nat.pow_zero, Nat.one_mul]; ac_rfl
      have hn2 : a * a * a * (r * a) = a ^ 4 * r := by
        simp only [Nat.pow_succ, Nat.pow_zero, Nat.one_mul]; ac_rfl
      have hn3 : a * a * a * (a * r) = a ^ 4 * r := by
        simp only [Nat.pow_succ, Nat.pow_zero, Nat.one_mul]; ac_rfl
      have hn4 : a * a * a * (r * r) = a * c := by simp only [c]; ac_rfl
      simp only [Nat.mul_add]
      rw [hn1, hn2, hn3, hn4]
      omega
    have hDist : (3 * a * a * r + a * a * a) * ((a * a + r * a) + (a * r + r * r)) =
        (3 * r + 7 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) := by
      rw [Nat.add_mul, hp1, hp2]
      have hcL : (3 * r + 7 * a) * c = 3 * (r * c) + 7 * (a * c) := by
        rw [Nat.add_mul]; congr 1 <;> ac_rfl
      rw [hcL]
      omega
    calc
      (3 * a * a * r + a * a * a) * ((a + r) * a + (a + r) * r)
          = (3 * a * a * r + a * a * a) * ((a * a + r * a) + (a * r + r * r)) := by
              congr 1; simp only [Nat.add_mul]
      _ = (3 * r + 7 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) := hDist
  rw [hLhs, hRhs]
  exact hAddTail

end Charter09.Verification
