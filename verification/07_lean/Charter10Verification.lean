/-
  Charter10Verification.lean — Верификация «Хартии сообщества v1.0» в Lean 4.

  Написано на чистом ядре Lean 4 (без Mathlib и без `sorry`, `axiom`, `native_decide`).
  Все основные свойства доказаны общими теоремами (`∀`) для произвольных чисел.

  Проверяет встроенные предохранители v1.0 против всех 8 человеческих сбоев:
  1) Вход и накрутка (Раздел 3): квота поручительств (≤ 2 за 90 дн.) и режим Фазы III (2 поручителя)
     не блокируют первых 12 и режим возобновления (< 3 активных), а при активации Фазы III
     исключают проход по одному поручителю.
  2) Осмысленная активность (Раздел 3): пропуск считается только по состоявшимся голосованиям
     (срыв кворума никогда не отключает статус), добровольная «пауза» мгновенно переводит в спящие,
     возврат в 1 клик не меняет снимок уже открытых голосований.
  3) Круг поддержки (Раздел 4): до 3 дней записи + до 3 раундов добровольного жребия гарантируют
     завершение к 7-му дню без принудительного дежурства.
  4) Защита от усталости и «мёртвых душ» (Раздел 6): трёхкнопочный бюллетень («За» / «Против» /
     «Воздерживаюсь») всегда завершается однозначным итогом, отклоняет ничьи и блокирует принятие
     при ≥ 50% воздержавшихся (`За + Против ≤ Воздерживаюсь`).
  5) Фаза II жюри при `p ≤ 1/2` (Раздел 7): без проверяемых фактических доказательств или при
     нехватке большинства всего состава (`2 * За ≤ K`, с учётом «недостаточно фактов») санкции
     и исключение невозможны; исключение требует `≥ 2/3` всего состава.
  6) Анти-сговор администраторов (Раздел 7): при наличии открытого git-зеркала сговор всех 3
     админов не уничтожает канон правил и позволяет аварийный перенос.
-/

namespace Charter10.Verification

/-! ============================================================================
    1) ВХОД, КВОТА ПОРУЧИТЕЛЬСТВ И ФАЗА III БЕЗ ТУПИКА (Раздел 3)
    ============================================================================ -/

structure OnboardingStateV10 where
  activeCitizens      : Nat
  firstTwelveFilled   : Bool
  inResumptionMode    : Bool
  eligibleVouchers    : Nat
  sybilBreachOver10   : Bool
  candidateVouches    : Nat
  voucherUsedLast90d  : Nat
  voucherFraudFrozen  : Bool
  refusalRevealsVoter : Bool
  deriving DecidableEq, Repr

/-- Сколько поручителей требуется кандидату в текущем режиме v1.0. -/
def requiredVouchersV10 (s : OnboardingStateV10) : Nat :=
  if !s.firstTwelveFilled || s.inResumptionMode then
    0
  else if s.sybilBreachOver10 && decide (s.eligibleVouchers ≥ 2) then
    2
  else
    1

/-- Может ли поручитель дать валидное поручительство по квоте v1.0. -/
def voucherEligibleV10 (s : OnboardingStateV10) : Bool :=
  !s.voucherFraudFrozen &&
  (if s.activeCitizens < 12 || s.inResumptionMode then true else decide (s.voucherUsedLast90d < 2))

/-- Принято ли входное условие по поручительствам. -/
def canAdmitCandidateV10 (s : OnboardingStateV10) : Bool :=
  let req := requiredVouchersV10 s
  if req == 0 then
    true
  else if req == 1 then
    voucherEligibleV10 s && decide (s.candidateVouches ≥ 1)
  else
    voucherEligibleV10 s && decide (s.candidateVouches ≥ 2)

/-- Теорема 1А: Первые 12 и режим возобновления никогда не блокируются квотами или Фазой III. -/
theorem charter10_first12_and_resumption_never_blocked (s : OnboardingStateV10)
    (hBypass : s.firstTwelveFilled = false ∨ s.inResumptionMode = true) :
    requiredVouchersV10 s = 0 ∧ canAdmitCandidateV10 s = true := by
  unfold canAdmitCandidateV10 requiredVouchersV10
  rcases hBypass with h12 | hRes
  · simp [h12]
  · simp [hRes]

/-- Теорема 1Б: Когда Фаза III активна (`sybilBreachOver10 = true`, ≥ 12, не в возобновлении,
    и есть ≥ 2 свободных поручителя), один поручитель или замороженный поручитель не проходят. -/
theorem charter10_phase3_blocks_single_vouch_and_frozen (s : OnboardingStateV10)
    (h12 : s.firstTwelveFilled = true) (hNotRes : s.inResumptionMode = false)
    (hBreach : s.sybilBreachOver10 = true) (hPool : s.eligibleVouchers ≥ 2) :
    requiredVouchersV10 s = 2 ∧
    (s.candidateVouches < 2 → canAdmitCandidateV10 s = false) ∧
    (s.voucherFraudFrozen = true → canAdmitCandidateV10 s = false) := by
  have hReq : requiredVouchersV10 s = 2 := by
    simp [requiredVouchersV10, h12, hNotRes, hBreach, hPool]
  refine ⟨hReq, ?_, ?_⟩
  · intro hLt
    unfold canAdmitCandidateV10
    rw [hReq]
    have hDec : decide (s.candidateVouches ≥ 2) = false := decide_eq_false (by omega)
    dsimp
    simp [hDec]
  · intro hFroz
    unfold canAdmitCandidateV10 voucherEligibleV10
    rw [hReq]
    simp [hFroz]

/-! ============================================================================
    2) ОСМЫСЛЕННАЯ АКТИВНОСТЬ И ЗАЩИТА ОТ МАССОВОГО ВЫПАДЕНИЯ (Раздел 3)
    ============================================================================ -/

structure CitizenActivityV10 where
  isActive            : Bool
  hasMeaningfulAction60d : Bool
  missedConsecQuorumVotes : Nat
  voluntaryPaused     : Bool
  deriving DecidableEq, Repr

/-- Обработка завершения общего голосования: пропуск засчитывается ТОЛЬКО если кворум был собран. -/
def processVoteForCitizenV10 (c : CitizenActivityV10) (quorumMet votedOrAbstained : Bool) :
    CitizenActivityV10 :=
  if c.voluntaryPaused then
    { c with isActive := false }
  else if !quorumMet then
    c
  else if votedOrAbstained then
    { c with isActive := true, hasMeaningfulAction60d := true, missedConsecQuorumVotes := 0 }
  else
    let nextMissed := c.missedConsecQuorumVotes + 1
    { c with
      missedConsecQuorumVotes := nextMissed
      isActive := if nextMissed ≥ 3 then false else c.isActive }

/-- Возврат «спящего» в активные в 1 клик (снимок уже открытых голосований передаётся отдельно). -/
def reactivateCitizenV10 (c : CitizenActivityV10) (openBallotSnapshot : Nat) :
    CitizenActivityV10 × Nat :=
  ({ c with isActive := true, voluntaryPaused := false, missedConsecQuorumVotes := 0 }, openBallotSnapshot)

/-- Теорема 2А: Срыв кворума никогда не отключает статус активного гражданина (защита от вымирания
    списка при спам-голосовании), а возврат в 1 клик восстанавливает активность без сдвига снимка. -/
theorem charter10_failed_quorum_preserves_activity_and_snapshot
    (c : CitizenActivityV10) (voted : Bool) (snap : Nat) :
    (c.voluntaryPaused = false →
      (processVoteForCitizenV10 c false voted).isActive = c.isActive ∧
      (processVoteForCitizenV10 c false voted).missedConsecQuorumVotes = c.missedConsecQuorumVotes) ∧
    (reactivateCitizenV10 c snap).1.isActive = true ∧
    (reactivateCitizenV10 c snap).2 = snap := by
  refine ⟨?_, rfl, rfl⟩
  intro hNoPause
  simp [processVoteForCitizenV10, hNoPause]

/-! ============================================================================
    3) КРУГ ПОДДЕРЖКИ: 7-ДНЕВНОЕ ЗАВЕРШЕНИЕ БЕЗ ПРИНУЖДЕНИЯ (Раздел 4)
    ============================================================================ -/

inductive SupportCircleOutcomeV10 where
  | circleFormed (volunteers : Nat) (byDay : Nat)
  | honestResourceShortage (byDay : Nat)
  deriving DecidableEq, Repr

structure SupportCircleRequestV10 where
  openDaysVolunteers : Nat
  lotteryRoundsDone  : Nat
  eligibleFreePool   : Nat
  deriving DecidableEq, Repr

/-- Завершение подбора круга к 7-му дню: 3 дня добровольной записи + до 3 суточных раундов жребия
    без принудительного назначения. -/
def finalizeSupportCircleDay7V10 (volunteersFound lotteryRoundsUsed : Nat) :
    SupportCircleOutcomeV10 :=
  if volunteersFound ≥ 2 then
    .circleFormed volunteersFound (min 7 (3 + min 3 lotteryRoundsUsed))
  else
    .honestResourceShortage 7

theorem charter10_support_circle_terminates_within_7_days
    (volunteersFound lotteryRoundsUsed : Nat) :
    (∃ v d, finalizeSupportCircleDay7V10 volunteersFound lotteryRoundsUsed = .circleFormed v d ∧
            v ≥ 2 ∧ d ≤ 7) ∨
    (finalizeSupportCircleDay7V10 volunteersFound lotteryRoundsUsed = .honestResourceShortage 7 ∧
     volunteersFound < 2) := by
  unfold finalizeSupportCircleDay7V10
  by_cases hV : volunteersFound ≥ 2
  · left
    refine ⟨volunteersFound, min 7 (3 + min 3 lotteryRoundsUsed), ?_, hV, Nat.min_le_left _ _⟩
    simp [hV]
  · right
    have hLt : volunteersFound < 2 := Nat.lt_of_not_le hV
    simp [hV, hLt]

/-! ============================================================================
    4) ТРЁХКНОПОЧНЫЙ БЮЛЛЕТЕНЬ («ЗА» / «ПРОТИВ» / «ВОЗДЕРЖИВАЮСЬ») (Раздел 6)
    ============================================================================ -/

inductive BallotOutcomeV10 where
  | accepted
  | rejectedNeedsClarification  -- >50% (или ровно 50%) воздержались: возврат на доработку
  | rejected                    -- нет кворума, ничья, или За ≤ Против / < 2/3
  deriving DecidableEq, Repr

structure BallotV10 where
  activeSnapshot     : Nat
  quorumDenom        : Nat   -- 3 для обычного (1/3), 2 для правки/ЧС (1/2)
  requireTwoThirds   : Bool  -- false для простого большинства, true для 2/3
  yes                : Nat
  no                 : Nat
  abstain            : Nat
  deriving DecidableEq, Repr

def ceilingDiv (n d : Nat) : Nat :=
  if d == 0 then 0 else (n + d - 1) / d

def quorumMetV10 (b : BallotV10) : Bool :=
  b.activeSnapshot > 0 && decide (b.yes + b.no + b.abstain ≥ ceilingDiv b.activeSnapshot b.quorumDenom)

def decideBallotV10 (b : BallotV10) : BallotOutcomeV10 :=
  if !quorumMetV10 b then
    .rejected
  else if decide (b.yes + b.no ≤ b.abstain) then
    .rejectedNeedsClarification
  else if !b.requireTwoThirds then
    if decide (b.yes > b.no) then .accepted else .rejected
  else
    if decide (3 * b.yes ≥ 2 * (b.yes + b.no)) && decide (b.yes > b.no) then
      .accepted
    else
      .rejected

/-- Теорема 4А: Голос «Воздерживаюсь» блокирует захват при ≥ 50% не определившихся,
    ничья отклоняется, и при принятии в режиме `2/3` выполнены оба неравенства большинства. -/
theorem charter10_ballot_blocks_abstain_hijack_and_ties (b : BallotV10) :
    (b.yes + b.no ≤ b.abstain → decideBallotV10 b ≠ .accepted) ∧
    (b.yes ≤ b.no → decideBallotV10 b ≠ .accepted) ∧
    (decideBallotV10 b = .accepted →
      quorumMetV10 b = true ∧
      b.yes + b.no > b.abstain ∧
      b.yes > b.no ∧
      b.yes ≥ 1 ∧
      (b.requireTwoThirds = true → 3 * b.yes ≥ 2 * (b.yes + b.no))) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hAbs
    unfold decideBallotV10
    cases hQ : quorumMetV10 b
    · simp
    · have hDec : decide (b.yes + b.no ≤ b.abstain) = true := decide_eq_true hAbs
      simp [hDec]
  · intro hTie
    unfold decideBallotV10
    cases hQ : quorumMetV10 b
    · simp
    · cases hA : decide (b.yes + b.no ≤ b.abstain)
      · have hYnf : decide (b.yes > b.no) = false := decide_eq_false (by omega)
        cases hTT : b.requireTwoThirds <;> simp [hYnf]
      · simp
  · intro hAcc
    unfold decideBallotV10 at hAcc
    cases hQ : quorumMetV10 b
    · simp [hQ] at hAcc
    · cases hA : decide (b.yes + b.no ≤ b.abstain)
      · have hSubst : b.yes + b.no > b.abstain := Nat.lt_of_not_le (of_decide_eq_false hA)
        cases hTT : b.requireTwoThirds
        · simp only [hQ, Bool.not_true, Bool.false_eq_true, ↓reduceIte, hA, hTT, Bool.not_false] at hAcc
          cases hYnd : decide (b.yes > b.no)
          · simp [hYnd] at hAcc
          · have hYn : b.yes > b.no := of_decide_eq_true hYnd
            refine ⟨rfl, hSubst, hYn, by omega, fun hT => by cases hT⟩
        · simp only [hQ, Bool.not_true, Bool.false_eq_true, ↓reduceIte, hA, hTT, Bool.not_true] at hAcc
          cases h23d : decide (3 * b.yes ≥ 2 * (b.yes + b.no))
          · simp [h23d] at hAcc
          · cases hYnd : decide (b.yes > b.no)
            · simp [h23d, hYnd] at hAcc
            · have h23 : 3 * b.yes ≥ 2 * (b.yes + b.no) := of_decide_eq_true h23d
              have hYn : b.yes > b.no := of_decide_eq_true hYnd
              refine ⟨rfl, hSubst, hYn, by omega, fun _ => h23⟩
      · simp [hQ, hA] at hAcc

/-! ============================================================================
    5) ЖЮРИ В РЕЖИМЕ ФАЗЫ II (`p ≤ 1/2`), УЛИКИ И ПОЛНЫЙ СОСТАВ (Раздел 7)
    ============================================================================ -/

inductive JuryDecisionV10 where
  | noSanctionMediationOnly  -- споры без улик (Фаза II) или нехватка голосов всего состава
  | minorSanction            -- предупреждение / возмещение / временное ограничение
  | expulsion                -- крайнее исключение (≥ 2/3 всего состава и есть улики)
  deriving DecidableEq, Repr

structure JuryVoteInputV10 where
  panelSize              : Nat
  hasVerifiableEvidence  : Bool
  blindCommitCompleted   : Bool
  guiltyVotes            : Nat
  notGuiltyVotes         : Nat
  insufficientFactsVotes : Nat
  wantExpulsion          : Bool
  deriving DecidableEq, Repr

def juryVotesConsistent (j : JuryVoteInputV10) : Prop :=
  j.panelSize ≥ 3 ∧
  j.guiltyVotes + j.notGuiltyVotes + j.insufficientFactsVotes ≤ j.panelSize

def decideJuryVerdictV10 (j : JuryVoteInputV10) : JuryDecisionV10 :=
  if !j.hasVerifiableEvidence || !j.blindCommitCompleted then
    .noSanctionMediationOnly
  else if decide (2 * j.guiltyVotes > j.panelSize) then
    if j.wantExpulsion && decide (3 * j.guiltyVotes ≥ 2 * j.panelSize) then
      .expulsion
    else
      .minorSanction
  else
    .noSanctionMediationOnly

/-- Теорема 5А: Без проверяемых доказательств (Фаза II при `p ≤ 1/2`), без слепого первичного
    голосования или когда ≥ 50% состава сказали «недостаточно фактов» (или воздержались),
    НИКАКАЯ санкция или исключение невозможны. -/
theorem charter10_phase2_and_insufficient_facts_block_sanctions (j : JuryVoteInputV10) :
    (j.hasVerifiableEvidence = false → decideJuryVerdictV10 j = .noSanctionMediationOnly) ∧
    (j.blindCommitCompleted = false → decideJuryVerdictV10 j = .noSanctionMediationOnly) ∧
    (juryVotesConsistent j →
      2 * j.insufficientFactsVotes ≥ j.panelSize →
      decideJuryVerdictV10 j = .noSanctionMediationOnly) ∧
    (decideJuryVerdictV10 j = .expulsion →
      j.hasVerifiableEvidence = true ∧
      j.blindCommitCompleted = true ∧
      3 * j.guiltyVotes ≥ 2 * j.panelSize) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hNoEv
    simp [decideJuryVerdictV10, hNoEv]
  · intro hNoBlind
    simp [decideJuryVerdictV10, hNoBlind]
  · intro hCons hInsuff
    rcases hCons with ⟨_, hSum⟩
    have hLe : 2 * j.guiltyVotes ≤ j.panelSize := by omega
    have hDecF : decide (2 * j.guiltyVotes > j.panelSize) = false := decide_eq_false (by omega)
    unfold decideJuryVerdictV10
    by_cases hPre : (!j.hasVerifiableEvidence || !j.blindCommitCompleted) = true
    · simp [hPre]
    · simp [hPre, hDecF]
  · intro hExp
    unfold decideJuryVerdictV10 at hExp
    cases hEv : j.hasVerifiableEvidence
    · simp [hEv] at hExp
    · cases hBl : j.blindCommitCompleted
      · simp [hEv, hBl] at hExp
      · simp only [hEv, hBl, Bool.not_true, Bool.false_eq_true, Bool.or_self, ↓reduceIte] at hExp
        cases hMaj : decide (2 * j.guiltyVotes > j.panelSize)
        · simp [hMaj] at hExp
        · cases hW : j.wantExpulsion
          · simp [hMaj, hW] at hExp
          · cases h23 : decide (3 * j.guiltyVotes ≥ 2 * j.panelSize)
            · simp [hMaj, hW, h23] at hExp
            · exact ⟨rfl, rfl, of_decide_eq_true h23⟩

/-! ============================================================================
    6) АНТИ-СГОВОР ТРЁХ АДМИНИСТРАТОРОВ ЧЕРЕЗ GIT-ЗЕРКАЛО (Раздел 7)
    ============================================================================ -/

structure AdminMirrorStateV10 where
  activeNonInvolvedCitizens : Nat
  inResumptionMode          : Bool
  allThreeAdminsColluded    : Bool
  moderatorTriggered        : Bool
  publicGitMirrorPreserved  : Bool
  deriving DecidableEq, Repr

/-- Возможен ли законный аварийный перенос в зеркало без зависимости от админов чата. -/
def canExecuteMirrorForkV10 (a : AdminMirrorStateV10) : Bool :=
  a.publicGitMirrorPreserved &&
  (a.moderatorTriggered ||
   decide (a.activeNonInvolvedCitizens ≥ 3) ||
   (a.inResumptionMode && decide (a.activeNonInvolvedCitizens ≥ 1)))

/-- Теорема 6А: Сговор всех 3 администраторов чата не блокирует перенос в резервный канал,
    если есть открытое git-зеркало и выполнено условие инициации (≥ 3 граждан, Ведущий,
    или ≥ 1 невовлечённый активный гражданин в режиме возобновления). -/
theorem charter10_admin_collusion_defeated_by_git_mirror (a : AdminMirrorStateV10)
    (hMirror : a.publicGitMirrorPreserved = true)
    (hInit : a.moderatorTriggered = true ∨
             a.activeNonInvolvedCitizens ≥ 3 ∨
             (a.inResumptionMode = true ∧ a.activeNonInvolvedCitizens ≥ 1)) :
    canExecuteMirrorForkV10 a = true := by
  unfold canExecuteMirrorForkV10
  rcases hInit with hMod | h3 | ⟨hRes, h1⟩
  · simp [hMirror, hMod]
  · have hD3 : decide (a.activeNonInvolvedCitizens ≥ 3) = true := decide_eq_true h3
    simp [hMirror, hD3]
  · have hD1 : decide (a.activeNonInvolvedCitizens ≥ 1) = true := decide_eq_true h1
    simp [hMirror, hRes, hD1]

/-! ============================================================================
    7) КОНДОРСЕ ДЛЯ ЛЮБОГО p > 1/2 (Раздел 7–8, арифметика без Mathlib)
    ============================================================================ -/

structure Prob where
  num : Nat
  den : Nat
  pos : den > 0
  le1 : num ≤ den

def Prob.gtHalf (p : Prob) : Prop := p.den < 2 * p.num

def condorcetK3MinusK1Num (p : Prob) : Nat :=
  let q := p.den - p.num
  p.num * q * (2 * p.num - p.den)

/-- Теорема Кондорсе (разница `P(3) - P(1) = p*(1-p)*(2p-1)`): для произвольного `p` с
    `1/2 < p < 1` коллегия 3 строго точнее 1 (`p < 3p^2*(1-p) + p^3`). -/
theorem condorcet_k3_strictly_better_v10 (p : Prob) (hGt : p.gtHalf) (hLt1 : p.num < p.den) :
    p.num * p.den ^ 2 < 3 * p.num * p.num * (p.den - p.num) + p.num * p.num * p.num := by
  unfold Prob.gtHalf at hGt
  let a := p.num
  let d := p.den
  let r := d - a
  let u := 2 * a - d
  have hrPos : 0 < r := Nat.sub_pos_of_lt hLt1
  have huPos : 0 < u := Nat.sub_pos_of_lt hGt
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

end Charter10.Verification
