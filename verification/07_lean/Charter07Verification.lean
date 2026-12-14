/-
  Charter07Verification.lean — Формальная верификация и поиск новых тупиков «Хартии сообщества v0.7» в Lean 4.

  Написано на чистом ядре Lean 4 (без Mathlib и без `sorry`, `axiom`, `native_decide`).
  Все основные свойства доказаны общими теоремами (`∀`) для произвольных чисел.

  Что проверяется в v0.7 (включая 3 запроса из дискуссии и аудит власти Ведущего):
  a) Режим возобновления v0.7: ≤ 3 кандидатов одновременно, учёт кандидатов с ≥ 1 делом
     для выхода из режима, но коллизия при `activeCitizens = 1` + `2` таких кандидата
     (режим выключен, хотя с правом голоса остался один гражданин).
  b) Казначеи v0.7: уход обоих -> 1 хранитель (доброволец / активный / из всех граждан),
     бессрочный мандат + стоп взносов на 30-й день; пробел при отказе или молчании неактивного.
  c) Сжатие органов v0.7: гистерезис 50 -> 40 (Рабочий совет) и 150 -> 120 (Хранители) без мёртвой зоны.
  d) Споры, предел повторов и временная защита Ведущего (Раздел 7 v0.7):
     1) при `nonParties ≥ 5` и запущенном голосовании предел `≤ 2` раундов закрывает спор за ≤ 58 дней;
     2) НАХОДКА #1 (бесконечная мера!): снятый порог 60 дней + требование `≥ 5` участников без сторон
        делает закрытие невозможным при `nonParties < 5` -> мера Ведущего сохраняется вечно;
     3) НАХОДКА #2 (давление через Ведущего!): нет самоотвода Ведущего при его конфликте интересов,
        и необязательность передачи собранию на 30-й день оставляет меру без подтверждения.
  e) ЧС 88/28 и Кондорсе `k=3 > k=1`, `k=5 > k=3` (для произвольных `1/2 < p < 1`).
-/

namespace Charter07.Verification

/-! ============================================================================
    a) РЕЖИМ ВОЗОБНОВЛЕНИЯ v0.7 И КОЛЛИЗИЯ ВЫХОДА ПО КАНДИДАТАМ (Раздел 3)
    ============================================================================ -/

structure ResumptionStateV07 where
  totalCitizens          : Nat
  activeCitizens         : Nat
  candidatesCount        : Nat
  candidatesWithOneDeed  : Nat
  guests                 : Nat
  activeRemainingUnan    : Bool
  deriving DecidableEq, Repr

def inResumptionModeV07 (s : ResumptionStateV07) : Bool :=
  decide (s.activeCitizens + s.candidatesWithOneDeed < 3)

def canAdmitCandidateResumptionV07 (s : ResumptionStateV07) : Prop :=
  s.totalCitizens > 0 ∧
  s.guests > 0 ∧
  inResumptionModeV07 s = true ∧
  s.candidatesCount < 3 ∧
  s.activeRemainingUnan = true

/-- ТЕОРЕМА A1 (Условие выхода из режима возобновления и защита от массовой накрутки):
    1) Пока `candidatesCount < 3` (и соблюдены условия), больше 3 кандидатов одновременно не принимается;
    2) Как только `activeCitizens + candidatesWithOneDeed ≥ 3`, режим возобновления закрывается
       без ожидания 3 месяцев (в т.ч. при `1` гражданине и `2` кандидатах с 1 делом). -/
theorem charter07_resumption_cap_and_exit_condition
    (s : ResumptionStateV07)
    (hExit : s.activeCitizens + s.candidatesWithOneDeed ≥ 3) :
    inResumptionModeV07 s = false ∧ ¬ canAdmitCandidateResumptionV07 s := by
  have hFalse : inResumptionModeV07 s = false := by
    unfold inResumptionModeV07
    exact decide_eq_false (by omega)
  refine ⟨hFalse, ?_⟩
  intro ⟨_, _, hIn, _, _⟩
  simp [hFalse] at hIn

/-- ТЕОРЕМА A2 (Находка v0.7: при `activeCitizens = 1` и `candidatesWithOneDeed = 2`
    режим возобновления УЖЕ выключен, хотя с правом голоса ровно 1 гражданин):
    Кандидаты до 3 мес. и 2 дел ещё не имеют права голоса, но формально вывели сообщество
    из режима возобновления — в результате кворумы и поручительства висят на 1–2 гражданах. -/
theorem charter07_exit_resumption_leaves_only_one_voting_citizen
    (total guests cands : Nat)
    (hTotalPos : total > 0) :
    let s : ResumptionStateV07 :=
      { totalCitizens := total, activeCitizens := 1
      , candidatesCount := cands, candidatesWithOneDeed := 2
      , guests := guests, activeRemainingUnan := true }
    inResumptionModeV07 s = false ∧ s.totalCitizens > 0 ∧ s.activeCitizens = 1 := by
  dsimp only
  refine ⟨?_, hTotalPos, rfl⟩
  simp [inResumptionModeV07]

/-! ============================================================================
    b) КАЗНАЧЕИ v0.7: БЕССРОЧНЫЙ ХРАНИТЕЛЬ, СТОП НА 30-Й ДЕНЬ И МОЛЧАНИЕ (Раздел 5)
    ============================================================================ -/

inductive CustodianSourceV07 where
  | volunteer
  | activeLottery
  | inactiveFallbackLottery
  | noneBecauseZeroCitizens
  deriving DecidableEq, Repr

structure BothExitTreasuryV07 where
  totalCitizens      : Nat
  activeCitizens     : Nat
  volunteerAvailable : Bool
  daysSinceExit      : Nat
  newTreasurersReady : Bool
  depositsStopped    : Bool
  custodianResponded : Bool
  deriving DecidableEq, Repr

def pickCustodianSourceV07 (t : BothExitTreasuryV07) : CustodianSourceV07 :=
  if t.totalCitizens = 0 then .noneBecauseZeroCitizens
  else if t.volunteerAvailable then .volunteer
  else if t.activeCitizens > 0 then .activeLottery
  else .inactiveFallbackLottery

def custodianHasOngoingMandateV07 (t : BothExitTreasuryV07) : Bool :=
  decide (t.totalCitizens > 0)

def depositsStoppedV07 (t : BothExitTreasuryV07) : Bool :=
  t.depositsStopped || decide (t.daysSinceExit ≥ 30)

/-- ТЕОРЕМА B1 (Бессрочный мандат хранителя при ≥ 1 гражданине и прекращение взносов на 30-й день):
    Для любого дня `d ≥ 30` и любого числа активных (вкл. `< 3`), пока `totalCitizens > 0`,
    хранитель назначается без обрыва на 31-й день, а взносы остановлены. -/
theorem charter07_both_exit_custodian_never_expires_and_stops_deposits
    (t : BothExitTreasuryV07) (hTotal : t.totalCitizens > 0) (hDays : t.daysSinceExit ≥ 30) :
    pickCustodianSourceV07 t ≠ .noneBecauseZeroCitizens ∧
    custodianHasOngoingMandateV07 t = true ∧
    depositsStoppedV07 t = true := by
  have hNe0 : t.totalCitizens ≠ 0 := by omega
  refine ⟨?_, ?_, ?_⟩
  · unfold pickCustodianSourceV07
    simp [hNe0]
    cases t.volunteerAvailable <;> simp
    · by_cases hAct : t.activeCitizens > 0 <;> simp [hAct]
  · unfold custodianHasOngoingMandateV07
    exact decide_eq_true hTotal
  · unfold depositsStoppedV07
    have hD : decide (t.daysSinceExit ≥ 30) = true := decide_eq_true hDays
    simp [hD]

/-- ТЕОРЕМА B2 (Находка v0.7: при `activeCitizens = 0` жребий из неактивных граждан может
    выбрать неактивного участника, который не отвечает или отказался по Разделу 7). -/
theorem charter07_inactive_lottery_custodian_can_be_unresponsive
    (t : BothExitTreasuryV07)
    (hTotal : t.totalCitizens > 0) (hNoVol : t.volunteerAvailable = false)
    (hNoActive : t.activeCitizens = 0) (hSilent : t.custodianResponded = false) :
    pickCustodianSourceV07 t = .inactiveFallbackLottery ∧
    t.custodianResponded = false := by
  have hNe0 : t.totalCitizens ≠ 0 := by omega
  refine ⟨?_, hSilent⟩
  unfold pickCustodianSourceV07
  simp [hNe0, hNoVol, hNoActive]

/-! ============================================================================
    c) СЖАТИЕ ОРГАНОВ v0.7: ГИСТЕРЕЗИС 50/40 И 150/120 (Раздел 5)
    ============================================================================ -/

def councilRequiredV07 (currentlyExists : Bool) (citizens : Nat) : Bool :=
  if citizens > 50 then true
  else if citizens < 40 then false
  else currentlyExists

def guardiansRequiredV07 (currentlyExists : Bool) (citizens : Nat) : Bool :=
  if citizens > 150 then true
  else if citizens < 120 then false
  else currentlyExists

/-- ТЕОРЕМА C1 (Строгая разделённость порогов гистерезиса: нет мгновенного дребезга создания/роспуска). -/
theorem charter07_organ_hysteresis_clean (c : Nat) :
    (c > 50 → councilRequiredV07 false c = true ∧ councilRequiredV07 true c = true) ∧
    (c < 40 → councilRequiredV07 false c = false ∧ councilRequiredV07 true c = false) ∧
    (40 ≤ c ∧ c ≤ 50 → councilRequiredV07 true c = true ∧ councilRequiredV07 false c = false) ∧
    (c > 150 → guardiansRequiredV07 false c = true ∧ guardiansRequiredV07 true c = true) ∧
    (c < 120 → guardiansRequiredV07 false c = false ∧ guardiansRequiredV07 true c = false) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro h; simp [councilRequiredV07, h]
  · intro h; simp [councilRequiredV07, h, Nat.not_lt_of_ge (by omega : c ≤ 50)]
  · intro ⟨h1, h2⟩
    have hn1 : ¬ (c > 50) := by omega
    have hn2 : ¬ (c < 40) := by omega
    simp [councilRequiredV07, hn1, hn2]
  · intro h; simp [guardiansRequiredV07, h]
  · intro h; simp [guardiansRequiredV07, h, Nat.not_lt_of_ge (by omega : c ≤ 150)]

/-! ============================================================================
    d) СПОРЫ, ВЛАСТЬ ВЕДУЩЕГО И БЕСКОНЕЧНАЯ МЕРА ПРИ `< 5` (Раздел 7 v0.7)
    ============================================================================ -/

inductive DisputeStageV07 where
  | mediationWaiting (day : Nat)
  | assemblyRound1 (dayInRound : Nat) (measureActive : Bool)
  | assemblyRound2 (dayInRound : Nat) (measureActive : Bool)
  | fallbackTurnout (attendeesNonParty : Nat) (measureActive : Bool)
  | closed (outcomeApproved : Bool)
  deriving DecidableEq, Repr

structure DisputeParamsV07 where
  nonPartyEligible : Nat
  attendeesRound1  : Nat
  attendeesRound2  : Nat
  attendeesFinal   : Nat
  yesFinal         : Nat
  noFinal          : Nat
  attendeesBound   : attendeesFinal ≤ nonPartyEligible
  deriving DecidableEq, Repr

/-- Финал эскалации по правилам v0.7:
    1) Не более 2 раундов по 14 дней на собрании (`roundsCount ≤ 2`);
    2) Если кворум ≥ 50% не собран дважды, решают пришедшие при условии `attendeesFinal ≥ 5`;
    3) Если `attendeesFinal < 5`, решение не выносится и мера сохраняется (`До решения меры сохраняются`). -/
def stepAfterTwoFailedRoundsV07 (p : DisputeParamsV07) : DisputeStageV07 :=
  if p.attendeesFinal ≥ 5 then
    .closed (decide (3 * p.yesFinal ≥ 2 * (p.yesFinal + p.noFinal) ∧ p.yesFinal > p.noFinal))
  else
    .fallbackTurnout p.attendeesFinal true  -- мера остаётся включённой!

/-- ТЕОРЕМА D1 (Когда без сторон есть ≥ 5 пришедших, предел 2 повторов гарантирует закрытие
    спора и снятие неограниченной длительности временной меры в конечный срок ≤ 58 дней). -/
theorem charter07_dispute_terminates_when_five_nonparties_attend
    (p : DisputeParamsV07) (hFive : p.attendeesFinal ≥ 5) (r1Days r2Days : Nat)
    (hr1 : r1Days ≤ 14) (hr2 : r2Days ≤ 14) :
    (30 + r1Days + r2Days ≤ 58) ∧
    ∃ b : Bool, stepAfterTwoFailedRoundsV07 p = .closed b := by
  refine ⟨by omega, ?_⟩
  unfold stepAfterTwoFailedRoundsV07
  simp [hFive]

/-- ТЕОРЕМА D2 (КРИТИЧЕСКАЯ НАХОДКА v0.7: снятый порог 60 дней + требование `≥ 5` без сторон
    порождает БЕСКОНЕЧНУЮ временную меру при `nonPartyEligible < 5`):
    В малом сообществе (напр. `total ≤ 6` активных, т.е. `nonPartyEligible ≤ 4`),
    даже при 100% явке всех участников без сторон `attendeesFinal ≤ nonPartyEligible < 5`,
    поэтому шаг 3 не срабатывает, а мера Ведущего сохраняется БЕССРОЧНО! -/
theorem charter07_measure_persists_forever_when_fewer_than_5_nonparties
    (p : DisputeParamsV07) (hSmall : p.nonPartyEligible < 5) :
    stepAfterTwoFailedRoundsV07 p = .fallbackTurnout p.attendeesFinal true := by
  have hLt5 : p.attendeesFinal < 5 := Nat.lt_of_le_of_lt p.attendeesBound hSmall
  unfold stepAfterTwoFailedRoundsV07
  simp [Nat.not_le_of_gt hLt5]

/-- Модель власти Ведущего в день 0:
    1) текст не запрещает Ведущему вводить меру, даже если сам Ведущий — сторона спора / заинтересован;
    2) текст не фиксирует автоматического вынесения на собрание на 30-й день («вправе передать»). -/
structure FacilitatorMeasurePowerV07 where
  facilitatorHasPersonalInterest : Bool
  day0MeasureImposed             : Bool
  escalationRequestedAfterDay30  : Bool
  assemblyVoted                  : Bool
  deriving DecidableEq, Repr

def measureRemainsUncheckedV07 (f : FacilitatorMeasurePowerV07) : Bool :=
  f.day0MeasureImposed && !f.assemblyVoted

/-- ТЕОРЕМА D3 (Находка v0.7: уязвимость давления через меру Ведущего):
    Даже если Ведущий заинтересован (`facilitatorHasPersonalInterest = true`) или
    сторона, которой выгодна мера, не запрашивает эскалацию после 30-го дня (`escalationRequestedAfterDay30 = false`),
    введённая в день 0 мера остаётся без проверки собранием (`measureRemainsUncheckedV07 = true`). -/
theorem charter07_facilitator_measure_pressure_gap
    (f : FacilitatorMeasurePowerV07)
    (hImposed : f.day0MeasureImposed = true)
    (hNoVote : f.assemblyVoted = false) :
    measureRemainsUncheckedV07 f = true := by
  unfold measureRemainsUncheckedV07
  simp [hImposed, hNoVote]

/-! ============================================================================
    e) КОНДОРСЕ `k=3 > k=1` И `k=5 > k=3` ДЛЯ ПРОИЗВОЛЬНОГО `1/2 < p < 1`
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

end Charter07.Verification
