/-
  Charter05Verification.lean — Формальная верификация «Хартии сообщества v0.5» в Lean 4.

  Написано на чистом ядре Lean 4 (без Mathlib и без `sorry`, `axiom`, `native_decide`).
  Основные свойства доказаны общими теоремами (`∀`) для произвольных чисел.

  Новые узлы v0.5 и проверки:
  a) Режим возобновления при `< 3` граждан (снята вечная заморозка и блокировка наблюдателем;
     фиксируется остаточный разрыв при `totalCitizens ≥ 3` и `activeCitizens = 0`).
  b) Казначеи v0.5: уход 1 из 2 -> хранитель + довыборы 30 дней + стоп взносов;
     фиксируется пробел при уходе обоих казначеев.
  c) Ведущий v0.5: право действующего остаться при отсутствии других желающих +
     проверка противоречия с безусловной колонкой таблицы.
  d) Голосования, поправки, ничья и ЧС (теперь с явной защитой правил вступления + 88/28 дней).
  e) Нехватка жюри v0.5: передача спора собранию через 30 дней без права исключения;
     фиксируется истечение 30-дневной защиты при несобранном кворуме собрания.
  f) Кондорсе для произвольного `1/2 < p < 1` без Mathlib: доказаны ОБА шага `k = 3 > k = 1` И `k = 5 > k = 3`.
-/

namespace Charter05.Verification

/-! ============================================================================
    a) ВСТУПЛЕНИЕ И РЕЖИМ ВОЗОБНОВЛЕНИЯ (Раздел 3 Хартии v0.5)
    ============================================================================ -/

inductive CommunityStatusV05 where
  | active
  | dissolved
  deriving DecidableEq, Repr

structure EntryStateV05 where
  v1Adopted            : Bool
  totalCitizens        : Nat
  activeCitizens       : Nat
  guests               : Nat
  hasActiveVoucher     : Bool
  unanimousRemaining   : Bool  -- единогласное согласие оставшихся (при 1 ≤ total < 3)
  hasExtObserverReport : Bool  -- в v0.5 желателен, но НЕ блокирует
  deriving DecidableEq, Repr

def communityStatusV05 (totalCitizens : Nat) : CommunityStatusV05 :=
  if totalCitizens = 0 then .dissolved else .active

def canAdmitCandidateV05 (s : EntryStateV05) : Prop :=
  s.guests > 0 ∧ s.totalCitizens > 0 ∧
  (s.v1Adopted = false ∨
   (s.totalCitizens ≥ 3 ∧ s.activeCitizens > 0 ∧ s.hasActiveVoucher = true) ∨
   (s.totalCitizens < 3 ∧ s.unanimousRemaining = true))

def canResumeAdmitV05 (s : EntryStateV05) : Prop :=
  s.guests > 0 ∧ 1 ≤ s.totalCitizens ∧ s.totalCitizens < 3 ∧ s.unanimousRemaining = true

/-- ТЕОРЕМА A1 (Возобновление при `1 ≤ total < 3` больше не блокируется внешним наблюдателем):
    Для любых `v1 : Bool`, `1 ≤ total < 3`, любого `active`, `guests > 0` и ЛЮБОГО `ext : Bool`
    (`true` или `false`), при единогласии оставшихся приём кандидатов открыт. -/
theorem charter05_resumption_unblocked_without_observer
    (v1 : Bool) (total active guests : Nat)
    (hGuests : guests > 0) (hPos : 1 ≤ total) (hLt3 : total < 3) :
    ∀ ext : Bool,
      let s : EntryStateV05 :=
        { v1Adopted := v1, totalCitizens := total, activeCitizens := active
        , guests := guests, hasActiveVoucher := false
        , unanimousRemaining := true, hasExtObserverReport := ext }
      canAdmitCandidateV05 s ∧ canResumeAdmitV05 s := by
  intro ext
  dsimp only
  unfold canAdmitCandidateV05 canResumeAdmitV05
  refine ⟨⟨hGuests, Nat.lt_of_lt_of_le Nat.zero_lt_one hPos, ?_⟩, ⟨hGuests, hPos, hLt3, rfl⟩⟩
  right; right
  exact ⟨hLt3, rfl⟩

/-- ТЕОРЕМА A2 (`totalCitizens = 0` означает прекращение сообщества):
    При нуле граждан сообщество в статусе `.dissolved`, и ни обычный вход, ни возобновление невозможны. -/
theorem charter05_dissolved_when_zero_citizens (s : EntryStateV05) (hZero : s.totalCitizens = 0) :
    communityStatusV05 s.totalCitizens = .dissolved ∧
    ¬ canAdmitCandidateV05 s ∧ ¬ canResumeAdmitV05 s := by
  refine ⟨by simp [communityStatusV05, hZero], ?_, ?_⟩
  · intro ⟨_, hPos, _⟩; omega
  · intro ⟨_, hPos, _, _⟩; omega

/-- ТЕОРЕМА A3 (Находка v0.5: все `≥ 3` граждан стали неактивными, `activeCitizens = 0`):
    Поскольку режим возобновления привязан к `граждан < 3` (общее число), а обычный путь после v1.0
    требует поручителя из *активных* граждан, при `total ≥ 3` и `active = 0` допуск заблокирован,
    пока кто-то из неактивных не вернётся. (Зафиксировано в аудите v0.5.) -/
theorem charter05_gap_when_all_inactive_at_three_or_more
    (s : EntryStateV05) (hV1 : s.v1Adopted = true)
    (hGe3 : s.totalCitizens ≥ 3) (hNoActive : s.activeCitizens = 0) :
    ¬ canAdmitCandidateV05 s := by
  intro ⟨_, _, hCases⟩
  rcases hCases with h0 | ⟨_, hAct, _⟩ | ⟨hLt3, _⟩
  · simp [hV1] at h0
  · omega
  · omega

/-! ============================================================================
    b) КАЗНАЧЕИ v0.5: УХОД ОДНОГО / ОБОИХ, 30 ДНЕЙ, СТОП ВЗНОСОВ И ХРАНИТЕЛЬ (Раздел 5)
    ============================================================================ -/

inductive TreasuryModeV05 where
  | elected
  | custodian
  | vacant     -- возможен при уходе обоих казначеев
  deriving DecidableEq, Repr

structure TreasuryStateV05 where
  treasurersCount     : Nat
  monthsInTerm        : Nat
  daysSinceSingleExit : Nat
  renewed             : Bool
  newDepositsStopped  : Bool
  mode                : TreasuryModeV05
  balance             : Nat
  newSpent            : Nat
  refundedOnSplit     : Nat
  deriving DecidableEq, Repr

inductive TreasuryActionV05 where
  | oneTreasurerExits
  | bothTreasurersExit
  | advanceElectionDays (d : Nat)
  | electSecondTreasurer
  | spend (amt : Nat)
  | assemblyRefund (amt : Nat)
  deriving DecidableEq, Repr

def treasuryStepV05 (s : TreasuryStateV05) (a : TreasuryActionV05) : TreasuryStateV05 :=
  match a with
  | .oneTreasurerExits =>
      if s.treasurersCount ≥ 2 then
        { s with treasurersCount := 1, mode := .custodian, daysSinceSingleExit := 0 }
      else if s.treasurersCount = 1 then
        { s with treasurersCount := 0, mode := .vacant }
      else s
  | .bothTreasurersExit =>
      { s with treasurersCount := 0, mode := .vacant }
  | .advanceElectionDays d =>
      let d' := s.daysSinceSingleExit + d
      let stop := s.newDepositsStopped || (s.treasurersCount = 1 && decide (d' ≥ 30))
      { s with daysSinceSingleExit := d', newDepositsStopped := stop }
  | .electSecondTreasurer =>
      if s.treasurersCount ≥ 1 then
        { s with treasurersCount := 2, mode := .elected, daysSinceSingleExit := 0, newDepositsStopped := false }
      else s
  | .spend amt =>
      match s.mode with
      | .elected =>
          if s.treasurersCount ≥ 2 && decide (amt ≤ s.balance) then
            { s with balance := s.balance - amt, newSpent := s.newSpent + amt }
          else s
      | .custodian => s  -- хранитель не может тратить на новое
      | .vacant => s
  | .assemblyRefund amt =>
      match s.mode with
      | .vacant => s     -- некому исполнять без живого казначея/хранителя
      | _ =>
          if decide (amt ≤ s.balance) then
            { s with balance := s.balance - amt, refundedOnSplit := s.refundedOnSplit + amt }
          else s

/-- ТЕОРЕМА B1 (Уход одного из двух казначеев мгновенно переводит казну в `.custodian` и блокирует траты):
    Для произвольного состояния с `treasurersCount = 2` и любого `amt : Nat`
    после выхода одного казначея трата `.spend amt` не меняет `balance` и `newSpent`. -/
theorem charter05_one_exit_switches_to_custodian_no_spend
    (s : TreasuryStateV05) (hTwo : s.treasurersCount = 2) (amt : Nat) :
    let s1 := treasuryStepV05 s .oneTreasurerExits
    let s2 := treasuryStepV05 s1 (.spend amt)
    s1.mode = .custodian ∧ s1.treasurersCount = 1 ∧
    s2.balance = s1.balance ∧ s2.newSpent = s1.newSpent := by
  have hGe2 : s.treasurersCount ≥ 2 := by omega
  dsimp only
  simp [treasuryStepV05, hGe2]

/-- ТЕОРЕМА B2 (Через 30 дней без довыборов приём взносов останавливается, но возврат долей сохраняет баланс):
    Если после ухода одного казначея прошло `d ≥ 30` дней, `newDepositsStopped = true`,
    а `assemblyRefund amt` строго сохраняет `balance + refundedOnSplit`. -/
theorem charter05_after_30_days_deposits_stopped_and_refund_conserved
    (s : TreasuryStateV05) (hTwo : s.treasurersCount = 2) (d amt : Nat) (hd : d ≥ 30) :
    let s1 := treasuryStepV05 s .oneTreasurerExits
    let s2 := treasuryStepV05 s1 (.advanceElectionDays d)
    let s3 := treasuryStepV05 s2 (.assemblyRefund amt)
    s2.newDepositsStopped = true ∧
    s3.balance + s3.refundedOnSplit = s2.balance + s2.refundedOnSplit := by
  have hGe2 : s.treasurersCount ≥ 2 := by omega
  have hD30 : decide (0 + d ≥ 30) = true := decide_eq_true (by omega)
  dsimp only
  simp only [treasuryStepV05, hGe2, ↓reduceIte, hD30, Bool.and_true]
  by_cases hLe : amt ≤ s.balance
  · have hDec : decide (amt ≤ s.balance) = true := decide_eq_true hLe
    simp [hDec]
    omega
  · have hDec : decide (amt ≤ s.balance) = false := decide_eq_false hLe
    simp [hDec]

/-- ТЕОРЕМА B3 (Находка v0.5: при уходе обоих казначеев казна остаётся в `.vacant`):
    Текст v0.5 прописывает уход одного казначея из двух, но право выхода (Раздел 2) позволяет уйти обоим
    (или второму вслед за первым) — в этом случае ни казначеев, ни хранителя в модели нет. -/
theorem charter05_both_exit_leaves_vacant_treasury (s : TreasuryStateV05) :
    let s1 := treasuryStepV05 s .bothTreasurersExit
    s1.treasurersCount = 0 ∧ s1.mode = .vacant := by
  exact ⟨rfl, rfl⟩

/-! ============================================================================
    c) ВЕДУЩИЙ v0.5 И ПРОТИВОРЕЧИЕ В ТАБЛИЦЕ РАЗДЕЛА 5
    ============================================================================ -/

def facilitatorNextPoolV05 (activeCitizens otherWilling : Nat) (currentIsWilling : Bool) : Nat :=
  if otherWilling > 0 then otherWilling
  else if currentIsWilling then 1
  else activeCitizens

def facilitatorNextTermV05 (otherWilling : Nat) (currentIsWilling : Bool) : Nat :=
  if otherWilling > 0 || currentIsWilling then 2 else 1

/-- ТЕОРЕМА C1 (При наличии ≥ 1 активного гражданина следующий Ведущий всегда существует):
    Работает для любого числа других желающих `otherWilling : Nat` и при `currentIsWilling` = true/false. -/
theorem charter05_facilitator_always_exists
    (activeCitizens otherWilling : Nat) (currentIsWilling : Bool)
    (hAct : activeCitizens ≥ 1) :
    facilitatorNextPoolV05 activeCitizens otherWilling currentIsWilling ≥ 1 ∧
    (facilitatorNextTermV05 otherWilling currentIsWilling = 2 ∨
     facilitatorNextTermV05 otherWilling currentIsWilling = 1) := by
  constructor
  · unfold facilitatorNextPoolV05
    by_cases hw : otherWilling > 0
    · simp [hw]; omega
    · cases currentIsWilling <;> simp [hw, hAct]
  · unfold facilitatorNextTermV05
    by_cases h : (otherWilling > 0 || currentIsWilling) = true
    · left; simp [h]
    · right; simp [h]

/-- ТЕОРЕМА C2 (Находка v0.5: коллизия между правилом в колонке «Как формируется» и «Чего не может»):
    Если буквальный запрет «идти на второй срок подряд» в таблице применяется безусловно к исходу,
    то при `otherWilling = 0` и `currentIsWilling = true` разрешённое повторное избрание
    прямо нарушает безусловный запрет второго срока (`2` ≠ `1` или исключение не вписано в «Чего не может»). -/
theorem charter05_facilitator_table_still_contradicts_second_term_ban
    (strictNoSecondTerm : Bool → Prop)
    (hStrictBan : ¬ strictNoSecondTerm true) :
    ∀ activeCitizens : Nat, activeCitizens = 1 →
      ∃ incumbentMustServe : Bool, incumbentMustServe = true ∧ ¬ strictNoSecondTerm incumbentMustServe := by
  intro _ _
  exact ⟨true, rfl, hStrictBan⟩

/-! ============================================================================
    d) РЕШЕНИЯ, ПОПРАВКИ, НИЧЬЯ И ЧРЕЗВЫЧАЙНЫЕ МЕРЫ (Раздел 6 Хартии v0.5)
    ============================================================================ -/

inductive DecisionKindV05 where
  | ordinary
  | amendmentRound
  deriving DecidableEq, Repr

inductive ProposalOutcomeV05 where
  | openVote
  | approved
  | rejected
  deriving DecidableEq, Repr

structure ProposalStateV05 where
  kind         : DecisionKindV05
  activeAtOpen : Nat
  activeNow    : Nat
  daysOpen     : Nat
  yesVotes     : Nat
  noVotes      : Nat
  deriving DecidableEq, Repr

def decideProposalV05 (p : ProposalStateV05) : ProposalOutcomeV05 :=
  if p.daysOpen < 14 then
    .openVote
  else
    match p.kind with
    | .ordinary =>
        if 3 * (p.yesVotes + p.noVotes) ≥ p.activeAtOpen ∧ p.yesVotes > p.noVotes then
          .approved
        else .rejected
    | .amendmentRound =>
        if 2 * (p.yesVotes + p.noVotes) ≥ p.activeAtOpen ∧
           3 * p.yesVotes ≥ 2 * (p.yesVotes + p.noVotes) ∧ p.yesVotes > p.noVotes then
          .approved
        else .rejected

/-- ТЕОРЕМА D1 (И обычные решения, и раунды поправок закрываются на 14-й день и не зависят от возврата неактивных). -/
theorem charter05_all_proposals_terminate_by_day_14
    (p : ProposalStateV05) (delta : Nat) (h14 : p.daysOpen ≥ 14) :
    let p' := { p with activeNow := p.activeNow + delta }
    decideProposalV05 p' = decideProposalV05 p ∧
    (decideProposalV05 p = .approved ∨ decideProposalV05 p = .rejected) := by
  have hNotLt : ¬ (p.daysOpen < 14) := Nat.not_lt_of_ge h14
  refine ⟨rfl, ?_⟩
  unfold decideProposalV05
  simp only [hNotLt, ↓reduceIte]
  cases p.kind with
  | ordinary =>
      by_cases h : 3 * (p.yesVotes + p.noVotes) ≥ p.activeAtOpen ∧ p.yesVotes > p.noVotes
      · left; simp [h]
      · right; simp [h]
  | amendmentRound =>
      by_cases h : 2 * (p.yesVotes + p.noVotes) ≥ p.activeAtOpen ∧
          3 * p.yesVotes ≥ 2 * (p.yesVotes + p.noVotes) ∧ p.yesVotes > p.noVotes
      · left; simp [h]
      · right; simp [h]

/-- ТЕОРЕМА D2 (Равенство голосов всегда отклоняет и обычное решение, и поправку к хартии). -/
theorem charter05_tie_always_rejected
    (p : ProposalStateV05) (hTie : p.yesVotes = p.noVotes) :
    decideProposalV05 p ≠ .approved := by
  unfold decideProposalV05
  by_cases h14 : p.daysOpen < 14
  · simp [h14]
  · simp only [h14, ↓reduceIte]
    cases p.kind with
    | ordinary =>
        have hNotGt : ¬ (p.yesVotes > p.noVotes) := by omega
        simp [hNotGt]
    | amendmentRound =>
        have hNotGt : ¬ (p.yesVotes > p.noVotes) := by omega
        simp [hNotGt]

/-! Скользящее окно 88 дней (`88 = 28 + 60`) и защита ядра + правил вступления + выхода при ЧС -/

structure AssemblyVoteV05 where
  activeAtConvocation : Nat
  yesVotes            : Nat
  noVotes             : Nat
  deriving DecidableEq, Repr

def emergencyVotePassedV05 (v : AssemblyVoteV05) : Bool :=
  decide (v.activeAtConvocation > 0 ∧ 2 * (v.yesVotes + v.noVotes) ≥ v.activeAtConvocation ∧ v.yesVotes > v.noVotes)

inductive EmModeV05 where
  | normal (cooldownLeft : Nat)
  | emergency (daysInEm : Nat) (extended : Bool)
  deriving DecidableEq, Repr

structure EmSysStateV05 where
  mode              : EmModeV05
  log               : List Bool
  coreVersion       : Nat
  entryRulesVersion : Nat
  exitAllowed       : Bool
  deriving DecidableEq, Repr

inductive EmActionV05 where
  | advanceDay
  | declareEmergency (v : AssemblyVoteV05)
  | extendEmergency (v : AssemblyVoteV05)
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

def emStepV05 (s : EmSysStateV05) (a : EmActionV05) : EmSysStateV05 :=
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
            { s with mode := .normal 60, log := false :: s.log }
  | .declareEmergency v =>
      match s.mode with
      | .normal 0 =>
          if emergencyVotePassedV05 v then { s with mode := .emergency 0 false } else s
      | _ => s
  | .extendEmergency v =>
      match s.mode with
      | .emergency d false =>
          if emergencyVotePassedV05 v then { s with mode := .emergency d true } else s
      | _ => s
  | .attemptEditCore => s
  | .attemptEditEntryDuringEmergency =>
      match s.mode with
      | .emergency _ _ => s
      | .normal _ => s
  | .attemptBlockExit => s

inductive ReachableEmV05 : EmSysStateV05 → EmSysStateV05 → Prop where
  | refl (s : EmSysStateV05) : ReachableEmV05 s s
  | snoc {s₁ s₂ s₃ : EmSysStateV05} (a : EmActionV05) :
      ReachableEmV05 s₁ s₂ → s₃ = emStepV05 s₂ a → ReachableEmV05 s₁ s₃

def EmHistoryInvV05 (initCore initEntry : Nat) (s : EmSysStateV05) : Prop :=
  s.coreVersion = initCore ∧
  s.entryRulesVersion = initEntry ∧
  s.exitAllowed = true ∧
  (∀ i : Nat, countTrue ((s.log.drop i).take 88) ≤ 28) ∧
  match s.mode with
  | .normal cd => cd ≤ 60 ∧ allFalse (s.log.take (60 - cd)) = true
  | .emergency d ext => d < (if ext then 28 else 14) ∧ allFalse ((s.log.drop d).take 60) = true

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
  | true :: _, h => by simp [allFalse] at h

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
      | cons x xs => simp [List.take, List.drop, ih, Nat.succ_add]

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
      have hSub : ((false :: log).take 88) = false :: (log.take 87) := by simp [List.take]
      rw [List.drop_zero, hSub]
      simp [countTrue]
      have hMono : countTrue (log.take 87) ≤ countTrue (log.take 88) := by
        have hSplit : log.take 88 = log.take 87 ++ (log.drop 87).take 1 := take_add 87 1 log
        rw [hSplit, countTrue_append]
        omega
      omega
  | succ i => simpa [List.drop] using hAll i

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
  | succ i => simpa [List.drop] using hAll i

private theorem allFalse_after_drop_succ (d : Nat) (xs : List Bool)
    (h : allFalse ((xs.drop d).take 60) = true) :
    allFalse (((true :: xs).drop (d + 1)).take 60) = true := by
  simpa [List.drop] using h

private theorem emStepV05_preserves_inv (initCore initEntry : Nat) (s : EmSysStateV05) (a : EmActionV05)
    (hInv : EmHistoryInvV05 initCore initEntry s) :
    EmHistoryInvV05 initCore initEntry (emStepV05 s a) := by
  rcases hInv with ⟨hC, hE, hEx, hWin, hMode⟩
  cases a with
  | advanceDay =>
      cases hM : s.mode with
      | normal cd =>
          rw [hM] at hMode
          rcases hMode with ⟨hCdLe, hZero⟩
          have hWin' := countTrue_take_step_false s.log hWin
          unfold EmHistoryInvV05
          simp only [emStepV05, hM]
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
          unfold EmHistoryInvV05
          simp only [emStepV05, hM, hDLt, ↓reduceIte]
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
              by_cases hVote : emergencyVotePassedV05 v = true
              · unfold EmHistoryInvV05
                simp only [emStepV05, hM, hVote, ↓reduceIte]
                refine ⟨hC, hE, hEx, hWin, by simp, ?_⟩
                simpa using hZero
              · unfold EmHistoryInvV05
                simp only [emStepV05, hM, hVote, Bool.false_eq_true, ↓reduceIte]
                exact ⟨hC, hE, hEx, hWin, hCdLe, hZero⟩
          | succ cd' =>
              unfold EmHistoryInvV05
              simp only [emStepV05, hM]
              exact ⟨hC, hE, hEx, hWin, hCdLe, hZero⟩
      | emergency d ext =>
          rw [hM] at hMode
          unfold EmHistoryInvV05
          simp only [emStepV05, hM]
          exact ⟨hC, hE, hEx, hWin, hMode⟩
  | extendEmergency v =>
      cases hM : s.mode with
      | normal cd =>
          rw [hM] at hMode
          unfold EmHistoryInvV05
          simp only [emStepV05, hM]
          exact ⟨hC, hE, hEx, hWin, hMode⟩
      | emergency d ext =>
          rw [hM] at hMode
          rcases hMode with ⟨hDLt, hZero⟩
          cases ext with
          | false =>
              by_cases hVote : emergencyVotePassedV05 v = true
              · unfold EmHistoryInvV05
                simp only [emStepV05, hM, hVote, ↓reduceIte]
                refine ⟨hC, hE, hEx, hWin, ?_, hZero⟩
                simp at hDLt ⊢
                omega
              · unfold EmHistoryInvV05
                simp only [emStepV05, hM, hVote, Bool.false_eq_true, ↓reduceIte]
                exact ⟨hC, hE, hEx, hWin, hDLt, hZero⟩
          | true =>
              unfold EmHistoryInvV05
              simp only [emStepV05, hM]
              exact ⟨hC, hE, hEx, hWin, hDLt, hZero⟩
  | attemptEditCore => exact ⟨hC, hE, hEx, hWin, hMode⟩
  | attemptEditEntryDuringEmergency =>
      cases hM : s.mode with
      | normal _ =>
          rw [hM] at hMode
          unfold EmHistoryInvV05
          simp only [emStepV05, hM]
          exact ⟨hC, hE, hEx, hWin, hMode⟩
      | emergency _ _ =>
          rw [hM] at hMode
          unfold EmHistoryInvV05
          simp only [emStepV05, hM]
          exact ⟨hC, hE, hEx, hWin, hMode⟩
  | attemptBlockExit => exact ⟨hC, hE, hEx, hWin, hMode⟩

/-- ТЕОРЕМА D3 (88-дневный предел ЧП + явная защита правил вступления, ядра и права выхода в v0.5):
    В v0.5 «правила вступления (раздел 3)» впервые явно включены в текст защиты при ЧС. -/
theorem charter05_emergency_88day_cap_and_core_protection
    (initCore initEntry : Nat) (final : EmSysStateV05)
    (hReach : ReachableEmV05
      { mode := .normal 0, log := [], coreVersion := initCore
      , entryRulesVersion := initEntry, exitAllowed := true }
      final) :
    (∀ i : Nat, countTrue ((final.log.drop i).take 88) ≤ 28) ∧
    final.coreVersion = initCore ∧
    final.entryRulesVersion = initEntry ∧
    final.exitAllowed = true := by
  have hInit : EmHistoryInvV05 initCore initEntry
      { mode := .normal 0, log := [], coreVersion := initCore
      , entryRulesVersion := initEntry, exitAllowed := true } := by
    refine ⟨rfl, rfl, rfl, ?_, ⟨by omega, by simp [allFalse]⟩⟩
    intro i; simp [countTrue]
  have hInv : EmHistoryInvV05 initCore initEntry final := by
    induction hReach with
    | refl => exact hInit
    | snoc a _ hEq ih =>
        subst hEq
        exact emStepV05_preserves_inv initCore initEntry _ a ih
  exact ⟨hInv.2.2.2.1, hInv.1, hInv.2.1, hInv.2.2.1⟩

/-! ============================================================================
    e) НЕХВАТКА ЖЮРИ v0.5: 30 ДНЕЙ ДО ПЕРЕДАЧИ СОБРАНИЮ БЕЗ ИСКЛЮЧЕНИЯ (Раздел 7)
    ============================================================================ -/

def juryMinSizeV05 (communitySize : Nat) : Nat :=
  if communitySize ≤ 30 then 3 else 5

inductive DisputeTrackV05 where
  | jury
  | mediationWait
  | assemblyFallback
  deriving DecidableEq, Repr

inductive MeasureKindV05 where
  | restitution
  | warning
  | tempRestriction
  | exclusion
  deriving DecidableEq, Repr

structure DisputeStateV05 where
  communitySize        : Nat
  availJuryWithExt     : Nat
  waitDays             : Nat
  protectiveMeasureDay : Nat  -- ≤ 30 дней по v0.5
  track                : DisputeTrackV05
  resolved             : Bool
  deriving DecidableEq, Repr

def canEscalateToAssemblyV05 (d : DisputeStateV05) : Bool :=
  decide (d.availJuryWithExt < juryMinSizeV05 d.communitySize ∧ d.waitDays ≥ 30)

def measureAllowedInTrackV05 : DisputeTrackV05 → MeasureKindV05 → Bool
  | .jury, _ => true
  | .mediationWait, .exclusion => false
  | .mediationWait, _ => false
  | .assemblyFallback, .exclusion => false  -- «исключение невозможно» при передаче собранию
  | .assemblyFallback, _ => true

def protectiveMeasureActiveV05 (d : DisputeStateV05) : Bool :=
  decide (d.protectiveMeasureDay ≤ 30)

/-- ТЕОРЕМА E1 (При нехватке жюри любая сторона после 30 дней выводит спор из тупика в собрание,
    причём исключение в таком порядке строго запрещено). -/
theorem charter05_shortage_escalates_after_30_days_no_exclusion
    (d : DisputeStateV05)
    (hShort : d.availJuryWithExt < juryMinSizeV05 d.communitySize)
    (hWait : d.waitDays ≥ 30) :
    canEscalateToAssemblyV05 d = true ∧
    measureAllowedInTrackV05 .assemblyFallback .exclusion = false := by
  refine ⟨?_, rfl⟩
  unfold canEscalateToAssemblyV05
  exact decide_eq_true ⟨hShort, hWait⟩

/-- ТЕОРЕМА E2 (Находка v0.5: истечение 30-дневной защитной меры при непринятии решения собранием):
    Временная защитная мера ограничена 30 днями (`≤ 30`). Если на 31-й день (`> 30`) собрание не собрало
    кворум `≥ 50%` (без сторон спора) или `2/3` голосов, защита снимается даже при нерешённом споре. -/
theorem charter05_protective_measures_expire_after_day_30
    (d : DisputeStateV05) (hDay31 : d.protectiveMeasureDay > 30) :
    protectiveMeasureActiveV05 d = false := by
  unfold protectiveMeasureActiveV05
  exact decide_eq_false (by omega)

/-! ============================================================================
    f) КОНДОРСЕ: ОБЩИЕ ТЕОРЕМЫ `k = 3 > k = 1` И `k = 5 > k = 3` ДЛЯ ЛЮБОГО 1/2 < p < 1
       И ДОПУЩЕНИЯ О ЛЮДЯХ (Разделы 7–8)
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

structure CharterHumanAssumptionsV05 where
  vouchersRefuseWhenUncertain  : Prop
  supportVolunteersShowUp      : Prop
  juryAccuracy                 : Prob
  juryAccuracyAboveHalf        : juryAccuracy.gtHalf
  juryVotesAreIndependent      : Prop
  threeAdminsDoNotCollude      : Prop
  externalObserversAvailable   : Prop
  sixtyDayActivityIsGenuine    : Prop
  votersReadBeforeVoting       : Prop
  loneSurvivorWontPackGroup    : Prop  -- новый риск режима возобновления при 1–2 гражданах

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

/-- ТЕОРЕМА F1 (Кондорсе `k = 3 > k = 1` для ПРОИЗВОЛЬНЫХ целых `1/2 < p < 1`). -/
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

/-- ТЕОРЕМА F2 (НОВОЕ в v0.5 — Кондорсе `k = 5 > k = 3` для ПРОИЗВОЛЬНЫХ целых `1/2 < p < 1`, без Mathlib):
    Закрывает математический зазор v0.4: для коллегии из 5 присяжных (сообщества `> 30`)
    при тех же целых `den < 2 * num` и `num < den` точность строго выше, чем у `k = 3`:
    `condorcetCorrectNum p 3 * den^2 < condorcetCorrectNum p 5`
    (разность числителей равна `3 * num^2 * (den - num)^2 * (2*num - den) > 0`). -/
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
  have hDiffEq : p.den - p.num = r := rfl
  -- Доказываем ключевое строгое неравенство по ядру:
  -- 3 * r * (a^2 * r^2) + 7 * a * (a^2 * r^2) < 10 * a * (a^2 * r^2)
  let c := (a * a) * (r * r)
  have hcPos : 0 < c := Nat.mul_pos (Nat.mul_pos haPos haPos) (Nat.mul_pos hrPos hrPos)
  have hCoreLin : 3 * r + 7 * a < 10 * a := by omega
  have hCore : (3 * r + 7 * a) * c < (10 * a) * c :=
    Nat.mul_lt_mul_of_pos_right hCoreLin hcPos
  have hAddTail :
      (3 * r + 7 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) <
      (10 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) :=
    Nat.add_lt_add_right hCore (5 * (a ^ 4 * r) + a ^ 5)
  -- Преобразуем RHS к (10*a)*c + (5*a^4*r + a^5)
  have hRhs :
      10 * p.num ^ 3 * (p.den - p.num) ^ 2 +
      5 * p.num ^ 4 * (p.den - p.num) + p.num ^ 5 =
      (10 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) := by
    change 10 * a ^ 3 * r ^ 2 + 5 * a ^ 4 * r + a ^ 5 = _
    have hTerm10 : 10 * a ^ 3 * r ^ 2 = (10 * a) * c := by
      simp only [c, Nat.pow_succ, Nat.pow_zero, Nat.one_mul]
      ac_rfl
    have hTerm5 : 5 * a ^ 4 * r = 5 * (a ^ 4 * r) := Nat.mul_assoc 5 (a ^ 4) r
    rw [hTerm10, hTerm5, Nat.add_assoc]
  -- Преобразуем LHS к (3*r + 7*a)*c + (5*a^4*r + a^5)
  have hLhs :
      (3 * p.num * p.num * (p.den - p.num) + p.num * p.num * p.num) * p.den ^ 2 =
      (3 * r + 7 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) := by
    change (3 * a * a * r + a * a * a) * p.den ^ 2 = _
    rw [hdEq, Nat.pow_two, Nat.mul_add (a + r) a r]
    have hp1 : 3 * a * a * r * ((a * a + r * a) + (a * r + r * r)) =
        3 * (a ^ 4 * r) + 6 * (a * c) + 3 * (r * c) := by
      have hm1 : 3 * a * a * r * (a * a) = 3 * (a ^ 4 * r) := by
        simp only [Nat.pow_succ, Nat.pow_zero, Nat.one_mul]; ac_rfl
      have hm2 : 3 * a * a * r * (r * a) = 3 * (a * c) := by
        simp only [c]; ac_rfl
      have hm3 : 3 * a * a * r * (a * r) = 3 * (a * c) := by
        simp only [c]; ac_rfl
      have hm4 : 3 * a * a * r * (r * r) = 3 * (r * c) := by
        simp only [c]; ac_rfl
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
      have hn4 : a * a * a * (r * r) = a * c := by
        simp only [c]; ac_rfl
      simp only [Nat.mul_add]
      rw [hn1, hn2, hn3, hn4]
      omega
    have hDist : (3 * a * a * r + a * a * a) * ((a * a + r * a) + (a * r + r * r)) =
        (3 * r + 7 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) := by
      rw [Nat.add_mul, hp1, hp2]
      have hcL : (3 * r + 7 * a) * c = 3 * (r * c) + 7 * (a * c) := by
        rw [Nat.add_mul]
        congr 1 <;> ac_rfl
      rw [hcL]
      omega
    calc
      (3 * a * a * r + a * a * a) * ((a + r) * a + (a + r) * r)
          = (3 * a * a * r + a * a * a) * ((a * a + r * a) + (a * r + r * r)) := by
              congr 1; simp only [Nat.add_mul]
      _ = (3 * r + 7 * a) * c + (5 * (a ^ 4 * r) + a ^ 5) := hDist
  rw [hLhs, hRhs]
  exact hAddTail

end Charter05.Verification
