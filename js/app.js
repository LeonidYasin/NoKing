// ============================================================
// js/app.js — Интерактивный Web UI NoKing для обычных пользователей
// ============================================================

const AppState = {
  tab: 'deals', // deals | feed | community
  identity: null,
  health: null,
  myAgreements: [],
  publicDisputes: [],
  mcpFeed: [],
  dao: { budget: 100, creditsUsed: 0, remaining: 100, proposals: [] },
  selectedAgreement: null,
  wizardStep: 1,
};

const STATUS_BADGES = {
  PENDING: { label: 'Ждёт второго участника', cls: 'badge--warn' },
  ACTIVE: { label: 'В работе', cls: 'badge--active' },
  FULFILLED: { label: 'Исполнено — ждёт подтверждения', cls: 'badge--teal' },
  DISPUTED: { label: 'Спор: жюри судей', cls: 'badge--danger' },
  APPEALABLE: { label: 'Вердикт жюри (окно апелляции 72ч)', cls: 'badge--gold' },
  COMPLETED: { label: 'Завершено', cls: 'badge--ok' },
  CANCELLED: { label: 'Отменено', cls: 'badge--muted' },
};

function esc(str) {
  return String(str ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function toast(msg, isError = false) {
  const el = document.getElementById('toastBanner');
  if (!el) return;
  el.textContent = msg;
  el.className = `toast-banner ${isError ? 'toast-banner--err' : 'toast-banner--ok'}`;
  el.style.display = 'block';
  clearTimeout(window.__nkToastTimer);
  window.__nkToastTimer = setTimeout(() => {
    el.style.display = 'none';
  }, 4500);
}

async function refreshAll() {
  try {
    AppState.health = await NoKingApi.health();
    renderServerHealth();
  } catch (err) {
    renderServerHealth(err.message);
  }

  if (NoKingApi.getToken()) {
    try {
      AppState.identity = await NoKingApi.me();
      AppState.myAgreements = await NoKingApi.listAgreements('mine');
    } catch {
      NoKingApi.clearSession();
      AppState.identity = null;
    }
  }

  try {
    AppState.publicDisputes = await NoKingApi.listAgreements('public');
  } catch {}

  try {
    AppState.dao = await NoKingApi.getDaoProposals();
  } catch {}

  renderShell();
}

function renderServerHealth(errMsg) {
  const pill = document.getElementById('serverHealthPill');
  const poolInfo = document.getElementById('poolCeilingHint');
  if (!pill) return;
  if (errMsg || !AppState.health) {
    pill.textContent = 'Сервер недоступен';
    pill.className = 'status-pill status-pill--off';
    return;
  }
  pill.textContent = `Онлайн • арбитров: ${AppState.health.arbitratorsCount} • потолок: $${AppState.health.maxSafeDealUsdc}`;
  pill.className = 'status-pill status-pill--on';
  if (poolInfo) {
    poolInfo.textContent = `Потолок защиты жюри: ~$${AppState.health.maxSafeDealUsdc} (при текущем залоге пула $${AppState.health.totalPoolStakeUsdc})`;
  }
}

function renderShell() {
  const connected = Boolean(AppState.identity);
  const onboarding = document.getElementById('onboarding');
  const dashboard = document.getElementById('dashboard');
  const walletStatus = document.getElementById('walletStatus');
  const connectBtn = document.getElementById('connectWalletBtn');

  if (connected) {
    onboarding.style.display = 'none';
    dashboard.style.display = 'block';
    walletStatus.textContent = `${AppState.identity.displayName} (${AppState.identity.id})`;
    connectBtn.textContent = 'Выйти';
    document.getElementById('userName').textContent = AppState.identity.displayName;
    document.getElementById('userRating').textContent =
      `⭐ ${Number(AppState.identity.reputationScore || 0).toFixed(1)} • сделок: ${AppState.identity.completedCount}`;
  } else {
    onboarding.style.display = 'block';
    dashboard.style.display = 'none';
    walletStatus.textContent = 'Гость';
    connectBtn.textContent = 'Войти в 1 клик';
  }

  document.querySelectorAll('[data-tab-btn]').forEach((btn) => {
    btn.classList.toggle('tab-btn--active', btn.dataset.tabBtn === AppState.tab);
  });
  document.querySelectorAll('[data-tab-pane]').forEach((pane) => {
    pane.style.display = pane.dataset.tabPane === AppState.tab ? 'block' : 'none';
  });

  renderDealsTab();
  renderFeedTab();
  renderCommunityTab();
}

function renderDealsTab() {
  const container = document.getElementById('activeAgreements');
  if (!container) return;
  if (!AppState.myAgreements.length) {
    container.innerHTML = `<div class="empty-box">
      <strong>Пока нет активных сделок</strong>
      <p>Нажмите <b>«+ Новая сделка (4 шага)»</b>, введите 6-значный код от партнёра или выберите объявление во вкладке <b>«Лента (mcp-rooms)»</b>.</p>
    </div>`;
    return;
  }

  const meId = AppState.identity?.id;
  container.innerHTML = AppState.myAgreements
    .map((ag) => {
      const b = STATUS_BADGES[ag.status] || { label: ag.status, cls: '' };
      const priceLabel = ag.amount > 0 ? `${ag.amount} ${ag.currency === 'RUB' ? '₽' : ag.currency}` : 'Бартер';
      const isA = ag.partyAId === meId;
      const isB = ag.partyBId === meId;
      return `<article class="deal-card">
        <div class="deal-card__top">
          <div>
            <span class="deal-id">${esc(ag.id)}</span>
            <span class="badge ${b.cls}">${esc(b.label)}</span>
          </div>
          <span class="deal-code">Код входа: <b>${esc(ag.inviteCode)}</b></span>
        </div>
        <h4 class="deal-title">${esc(ag.title)}</h4>
        <div class="deal-terms">
          <div><span>Отдаёте / делает А:</span> ${esc(ag.valueA)}</div>
          <div><span>Встречно (Б):</span> ${esc(ag.valueB)} (${esc(priceLabel)})</div>
        </div>
        <div class="deal-meta">
          <span>Сторона А: ${esc(ag.partyAName)}</span>
          <span>Сторона Б: ${ag.partyBName ? esc(ag.partyBName) : '⏳ ждём по коду'}</span>
          <span>Срок: ${ag.deadlineDays} дн.</span>
        </div>
        ${ag.juryVerdict ? `<div class="deal-jury-note">⚖️ ${esc(ag.juryVerdict)}</div>` : ''}
        <div class="deal-actions">
          <button class="btn btn--secondary btn--sm" data-open-deal="${esc(ag.id)}">Открыть комнату и фото</button>
          ${isA && (ag.status === 'PENDING' || ag.status === 'ACTIVE') ? `<button class="btn btn--primary btn--sm" data-fulfill="${esc(ag.id)}">Я выполнил</button>` : ''}
          ${(isB || (!ag.partyBId && isA)) && (ag.status === 'ACTIVE' || ag.status === 'FULFILLED') ? `<button class="btn btn--primary btn--sm" data-confirm="${esc(ag.id)}" data-no-b="${!ag.partyBId}">Подтвердить завершение</button>` : ''}
          ${ag.partyBId && (ag.status === 'ACTIVE' || ag.status === 'FULFILLED') ? `<button class="btn btn--danger btn--sm" data-dispute="${esc(ag.id)}">Открыть спор</button>` : ''}
          ${ag.status === 'APPEALABLE' ? `<button class="btn btn--secondary btn--sm" data-appeal="${esc(ag.id)}">Апелляция</button><button class="btn btn--primary btn--sm" data-finalize="${esc(ag.id)}">Финализировать</button>` : ''}
        </div>
      </article>`;
    })
    .join('');

  container.querySelectorAll('[data-open-deal]').forEach((el) =>
    el.addEventListener('click', () => openDealDrawer(el.dataset.openDeal)),
  );
  container.querySelectorAll('[data-fulfill]').forEach((el) =>
    el.addEventListener('click', async () => {
      try {
        await NoKingApi.fulfill(el.dataset.fulfill, 'Отмечено выполнение работы/передачи');
        toast('Статус обновлён: ждём подтверждения второй стороны');
        await refreshAll();
      } catch (e) {
        toast(e.message, true);
      }
    }),
  );
  container.querySelectorAll('[data-confirm]').forEach((el) =>
    el.addEventListener('click', async () => {
      try {
        const noB = el.dataset.noB === 'true';
        await NoKingApi.confirm(el.dataset.confirm, noB);
        toast('Сделка успешно завершена! Рейтинг пересчитан.');
        await refreshAll();
      } catch (e) {
        toast(e.message, true);
      }
    }),
  );
  container.querySelectorAll('[data-dispute]').forEach((el) =>
    el.addEventListener('click', async () => {
      const reason = prompt('Опишите суть проблемы (её увидят независимые судьи):');
      if (!reason || reason.trim().length < 4) return;
      try {
        await NoKingApi.dispute(el.dataset.dispute, reason.trim());
        toast('Спор открыт! Дело передано на закрытое голосование жюри.');
        await refreshAll();
      } catch (e) {
        toast(e.message, true);
      }
    }),
  );
  container.querySelectorAll('[data-appeal]').forEach((el) =>
    el.addEventListener('click', async () => {
      try {
        await NoKingApi.appeal(el.dataset.appeal, 'Не согласен с первичным вердиктом, прошу пересмотр 2-го уровня.');
        toast('Апелляция подана во 2-й независимый пул судей!');
        await refreshAll();
      } catch (e) {
        toast(e.message, true);
      }
    }),
  );
  container.querySelectorAll('[data-finalize]').forEach((el) =>
    el.addEventListener('click', async () => {
      try {
        await NoKingApi.finalize(el.dataset.finalize);
        toast('Спор окончательно закрыт.');
        await refreshAll();
      } catch (e) {
        toast(e.message, true);
      }
    }),
  );
}

function renderFeedTab() {
  const el = document.getElementById('mcpFeedList');
  if (!el) return;
  if (!AppState.mcpFeed.length) {
    el.innerHTML = `<div class="empty-box">Нажмите «Обновить живую ленту mcp-rooms», чтобы загрузить объявления с <code>https://leonid-mcp.duckdns.org</code>.</div>`;
    return;
  }
  el.innerHTML = AppState.mcpFeed
    .map(
      (item) => `<article class="deal-card">
      <div class="deal-card__top">
        <span class="badge badge--active">${item.kind === 'request' ? 'Ищу' : 'Предлагаю'} • ${esc(item.locality)}</span>
        <span class="deal-code">${item.priceRubles > 0 ? `${item.priceRubles} ₽` : 'Договорная / бартер'}</span>
      </div>
      <h4 class="deal-title">${esc(item.title)}</h4>
      <p class="deal-desc">${esc(item.description)}</p>
      <div class="deal-actions">
        <button class="btn btn--primary btn--sm" data-import-mcp="${esc(item.id)}">Оформить сделку в NoKing</button>
      </div>
    </article>`,
    )
    .join('');

  el.querySelectorAll('[data-import-mcp]').forEach((btn) =>
    btn.addEventListener('click', () => {
      const found = AppState.mcpFeed.find((x) => x.id === btn.dataset.importMcp);
      if (!found) return;
      openWizardModal({
        title: found.title,
        valueA: found.title,
        valueB: found.priceRubles > 0 ? `${found.priceRubles} ₽` : 'Бартер / по договорённости',
        amount: found.priceRubles || 0,
        currency: found.priceRubles > 0 ? 'RUB' : 'BARTER',
        description: `Из ленты mcp-rooms (${found.id}): ${found.description}`,
        mcpListingId: found.id,
      });
    }),
  );
}

function renderCommunityTab() {
  const disputeList = document.getElementById('openDisputesList');
  const daoContainer = document.getElementById('daoVotes');
  const qvHint = document.getElementById('qvBudgetBadge');

  if (disputeList) {
    const disputes = AppState.publicDisputes.filter((d) => d.status === 'DISPUTED' || d.status === 'APPEALABLE');
    if (!disputes.length) {
      disputeList.innerHTML = '<div class="empty-box">Открытых споров для судей сейчас нет — и это хороший знак.</div>';
    } else {
      const salts = NoKingApi.getLocalSalts();
      const meId = AppState.identity?.id;
      disputeList.innerHTML = disputes
        .map((d) => {
          const isParticipant = d.partyAId === meId || d.partyBId === meId;
          const myCommit = salts[`${d.id}:${d.juryTier || 1}`];
          return `<article class="deal-card">
            <div class="deal-card__top">
              <span class="deal-id">${esc(d.id)} • Суд ур. ${d.juryTier || 1}</span>
              <span class="badge badge--danger">${esc(d.status)}</span>
            </div>
            <h4 class="deal-title">${esc(d.title)}</h4>
            <p class="deal-desc"><b>Причина спора:</b> ${esc(d.disputeReason || d.juryVerdict || 'На рассмотрении')}</p>
            ${
              isParticipant
                ? '<p class="deal-meta">Вы участник этой сделки — голосовать в собственном споре запрещено.</p>'
                : d.status === 'DISPUTED'
                ? `<div class="deal-actions">
                    <button class="btn btn--secondary btn--sm" data-commit-vote="${esc(d.id)}" data-tier="${d.juryTier || 1}" data-verdict="FOR_A">Закрытый голос: Сторона А</button>
                    <button class="btn btn--secondary btn--sm" data-commit-vote="${esc(d.id)}" data-tier="${d.juryTier || 1}" data-verdict="FOR_B">Сторона Б</button>
                    <button class="btn btn--secondary btn--sm" data-commit-vote="${esc(d.id)}" data-tier="${d.juryTier || 1}" data-verdict="SPLIT">50/50</button>
                    ${myCommit ? `<button class="btn btn--primary btn--sm" data-reveal-vote="${esc(d.id)}" data-tier="${d.juryTier || 1}">Раскрыть голос</button>` : ''}
                  </div>`
                : `<p class="deal-jury-note">⚖️ ${esc(d.juryVerdict || '')}</p>`
            }
          </article>`;
        })
        .join('');

      disputeList.querySelectorAll('[data-commit-vote]').forEach((btn) =>
        btn.addEventListener('click', async () => {
          try {
            await NoKingApi.juryCommit(btn.dataset.commitVote, Number(btn.dataset.tier), btn.dataset.verdict);
            toast('Запечатанный бюллетень отправлен (Commit)! Теперь нажмите «Раскрыть голос».');
            await refreshAll();
          } catch (e) {
            toast(e.message, true);
          }
        }),
      );
      disputeList.querySelectorAll('[data-reveal-vote]').forEach((btn) =>
        btn.addEventListener('click', async () => {
          try {
            const res = await NoKingApi.juryReveal(btn.dataset.revealVote, Number(btn.dataset.tier));
            toast(res.tally?.summary || 'Голос раскрыт и учтён');
            await refreshAll();
          } catch (e) {
            toast(e.message, true);
          }
        }),
      );
    }
  }

  if (qvHint) {
    qvHint.textContent = `Остаток бюджета: ${AppState.dao.remaining} / ${AppState.dao.budget} кредитов (цена = голоса²)`;
  }

  if (daoContainer) {
    daoContainer.innerHTML = (AppState.dao.proposals || [])
      .map((p) => {
        const total = Math.max(1, p.forVotes + p.againstVotes);
        const pct = Math.round((p.forVotes / total) * 100);
        return `<article class="deal-card">
          <div class="deal-card__top">
            <span class="deal-id">${esc(p.id)} • ${esc(p.category)}</span>
            <span class="deal-code">Ваш голос: ${p.myVotes} (цена ${p.myCost} кр.)</span>
          </div>
          <h4 class="deal-title">${esc(p.title)}</h4>
          <p class="deal-desc">${esc(p.description)}</p>
          <div class="qv-bar"><div class="qv-bar__fill" style="width:${pct}%"></div></div>
          <div class="deal-meta"><span>За: ${p.forVotes}</span><span>Против: ${p.againstVotes}</span><span>Осталось ${p.daysLeft} дн.</span></div>
          <div class="deal-actions">
            <button class="btn btn--secondary btn--sm" data-dao-id="${esc(p.id)}" data-dao-delta="-1">− Против</button>
            <button class="btn btn--primary btn--sm" data-dao-id="${esc(p.id)}" data-dao-delta="1">+ За</button>
          </div>
        </article>`;
      })
      .join('');

    daoContainer.querySelectorAll('[data-dao-id]').forEach((btn) =>
      btn.addEventListener('click', async () => {
        if (!AppState.identity) {
          toast('Войдите в 1 клик, чтобы голосовать кредитами', true);
          return;
        }
        const prop = AppState.dao.proposals.find((x) => x.id === btn.dataset.daoId);
        if (!prop) return;
        const nextVotes = prop.myVotes + Number(btn.dataset.daoDelta);
        try {
          await NoKingApi.voteDao(prop.id, nextVotes);
          await refreshAll();
        } catch (e) {
          toast(e.message, true);
        }
      }),
    );
  }
}

async function openDealDrawer(id) {
  try {
    const ag = await NoKingApi.getAgreement(id);
    AppState.selectedAgreement = ag;
    const modal = document.getElementById('dealDrawerModal');
    document.getElementById('drawerTitle').textContent = `${ag.id} • ${ag.title}`;
    document.getElementById('drawerMeta').textContent =
      `Статус: ${STATUS_BADGES[ag.status]?.label || ag.status} | Код приглашения: ${ag.inviteCode} | Комиссия 0.5%: ${ag.fee}`;
    document.getElementById('drawerEvents').innerHTML = (ag.events || [])
      .map(
        (ev) => `<div class="event-row">
        <div class="event-row__head"><b>${esc(ev.actorName)}</b> • <span>${esc(ev.eventType)}</span></div>
        <div>${esc(ev.text)}</div>
        ${ev.attachmentUrl ? `<img class="event-img" src="${esc(ev.attachmentUrl)}" alt="Доказательство" />` : ''}
      </div>`,
      )
      .join('');
    modal.style.display = 'flex';
  } catch (e) {
    toast(e.message, true);
  }
}

function openWizardModal(prefill = {}) {
  AppState.wizardStep = 1;
  document.getElementById('valueA').value = prefill.valueA || '';
  document.getElementById('valueB').value = prefill.valueB || '';
  document.getElementById('amountB').value = prefill.amount ?? 0;
  document.getElementById('currencySelect').value = prefill.currency || 'RUB';
  document.getElementById('deadline').value = prefill.deadlineDays || 7;
  document.getElementById('description').value = prefill.description || '';
  document.getElementById('mcpListingIdField').value = prefill.mcpListingId || '';
  updateWizardView();
  document.getElementById('agreementModal').style.display = 'flex';
}

function updateWizardView() {
  document.querySelectorAll('[data-wizard-step]').forEach((el) => {
    el.style.display = Number(el.dataset.wizardStep) === AppState.wizardStep ? 'block' : 'none';
  });
  document.getElementById('wizardStepLabel').textContent = `Шаг ${AppState.wizardStep} из 4`;
  if (AppState.wizardStep === 4) {
    const valA = document.getElementById('valueA').value.trim();
    const valB = document.getElementById('valueB').value.trim();
    const amt = Number(document.getElementById('amountB').value || 0);
    const cur = document.getElementById('currencySelect').value;
    const days = document.getElementById('deadline').value;
    document.getElementById('wizardSummaryBox').innerHTML = `
      <p><b>Вы отдаёте:</b> ${esc(valA || '—')}</p>
      <p><b>Получаете взамен:</b> ${esc(valB || '—')} (${amt > 0 ? `${amt} ${cur}` : 'Бартер'})</p>
      <p><b>Срок:</b> ${esc(days)} дн.</p>
      <p><b>Что дальше:</b> сервер выдаст короткий код приглашения для второй стороны, а все шаги и доказательства будут сохраняться с проверкой подписи.</p>
    `;
  }
}

document.addEventListener('DOMContentLoaded', async () => {
  const connectBtn = document.getElementById('connectWalletBtn');
  const startBtn = document.getElementById('startBtn');
  const nameInput = document.getElementById('onboardingNameInput');

  const doRegister = async () => {
    const chosen = (nameInput?.value || '').trim() || prompt('Как к вам обращаться в сделках? (например, Иван Д.)');
    if (!chosen || chosen.trim().length < 2) return;
    try {
      await NoKingApi.register(chosen.trim());
      toast('Профиль создан! Ключи устройства сгенерированы.');
      await refreshAll();
    } catch (e) {
      toast(e.message, true);
    }
  };

  connectBtn?.addEventListener('click', () => {
    if (AppState.identity) {
      NoKingApi.clearSession();
      AppState.identity = null;
      AppState.myAgreements = [];
      renderShell();
    } else {
      doRegister();
    }
  });
  startBtn?.addEventListener('click', doRegister);

  document.getElementById('openHelpBtn')?.addEventListener('click', () => {
    document.getElementById('helpModal').style.display = 'flex';
  });
  document.getElementById('closeHelpBtn')?.addEventListener('click', () => {
    document.getElementById('helpModal').style.display = 'none';
  });

  document.querySelectorAll('[data-tab-btn]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      AppState.tab = btn.dataset.tabBtn;
      if (AppState.tab === 'feed' && !AppState.mcpFeed.length) {
        try {
          const feed = await NoKingApi.getMcpFeed();
          AppState.mcpFeed = feed.items || [];
        } catch (e) {
          toast('Не удалось загрузить ленту mcp-rooms: ' + e.message, true);
        }
      }
      renderShell();
    });
  });

  document.getElementById('refreshMcpFeedBtn')?.addEventListener('click', async () => {
    try {
      const feed = await NoKingApi.getMcpFeed();
      AppState.mcpFeed = feed.items || [];
      renderFeedTab();
      toast(`Загружено объявлений: ${AppState.mcpFeed.length}`);
    } catch (e) {
      toast(e.message, true);
    }
  });

  document.getElementById('joinByCodeBtn')?.addEventListener('click', async () => {
    const input = document.getElementById('joinCodeInput');
    const code = (input?.value || '').trim();
    if (!code) return toast('Введите код сделки от партнёра (например, ABC-123)', true);
    try {
      await NoKingApi.joinByCode(code);
      input.value = '';
      toast('Вы вошли в сделку!');
      await refreshAll();
    } catch (e) {
      toast(e.message, true);
    }
  });

  document.getElementById('createAgreementBtn')?.addEventListener('click', () => openWizardModal());
  document.getElementById('closeModalBtn')?.addEventListener('click', () => {
    document.getElementById('agreementModal').style.display = 'none';
  });
  document.getElementById('wizardPrevBtn')?.addEventListener('click', () => {
    if (AppState.wizardStep > 1) {
      AppState.wizardStep--;
      updateWizardView();
    }
  });
  document.getElementById('wizardNextBtn')?.addEventListener('click', () => {
    if (AppState.wizardStep < 4) {
      AppState.wizardStep++;
      updateWizardView();
    }
  });

  document.getElementById('agreementForm')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      const payload = {
        exchangeType: document.getElementById('exchangeType').value,
        valueA: document.getElementById('valueA').value.trim(),
        valueB: document.getElementById('valueB').value.trim(),
        currency: document.getElementById('currencySelect').value,
        amount: Number(document.getElementById('amountB').value || 0),
        deadlineDays: Number(document.getElementById('deadline').value || 7),
        description: document.getElementById('description').value.trim(),
        mcpListingId: document.getElementById('mcpListingIdField').value.trim() || null,
      };
      const res = await NoKingApi.createAgreement(payload);
      document.getElementById('agreementModal').style.display = 'none';
      toast(`Сделка ${res.agreement.id} создана! Код для партнёра: ${res.agreement.inviteCode}`);
      await refreshAll();
    } catch (err) {
      toast(err.message, true);
    }
  });

  document.getElementById('closeDrawerBtn')?.addEventListener('click', () => {
    document.getElementById('dealDrawerModal').style.display = 'none';
  });
  document.getElementById('drawerSendMsgBtn')?.addEventListener('click', async () => {
    const ag = AppState.selectedAgreement;
    const msgInput = document.getElementById('drawerMsgInput');
    const fileInput = document.getElementById('drawerFileInput');
    if (!ag) return;
    try {
      let attachmentUrl = null;
      if (fileInput?.files?.length) {
        const up = await NoKingApi.uploadEvidenceFile(fileInput.files[0]);
        attachmentUrl = up.url;
        fileInput.value = '';
      }
      await NoKingApi.postMessage(ag.id, msgInput.value.trim(), attachmentUrl);
      msgInput.value = '';
      await openDealDrawer(ag.id);
    } catch (e) {
      toast(e.message, true);
    }
  });

  await refreshAll();
});
