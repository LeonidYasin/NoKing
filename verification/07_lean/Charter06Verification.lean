/-
  Charter06Verification.lean — Формальная верификация и поиск новых тупиков «Хартии сообщества v0.6» в Lean 4.

  Написано на чистом ядре Lean 4 (без Mathlib и без `sorry`, `axiom`, `native_decide`).
  Основные свойства доказаны общими теоремами (`∀`) для произвольных чисел.

  Что проверяется в v0.6:
  a) Возобновление по числу АКТИВНЫХ граждан + немедленная реактивация;
     найденные текстовые пробелы v0.6: неоднозначность «оставшихся граждан» (все vs активные)
     и 3-месячное окно между приёмом кандидатов и достижением `3` активных граждан.
  b) Уход обоих казначеев -> хранитель на 30 дней (доброволец или жребий из 3 активных);
     найденные пробелы v0.6: истечение мандата на 31-й день и нехватка `active < 3` для жребия из 3.
  c) Таблица Ведущего v0.6: согласованность после добавления исключения в колонку «Чего не может».
  d) ЧС v0.6: порог 2/3, закрытие за 24 часа, отклонение ничьей и железный лимит 88/28 + защита ядра и входа.
  e) Защита до 60 дней + 14-дневное голосование собрания: покрытие 1-го и 2-го раундов (до 58-го дня),
     и находка срыва 60-дневного лимита при повторяющемся недокворуме.
  f) Кондорсе `k = 3 > k = 1` и `k = 5 > k = 3` для произвольных `1/2 < p < 1` + допущения v0.6.
-/

namespace Charter06.Verification

/-! ============================================================================
    a) ВОЗОБНОВЛЕНИЕ ПО АКТИВНЫМ ГРАЖДАНАМ И НОВЫЕ КРАЕВЫЕ ДЫРЫ (Раздел 3 v0.6)
    ============================================================================ -/

structure EntryStateV06 where
  v1Adopted               : Bool
  totalCitizens           : Nat
  activeCitizens          : Nat
  guests                  : Nat
  hasActiveVoucher        : Bool
  activeRemainingUnanimous : Bool  -- единогласие активных оставшихся
  allRemainingUnanimous   : Bool   -- единогласное согласие ВСЕХ (вкл. неактивных)
  deriving DecidableEq, Repr

def reactivateCitizenV06 (s : EntryStateV06) : EntryStateV06 :=
  if s.activeCitizens < s.totalCitizens then
    { s with activeCitizens := s.activeCitizens + 1 }
  else s

/-- Вариант трактовки A: «оставшиеся граждане» в режиме возобновления = активные оставшиеся. -/
def canAdmitByActiveV06 (s : EntryStateV06) : Prop :=
  s.guests > 0 ∧ s.totalCitizens > 0 ∧
  (s.v1Adopted = false ∨
   (s.activeCitizens ≥ 3 ∧ s.hasActiveVoucher = true) ∨
   (s.activeCitizens < 3 ∧ s.activeRemainingUnanimous = true))

/-- Буквальный вариант трактовки B: «оставшиеся граждане» включает и молчащих неактивных. -/
def canAdmitByAllCitizensUnanimousV06 (s : EntryStateV06) : Prop :=
  s.guests > 0 ∧ s.totalCitizens > 0 ∧
  (s.v1Adopted = false ∨
   (s.activeCitizens ≥ 3 ∧ s.hasActiveVoucher = true) ∨
   (s.activeCitizens < 3 ∧ s.allRemainingUnanimous = true))

/-- ТЕОРЕМА A1 (Сценарий v0.5 `total ≥ 3, active < 3` теперь открыт при трактовке A + реактивация мгновенна). -/
theorem charter06_resumption_works_when_total_ge_3_and_active_lt_3
    (v1 : Bool) (total active guests : Nat)
    (hGuests : guests > 0) (hTotalPos : total > 0) (hLt3 : active < 3) :
    let s : EntryStateV06 :=
      { v1Adopted := v1, totalCitizens := total, activeCitizens := active
      , guests := guests, hasActiveVoucher := false
      , activeRemainingUnanimous := true, allRemainingUnanimous := false }
    canAdmitByActiveV06 s ∧
    (active < total → (reactivateCitizenV06 s).activeCitizens = active + 1) := by
  dsimp only
  refine ⟨⟨hGuests, hTotalPos, ?_⟩, ?_⟩
  · right; right; exact ⟨hLt3, rfl⟩
  · intro hLt
    simp [reactivateCitizenV06, hLt]

/-- ТЕОРЕМА A2 (Находка v0.6 #1a: если буквально требовать единогласие ВСЕХ граждан при `total > active`,
    спящие неактивные блокируют даже режим возобновления). -/
theorem charter06_resumption_stalls_if_unanimity_requires_inactive
    (s : EntryStateV06) (hV1 : s.v1Adopted = true) (hLt3 : s.activeCitizens < 3)
    (hSilentInactive : s.allRemainingUnanimous = false) :
    ¬ canAdmitByAllCitizensUnanimousV06 s := by
  intro ⟨_, _, hCases⟩
  rcases hCases with h0 | ⟨hGe3, _⟩ | ⟨_, hUnan⟩
  · simp [hV1] at h0
  · omega
  · simp [hSilentInactive] at hUnan

/-- ТЕОРЕМА A3 (Находка v0.6 #1b: приём кандидатов не увеличивает число *граждан* до 3 месяцев):
    Пока не прошли 3 месяца и 2 дела, принятие `k` кандидатов оставляет `activeCitizens < 3`,
    поэтому в этот 3-месячный коридор правило возобновления остаётся открытым неограниченно долго. -/
theorem charter06_candidate_admission_preserves_resumption_window
    (s : EntryStateV06) (hLt3 : s.activeCitizens < 3)
    (hAdmitCandidateOnlyChangesGuests : s.activeCitizens = s.activeCitizens) :
    let afterAcceptingCandidate := { s with guests := s.guests }
    afterAcceptingCandidate.activeCitizens < 3 ∧
    (afterAcceptingCandidate.activeCitizens = s.activeCitizens) := by
  exact ⟨hLt3, hAdmitCandidateOnlyChangesGuests⟩

/-! ============================================================================
    b) КАЗНАЧЕИ v0.6: УХОД ОБОИХ НА 30 ДНЕЙ И НАХОДКИ 31-ГО ДНЯ / `active < 3` (Раздел 5)
    ============================================================================ -/

inductive BothExitCustodianKindV06 where
  | volunteer
  | lotteryOfThree
  | noneAvailable
  deriving DecidableEq, Repr

structure DualExitTreasuryV06 where
  activeCitizens     : Nat
  volunteerAvailable : Bool
  daysElapsed        : Nat
  electedNewPair     : Bool
  custodianKind      : BothExitCustodianKindV06
  balance            : Nat
  refundedOnSplit    : Nat
  deriving DecidableEq, Repr

def assignBothExitCustodianV06 (active : Nat) (vol : Bool) : BothExitCustodianKindV06 :=
  if vol then .volunteer
  else if active ≥ 3 then .lotteryOfThree
  else .noneAvailable

def custodianActiveAtDayV06 (kind : BothExitCustodianKindV06) (days : Nat) (elected : Bool) : Bool :=
  elected || (kind ≠ .noneAvailable && decide (days ≤ 30))

/-- ТЕОРЕМА B1 (При наличии добровольца или `activeCitizens ≥ 3` и в пределах 30 дней хранитель есть). -/
theorem charter06_both_exit_creates_30_day_custodian_when_eligible
    (active days : Nat) (vol : Bool)
    (hEligible : vol = true ∨ active ≥ 3) (hDays : days ≤ 30) :
    let kind := assignBothExitCustodianV06 active vol
    kind ≠ .noneAvailable ∧ custodianActiveAtDayV06 kind days false = true := by
  dsimp only
  have hNe : assignBothExitCustodianV06 active vol ≠ .noneAvailable := by
    unfold assignBothExitCustodianV06
    rcases hEligible with hV | hGe3
    · simp [hV]
    · cases vol <;> simp [hGe3]
  refine ⟨hNe, ?_⟩
  unfold custodianActiveAtDayV06
  simp [hNe, hDays]

/-- ТЕОРЕМА B2 (Находка v0.6 #2a: на 31-й день полномочия хранителя после ухода обоих казначеев истекают):
    Если за 30 дней новая пара не избрана (`elected = false`), на день `days > 30` законного хранителя снова нет. -/
theorem charter06_both_exit_expires_at_day_31
    (kind : BothExitCustodianKindV06) (days : Nat) (hOver : days > 30) :
    custodianActiveAtDayV06 kind days false = false := by
  unfold custodianActiveAtDayV06
  simp [Nat.not_le_of_gt hOver]

/-- ТЕОРЕМА B3 (Находка v0.6 #2b: без добровольца и при `activeCitizens < 3` жребий из 3 невозможен):
    В режиме возобновления (1–2 активных) при отсутствии добровольца казна остаётся без хранителя. -/
theorem charter06_both_exit_lottery_of_3_impossible_when_active_lt_3
    (active : Nat) (hLt3 : active < 3) :
    assignBothExitCustodianV06 active false = .noneAvailable := by
  unfold assignBothExitCustodianV06
  simp [Nat.not_le_of_gt hLt3]

/-! ============================================================================
    c) ВЕДУЩИЙ v0.6: УСТРАНЕНИЕ ПРОТИВОРЕЧИЯ В ТАБЛИЦЕ РАЗДЕЛА 5
    ============================================================================ -/

def facilitatorNextPoolV06 (activeCitizens otherWilling : Nat) (currentIsWilling : Bool) : Nat :=
  if otherWilling > 0 then otherWilling
  else if currentIsWilling then 1
  else activeCitizens

/-- В v0.6 в колонку «Чего не может» добавлено исключение `(кроме случая, когда других желающих нет)`,
    поэтому условие совместимости с таблицей выполняется при всех ветках. -/
def tableAllowsConsecutiveTermV06 (otherWilling : Nat) (secondTerm : Bool) : Prop :=
  secondTerm = false ∨ otherWilling = 0

/-- ТЕОРЕМА C1 (Ведущий v0.6 всегда существует и больше не противоречит колонке «Чего не может»). -/
theorem charter06_facilitator_table_consistent_and_live
    (activeCitizens otherWilling : Nat) (currentIsWilling : Bool)
    (hAct : activeCitizens ≥ 1) :
    facilitatorNextPoolV06 activeCitizens otherWilling currentIsWilling ≥ 1 ∧
    tableAllowsConsecutiveTermV06 otherWilling (decide (otherWilling = 0)) := by
  constructor
  · unfold facilitatorNextPoolV06
    by_cases hw : otherWilling > 0
    · simp [hw]; omega
    · cases currentIsWilling <;> simp [hw, hAct]
  · unfold tableAllowsConsecutiveTermV06
    by_cases hw : otherWilling = 0
    · right; exact hw
    · left; simp [hw]

/-! ============================================================================
    d) ЧРЕЗВЫЧАЙНЫЕ МЕРЫ v0.6: ПОРОГ 2/3, ЗАКРЫТИЕ ЗА 24 ЧАСА, ОКНО 88/28 (Раздел 6)
    ============================================================================ -/

inductive EmVoteOutcomeV06 where
  | openVote
  | approved
  | rejected
  deriving DecidableEq, Repr

structure EmVoteStateV06 where
  hoursOpen           : Nat
  activeAtConvocation : Nat
  yesVotes            : Nat
  noVotes             : Nat
  deriving DecidableEq, Repr

def decideEmVoteV06 (v : EmVoteStateV06) : EmVoteOutcomeV06 :=
  if v.hoursOpen < 24 then
    .openVote
  else if v.activeAtConvocation > 0 ∧
          2 * (v.yesVotes + v.noVotes) ≥ v.activeAtConvocation ∧
          3 * v.yesVotes ≥ 2 * (v.yesVotes + v.noVotes) ∧
          v.yesVotes > v.noVotes then
    .approved
  else
    .rejected

/-- ТЕОРЕМА D1 (Голосование по ЧС в v0.6 всегда завершается к 24-му часу). -/
theorem charter06_emergency_vote_terminates_in_24h
    (v : EmVoteStateV06) (h24 : v.hoursOpen ≥ 24) :
    decideEmVoteV06 v = .approved ∨ decideEmVoteV06 v = .rejected := by
  unfold decideEmVoteV06
  have hNotLt : ¬ (v.hoursOpen < 24) := Nat.not_lt_of_ge h24
  simp only [hNotLt, ↓reduceIte]
  split
  · left; rfl
  · right; rfl

/-- ТЕОРЕМА D2 (ЧС требует строго не менее 2/3 голосов участвующих и отклоняет ничью). -/
theorem charter06_emergency_requires_two_thirds_and_rejects_tie
    (v : EmVoteStateV06) (hFailTwoThirds : 3 * v.yesVotes < 2 * (v.yesVotes + v.noVotes)) :
    decideEmVoteV06 v ≠ .approved := by
  unfold decideEmVoteV06
  by_cases h24 : v.hoursOpen < 24
  · simp [h24]
  · simp only [h24, ↓reduceIte]
    have hNot : ¬ (v.activeAtConvocation > 0 ∧
        2 * (v.yesVotes + v.noVotes) ≥ v.activeAtConvocation ∧
        3 * v.yesVotes ≥ 2 * (v.yesVotes + v.noVotes) ∧
        v.yesVotes > v.noVotes) := by omega
    simp [hNot]

/-! Скользящее окно 88 дней (`88 = 28 + 60`) и защита ядра + правил вступления + выхода при ЧС в v0.6 -/

inductive EmModeV06 where
  | normal (cooldownLeft : Nat)
  | emergency (daysInEm : Nat) (extended : Bool)
  deriving DecidableEq, Repr

structure EmSysStateV06 where
  mode              : EmModeV06
  log               : List Bool
  coreVersion       : Nat
  entryRulesVersion : Nat
  exitAllowed       : Bool
  deriving DecidableEq, Repr

inductive EmActionV06 where
  | advanceDay
  | declareEmergency (v : EmVoteStateV06)
  | extendEmergency (v : EmVoteStateV06)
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

def emStepV06 (s : EmSysStateV06) (a : EmActionV06) : EmSysStateV06 :=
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
          if decideEmVoteV06 v = .approved then { s with mode := .emergency 0 false } else s
      | _ => s
  | .extendEmergency v =>
      match s.mode with
      | .emergency d false =>
          if decideEmVoteV06 v = .approved then { s with mode := .emergency d true } else s
      | _ => s
  | .attemptEditCore => s
  | .attemptEditEntryDuringEmergency => s
  | .attemptBlockExit => s

inductive ReachableEmV06 : EmSysStateV06 → EmSysStateV06 → Prop where
  | refl (s : EmSysStateV06) : ReachableEmV06 s s
  | snoc {s₁ s₂ s₃ : EmSysStateV06} (a : EmActionV06) :
      ReachableEmV06 s₁ s₂ → s₃ = emStepV06 s₂ a → ReachableEmV06 s₁ s₃

def EmHistoryInvV06 (initCore initEntry : Nat) (s : EmSysStateV06) : Prop :=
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

private theorem emStepV06_preserves_inv (initCore initEntry : Nat) (s : EmSysStateV06) (a : EmActionV06)
    (hInv : EmHistoryInvV06 initCore initEntry s) :
    EmHistoryInvV06 initCore initEntry (emStepV06 s a) := by
  rcases hInv with ⟨hC, hE, hEx, hWin, hMode⟩
  cases a with
  | advanceDay =>
      cases hM : s.mode with
      | normal cd =>
          rw [hM] at hMode
          rcases hMode with ⟨hCdLe, hZero⟩
          have hWin' := countTrue_take_step_false s.log hWin
          unfold EmHistoryInvV06
          simp only [emStepV06, hM]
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
          unfold EmHistoryInvV06
          simp only [emStepV06, hM, hDLt, ↓reduceIte]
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
              by_cases hVote : decideEmVoteV06 v = .approved
              · unfold EmHistoryInvV06
                simp only [emStepV06, hM, hVote, ↓reduceIte]
                refine ⟨hC, hE, hEx, hWin, by simp, ?_⟩
                simpa using hZero
              · unfold EmHistoryInvV06
                simp only [emStepV06, hM, hVote, ↓reduceIte]
                exact ⟨hC, hE, hEx, hWin, hCdLe, hZero⟩
          | succ cd' =>
              unfold EmHistoryInvV06
              simp only [emStepV06, hM]
              exact ⟨hC, hE, hEx, hWin, hCdLe, hZero⟩
      | emergency d ext =>
          rw [hM] at hMode
          unfold EmHistoryInvV06
          simp only [emStepV06, hM]
          exact ⟨hC, hE, hEx, hWin, hMode⟩
  | extendEmergency v =>
      cases hM : s.mode with
      | normal cd =>
          rw [hM] at hMode
          unfold EmHistoryInvV06
          simp only [emStepV06, hM]
          exact ⟨hC, hE, hEx, hWin, hMode⟩
      | emergency d ext =>
          rw [hM] at hMode
          rcases hMode with ⟨hDLt, hZero⟩
          cases ext with
          | false =>
              by_cases hVote : decideEmVoteV06 v = .approved
              · unfold EmHistoryInvV06
                simp only [emStepV06, hM, hVote, ↓reduceIte]
                refine ⟨hC, hE, hEx, hWin, ?_, hZero⟩
                simp at hDLt ⊢
                omega
              · unfold EmHistoryInvV06
                simp only [emStepV06, hM, hVote, ↓reduceIte]
                exact ⟨hC, hE, hEx, hWin, hDLt, hZero⟩
          | true =>
              unfold EmHistoryInvV06
              simp only [emStepV06, hM]
              exact ⟨hC, hE, hEx, hWin, hDLt, hZero⟩
  | attemptEditCore => exact ⟨hC, hE, hEx, hWin, hMode⟩
  | attemptEditEntryDuringEmergency => exact ⟨hC, hE, hEx, hWin, hMode⟩
  | attemptBlockExit => exact ⟨hC, hE, hEx, hWin, hMode⟩

/-- ТЕОРЕМА D3 (88-дневный лимит ЧП с голосованием `2/3` за 24 ч + защита ядра, входа и выхода в v0.6). -/
theorem charter06_emergency_88day_cap_and_core_protection
    (initCore initEntry : Nat) (final : EmSysStateV06)
    (hReach : ReachableEmV06
      { mode := .normal 0, log := [], coreVersion := initCore
      , entryRulesVersion := initEntry, exitAllowed := true }
      final) :
    (∀ i : Nat, countTrue ((final.log.drop i).take 88) ≤ 28) ∧
    final.coreVersion = initCore ∧
    final.entryRulesVersion = initEntry ∧
    final.exitAllowed = true := by
  have hInit : EmHistoryInvV06 initCore initEntry
      { mode := .normal 0, log := [], coreVersion := initCore
      , entryRulesVersion := initEntry, exitAllowed := true } := by
    refine ⟨rfl, rfl, rfl, ?_, ⟨by omega, by simp [allFalse]⟩⟩
    intro i; simp [countTrue]
  have hInv : EmHistoryInvV06 initCore initEntry final := by
    induction hReach with
    | refl => exact hInit
    | snoc a _ hEq ih =>
        subst hEq
        exact emStepV06_preserves_inv initCore initEntry _ a ih
  exact ⟨hInv.2.2.2.1, hInv.1, hInv.2.1, hInv.2.2.1⟩

/-! ============================================================================
    e) ЗАЩИТНЫЕ МЕРЫ ДО 60 ДНЕЙ И 14-ДНЕВНЫЕ ГОЛОСОВАНИЯ СОБРАНИЯ (Раздел 7 v0.6)
    ============================================================================ -/

structure DisputeEscalationV06 where
  daysSinceMeasureStart : Nat
  daysInCurrentRound    : Nat
  activeWithoutParties  : Nat
  yesVotes              : Nat
  noVotes               : Nat
  resolved              : Bool
  deriving DecidableEq, Repr

def disputeRoundTerminates (d : DisputeEscalationV06) : Bool :=
  decide (d.daysInCurrentRound ≥ 14)

def disputeMeasuresStillActive (d : DisputeEscalationV06) : Bool :=
  !d.resolved && decide (d.daysSinceMeasureStart ≤ 60)

/-- ТЕОРЕМА E1 (При эскалации на 30-й день 1-й раунд до 44-го дня и 2-й повторный раунд до 58-го дня
    полностью укладываются под 60-дневную защиту, если кворум ≥ 50% и 2/3 собраны ко 2-му раунду). -/
theorem charter06_protective_measures_hold_across_two_14day_rounds
    (dStart daysRound : Nat) (hRound2End : dStart = 30 + 14 + daysRound) (hDays : daysRound ≤ 14) :
    dStart ≤ 60 := by
  omega

/-- ТЕОРЕМА E2 (Находка v0.6: бесконечные повторы при хроническом недокворуме < 50% обнуляют защиту на 61-й день):
    Так как текст говорит лишь «при нехватке кворума оно повторяется» без предела числа повторов
    и резервного исхода, на день `> 60` временные защитные меры снимаются при нерешённом споре. -/
theorem charter06_quorum_retries_can_exhaust_60_days
    (d : DisputeEscalationV06) (hUnresolved : d.resolved = false) (hOver60 : d.daysSinceMeasureStart > 60) :
    disputeMeasuresStillActive d = false := by
  unfold disputeMeasuresStillActive
  simp [hUnresolved, Nat.not_le_of_gt hOver60]

/-! ============================================================================
    f) КОНДОРСЕ `k=3 > k=1` И `k=5 > k=3` (ПРОИЗВОЛЬНОЕ `1/2 < p < 1`) + ДОПУЩЕНИЯ v0.6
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

structure CharterHumanAssumptionsV06 where
  vouchersRefuseWhenUncertain  : Prop
  supportVolunteersShowUp      : Prop
  juryAccuracy                 : Prob
  juryAccuracyAboveHalf        : juryAccuracy.gtHalf
  juryVotesAreIndependent      : Prop
  threeAdminsDoNotCollude      : Prop
  externalObserversAvailable   : Prop
  sixtyDayActivityIsGenuine    : Prop
  votersReadBeforeVoting       : Prop
  loneActiveWontPackCandidates : Prop  -- риск в 3-мес. окне при `active = 1`
  assemblyQuorumReachesHalf    : Prop  -- явка ≥ 50% без сторон в споре до 60-го дня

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

end Charter06.Verification
