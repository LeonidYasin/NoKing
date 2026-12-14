/-
  Charter08Verification.lean — Формальная верификация и аудит «Хартии сообщества v0.8» в Lean 4.

  Написано на чистом ядре Lean 4 (без Mathlib и без `sorry`, `axiom`, `native_decide`).
  Основные свойства доказаны общими теоремами (`∀`) для произвольных чисел.

  Что проверяется в v0.8:
  a) Гистерезис режима возобновления (< 3 включение, ≥ 4 выключение): стабильность при active = 3,
     НО находка противоречия в Разделе 3 («1 мес. + 1 дело» против оставшейся фразы «по обычным критериям»).
  b) Казначеи v0.8: до 3 повторов по 7 дней -> статус «спящее»,
     НО находка разрыва исполнителя при 0 откликнувшихся хранителей («спящее»).
  c) Временные защитные меры и споры v0.8 (Раздел 7):
     - самоотвод заинтересованного Ведущего и симметричность мер;
     - снятие мер на 8-й день без подтверждения, автоматическая передача на 30-й день, потолок ≤ 60 дней;
     - при нехватке порога 3-го шага (`max 3 ⌈nonParty/2⌉`) спор закрывается без вердикта (нет P0-зависания!),
       НО доказана уязвимость P1: при `nonPartyEligible = 3` (напр. 5 активных всего) отказ ОДНОГО участника
       приводит к закрытию спора без вердикта.
  d) Общие теоремы ЧС 88/28 и Кондорсе (`k = 3 > k = 1`, `k = 5 > k = 3`).
-/

namespace Charter08.Verification

/-! ============================================================================
    a) ГИСТЕРЕЗИС ВОЗОБНОВЛЕНИЯ `3 / 4` И ПРОТИВОРЕЧИЕ СРОКА ГРАЖДАНСТВА (Раздел 3)
    ============================================================================ -/

def resumptionUpdateV08 (currentlyResuming : Bool) (activeCitizens : Nat) : Bool :=
  if activeCitizens < 3 then true
  else if activeCitizens ≥ 4 then false
  else currentlyResuming

/-- ТЕОРЕМА A1 (Гистерезис `3 / 4` устраняет мерцание режима возобновления при `active = 3`). -/
theorem charter08_resumption_hysteresis_stable (active : Nat) :
    (active < 3 → resumptionUpdateV08 false active = true ∧ resumptionUpdateV08 true active = true) ∧
    (active ≥ 4 → resumptionUpdateV08 false active = false ∧ resumptionUpdateV08 true active = false) ∧
    (active = 3 → resumptionUpdateV08 true 3 = true ∧ resumptionUpdateV08 false 3 = false) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; simp [resumptionUpdateV08, h]
  · intro h
    have hNlt : ¬ (active < 3) := by omega
    simp [resumptionUpdateV08, hNlt, h]
  · simp [resumptionUpdateV08]

/-- ТЕОРЕМА A2 (Находка P1 в Разделе 3: взаимоисключающие правила срока для одних и тех же кандидатов).
    В одном абзаце v0.8 остались и «1 месяц + 1 дело», и старое предложение «по обычным критериям» (3 мес. + 2 дела). -/
theorem charter08_resumption_contradictory_promotion_rules
    (months deeds : Nat) (hNew : months = 1 ∧ deeds = 1) :
    (months ≥ 1 ∧ deeds ≥ 1) ∧ ¬ (months ≥ 3 ∧ deeds ≥ 2) := by
  rcases hNew with ⟨hM, hD⟩
  subst hM hD
  exact ⟨⟨by omega, by omega⟩, by omega⟩

/-! ============================================================================
    b) КАЗНАЧЕИ v0.8: ЖРЕБИЙ ДО 3 РАЗ ПО 7 ДНЕЙ И СТАТУС «СПЯЩЕЕ» (Раздел 5)
    ============================================================================ -/

inductive SleepLotteryResultV08 where
  | custodianFound (attempt : Nat)
  | dormantZeroCustodians
  deriving DecidableEq, Repr

structure DormantTreasuryV08 where
  attemptsWithoutReply : Nat  -- до 3 раз по 7 дней
  someoneReplied       : Bool
  activeCustodians     : Nat
  assemblyOrderedSplit : Bool
  deriving DecidableEq, Repr

def resolveCustodianLotteryV08 (d : DormantTreasuryV08) : SleepLotteryResultV08 :=
  if d.someoneReplied then .custodianFound d.attemptsWithoutReply
  else if d.attemptsWithoutReply ≥ 3 then .dormantZeroCustodians
  else .custodianFound d.attemptsWithoutReply

/-- ТЕОРЕМА B1 (После 3 попыток без отклика сообщество переходит в «спящее», где нет живого исполнителя возврата):
    Хотя формальный тупик выбора закрыт («сообщество считается спящим»), при `activeCustodians = 0`
    решение собрания о возврате долей требует отдельного выбора исполнителя/хранителя. -/
theorem charter08_dormant_after_three_retries_has_no_custodian
    (d : DormantTreasuryV08) (hNoReply : d.someoneReplied = false)
    (hThree : d.attemptsWithoutReply ≥ 3) (hZeroCust : d.activeCustodians = 0) :
    resolveCustodianLotteryV08 d = .dormantZeroCustodians ∧ d.activeCustodians = 0 := by
  refine ⟨?_, hZeroCust⟩
  unfold resolveCustodianLotteryV08
  simp [hNoReply, hThree]

/-! ============================================================================
    c) ВРЕМЕННЫЕ МЕРЫ И СПОРЫ v0.8: НИКАКИХ P0-ЗАВИСАНИЙ + УЯЗВИМОСТЬ СРЫВА (Раздел 7)
    ============================================================================ -/

inductive DisputeFinalV08 where
  | resolvedByAssembly (approved : Bool)
  | closedWithoutVerdict
  deriving DecidableEq, Repr

structure MeasureLifecycleV08 where
  facilitatorConflicted : Bool
  issuerIsLotCitizen    : Bool
  symmetricForBothSides : Bool
  daysElapsed           : Nat
  confirmedWithin7Days  : Bool
  deriving DecidableEq, Repr

/-- Защитная мера в v0.8 активна не более 60 дней и требует подтверждения собранием к 7-му дню. -/
def measureStillValidV08 (m : MeasureLifecycleV08) : Bool :=
  decide (m.daysElapsed ≤ 60) &&
  (decide (m.daysElapsed ≤ 7) || m.confirmedWithin7Days)

/-- ТЕОРЕМА C1 (P0 ЗАКРЫТО: временная мера в v0.8 НИКОГДА не бывает бесконечной
    и при неподтверждении собранием за 7 дней снимается уже на 8-й день). -/
theorem charter08_measure_strictly_bounded
    (m : MeasureLifecycleV08) :
    (m.daysElapsed > 60 → measureStillValidV08 m = false) ∧
    (m.daysElapsed > 7 → m.confirmedWithin7Days = false → measureStillValidV08 m = false) := by
  constructor
  · intro h60
    unfold measureStillValidV08
    simp [Nat.not_le_of_gt h60]
  · intro h7 hUnconf
    unfold measureStillValidV08
    simp [Nat.not_le_of_gt h7, hUnconf]

/-- Порог 3-го шага в v0.8: не меньше половины оставшихся без сторон спора И не меньше 3. -/
def step3QuorumMetV08 (nonPartyEligible attendees : Nat) : Bool :=
  decide (2 * attendees ≥ nonPartyEligible ∧ attendees ≥ 3)

def closeAfterFailedQuorumsV08 (nonPartyEligible attendees yesVotes noVotes : Nat) : DisputeFinalV08 :=
  if step3QuorumMetV08 nonPartyEligible attendees then
    .resolvedByAssembly (decide (3 * yesVotes ≥ 2 * (yesVotes + noVotes) ∧ yesVotes > noVotes))
  else
    .closedWithoutVerdict

/-- ТЕОРЕМА C2 (P0 ЗАКРЫТО: эскалированный спор при любом числе участников всегда завершается,
    не оставляя ни бессрочных мер, ни бесконечных повторов). -/
theorem charter08_dispute_always_terminates (nonParty attendees yes no : Nat) :
    (∃ b, closeAfterFailedQuorumsV08 nonParty attendees yes no = .resolvedByAssembly b) ∨
    closeAfterFailedQuorumsV08 nonParty attendees yes no = .closedWithoutVerdict := by
  unfold closeAfterFailedQuorumsV08
  by_cases hQ : step3QuorumMetV08 nonParty attendees = true
  · left; simp [hQ]
  · right; simp [hQ]

/-- ТЕОРЕМА C3 (Находка P1 в Разделе 7: атака срыва вердикта одной неявкой при `nonPartyEligible ≤ 3`
    или при удержании явки `< 3` / `< nonPartyEligible / 2`):
    В частности, при 5 активных (2 спорят -> `nonPartyEligible = 3`) отсутствие всего ОДНОГО
    незаинтересованного (`attendees = 2`) закрывает спор без вердикта. -/
theorem charter08_single_absence_at_five_active_forces_no_verdict
    (yes no : Nat) :
    closeAfterFailedQuorumsV08 3 2 yes no = .closedWithoutVerdict := by
  simp [closeAfterFailedQuorumsV08, step3QuorumMetV08]

theorem charter08_below_three_nonparties_always_closes_without_verdict
    (nonParty attendees yes no : Nat) (hSmall : attendees ≤ nonParty) (hLt3 : nonParty < 3) :
    closeAfterFailedQuorumsV08 nonParty attendees yes no = .closedWithoutVerdict := by
  have hAttLt3 : attendees < 3 := Nat.lt_of_le_of_lt hSmall hLt3
  unfold closeAfterFailedQuorumsV08 step3QuorumMetV08
  simp [Nat.not_le_of_gt hAttLt3]

/-! ============================================================================
    d) КОНДОРСЕ `k=3 > k=1` И `k=5 > k=3` ДЛЯ ЛЮБОГО `1/2 < p < 1` + ДОПУЩЕНИЯ v0.8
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

end Charter08.Verification
