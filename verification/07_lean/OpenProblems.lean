/-
  OpenProblems.lean — Математически формализуемые ядра открытых задач (Глава 10) на языке Lean 4.

  ВАЖНО О ГРАНИЦАХ ФОРМАЛИЗАЦИИ:
  Здесь собраны те части 5 открытых задач из книги «Идеальное сообщество глазами науки о сетях и теории игр»,
  которые можно строго записать в Lean 4 в стиле открытых гипотез (`Prop := by sorry`) —
  то есть теоремы существования механизмов (`∃ M`) или границы невозможности (`¬ ∃ M`).

  Эмпирические параметры физического мира и психологии реальных людей (реальная точность судей p,
  кривая усталости от голосований, готовность к залогу, юридическая применимость в конкретной стране)
  принципиально НЕ выводятся из аксиом и вынесены в `EMPIRICAL_HUMAN_TASKS.md`.

  Написано на чистом ядре Lean 4 (без сторонних пакетов) для совместимости с любым Lean 4.x.
-/

namespace NoKing.OpenProblems

/-- Простая рациональная вероятность `p = num / den ∈ [0, 1]`. -/
structure Prob where
  num     : Nat
  den     : Nat
  den_pos : 0 < den
  le_one  : num ≤ den
  deriving DecidableEq, Repr

def Prob.gtHalf (p : Prob) : Prop := p.den < 2 * p.num

instance (p : Prob) : Decidable p.gtHalf :=
  inferInstanceAs (Decidable (p.den < 2 * p.num))

def Prob.le (a b : Prob) : Prop := a.num * b.den ≤ b.num * a.den

/-- Биномиальный коэффициент `C(n, k)`. -/
def choose : Nat → Nat → Nat
  | _, 0 => 1
  | 0, _ + 1 => 0
  | n + 1, k + 1 => choose n k + choose n (k + 1)

/-- Числитель вероятности верного решения большинства в нечётной коллегии из `k` независимых судей
    при индивидуальной точности `p` (знаменатель = `p.den ^ k`). -/
def majorityCorrectNum (p : Prob) (k : Nat) : Nat :=
  (List.range (k + 1)).foldl
    (fun acc i =>
      if 2 * i > k then
        acc + choose k i * (p.num ^ i) * ((p.den - p.num) ^ (k - i))
      else acc)
    0

def juryErrorProb (p : Prob) (k : Nat) : Nat × Nat :=
  let total := p.den ^ k
  (total - majorityCorrectNum p k, total)

/-!
  =============================================================================
  ЗАДАЧА 1 (Глава 10): Приватное подтверждение уникальной личности без слежки
  =============================================================================
  Математическое ядро:
  На графе социального доверия G = (V, E) со степенью узла ≤ 150 (число Данбара),
  разбитом на честных пользователей H и Сивилл S с пропускной способностью разреза `cutCap`,
  можно ли построить децентрализованный протокол допуска без глобального ID/биометрии?
-/

structure DunbarTrustGraph where
  numNodes        : Nat
  honestNodes     : Nat
  sybilNodes      : Nat
  cutCapacity     : Nat     -- число «подставных связей», которое жулики смогли купить у честных
  maxDegree       : Nat
  dunbar_bound    : maxDegree ≤ 150
  partition_valid : honestNodes + sybilNodes = numNodes

structure SybilProtocol where
  /-- Максимальная доля пропущенных Сивилл при заданном разрезе `cutCapacity`. -/
  maxAcceptedSybils : DunbarTrustGraph → Nat
  /-- Доля честных людей, ошибочно отсеянных протоколом (процент ложных отказов). -/
  falseRejectRate   : DunbarTrustGraph → Prob
  /-- Протокол доказывает уникальность с нулевым разглашением графа (без центрального реестра паспортов). -/
  zeroKnowledgePrivacy : Prop
  /-- Децентрализованность (нет единого издателя с правом бана). -/
  noCentralAuthority   : Prop

/-- ОТКРЫТАЯ ГИПОТЕЗА 1 (Граница Сивиллы vs Приватность на графах Данбара):
    Существует ли полностью децентрализованный ZK-протокол поручительств с постоянным множителем `C`,
    удерживающий число Сивилл в рамках `C * cutCapacity` при малом ложном отсеве честных?
    (Снять `sorry` можно либо конструкцией алгоритма, либо теоремой невозможности.) -/
theorem open_problem_1_private_sybil_resistance :
    ∃ (proto : SybilProtocol) (C : Nat) (eps : Prob),
      proto.zeroKnowledgePrivacy ∧
      proto.noCentralAuthority ∧
      2 * eps.num < eps.den ∧
      ∀ (g : DunbarTrustGraph),
        g.cutCapacity > 0 →
        proto.maxAcceptedSybils g ≤ C * g.cutCapacity ∧
        Prob.le (proto.falseRejectRate g) eps := by
  sorry

/-!
  =============================================================================
  ЗАДАЧА 2 (Глава 10): «Шторка в смартфоне» (Тайная урна без Dark DAO взятки)
  =============================================================================
  Крипто-игровое ядро:
  Участник голосует со смартфона в условиях, когда внешний агрессор / скупщик голосов
  предлагает автоматический смарт-контракт взятки (Dark DAO / p+ε контракт).
-/

structure MobileVotingProtocol where
  numVoters               : Nat
  messagesPerVoter        : Nat
  usesTrustedHardwareTEE  : Bool
  usesSingleCentralSecret : Bool
  e2eVerifiable           : Prop  -- избиратель сам проверяет, что голос учтён в итоге
  coercionResistant       : Prop  -- избиратель не может предъявить чек скупщику (receipt-free / MACI-подобное)
  resistantToBribeSmartContract : Prop

/-- ОТКРЫТАЯ ГИПОТЕЗА 2 (Трилемма мобильной тайной урны):
    Существует ли для любого `N ≥ 3` протокол голосования со смартфона за ≤ K сообщений,
    НЕ требующий ни доверенного аппаратного чипа (TEE), ни единого центрального секрета,
    но сохраняющий проверяемость итога и стойкость к взятке через смарт-контракт? -/
theorem open_problem_2_smartphone_secret_ballot :
    ∃ (K : Nat), ∀ (N : Nat), N ≥ 3 →
      ∃ (P : MobileVotingProtocol),
        P.numVoters = N ∧
        P.messagesPerVoter ≤ K ∧
        P.usesTrustedHardwareTEE = false ∧
        P.usesSingleCentralSecret = false ∧
        P.e2eVerifiable ∧
        P.coercionResistant ∧
        P.resistantToBribeSmartContract := by
  sorry

/-!
  =============================================================================
  ЗАДАЧА 3-МАТ (Глава 10 & NoKing): Усиление точности жюри `5 → 17`
  =============================================================================
  Важно: в отличие от Задач 1 и 2, здесь сама теорема Кондорсе доказуема на Mathlib/Lean 4
  *при условии*, что реальные судьи ошибаются реже 50% (`p.gtHalf`).
  Выяснение реального распределения `p` у людей на фото/переписке — задача эмпирическая (`EMPIRICAL_HUMAN_TASKS.md`).
-/

/-- ОТКРЫТАЯ ГИПОТЕЗА 3 (Арифметическая верификация усиления NoKing `k=5 → k'=17`):
    Если индивидуальная точность судьи `p > 1/2` (и голоса условно независимы после Commit-Reveal),
    то доля ошибок на апелляции 17 судей строго меньше доли ошибок первичной коллегии из 5 судей. -/
theorem open_problem_3_noking_appeal_amplifies_accuracy (p : Prob)
    (hp : p.gtHalf) (hlt1 : p.num < p.den) :
    let (err5, tot5) := juryErrorProb p 5
    let (err17, tot17) := juryErrorProb p 17
    err17 * tot5 < err5 * tot17 := by
  sorry

/-!
  =============================================================================
  ЗАДАЧА 4 (Глава 10): Концентрация власти при ленивом делегировании (Жидкая демократия)
  =============================================================================
  Теоретико-игровое ядро:
  Если у граждан есть стоимость внимания `attentionCost > 0`, без ограничений возникает
  олигархия «супер-делегатов». Нужен механизм (кап веса + ротация), сохраняющий качество решений.
-/

structure LiquidDemocracyMechanism where
  totalCitizens     : Nat
  attentionCost     : Nat
  weightCapPercent  : Nat   -- потолок доли голосов на одного делегата (например, 5%)
  autoDecayEpochs   : Nat   -- авто-сброс мандата через T эпох без подтверждения
  maxDelegateShare  : Nat   -- максимальная концентрация голосов в равновесии (%)
  groupAccuracy     : Prob  -- точность итогового решения против оракула
  directAccuracy    : Prob  -- точность при прямом голосовании тех, кто дошёл до урны

/-- ОТКРЫТАЯ ГИПОТЕЗА 4 (Защита от супер-делегатов без потери точности):
    Для любой модели стоимости внимания существуют такие `weightCapPercent` и период ротации,
    что равновесная доля ни одного делегата не превышает порог олигархии `thetaMax` (напр. 10%),
    при этом точность сети не хуже прямого голосования. -/
theorem open_problem_4_anti_superdelegate_equilibrium
    (thetaMax : Nat) (hTheta : thetaMax = 10) :
    ∃ (cap epochs : Nat), 0 < cap ∧ cap ≤ thetaMax ∧ 0 < epochs ∧
      ∀ (N cost : Nat), N ≥ 50 → cost > 0 →
        ∃ (M : LiquidDemocracyMechanism),
          M.totalCitizens = N ∧
          M.attentionCost = cost ∧
          M.weightCapPercent = cap ∧
          M.autoDecayEpochs = epochs ∧
          M.maxDelegateShare ≤ thetaMax ∧
          Prob.le M.directAccuracy M.groupAccuracy := by
  sorry

/-!
  =============================================================================
  ЗАДАЧА 5 (Глава 10): Автоматический «аварийный рубильник» с таймером
  =============================================================================
  Формальная безопасность временного антикризисного мандата:
  ни одно решение кризисного штаба не может продлить или отменить собственный дедлайн.
-/

inductive RegimeMode where
  | normal
  | emergency (startedAt maxDuration : Nat)
  deriving DecidableEq, Repr

structure GovernanceState where
  tNow : Nat
  mode : RegimeMode
  deriving DecidableEq, Repr

inductive GovAction where
  | advanceTime (dt : Nat)
  | declareEmergency (duration : Nat)
  | emergencyDecree
  | revokeExpiredEmergency
  deriving DecidableEq, Repr

/-- Безусловный шаг автомата с железным таймером отключения:
    - ЧП нельзя объявить поверх ЧП (иначе можно было бы бесконечно сбрасывать счётчик);
    - По истечении `startedAt + maxDuration` любые указы штаба невалидны, и любой узел может вернуть `normal`. -/
def govStep (s : GovernanceState) (a : GovAction) : GovernanceState :=
  match s.mode, a with
  | _, .advanceTime dt =>
      { s with tNow := s.tNow + dt }
  | .normal, .declareEmergency dur =>
      { s with mode := .emergency s.tNow (min dur 30) }
  | .emergency t0 d, .revokeExpiredEmergency =>
      if s.tNow ≥ t0 + d then { s with mode := .normal } else s
  | _, _ => s

/-- ОТКРЫТАЯ/ПРОВЕРЯЕМАЯ ТЕОРЕМА 5 (Неотменяемый таймер выхода из ЧП):
    В любом достижимом режиме ЧП не существует последовательности `emergencyDecree`,
    способной сдвинуть дедлайн `t0 + d` вперёд; как только `tNow ≥ t0 + d`,
    один вызов `revokeExpiredEmergency` принудительно возвращает систему в `.normal`. -/
theorem open_problem_5_unstoppable_crisis_sunset
    (tNow t0 d : Nat) (hExpired : tNow ≥ t0 + d) :
    (govStep { tNow := tNow, mode := .emergency t0 d } .revokeExpiredEmergency).mode = .normal := by
  simp [govStep, hExpired]

/-!
  =============================================================================
  ОБЩАЯ ТЕОРИЯ ВСЕХ ВАРИАНТОВ: Фазовый классификатор (Фазы I–IV)
  =============================================================================
  Связывает эмпирические замеры живых людей (`EMPIRICAL_HUMAN_TASKS.md`) с
  безопасным переключением архитектуры сообщества и протокола NoKing.
  Вместо угадывания «какие люди на самом деле» мы перебираем все возможные
  человеческие профили `HumanProfile` и гарантируем, что опасный для данной
  фазы механизм математически заблокирован.
-/

/-- Измеряемый профиль реальной человеческой аудитории (питается пилотами H1–H5). -/
structure HumanProfile where
  judgeAccuracy          : Prob  -- Задача H1.1: точность случайного жюри по уликам
  sybilCutRatioPct       : Nat   -- Задача H3.1: % утечки фейковых поручительств «по дружбе»
  delegationLazinessPct  : Nat   -- Задача H2.1: % пассивно брошенных на супер-делегата голосов
  phoneBriberyVulnerable : Bool  -- Задача H4.1: массовая продажа/передача смартфона в реале
  deriving DecidableEq, Repr

/-- Четыре качественно различных режима («фазы реальности») сообщества. -/
inductive CommunityPhase where
  | phase1_fullSelfGov         -- Фаза I: высокий доверительный ресурс → полный 5-слойный стек
  | phase2_objectiveEvidenceOnly -- Фаза II: люди ошибаются в сложных спорах (p ≤ 0.5) → без субъективного жюри
  | phase3_zkSortition         -- Фаза III: пробой поручительств или сильная лень → ZK-ID + жребий
  | phase4_smallDunbarOnly     -- Фаза IV: враждебная среда + подкуп в реале → только малые соты ≤ 150
  deriving DecidableEq, Repr

/-- Конфигурация разрешённых и запрещённых модулей системы для конкретной фазы. -/
structure SafeMechanismConfig where
  useOpenJury5to17       : Bool
  requireObjectiveProof  : Bool
  useLiquidDelegation    : Bool
  useSortitionAssemblies : Bool
  useDunbarVouchingOnly  : Bool
  requireZKPseudonym     : Bool
  smallCellsOnlyCap150   : Bool
  deriving DecidableEq, Repr

def judgeIsCompetent (h : HumanProfile) : Bool :=
  decide (h.judgeAccuracy.den < 2 * h.judgeAccuracy.num)

/-- Классификатор макро-фазы для инфографики и навигации по режимам сообщества. -/
def selectPhase (h : HumanProfile) : CommunityPhase :=
  if h.phoneBriberyVulnerable && decide (h.sybilCutRatioPct > 20) then
    .phase4_smallDunbarOnly
  else if !(judgeIsCompetent h) then
    .phase2_objectiveEvidenceOnly
  else if decide (h.sybilCutRatioPct > 10) || decide (h.delegationLazinessPct > 60) then
    .phase3_zkSortition
  else
    .phase1_fullSelfGov

/-- Безопасный выбор модулей по осям человеческого профиля `HumanProfile`.
    Формальная проверка показала, что жёсткий маппинг только по 4 фазам упускает смешанный случай
    (например, `p ≤ 0.5` и одновременно `sybilCut = 15%`), поэтому конфигуратор проверяет
    каждую критическую ось независимо внутри неаварийных фаз I–III. -/
def selectMechanism (h : HumanProfile) : SafeMechanismConfig :=
  if h.phoneBriberyVulnerable && decide (h.sybilCutRatioPct > 20) then
    -- Фаза IV: открытая крупная сеть невозможна, только малые соты Данбара ≤ 150 и оффлайн-гарантии
    { useOpenJury5to17 := false, requireObjectiveProof := true
    , useLiquidDelegation := false, useSortitionAssemblies := false
    , useDunbarVouchingOnly := false, requireZKPseudonym := false
    , smallCellsOnlyCap150 := true }
  else
    let pOk := judgeIsCompetent h
    let lowLaziness := decide (h.delegationLazinessPct ≤ 60)
    let lowSybil := decide (h.sybilCutRatioPct ≤ 10)
    { useOpenJury5to17 := pOk
    , requireObjectiveProof := !pOk
    , useLiquidDelegation := lowLaziness
    , useSortitionAssemblies := true
    , useDunbarVouchingOnly := lowSybil
    , requireZKPseudonym := !lowSybil
    , smallCellsOnlyCap150 := false }

/-- ТЕОРЕМА 6А (Полнота и структурная безопасность классификатора, доказана без `sorry`):
    Для ЛЮБОГО возможного профиля людей `h`:
    1) народное жюри `5 → 17` включается только при `p > 1/2`;
    2) жидкая демократия включается только при лени `≤ 60%`;
    3) чистые поручительства Данбара без ZK-ID включаются только при утечке `≤ 10%`;
    4) при коллапсе Фазы IV все крупные открытые модули принудительно отключаются. -/
theorem mechanism_guards_all_human_profiles (h : HumanProfile) :
    ((selectMechanism h).useOpenJury5to17 = true → h.judgeAccuracy.gtHalf) ∧
    ((selectMechanism h).useLiquidDelegation = true → h.delegationLazinessPct ≤ 60) ∧
    ((selectMechanism h).useDunbarVouchingOnly = true → h.sybilCutRatioPct ≤ 10) ∧
    (selectPhase h = .phase4_smallDunbarOnly →
      (selectMechanism h).smallCellsOnlyCap150 = true ∧
      (selectMechanism h).useOpenJury5to17 = false ∧
      (selectMechanism h).useLiquidDelegation = false) := by
  unfold selectMechanism selectPhase
  by_cases h4 : (h.phoneBriberyVulnerable && decide (h.sybilCutRatioPct > 20)) = true
  · simp [h4]
  · simp only [h4, ↓reduceIte, Bool.false_eq_true]
    refine ⟨?_, ?_, ?_, ?_⟩
    · intro hJury
      exact of_decide_eq_true hJury
    · intro hLiq
      exact of_decide_eq_true hLiq
    · intro hVouch
      exact of_decide_eq_true hVouch
    · intro hContra
      by_cases h2 : !(judgeIsCompetent h) = true <;>
        by_cases h3 : (decide (h.sybilCutRatioPct > 10) || decide (h.delegationLazinessPct > 60)) = true <;>
        simp_all

/-- ОТКРЫТАЯ ГИПОТЕЗА 6 (Полнота 4 фаз и граница невозможности Фазы IV):
    Для любого профиля `h` и сети `N > 150`:
    - если `selectPhase h ≠ .phase4_smallDunbarOnly`, то адаптированный конфиг `selectMechanism h`
      существует и не требует центрального арбитра для поддержания устойчивости сети;
    - в Фазе IV (`phoneBriberyVulnerable = true ∧ sybilCutRatioPct > 20`) ни один децентрализованный
      открытый механизм для `N > 150` не обеспечивает одновременно защиту от Сивилл и устойчивость к подкупу. -/
theorem open_problem_6_phase_boundary (h : HumanProfile) (N : Nat) (_hN : N > 150) :
    (selectPhase h ≠ .phase4_smallDunbarOnly →
      (selectMechanism h).smallCellsOnlyCap150 = false ∧
      (selectMechanism h).useSortitionAssemblies = true) ∧
    (selectPhase h = .phase4_smallDunbarOnly →
      ∀ (M : MobileVotingProtocol), M.numVoters = N →
        M.usesTrustedHardwareTEE = false →
        M.usesSingleCentralSecret = false →
        ¬ (M.e2eVerifiable ∧ M.coercionResistant ∧ M.resistantToBribeSmartContract)) := by
  constructor
  · intro hNot4
    unfold selectPhase at hNot4
    unfold selectMechanism
    by_cases h4 : (h.phoneBriberyVulnerable && decide (h.sybilCutRatioPct > 20)) = true
    · simp [h4] at hNot4
    · simp [h4]
  · sorry

end NoKing.OpenProblems
