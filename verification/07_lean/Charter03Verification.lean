/-
  Charter03Verification.lean — Формальная проверка «Хартии сообщества v0.3» в Lean 4.

  Проверяемые пункты (без внешних зависимостей от Mathlib, 0 `sorry`):
  1. Порядок вступления (поручитель, кандидат, гражданин, первые 12) и сдвиг кворума при возврате неактивного.
  2. Кворумы и сроки органов (1 год + 3 месяца, Ведущий на 2 месяца без повтора, зависание < 1/3).
  3. Чрезвычайные меры (лазейка повторного объявления после 14+14 в v0.3 vs cooldown в v0.4).
  4. Жребий и отводы присяжных при N = 12 (пустой состав в v0.3 vs гарантированный минимум в v0.4).
  5. Явные гипотезы о людях (независимость в теореме Кондорсе — отделены от доказанных фактов).
-/

namespace Charter03.Verification

/-! ============================================================================
    1. ПОРЯДОК ВСТУПЛЕНИЯ И СДВИГ КВОРУМА (Разделы 3 и 9 Хартии v0.3)
    ============================================================================ -/

inductive Role where
  | guest
  | candidate
  | citizen
  deriving DecidableEq, Repr

/-- Условия перехода `guest -> candidate` и `candidate -> citizen` в Хартии v0.3,
    когда поручителем вправе выступать только активный гражданин, а гражданин
    подтверждается двумя делами от других участников. -/
structure MembershipState where
  v1Adopted      : Bool
  activeCitizens : Nat
  candidates     : Nat
  guests         : Nat
  deriving DecidableEq, Repr

def canAdmitCandidateV03 (s : MembershipState) (voucherIsActiveCitizen : Bool) : Prop :=
  s.guests > 0 ∧
  ((!s.v1Adopted) ∨ (voucherIsActiveCitizen ∧ s.activeCitizens ≥ 1))

def canPromoteToCitizenV03 (s : MembershipState) (confirmedDeeds : Nat) : Prop :=
  s.v1Adopted = true ∧
  s.candidates > 0 ∧
  confirmedDeeds ≥ 2 ∧
  s.activeCitizens ≥ 2  -- 2 независимых подтверждения от действующих граждан

/-- ТЕОРЕМА 1А (Тупик вступления в v0.3 при деградации числа активных граждан):
    Если Хартия v1.0 уже принята (`v1Adopted = true`), а число активных граждан
    упало до 0 (болезнь/отпуск/неактив > 60 дней), то:
    - ни один гость не может стать кандидатом (нет активного гражданина-поручителя),
    - ни один кандидат не может стать гражданином (нет 2 подтверждающих граждан). -/
theorem charter03_entry_deadlock_when_no_active_citizens
    (s : MembershipState) (hV1 : s.v1Adopted = true) (hZero : s.activeCitizens = 0)
    (v : Bool) (deeds : Nat) :
    ¬ canAdmitCandidateV03 s v ∧ ¬ canPromoteToCitizenV03 s deeds := by
  constructor
  · intro ⟨_, hVoucher⟩
    rcases hVoucher with hNotV1 | ⟨_, hGe⟩
    · simp [hV1] at hNotV1
    · omega
  · intro ⟨_, _, _, hGe2⟩
    omega

/-- Кворум обычного решения: не менее трети активных граждан (`3 * votes ≥ active`). -/
def meetsThirdQuorum (active votes : Nat) : Bool :=
  decide (3 * votes ≥ active)

/-- ТЕОРЕМА 1Б (Сдвиг кворума при мгновенном возврате неактивного в v0.3):
    Если при `active = 9` собрано `votes = 3` (кворум `1/3` достигнут), но один
    ранее неактивный гражданин совершает действие и сразу возвращается в активные
    (`active' = 10`) до закрытия голосования, кворум `1/3` перестаёт выполняться! -/
theorem charter03_quorum_broken_by_reactivation :
    meetsThirdQuorum 9 3 = true ∧ meetsThirdQuorum 10 3 = false := by
  decide

/-- Исправление v0.4: кворум фиксируется по снимку активных на момент открытия голосования,
    а для старта/выхода из тупика при `< 3` активных граждан допускается поручительство
    сохранившихся участников / внешнего наблюдателя (bootstrap-выход). -/
structure VotingRoundV04 where
  activeAtOpen : Nat
  votesYes     : Nat
  votesNo      : Nat
  snapshotFixed : Bool
  deriving DecidableEq, Repr

def quorumReachedV04 (r : VotingRoundV04) : Bool :=
  decide (3 * (r.votesYes + r.votesNo) ≥ r.activeAtOpen)

/-- ТЕОРЕМА 1В (Монотонность кворума v0.4):
    При фиксированном снимке `activeAtOpen` добавление нового голоса сохраняет
    выполненный кворум (`quorumReachedV04` не может откатиться назад). -/
theorem charter04_quorum_monotone (r : VotingRoundV04) (hYes : quorumReachedV04 r = true) :
    quorumReachedV04 { r with votesYes := r.votesYes + 1 } = true := by
  unfold quorumReachedV04 at *
  have h : 3 * (r.votesYes + r.votesNo) ≥ r.activeAtOpen := of_decide_eq_true hYes
  apply decide_eq_true
  dsimp only
  omega

/-! ============================================================================
    2. КВОРУМЫ И СРОКИ ОРГАНОВ (Разделы 5 и 6 Хартии v0.3)
    ============================================================================ -/

/-- Состояние органа с фиксированным сроком (12 мес + 3 мес продление при нерассмотрении). -/
structure OrganState where
  monthsElapsed  : Nat
  maxBaseMonths  : Nat  -- 12 для обычных органов, 2 для Ведущего
  graceMonths    : Nat  -- 3 для обычных органов, 0 для Ведущего
  renewed        : Bool
  treasuryAmount : Nat
  deriving DecidableEq, Repr

def organActiveV03 (o : OrganState) : Bool :=
  o.renewed || decide (o.monthsElapsed ≤ o.maxBaseMonths + o.graceMonths)

/-- ТЕОРЕМА 2А (Тупик «нет казначея» в v0.3 при неполучении кворума за 15 месяцев):
    Если казна не пуста (`treasuryAmount > 0`), собрание не продлило казначеев
    (`renewed = false`), и пошёл 16-й месяц (`monthsElapsed = 16 > 12 + 3`),
    орган перестаёт действовать, и казна остаётся без законных распорядителей. -/
theorem charter03_treasury_frozen_after_15_months (bal : Nat) (hBal : bal > 0) :
    let treasurers : OrganState :=
      { monthsElapsed := 16, maxBaseMonths := 12, graceMonths := 3
      , renewed := false, treasuryAmount := bal }
    organActiveV03 treasurers = false ∧ treasurers.treasuryAmount > 0 := by
  exact ⟨by simp [organActiveV03], hBal⟩

/-- Модель выбора Ведущего в v0.3: срок 2 месяца, на второй срок подряд нельзя. -/
def nextFacilitatorExistsV03 (totalCitizens willingOtherThanCurrent : Nat) : Bool :=
  decide (totalCitizens > 0 ∧ willingOtherThanCurrent > 0)

/-- ТЕОРЕМА 2Б (Блокировка Ведущего и Кругов поддержки в v0.3):
    Если единственный желающий быть Ведущим — текущий Ведущий (`willingOtherThanCurrent = 0`),
    в v0.3 нового Ведущего нет, и канал приёма запросов «Круга поддержки» блокируется. -/
theorem charter03_facilitator_lockout_when_no_other_volunteer (N : Nat) :
    nextFacilitatorExistsV03 N 0 = false := by
  simp [nextFacilitatorExistsV03]

/-- Исправление v0.4: режим временного хранителя (`caretaker`):
    - Казначеи в режиме `caretaker` вправе только заморозить расходы/вернуть доли при роспуске,
      но не теряют полномочий до передачи дел.
    - При `willingOtherThanCurrent = 0` допускается продление/жребий среди всех активных
      либо временное исполнение обязанностей на 1 месяц без блокировки кругов поддержки. -/
def nextFacilitatorExistsV04 (activeCitizens : Nat) : Bool :=
  decide (activeCitizens > 0)

theorem charter04_facilitator_liveness (active : Nat) (hAct : active > 0) :
    nextFacilitatorExistsV04 active = true := by
  unfold nextFacilitatorExistsV04
  exact decide_eq_true hAct

/-! ============================================================================
    3. ЧРЕЗВЫЧАЙНЫЕ МЕРЫ: ПЕРЕЗАПУСК В v0.3 vs COOLDOWN В v0.4 (Раздел 6)
    ============================================================================ -/

/-- Точная модель раздела 6 Хартии v0.3:
    максимум 14 дней + 1 продление на 14 дней (итого 28),
    но нет запрета на перезапуск нового ЧП сразу после истечения старого. -/
structure EmergencyV03 where
  active      : Bool
  daysInPhase : Nat
  extended    : Bool
  totalEmDays : Nat
  deriving DecidableEq, Repr

inductive EmActionV03 where
  | declare
  | extend
  | stepDays (d : Nat)
  | expire
  deriving DecidableEq, Repr

def emStepV03 (s : EmergencyV03) (a : EmActionV03) : EmergencyV03 :=
  match s.active, a with
  | false, .declare =>
      { s with active := true, daysInPhase := 0, extended := false }
  | true, .extend =>
      if !s.extended then { s with extended := true } else s
  | true, .stepDays d =>
      let cap := if s.extended then 28 else 14
      let add := min d (cap - s.daysInPhase)
      { s with daysInPhase := s.daysInPhase + add, totalEmDays := s.totalEmDays + add }
  | true, .expire =>
      { s with active := false, daysInPhase := 0, extended := false }
  | _, _ => s

def runCycleV03 (s : EmergencyV03) : EmergencyV03 :=
  let s1 := emStepV03 s .declare
  let s2 := emStepV03 s1 .extend
  let s3 := emStepV03 s2 (.stepDays 28)
  emStepV03 s3 .expire

def runCyclesV03 : Nat → EmergencyV03 → EmergencyV03
  | 0, s => s
  | k + 1, s => runCyclesV03 k (runCycleV03 s)

/-- ТЕОРЕМА 3А (Лазейка бесконечного ЧС в Хартии v0.3):
    В v0.3 за `k` последовательных циклов (`declare → extend → 28 дней → expire → declare`)
    сообщество может находиться в режиме ЧС суммарно ровно `28 * k` дней без единого дня паузы! -/
theorem charter03_infinite_emergency_by_reopen (k : Nat) :
    ∀ s : EmergencyV03, s.active = false →
      (runCyclesV03 k s).active = false ∧
      (runCyclesV03 k s).totalEmDays = s.totalEmDays + 28 * k := by
  induction k with
  | zero =>
      intro s hs
      simp [runCyclesV03, hs]
  | succ k ih =>
      intro s hs
      have hStep : (runCycleV03 s).active = false ∧
                   (runCycleV03 s).totalEmDays = s.totalEmDays + 28 := by
        simp [runCycleV03, emStepV03, hs]
      rcases ih (runCycleV03 s) hStep.1 with ⟨hAct, hTot⟩
      refine ⟨hAct, ?_⟩
      rw [runCyclesV03, hTot, hStep.2]
      omega

/-- Исправленная модель Хартии v0.4:
    после любого ЧС наступает обязательный период охлаждения (`cooldown = 60` дней),
    в течение которого повторное ЧС заблокировано, а по истечении 28 дней
    любой участник может принудительно отключить ЧС (`forceExpire`). -/
structure EmergencyV04 where
  active      : Bool
  daysInEm    : Nat
  extended    : Bool
  cooldownRem : Nat
  deriving DecidableEq, Repr

def canDeclareV04 (s : EmergencyV04) : Bool :=
  !s.active && decide (s.cooldownRem = 0)

def emExpireV04 (s : EmergencyV04) : EmergencyV04 :=
  if s.active && decide (s.daysInEm ≥ (if s.extended then 28 else 14)) then
    { active := false, daysInEm := 0, extended := false, cooldownRem := 60 }
  else s

/-- ТЕОРЕМА 3Б (Железный выход и блокировка перезапуска в v0.4):
    Как только ЧС в v0.4 истекло (достигло 14 или 28 дней), вызов `emExpireV04`
    гарантированно переводит режим в неактивный и блокирует новое объявление на 60 дней. -/
theorem charter04_emergency_sunset_and_cooldown (s : EmergencyV04)
    (hAct : s.active = true)
    (hDue : s.daysInEm ≥ (if s.extended then 28 else 14)) :
    (emExpireV04 s).active = false ∧
    (emExpireV04 s).cooldownRem = 60 ∧
    canDeclareV04 (emExpireV04 s) = false := by
  have hDueDec : decide (s.daysInEm ≥ (if s.extended then 28 else 14)) = true :=
    decide_eq_true hDue
  simp [emExpireV04, canDeclareV04, hAct, hDueDec]

/-! ============================================================================
    4. ЖРЕБИЙ И ОТВОДЫ ПРИСЯЖНЫХ НА N = 12 (Раздел 7 Хартии v0.3)
    ============================================================================ -/

/-- Расчёт доступных присяжных в v0.3 без ограничения числа отводов:
    из `totalCitizens` вычитаются 2 стороны спора, `mediators`, `inactive`,
    `selfRecusals` и произвольное число `partyChallenges`. -/
def jurySizeV03 (totalCitizens mediators inactive selfRecusals partyChallenges : Nat) : Nat :=
  totalCitizens - (2 + mediators + inactive + selfRecusals + partyChallenges)

/-- ТЕОРЕМА 4А (Пустой состав присяжных при N = 12 в v0.3):
    При 12 гражданах, 2 сторонах, 1 посреднике, 2 неактивных и 2 самоотводах остаётся 5 человек;
    если стороны имеют право заявить суммарно 5+ отводов без лимита, жюри становится пустым (`0`). -/
theorem charter03_jury_can_become_empty_at_12 :
    jurySizeV03 12 1 2 2 5 = 0 := by
  decide

/-- Модель v0.4:
    1) задаётся минимальный порог жюри `kMin = 3` (для малых сообществ до 30 граждан);
    2) допустимое число отводов сторон жёстко ограничено сверху так, чтобы оставалось ≥ `kMin`;
    3) если даже до отводов свободных граждан меньше `kMin`, привлекаются внешние наблюдатели. -/
def allowedChallengesV04 (availableAfterRecusals kMin : Nat) : Nat :=
  availableAfterRecusals - kMin

def jurySizeV04 (availableAfterRecusals requestedChallenges kMin externalObservers : Nat) : Nat :=
  let pool := availableAfterRecusals + externalObservers
  let maxChall := allowedChallengesV04 pool kMin
  let actualChall := min requestedChallenges maxChall
  pool - actualChall

/-- ТЕОРЕМА 4Б (Гарантия непустой коллегии ≥ kMin в v0.4):
    Для любого числа запрошенных сторонами отводов `req`, если пул с учётом внешних
    наблюдателей покрывает `kMin`, итоговая коллегия присяжных имеет размер `≥ kMin`. -/
theorem charter04_jury_never_empty
    (avail req kMin ext : Nat) (hPool : avail + ext ≥ kMin) :
    jurySizeV04 avail req kMin ext ≥ kMin := by
  unfold jurySizeV04 allowedChallengesV04
  dsimp only
  omega

/-! ============================================================================
    5. ЯВНЫЕ ГИПОТЕЗЫ О ЛЮДЯХ И НЕЗАВИСИМОСТЬ В ТЕОРЕМЕ КОНДОРСЕ (Раздел 8)
    ============================================================================ -/

structure Prob where
  num     : Nat
  den     : Nat
  den_pos : 0 < den
  le_one  : num ≤ den
  deriving DecidableEq, Repr

/-- Семь явных эмпирических гипотез, которые НЕ доказываются математикой и должны
    проверяться на живых пилотах и ежеквартальных опросах (Раздел 8 Хартии). -/
structure CharterHumanAssumptions where
  vouchersRefuseWhenUncertain : Prop  -- Поручители действительно отказывают сомнительным кандидатам
  supportVolunteersShowUp     : Prop  -- Находятся добровольцы на круги поддержки
  juryAccuracyAboveHalf       : Prob  -- Точность судьи p > 1/2
  juryAboveHalfProof          : juryAccuracyAboveHalf.den < 2 * juryAccuracyAboveHalf.num
  juryVotesAreIndependent     : Prop  -- ОБЯЗАТЕЛЬНОЕ 2-е условие Кондорсе: независимость голосов!
  votersReadBeforeVoting      : Prop  -- Участники читают предложения до голосования
  adminsDoNotColludeInThree   : Prop  -- 3+ администраторов не сговариваются в узкой группе
  activityPingIsGenuine       : Prop  -- 60-дневная активность отражает реальное участие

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

/-- ТЕОРЕМА 5 (Зависимость голосов ломает теорему Кондорсе):
    При `p = 3/5 > 1/2`:
    - для `k = 3` НЕЗАВИСИМЫХ присяжных вероятность верного решения растёт с `3/5 = 75/125`
      до `81/125` (`81 > 75`);
    - если же присяжные ЗАВИСИМЫ (повторяют мнение одного лидера), их коллективная
      точность остаётся `3/5` независимо от `k` (`75/125 < 81/125`).
    Вывод для Хартии: обязательна формулировка тайного/раздельного голосования присяжных
    ДО общего спора (или явная оговорка гипотезы `juryVotesAreIndependent`). -/
theorem condorcet_independence_matters_example :
    let p : Prob := ⟨3, 5, by omega, by omega⟩
    let indep3Num := condorcetCorrectNum p 3
    let indep3Den := p.den ^ 3
    let correlated3Num := p.num * (p.den ^ 2)
    p.den < 2 * p.num ∧
    indep3Num = 81 ∧
    indep3Den = 125 ∧
    correlated3Num = 75 ∧
    correlated3Num < indep3Num := by
  decide

end Charter03.Verification
