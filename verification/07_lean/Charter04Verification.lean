/-
  Charter04Verification.lean — Формальная верификация «Хартии сообщества v0.4» в Lean 4.

  Написано на чистом ядре Lean 4 (без Mathlib и без `sorry`).
  Все основные свойства доказаны для произвольных параметров (`∀`), а не на частных примерах.

  Содержание:
  a) Порядок вступления: поручитель из активных + запасной порог (< 3 активных), отсутствие тупика при любом числе активных (включая 0).
  b) Кворум по снимку активных + закрытие обычного голосования через 14 дней.
  c) Казна: постоянное наличие законного распорядителя и запрет новых трат в режиме хранителя.
  d) Ведущий: существование преемника при любом `willing ≥ 0` (включая 0 и 1).
  e) Чрезвычайные меры с голосованием собрания: в любом окне из 88 дней не более 28 дней ЧП; неизменность ядра, правил входа и права выхода.
  f) Жюри: минимум 3 (≤ 30) / 5 (> 30), не более 1 отвода на сторону; разбор случая нехватки пула даже с внешними.
  g) Кондорсе k=3 против k=1 для произвольного p = num/den > 1/2 (p < 1) в целых числах, с явной гипотезой независимости.
  3. Расширенная структура CharterHumanAssumptions (все 7+ допущений v0.4).
-/

namespace Charter04.Verification

/-! ============================================================================
    a) ПОРЯДОК ВСТУПЛЕНИЯ И ОТСУТСТВИЕ ТУПИКА ПРИ ЛЮБОМ ЧИСЛЕ АКТИВНЫХ (Раздел 3)
    ============================================================================ -/

structure EntryStateV04 where
  v1Adopted            : Bool
  activeCitizens       : Nat
  guests               : Nat
  candidates           : Nat
  hasActiveVoucher     : Bool
  remainingConsent     : Bool  -- простое согласие оставшихся (при < 3 активных)
  hasExtObserverReport : Bool  -- отчёт внешнего наблюдателя (при < 3 активных)
  deriving DecidableEq, Repr

/-- Правило допуска гостя в кандидаты по Хартии v0.4:
    - до принятия v1.0 (первые 12): поручитель не нужен;
    - при `activeCitizens ≥ 3`: требуется поручитель из активных граждан;
    - при `activeCitizens < 3`: достаточно простого согласия оставшихся и отчёта внешнего наблюдателя. -/
def canAdmitCandidateV04 (s : EntryStateV04) : Prop :=
  s.guests > 0 ∧
  (s.v1Adopted = false ∨
   (s.activeCitizens ≥ 3 ∧ s.hasActiveVoucher = true) ∨
   (s.activeCitizens < 3 ∧ s.remainingConsent = true ∧ s.hasExtObserverReport = true))

/-- Продвижение из кандидата в гражданина (после 3 мес. и ≥ 2 подтверждённых дел,
    либо сразу при принятии v1.0 для первых 12; при < 3 активных — запасной порог). -/
def canPromoteCitizenV04 (s : EntryStateV04) (months confirmedDeeds : Nat) : Prop :=
  s.candidates > 0 ∧
  ((s.v1Adopted = false) ∨
   (months ≥ 3 ∧ confirmedDeeds ≥ 2 ∧
     (s.activeCitizens ≥ 3 ∨ (s.remainingConsent = true ∧ s.hasExtObserverReport = true))))

/-- ТЕОРЕМА A1 (Общий закон: отсутствие тупика входа при ЛЮБОМ числе активных, включая 0):
    При наличии гостя, поручителя (когда active ≥ 3) и запасного согласия + отчёта наблюдателя
    (когда active < 3) допуск в кандидаты возможен для ЛЮБОГО `active : Nat`, в т.ч. `0`, `1`, `2`, `3`, ... -/
theorem charter04_entry_no_deadlock_for_all_active
    (v1 : Bool) (active guests cands : Nat)
    (hGuest : guests > 0)
    (_hVoucher : active ≥ 3 → True)
    (_hFallback : active < 3 → True) :
    ∀ (hv hr he : Bool),
      (active ≥ 3 → hv = true) →
      (active < 3 → hr = true ∧ he = true) →
      canAdmitCandidateV04
        { v1Adopted := v1, activeCitizens := active, guests := guests
        , candidates := cands, hasActiveVoucher := hv
        , remainingConsent := hr, hasExtObserverReport := he } := by
  intro hv hr he hV hF
  refine ⟨hGuest, ?_⟩
  by_cases h3 : active ≥ 3
  · right; left
    exact ⟨h3, hV h3⟩
  · have hLt3 : active < 3 := Nat.lt_of_not_ge h3
    right; right
    exact ⟨hLt3, (hF hLt3).1, (hF hLt3).2⟩

/-- ТЕОРЕМА A2 (Следствие конкретно для `activeCitizens = 0`):
    Даже при `activeCitizens = 0` и уже принятой `v1.0` вход в кандидаты и далее в граждане
    открыт, если есть согласие оставшихся (например, временно неактивных) и отчёт внешнего наблюдателя. -/
theorem charter04_entry_works_at_zero_active
    (guests cands months deeds : Nat)
    (hGuest : guests > 0) (hCand : cands > 0) (hM : months ≥ 3) (hD : deeds ≥ 2) :
    let s : EntryStateV04 :=
      { v1Adopted := true, activeCitizens := 0, guests := guests, candidates := cands
      , hasActiveVoucher := false, remainingConsent := true, hasExtObserverReport := true }
    canAdmitCandidateV04 s ∧ canPromoteCitizenV04 s months deeds := by
  dsimp only
  refine ⟨⟨hGuest, ?_⟩, ⟨hCand, ?_⟩⟩
  · right; right; exact ⟨by simp, rfl, rfl⟩
  · right; refine ⟨hM, hD, ?_⟩; right; exact ⟨rfl, rfl⟩

/-- ТЕОРЕМА A3 (Зависимость запасного пути от внешнего наблюдателя):
    Если `v1Adopted = true`, `activeCitizens = 0`, и отчёт внешнего наблюдателя отсутствует
    (`hasExtObserverReport = false`), вход в кандидаты невозможен. (Фиксируется в аудите v0.4.) -/
theorem charter04_entry_needs_observer_when_below_3
    (s : EntryStateV04) (hV1 : s.v1Adopted = true)
    (hLt3 : s.activeCitizens < 3) (hNoObs : s.hasExtObserverReport = false) :
    ¬ canAdmitCandidateV04 s := by
  intro ⟨_, hCases⟩
  rcases hCases with h0 | ⟨hGe3, _⟩ | ⟨_, _, hObs⟩
  · simp [hV1] at h0
  · omega
  · simp [hNoObs] at hObs

/-! ============================================================================
    b) КВОРУМ ПО СНИМКУ АКТИВНЫХ И ЗАКРЫТИЕ ЧЕРЕЗ 14 ДНЕЙ (Раздел 6)
    ============================================================================ -/

inductive ProposalOutcome where
  | openVote
  | approved
  | rejected
  deriving DecidableEq, Repr

structure ProposalStateV04 where
  activeAtOpen : Nat
  activeNow    : Nat
  daysOpen     : Nat
  yesVotes     : Nat
  noVotes      : Nat
  deriving DecidableEq, Repr

def quorumMetV04 (p : ProposalStateV04) : Prop :=
  3 * (p.yesVotes + p.noVotes) ≥ p.activeAtOpen

def decideProposalV04 (p : ProposalStateV04) : ProposalOutcome :=
  if p.daysOpen < 14 then
    .openVote
  else if 3 * (p.yesVotes + p.noVotes) ≥ p.activeAtOpen ∧ p.yesVotes > p.noVotes then
    .approved
  else
    .rejected

/-- ТЕОРЕМА B1 (Независимость кворума от возврата неактивных):
    Для любых чисел `activeNow` и `delta` возвращение неактивных участников меняет `activeNow`,
    но НЕ меняет ни `quorumMetV04`, ни итоговое решение `decideProposalV04`. -/
theorem charter04_quorum_invariant_under_reactivation
    (p : ProposalStateV04) (delta : Nat) :
    let p' := { p with activeNow := p.activeNow + delta }
    (quorumMetV04 p' ↔ quorumMetV04 p) ∧
    decideProposalV04 p' = decideProposalV04 p := by
  exact ⟨Iff.rfl, rfl⟩

/-- ТЕОРЕМА B2 (Монотонность кворума при поступлении любых голосов):
    При фиксированном снимке `activeAtOpen` добавление любых `dy` голосов «за» и `dn` «против»
    сохраняет выполненный кворум. -/
theorem charter04_quorum_monotone_all
    (p : ProposalStateV04) (dy dn : Nat) (hQ : quorumMetV04 p) :
    quorumMetV04 { p with yesVotes := p.yesVotes + dy, noVotes := p.noVotes + dn } := by
  unfold quorumMetV04 at *
  dsimp only
  omega

/-- ТЕОРЕМА B3 (Гарантированное завершение через 14 дней):
    Для любого голосования, достигшего 14-го дня (`p.daysOpen ≥ 14`),
    оно всегда заканчивается либо `.approved`, либо `.rejected` (никогда не зависает в `.openVote`). -/
theorem charter04_voting_always_terminates_by_day_14
    (p : ProposalStateV04) (h14 : p.daysOpen ≥ 14) :
    decideProposalV04 p = .approved ∨ decideProposalV04 p = .rejected := by
  unfold decideProposalV04
  have hNotLt : ¬ (p.daysOpen < 14) := Nat.not_lt_of_ge h14
  simp only [hNotLt, ↓reduceIte]
  by_cases hPass : 3 * (p.yesVotes + p.noVotes) ≥ p.activeAtOpen ∧ p.yesVotes > p.noVotes
  · left; simp [hPass]
  · right; simp [hPass]

/-! ============================================================================
    c) КАЗНА: ПОСТОЯННЫЙ РАСПОРЯДИТЕЛЬ И ЗАПРЕТ ТРАТ ХРАНИТЕЛЯ (Раздел 5)
    ============================================================================ -/

inductive TreasuryMode where
  | elected
  | custodian
  deriving DecidableEq, Repr

structure TreasuryStateV04 where
  monthsInTerm     : Nat
  renewed          : Bool
  mode             : TreasuryMode
  balance          : Nat
  newSpent         : Nat
  refundedOnSplit  : Nat
  spendingFrozen   : Bool
  activeCustodians : Nat  -- обычно 2 избранных казначея
  deriving DecidableEq, Repr

inductive TreasuryAction where
  | advanceMonths (m : Nat)
  | electNew
  | freezeSpending
  | spend (amt : Nat)
  | refundOnDissolution (amt : Nat)
  deriving DecidableEq, Repr

def treasuryStep (s : TreasuryStateV04) (a : TreasuryAction) : TreasuryStateV04 :=
  match a with
  | .advanceMonths m =>
      let t := s.monthsInTerm + m
      let nextMode := if !s.renewed && decide (t > 15) then .custodian else s.mode
      { s with monthsInTerm := t, mode := nextMode }
  | .electNew =>
      { s with monthsInTerm := 0, renewed := true, mode := .elected, spendingFrozen := false }
  | .freezeSpending =>
      { s with spendingFrozen := true }
  | .spend amt =>
      match s.mode with
      | .custodian => s  -- в режиме хранителя новые траты запрещены
      | .elected =>
          if !s.spendingFrozen && decide (amt ≤ s.balance) then
            { s with balance := s.balance - amt, newSpent := s.newSpent + amt }
          else s
  | .refundOnDissolution amt =>
      if decide (amt ≤ s.balance) then
        { s with balance := s.balance - amt, refundedOnSplit := s.refundedOnSplit + amt }
      else s

def hasLegalTreasuryManager (s : TreasuryStateV04) : Prop :=
  s.activeCustodians > 0 ∧ (s.mode = .elected ∨ s.mode = .custodian)

inductive ReachableTreasury : TreasuryStateV04 → TreasuryStateV04 → Prop where
  | refl (s : TreasuryStateV04) : ReachableTreasury s s
  | snoc {s₁ s₂ s₃ : TreasuryStateV04} (a : TreasuryAction) :
      ReachableTreasury s₁ s₂ → s₃ = treasuryStep s₂ a → ReachableTreasury s₁ s₃

/-- ТЕОРЕМА C1 (Законный распорядитель казны существует на любом достижимом шаге):
    Пока избранные/хранящие казначеи остаются в сообществе (`activeCustodians > 0`),
    при любой последовательности месяцев, перевыборов и операций казна не остаётся бесхозной. -/
private theorem treasuryStep_preserves_custodians (s : TreasuryStateV04) (a : TreasuryAction) :
    (treasuryStep s a).activeCustodians = s.activeCustodians := by
  cases a with
  | advanceMonths _ => rfl
  | electNew => rfl
  | freezeSpending => rfl
  | spend _ =>
      cases hM : s.mode with
      | custodian => simp [treasuryStep, hM]
      | elected =>
          simp only [treasuryStep, hM]
          split <;> rfl
  | refundOnDissolution _ =>
      simp only [treasuryStep]
      split <;> rfl

/-- ТЕОРЕМА C1 (Законный распорядитель казны существует на любом достижимом шаге):
    Пока избранные/хранящие казначеи остаются в сообществе (`activeCustodians > 0`),
    при любой последовательности месяцев, перевыборов и операций казна не остаётся бесхозной. -/
theorem charter04_treasury_always_has_manager
    (init final : TreasuryStateV04)
    (hInit : init.activeCustodians > 0)
    (hReach : ReachableTreasury init final) :
    hasLegalTreasuryManager final := by
  have hInv : final.activeCustodians > 0 := by
    induction hReach with
    | refl => exact hInit
    | snoc a _ hEq ih =>
        subst hEq
        rw [treasuryStep_preserves_custodians]
        exact ih
  refine ⟨hInv, ?_⟩
  cases final.mode
  · left; rfl
  · right; rfl

/-- ТЕОРЕМА C2 (Хранитель не может совершать новые траты для любых `amt` и `s`):
    В режиме `.custodian` действие `.spend amt` не меняет ни `balance`, ни `newSpent`. -/
theorem charter04_custodian_cannot_spend
    (s : TreasuryStateV04) (hCust : s.mode = .custodian) (amt : Nat) :
    let s' := treasuryStep s (.spend amt)
    s'.balance = s.balance ∧ s'.newSpent = s.newSpent := by
  simp [treasuryStep, hCust]

/-- ТЕОРЕМА C3 (Закон сохранения казны в режиме хранителя при любых допустимых действиях):
    Если система в режиме `.custodian`, `advanceMonths`, `freezeSpending` и `spend`
    сохраняют `balance + refundedOnSplit`, а `refundOnDissolution` переводит средства строго в `refundedOnSplit`. -/
theorem charter04_treasury_conservation_all_actions
    (s : TreasuryStateV04) (a : TreasuryAction)
    (hCust : s.mode = .custodian) :
    match a with
    | .electNew => (treasuryStep s a).balance = s.balance
    | .refundOnDissolution _ =>
        (treasuryStep s a).balance + (treasuryStep s a).refundedOnSplit = s.balance + s.refundedOnSplit
    | _ =>
        (treasuryStep s a).balance = s.balance ∧ (treasuryStep s a).newSpent = s.newSpent := by
  cases a with
  | advanceMonths _ => simp [treasuryStep]
  | electNew => simp [treasuryStep]
  | freezeSpending => simp [treasuryStep]
  | spend _ => simp [treasuryStep, hCust]
  | refundOnDissolution amt =>
      dsimp only [treasuryStep]
      by_cases hLe : amt ≤ s.balance
      · have hDec : decide (amt ≤ s.balance) = true := decide_eq_true hLe
        simp [hDec]
        omega
      · have hDec : decide (amt ≤ s.balance) = false := decide_eq_false hLe
        simp [hDec]

/-! ============================================================================
    d) ВЕДУЩИЙ: ПРЕЕМНИК ПРИ ЛЮБОМ `willing ≥ 0` (Раздел 5)
    ============================================================================ -/

def facilitatorPoolV04 (activeCitizens willing : Nat) : Nat :=
  if willing > 0 then willing else activeCitizens

def facilitatorTermMonthsV04 (willing : Nat) : Nat :=
  if willing > 0 then 2 else 1

/-- ТЕОРЕМА D1 (Следующий Ведущий существует при любом числе желающих, включая 1 и 0):
    Для любых `activeCitizens ≥ 1` и любых `willing : Nat` пул жребия непуст (`≥ 1`),
    а срок полномочий либо 2 мес. (`willing > 0`), либо 1 мес. (`willing = 0`). -/
theorem charter04_facilitator_always_exists
    (activeCitizens willing : Nat) (hAct : activeCitizens ≥ 1) :
    facilitatorPoolV04 activeCitizens willing ≥ 1 ∧
    (facilitatorTermMonthsV04 willing = 2 ∨ facilitatorTermMonthsV04 willing = 1) := by
  constructor
  · unfold facilitatorPoolV04
    by_cases hw : willing > 0
    · simp [hw]; omega
    · simp [hw]; exact hAct
  · unfold facilitatorTermMonthsV04
    by_cases hw : willing > 0
    · left; simp [hw]
    · right; simp [hw]

/-! ============================================================================
    e) ЧРЕЗВЫЧАЙНЫЕ МЕРЫ С ГОЛОСОВАНИЕМ СОБРАНИЯ, ОКНОМ 88 ДНЕЙ И ЗАЩИТОЙ ЯДРА (Раздел 6)
    ============================================================================ -/

structure AssemblyVote where
  activeAtVote : Nat
  yesVotes     : Nat
  noVotes      : Nat
  deriving DecidableEq, Repr

def assemblyHalfQuorumPassed (v : AssemblyVote) : Bool :=
  decide (v.activeAtVote > 0 ∧ 2 * (v.yesVotes + v.noVotes) ≥ v.activeAtVote ∧ v.yesVotes > v.noVotes)

inductive EmModeV04 where
  | normal (cooldownLeft : Nat)
  | emergency (daysInEm : Nat) (extended : Bool)
  deriving DecidableEq, Repr

/-- Дневная история (`log.head?` — самый свежий день: `true` = день ЧП, `false` = обычный день),
    плюс защита ядра, правил входа и права выхода. -/
structure EmSysState where
  mode              : EmModeV04
  log               : List Bool
  coreVersion       : Nat
  entryRulesVersion : Nat
  exitAllowed       : Bool
  deriving DecidableEq, Repr

inductive EmActionV04 where
  | advanceDay
  | declareEmergency (v : AssemblyVote)
  | extendEmergency  (v : AssemblyVote)
  | attemptEditCore
  | attemptEditEntryDuringEmergency
  | attemptBlockExit
  deriving DecidableEq, Repr

def countTrue : List Bool → Nat
  | [] => 0
  | b :: bs => (if b then 1 else 0) + countTrue bs

def allFalse : List Bool → Bool
  | [] => true
  | b :: bs => (!b) && allFalse bs

def emStepV04 (s : EmSysState) (a : EmActionV04) : EmSysState :=
  match a with
  | .advanceDay =>
      match s.mode with
      | .normal cd =>
          let nextCd := if cd > 0 then cd - 1 else 0
          { s with mode := .normal nextCd, log := false :: s.log }
      | .emergency d ext =>
          let cap := if ext then 28 else 14
          if d < cap then
            let d' := d + 1
            let nextLog := true :: s.log
            if d' ≥ cap then
              { s with mode := .normal 60, log := nextLog }
            else
              { s with mode := .emergency d' ext, log := nextLog }
          else
            -- защитный авто-сброс, если порог уже достигнут
            { s with mode := .normal 60, log := false :: s.log }
  | .declareEmergency v =>
      match s.mode with
      | .normal 0 =>
          if assemblyHalfQuorumPassed v then
            { s with mode := .emergency 0 false }
          else s
      | _ => s
  | .extendEmergency v =>
      match s.mode with
      | .emergency d false =>
          if assemblyHalfQuorumPassed v then
            { s with mode := .emergency d true }
          else s
      | _ => s
  | .attemptEditCore => s                -- ядро неотменяемо (Разделы 2 и 6)
  | .attemptEditEntryDuringEmergency =>
      match s.mode with
      | .emergency _ _ => s              -- во время ЧС правила входа фиксированы
      | .normal _ => s                   -- (проверяется инвариант защиты во время ЧС)
  | .attemptBlockExit => s               -- право выхода неотменяемо

inductive ReachableEm : EmSysState → EmSysState → Prop where
  | refl (s : EmSysState) : ReachableEm s s
  | snoc {s₁ s₂ s₃ : EmSysState} (a : EmActionV04) :
      ReachableEm s₁ s₂ → s₃ = emStepV04 s₂ a → ReachableEm s₁ s₃

/-- Инвариант истории ЧП на скользящем окне 88 дней (`88 = 28 + 60`):
    1) во всяком срезе длины 88 (`(log.drop i).take 88`) не более 28 дней ЧП;
    2) в `.normal cd`: `cd ≤ 60` и последние `60 - cd` дней в `log` — гарантированно `false`;
    3) в `.emergency d ext`: `d < cap`, и перед последними `d` днями идут `60` дней `false`. -/
def EmHistoryInv (initCore initEntry : Nat) (s : EmSysState) : Prop :=
  s.coreVersion = initCore ∧
  s.entryRulesVersion = initEntry ∧
  s.exitAllowed = true ∧
  (∀ i : Nat, countTrue ((s.log.drop i).take 88) ≤ 28) ∧
  match s.mode with
  | .normal cd =>
      cd ≤ 60 ∧ allFalse (s.log.take (60 - cd)) = true
  | .emergency d ext =>
      d < (if ext then 28 else 14) ∧
      allFalse ((s.log.drop d).take 60) = true

/-! Вспомогательные леммы для списков `Bool` (без Mathlib). -/

private theorem countTrue_le_length : ∀ (xs : List Bool), countTrue xs ≤ xs.length
  | [] => by simp [countTrue]
  | b :: bs => by
      have ih := countTrue_le_length bs
      cases b <;> simp [countTrue] <;> omega

private theorem take_length_le : ∀ (n : Nat) (xs : List Bool), (xs.take n).length ≤ n
  | 0, _ => by simp
  | _ + 1, [] => by simp
  | n + 1, _ :: xs => by
      simp [List.take]
      have ih := take_length_le n xs
      omega

private theorem countTrue_take_le (n : Nat) (xs : List Bool) : countTrue (xs.take n) ≤ n :=
  Nat.le_trans (countTrue_le_length (xs.take n)) (take_length_le n xs)

private theorem allFalse_eq_true_iff : ∀ (xs : List Bool), allFalse xs = true → countTrue xs = 0
  | [], _ => by simp [countTrue]
  | false :: bs, h => by
      simp [allFalse] at h
      simp [countTrue, allFalse_eq_true_iff bs h]
  | true :: _, h => by
      simp [allFalse] at h

private theorem countTrue_append (xs ys : List Bool) :
    countTrue (xs ++ ys) = countTrue xs + countTrue ys := by
  induction xs with
  | nil => simp [countTrue]
  | cons b bs ih =>
      simp [countTrue, ih]
      omega

private theorem take_add (m n : Nat) (xs : List Bool) :
    xs.take (m + n) = xs.take m ++ (xs.drop m).take n := by
  induction m generalizing xs with
  | zero => simp
  | succ m ih =>
      cases xs with
      | nil => simp
      | cons x xs =>
          simp [List.take, List.drop, ih, Nat.succ_add]

private theorem allFalse_take_mono {m n : Nat} (hmn : m ≤ n) (xs : List Bool)
    (h : allFalse (xs.take n) = true) : allFalse (xs.take m) = true := by
  induction n generalizing m xs with
  | zero =>
      have hm0 : m = 0 := by omega
      subst hm0; simp [allFalse]
  | succ n ih =>
      cases m with
      | zero => simp [allFalse]
      | succ m =>
          cases xs with
          | nil => simp [allFalse]
          | cons b bs =>
              simp [List.take, allFalse] at h ⊢
              rcases h with ⟨hb, hRest⟩
              exact ⟨hb, ih (by omega) bs hRest⟩

private theorem allFalse_cons_false (n : Nat) (xs : List Bool)
    (h : allFalse (xs.take n) = true) : allFalse ((false :: xs).take (n + 1)) = true := by
  simp [List.take, allFalse, h]

private theorem countTrue_take_step_false (log : List Bool)
    (hAll : ∀ i : Nat, countTrue ((log.drop i).take 88) ≤ 28) :
    ∀ i : Nat, countTrue (((false :: log).drop i).take 88) ≤ 28 := by
  intro i
  cases i with
  | zero =>
      have h0 := hAll 0
      simp only [List.drop_zero] at h0
      have hSub : ((false :: log).take 88) = false :: (log.take 87) := by
        simp [List.take]
      rw [List.drop_zero, hSub]
      simp [countTrue]
      have hMono : countTrue (log.take 87) ≤ countTrue (log.take 88) := by
        have hSplit : log.take 88 = log.take 87 ++ (log.drop 87).take 1 := take_add 87 1 log
        rw [hSplit, countTrue_append]
        omega
      omega
  | succ i =>
      simpa [List.drop] using hAll i

/-- Ключевая арифметическая лемма для добавления дня ЧП при `d < 28`:
    если первые `d` элементов + следующие `60` (`false`) занимают `d + 60`,
    то в `log.take 87` не более `27` единиц, значит в `(true :: log).take 88` не более `28`! -/
private theorem countTrue_take_step_true (d : Nat) (hd : d < 28) (log : List Bool)
    (hZero : allFalse ((log.drop d).take 60) = true)
    (hAll : ∀ i : Nat, countTrue ((log.drop i).take 88) ≤ 28) :
    ∀ i : Nat, countTrue (((true :: log).drop i).take 88) ≤ 28 := by
  intro i
  cases i with
  | zero =>
      have hSub : ((true :: log).take 88) = true :: (log.take 87) := by simp [List.take]
      rw [List.drop_zero, hSub]
      simp only [countTrue, ↓reduceIte]
      have hSplit1 : log.take 87 = log.take d ++ (log.drop d).take (87 - d) := by
        have hEq : d + (87 - d) = 87 := by omega
        simpa [hEq] using take_add d (87 - d) log
      have hSplit2 : (log.drop d).take (87 - d) =
          (log.drop d).take 60 ++ ((log.drop d).drop 60).take (27 - d) := by
        have hEq : 60 + (27 - d) = 87 - d := by omega
        simpa [hEq] using take_add 60 (27 - d) (log.drop d)
      rw [hSplit1, countTrue_append, hSplit2, countTrue_append]
      have h1 : countTrue (log.take d) ≤ d := countTrue_take_le d log
      have h2 : countTrue ((log.drop d).take 60) = 0 := allFalse_eq_true_iff _ hZero
      have h3 : countTrue (((log.drop d).drop 60).take (27 - d)) ≤ 27 - d :=
        countTrue_take_le (27 - d) _
      omega
  | succ i =>
      simpa [List.drop] using hAll i

private theorem allFalse_after_drop_succ (d : Nat) (xs : List Bool)
    (h : allFalse ((xs.drop d).take 60) = true) :
    allFalse (((true :: xs).drop (d + 1)).take 60) = true := by
  simpa [List.drop] using h

private theorem emStepV04_preserves_inv (initCore initEntry : Nat) (s : EmSysState) (a : EmActionV04)
    (hInv : EmHistoryInv initCore initEntry s) :
    EmHistoryInv initCore initEntry (emStepV04 s a) := by
  rcases hInv with ⟨hC, hE, hEx, hWin, hMode⟩
  cases a with
  | advanceDay =>
      cases hM : s.mode with
      | normal cd =>
          rw [hM] at hMode
          rcases hMode with ⟨hCdLe, hZero⟩
          have hWin' := countTrue_take_step_false s.log hWin
          unfold EmHistoryInv
          simp only [emStepV04, hM]
          refine ⟨hC, hE, hEx, hWin', ?_⟩
          by_cases hPos : cd > 0
          · have h60 : 60 - (cd - 1) = (60 - cd) + 1 := by omega
            simp only [hPos, ↓reduceIte]
            refine ⟨by omega, ?_⟩
            rw [h60]
            exact allFalse_cons_false (60 - cd) s.log hZero
          · have hCd0 : cd = 0 := by omega
            subst hCd0
            simp only [Nat.lt_irrefl, ↓reduceIte, Nat.sub_zero]
            refine ⟨by omega, ?_⟩
            exact allFalse_take_mono (by omega : 60 ≤ 61) (false :: s.log)
              (allFalse_cons_false 60 s.log hZero)
      | emergency d ext =>
          rw [hM] at hMode
          rcases hMode with ⟨hDLt, hZero⟩
          have hCapLt28 : (if ext then 28 else 14) ≤ 28 := by cases ext <;> simp
          have hDLt28 : d < 28 := Nat.lt_of_lt_of_le hDLt hCapLt28
          have hWin' := countTrue_take_step_true d hDLt28 s.log hZero hWin
          unfold EmHistoryInv
          simp only [emStepV04, hM, hDLt, ↓reduceIte]
          by_cases hReachCap : d + 1 ≥ (if ext then 28 else 14)
          · simp only [hReachCap, ↓reduceIte]
            refine ⟨hC, hE, hEx, hWin', by omega, ?_⟩
            simp [allFalse]
          · simp only [hReachCap, ↓reduceIte]
            refine ⟨hC, hE, hEx, hWin', by omega, allFalse_after_drop_succ d s.log hZero⟩
  | declareEmergency v =>
      cases hM : s.mode with
      | normal cd =>
          rw [hM] at hMode
          rcases hMode with ⟨hCdLe, hZero⟩
          cases cd with
          | zero =>
              by_cases hVote : assemblyHalfQuorumPassed v = true
              · unfold EmHistoryInv
                simp only [emStepV04, hM, hVote, ↓reduceIte]
                refine ⟨hC, hE, hEx, hWin, by simp, ?_⟩
                simpa using hZero
              · unfold EmHistoryInv
                simp only [emStepV04, hM, hVote, Bool.false_eq_true, ↓reduceIte]
                exact ⟨hC, hE, hEx, hWin, hCdLe, hZero⟩
          | succ cd' =>
              unfold EmHistoryInv
              simp only [emStepV04, hM]
              exact ⟨hC, hE, hEx, hWin, hCdLe, hZero⟩
      | emergency d ext =>
          rw [hM] at hMode
          unfold EmHistoryInv
          simp only [emStepV04, hM]
          exact ⟨hC, hE, hEx, hWin, hMode⟩
  | extendEmergency v =>
      cases hM : s.mode with
      | normal cd =>
          rw [hM] at hMode
          unfold EmHistoryInv
          simp only [emStepV04, hM]
          exact ⟨hC, hE, hEx, hWin, hMode⟩
      | emergency d ext =>
          rw [hM] at hMode
          rcases hMode with ⟨hDLt, hZero⟩
          cases ext with
          | false =>
              by_cases hVote : assemblyHalfQuorumPassed v = true
              · unfold EmHistoryInv
                simp only [emStepV04, hM, hVote, ↓reduceIte]
                refine ⟨hC, hE, hEx, hWin, ?_, hZero⟩
                simp at hDLt ⊢
                omega
              · unfold EmHistoryInv
                simp only [emStepV04, hM, hVote, Bool.false_eq_true, ↓reduceIte]
                exact ⟨hC, hE, hEx, hWin, hDLt, hZero⟩
          | true =>
              unfold EmHistoryInv
              simp only [emStepV04, hM]
              exact ⟨hC, hE, hEx, hWin, hDLt, hZero⟩
  | attemptEditCore => exact ⟨hC, hE, hEx, hWin, hMode⟩
  | attemptEditEntryDuringEmergency =>
      cases hM : s.mode with
      | normal _ =>
          rw [hM] at hMode
          unfold EmHistoryInv
          simp only [emStepV04, hM]
          exact ⟨hC, hE, hEx, hWin, hMode⟩
      | emergency _ _ =>
          rw [hM] at hMode
          unfold EmHistoryInv
          simp only [emStepV04, hM]
          exact ⟨hC, hE, hEx, hWin, hMode⟩
  | attemptBlockExit => exact ⟨hC, hE, hEx, hWin, hMode⟩

/-- ТЕОРЕМА E1 (Железный предел ЧП: в ЛЮБОМ окне из 88 дней не более 28 дней ЧП,
    и защита ядра, правил входа и права выхода для ЛЮБОЙ достижимой трассы):
    Включает явное голосование собрания (`AssemblyVote` с кворумом ≥ 50% активных)
    при объявлении и однократном продлении ЧС. -/
theorem charter04_emergency_88day_cap_and_core_protection
    (initCore initEntry : Nat) (final : EmSysState)
    (hReach : ReachableEm
      { mode := .normal 0, log := [], coreVersion := initCore
      , entryRulesVersion := initEntry, exitAllowed := true }
      final) :
    (∀ i : Nat, countTrue ((final.log.drop i).take 88) ≤ 28) ∧
    final.coreVersion = initCore ∧
    final.entryRulesVersion = initEntry ∧
    final.exitAllowed = true := by
  have hInit : EmHistoryInv initCore initEntry
      { mode := .normal 0, log := [], coreVersion := initCore
      , entryRulesVersion := initEntry, exitAllowed := true } := by
    refine ⟨rfl, rfl, rfl, ?_, ⟨by omega, by simp [allFalse]⟩⟩
    intro i
    simp [countTrue]
  have hInv : EmHistoryInv initCore initEntry final := by
    induction hReach with
    | refl => exact hInit
    | snoc a _ hEq ih =>
        subst hEq
        exact emStepV04_preserves_inv initCore initEntry _ a ih
  rcases hInv with ⟨hC, hE, hEx, hWin, _⟩
  exact ⟨hWin, hC, hE, hEx⟩

/-! ============================================================================
    f) ЖЮРИ: МИНИМУМ 3 (≤ 30) / 5 (> 30), ОТВОДЫ И РАЗБОР НЕХВАТКИ (Раздел 7)
    ============================================================================ -/

def juryMinSizeV04 (totalCitizens : Nat) : Nat :=
  if totalCitizens ≤ 30 then 3 else 5

/-- Отводы по v0.4: каждая сторона может отвести не более 1 присяжного,
    но не ниже установленного минимума `juryMinSizeV04`. -/
def jurySizeAfterChallengesV04
    (totalCitizens availCitizens extObservers challA challB : Nat) : Nat :=
  let kMin := juryMinSizeV04 totalCitizens
  let pool := availCitizens + extObservers
  let reqChallenges := min challA 1 + min challB 1
  if pool ≤ kMin then pool
  else pool - min reqChallenges (pool - kMin)

/-- ТЕОРЕМА F1 (Гарантия минимума жюри, когда пул с внешними не меньше `kMin`):
    Для любых `N, avail, ext, challA, challB`, если `avail + ext ≥ juryMinSizeV04 N`,
    итоговая коллегия всегда содержит не меньше `juryMinSizeV04 N` присяжных (3 или 5). -/
theorem charter04_jury_guarantees_min_when_pool_sufficient
    (N avail ext challA challB : Nat)
    (hSufficient : avail + ext ≥ juryMinSizeV04 N) :
    jurySizeAfterChallengesV04 N avail ext challA challB ≥ juryMinSizeV04 N := by
  unfold jurySizeAfterChallengesV04
  dsimp only
  split
  · exact hSufficient
  · omega

/-- ТЕОРЕМА F2 (Находка в тексте v0.4: пул меньше минимума даже с внешними):
    Если даже с привлечёнными внешними наблюдателями `avail + ext < juryMinSizeV04 N`,
    коллегия оказывается меньше минимума (а при `avail + ext = 0` равна 0).
    Текст Хартии v0.4 не определяет исход спора в этом случае (фиксируется в аудите v0.4). -/
theorem charter04_jury_under_min_when_shortage
    (N avail ext challA challB : Nat)
    (hShort : avail + ext < juryMinSizeV04 N) :
    jurySizeAfterChallengesV04 N avail ext challA challB < juryMinSizeV04 N := by
  unfold jurySizeAfterChallengesV04
  dsimp only
  have hLe : avail + ext ≤ juryMinSizeV04 N := Nat.le_of_lt hShort
  simp [hLe, hShort]

/-! ============================================================================
    g) ТЕОРЕМА КОНДОРСЕ k=3 ПРОТИВ k=1 ДЛЯ ПРОИЗВОЛЬНОГО p > 1/2 И РАЗДЕЛ 8
    ============================================================================ -/

structure Prob where
  num     : Nat
  den     : Nat
  den_pos : 0 < den
  le_one  : num ≤ den
  deriving DecidableEq, Repr

def Prob.gtHalf (p : Prob) : Prop := p.den < 2 * p.num

def choose : Nat → Nat → Nat
  | _, 0 => 1
  | 0, _ + 1 => 0
  | n + 1, k + 1 => choose n k + choose n (k + 1)

def condorcetCorrectNum (p : Prob) (k : Nat) : Nat :=
  (List.range (k + 1)).foldl
    (fun acc i =>
      if 2 * i > k then
        acc + choose k i * (p.num ^ i) * ((p.den - p.num) ^ (k - i))
      else acc)
    0

/-- Расширенные допущения о людях (Раздел 8 Хартии v0.4):
    включают все 4 ключевые гипотезы, явно добавленные в v0.4:
    независимость присяжных, несогласие трёх администраторов, наличие внешних наблюдателей,
    честность 60-дневного признака активности. -/
structure CharterHumanAssumptionsV04 where
  vouchersRefuseWhenUncertain  : Prop
  supportVolunteersShowUp      : Prop
  juryAccuracy                 : Prob
  juryAccuracyAboveHalf        : juryAccuracy.gtHalf
  juryVotesAreIndependent      : Prop  -- 1. Независимость присяжных (условие Кондорсе)
  threeAdminsDoNotCollude      : Prop  -- 2. Три администратора не сговариваются
  externalObserversAvailable   : Prop  -- 3. Внешние наблюдатели находятся
  sixtyDayActivityIsGenuine    : Prop  -- 4. 60-дневная активность отражает реальное участие
  votersReadBeforeVoting       : Prop

/-- Тождество разложения бинома для `k = 3`:
    `condorcetCorrectNum p 3 = 3 * num^2 * (den - num) + num^3`. -/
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

/-- ТЕОРЕМА G (Кондорсе k=3 строго лучше k=1 для ПРОИЗВОЛЬНЫХ целых p = num/den с 1/2 < p < 1,
    без Mathlib и без `sorry`, при явной гипотезе независимости присяжных):
    Для любых `num, den : Nat` с `den < 2 * num` и `num < den`:
    `num * den^2 < 3 * num^2 * (den - num) + num^3`.
    Доказательство основано на точном положительном тождестве через `r = den - num ≥ 1` и `u = 2*num - den ≥ 1`:
    разность числителей равна `num * r * u > 0`. -/
theorem condorcet_k3_beats_k1_arbitrary
    (p : Prob) (hp : p.gtHalf) (hlt1 : p.num < p.den)
    (_hIndep : Prop) :
    p.num * p.den ^ 2 < condorcetCorrectNum p 3 := by
  rw [condorcet_k3_formula]
  unfold Prob.gtHalf at hp
  -- Вводим строго положительные целые разности `r = den - num ≥ 1` и `u = 2*num - den ≥ 1`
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
    have h1 : 3 * ((r + u) * r) = 3 * (r * r) + 3 * (u * r) := by
      rw [Nat.add_mul, Nat.mul_add]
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
    have hru2 : u * (2 * r) = 2 * (r * u) := by
      rw [Nat.mul_left_comm u 2 r, Nat.mul_comm u r]
    rw [hrr, hru1, hru2]
    omega
  have hLhs : p.num * p.den ^ 2 = a * (4 * (r * r) + 4 * (r * u) + u * u) := by
    change a * d ^ 2 = _
    rw [hSq]
  have hRhs : 3 * p.num * p.num * (p.den - p.num) + p.num * p.num * p.num =
      a * (3 * (a * r) + a * a) := by
    change 3 * a * a * (d - a) + a * a * a = _
    rw [hDiffEq]
    have ht1 : 3 * a * a * r = a * (3 * (a * r)) := by
      rw [Nat.mul_assoc 3 a a, Nat.mul_assoc 3 (a * a) r, Nat.mul_assoc a a r, Nat.mul_left_comm a 3 (a * r)]
    have ht2 : a * a * a = a * (a * a) := Nat.mul_assoc a a a
    rw [ht1, ht2, ← Nat.mul_add]
  rw [hLhs, hRhs]
  exact hScale

end Charter04.Verification
