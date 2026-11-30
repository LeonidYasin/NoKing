package com.noking.app.ui.screens

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.Logout
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.noking.app.model.Agreement
import com.noking.app.model.AgreementStatus
import com.noking.app.model.CreateAgreementRequest
import com.noking.app.model.McpImportDraft
import com.noking.app.model.NoKingEngine
import com.noking.app.ui.theme.DangerRed
import com.noking.app.ui.theme.GoldAccent
import com.noking.app.ui.theme.MutedBlue
import com.noking.app.ui.theme.NavyBg
import com.noking.app.ui.theme.NavyBorder
import com.noking.app.ui.theme.NavyCard
import com.noking.app.ui.theme.TealAccent
import com.noking.app.ui.theme.TealBright

/**
 * Tab 2: User's agreements (deals).
 * Register/login if offline before, create deal (or from draft), join by invite code,
 * fulfill, confirm, dispute, appeal, finalize, cancel.
 */
@Composable
fun DealsScreen(
    agreements: List<Agreement>,
    myIdentityId: String?,
    displayName: String,
    reputationScore: Double,
    completedCount: Int,
    poolStakeUsdc: Double,
    isLoggedIn: Boolean,
    pendingDraft: McpImportDraft?,
    onClearPendingDraft: () -> Unit,
    onRegister: (String) -> Unit,
    onCreateAgreement: (CreateAgreementRequest) -> Unit,
    onJoinByCode: (String) -> Unit,
    onFulfill: (String) -> Unit,
    onConfirm: (String, Boolean) -> Unit,
    onDispute: (String, String) -> Unit,
    onAppeal: (String) -> Unit,
    onFinalize: (String) -> Unit,
    onCancel: (String) -> Unit,
    onRefresh: () -> Unit,
    onLogout: () -> Unit,
) {
    var showCreateDialog by remember { mutableStateOf(false) }
    var showJoinDialog by remember { mutableStateOf(false) }
    var disputeTargetId by remember { mutableStateOf<String?>(null) }

    val openCreate = showCreateDialog || pendingDraft != null

    Scaffold(
        containerColor = NavyBg,
        floatingActionButton = {
            if (isLoggedIn) {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    FloatingActionButton(
                        onClick = { showJoinDialog = true },
                        containerColor = GoldAccent,
                        contentColor = NavyBg,
                    ) {
                        Icon(Icons.Default.Link, contentDescription = "Войти по коду")
                    }
                    FloatingActionButton(
                        onClick = { showCreateDialog = true },
                        containerColor = TealAccent,
                        contentColor = NavyBg,
                    ) {
                        Icon(Icons.Default.Add, contentDescription = "Новая сделка")
                    }
                }
            }
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            // ── Profile / Registration card ──────────────────────────────────
            item {
                Spacer(Modifier.height(8.dp))
                if (!isLoggedIn) {
                    ConnectProfileCard(
                        initialName = displayName.takeIf { it != "Участник" } ?: "",
                        onRegister = onRegister,
                    )
                } else {
                    Card(
                        colors = CardDefaults.cardColors(containerColor = NavyCard),
                        border = BorderStroke(1.dp, NavyBorder),
                        shape = RoundedCornerShape(16.dp),
                    ) {
                        Column(Modifier.padding(16.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Column(Modifier.weight(1f)) {
                                    Text(
                                        displayName,
                                        style = MaterialTheme.typography.titleMedium,
                                        fontWeight = FontWeight.Bold,
                                        color = Color.White,
                                    )
                                    val rating = if (reputationScore > 0) reputationScore else
                                        NoKingEngine.computeBayesianRating(completedCount, 0.0)
                                    Text(
                                        "Рейтинг: $rating / 5.0 • Завершено: $completedCount • Комиссия 0.5%",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = GoldAccent,
                                    )
                                }
                                Row {
                                    IconButton(onClick = onRefresh) {
                                        Icon(Icons.Default.Refresh, "Обновить", tint = TealBright)
                                    }
                                    IconButton(onClick = onLogout) {
                                        Icon(Icons.Default.Logout, "Выйти", tint = MutedBlue)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            if (isLoggedIn && agreements.isEmpty()) {
                item {
                    Card(
                        colors = CardDefaults.cardColors(containerColor = NavyCard),
                        border = BorderStroke(1.dp, TealAccent),
                        shape = RoundedCornerShape(16.dp),
                    ) {
                        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text("Пока нет сделок", fontWeight = FontWeight.Bold, color = Color.White)
                            Text(
                                "1) Нажмите «+» чтобы создать прямую сделку.\n" +
                                    "2) Или «🔗» чтобы войти по коду от партнёра.\n" +
                                    "3) Или выберите предложение во вкладке «Лента».",
                                color = MutedBlue,
                                style = MaterialTheme.typography.bodySmall,
                            )
                        }
                    }
                }
            }

            items(agreements, key = { it.id }) { deal ->
                DealCard(
                    deal = deal,
                    myIdentityId = myIdentityId,
                    onFulfill = { onFulfill(deal.id) },
                    onConfirm = { offline -> onConfirm(deal.id, offline) },
                    onDispute = { disputeTargetId = deal.id },
                    onAppeal = { onAppeal(deal.id) },
                    onFinalize = { onFinalize(deal.id) },
                    onCancel = { onCancel(deal.id) },
                )
            }

            item { Spacer(Modifier.height(96.dp)) }
        }
    }

    if (openCreate) {
        CreateDealDialog(
            initialDraft = pendingDraft,
            poolStakeUsdc = poolStakeUsdc,
            onDismiss = {
                showCreateDialog = false
                onClearPendingDraft()
            },
            onSubmit = { request ->
                onCreateAgreement(request)
                showCreateDialog = false
                onClearPendingDraft()
            },
        )
    }

    if (showJoinDialog) {
        JoinByCodeDialog(
            onDismiss = { showJoinDialog = false },
            onJoin = { code ->
                onJoinByCode(code)
                showJoinDialog = false
            },
        )
    }

    disputeTargetId?.let { id ->
        DisputeDialog(
            onDismiss = { disputeTargetId = null },
            onSubmit = { reason ->
                onDispute(id, reason)
                disputeTargetId = null
            },
        )
    }
}

@Composable
private fun ConnectProfileCard(
    initialName: String,
    onRegister: (String) -> Unit,
) {
    var name by remember { mutableStateOf(initialName) }
    Card(
        colors = CardDefaults.cardColors(containerColor = NavyCard),
        border = BorderStroke(1.dp, GoldAccent),
        shape = RoundedCornerShape(16.dp),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("Вход в рабочий контур NoKing", fontWeight = FontWeight.Bold, color = GoldAccent)
            Text(
                "Введите имя или псевдоним для создания профиля на сервере NoKing (адрес можно изменить в ⚙ Настройках).",
                style = MaterialTheme.typography.bodySmall,
                color = MutedBlue,
            )
            OutlinedTextField(
                value = name,
                onValueChange = { name = it },
                label = { Text("Ваше имя (от 2 символов)") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            Button(
                enabled = name.trim().length >= 2,
                onClick = { onRegister(name.trim()) },
                modifier = Modifier.fillMaxWidth(),
                colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
            ) {
                Text("Подключить профиль", fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
private fun DealCard(
    deal: Agreement,
    myIdentityId: String?,
    onFulfill: () -> Unit,
    onConfirm: (Boolean) -> Unit,
    onDispute: () -> Unit,
    onAppeal: () -> Unit,
    onFinalize: () -> Unit,
    onCancel: () -> Unit,
) {
    val badgeColor = when (deal.statusEnum) {
        AgreementStatus.PENDING -> MutedBlue
        AgreementStatus.ACTIVE -> GoldAccent
        AgreementStatus.FULFILLED -> TealBright
        AgreementStatus.COMPLETED -> TealAccent
        AgreementStatus.DISPUTED, AgreementStatus.APPEALABLE -> DangerRed
        AgreementStatus.CANCELLED -> MutedBlue
    }
    val isPartyA = myIdentityId != null && deal.partyAId == myIdentityId
    val isPartyB = myIdentityId != null && deal.partyBId == myIdentityId

    Card(
        colors = CardDefaults.cardColors(containerColor = NavyCard),
        border = BorderStroke(1.dp, NavyBorder),
        shape = RoundedCornerShape(16.dp),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(
                    "${deal.id} • ${deal.exchangeType}",
                    style = MaterialTheme.typography.labelMedium,
                    color = MutedBlue,
                )
                Text(
                    deal.statusEnum.label,
                    style = MaterialTheme.typography.labelMedium,
                    fontWeight = FontWeight.Bold,
                    color = badgeColor,
                )
            }

            Text(
                deal.title.ifEmpty { deal.valueA },
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold,
                color = Color.White,
            )

            Text(
                "Отдаёт А: ${deal.valueA}\nВзамен Б: ${deal.valueB}\nСумма: ${deal.amountDisplay} • Срок: ${deal.deadlineDays} дн.",
                color = TealBright,
                style = MaterialTheme.typography.bodySmall,
            )

            Row {
                Text(deal.partyAName, color = Color.White, style = MaterialTheme.typography.bodySmall)
                deal.partyBName?.let {
                    Text(" ↔ $it", color = TealBright, style = MaterialTheme.typography.bodySmall)
                } ?: Text(" • ждёт второго участника", color = GoldAccent, style = MaterialTheme.typography.bodySmall)
            }

            if (deal.partyBId == null && deal.inviteCode.isNotBlank() && deal.statusEnum in listOf(AgreementStatus.PENDING, AgreementStatus.ACTIVE)) {
                Text(
                    "Код приглашения для партнёра: ${deal.inviteCode}",
                    style = MaterialTheme.typography.labelMedium,
                    fontWeight = FontWeight.Bold,
                    color = GoldAccent,
                )
            }

            if (!deal.mcpRoomId.isNullOrBlank()) {
                Text("Источник: mcp-rooms #${deal.mcpRoomId}", color = GoldAccent, style = MaterialTheme.typography.labelSmall)
            }
            if (deal.description.isNotBlank()) {
                Text(deal.description, style = MaterialTheme.typography.bodySmall, color = MutedBlue)
            }
            if (!deal.disputeReason.isNullOrBlank()) {
                Text("Причина спора: ${deal.disputeReason}", style = MaterialTheme.typography.bodySmall, color = DangerRed)
            }
            if (!deal.juryVerdict.isNullOrBlank()) {
                Text("Жюри: ${deal.juryVerdict}", style = MaterialTheme.typography.bodySmall, color = TealBright)
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                when (deal.statusEnum) {
                    AgreementStatus.PENDING -> {
                        if (isPartyA) {
                            Button(
                                onClick = onFulfill,
                                colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
                            ) { Text("Исполнил") }
                            OutlinedButton(onClick = onCancel) { Text("Отменить", color = MutedBlue) }
                        }
                    }
                    AgreementStatus.ACTIVE -> {
                        if (isPartyA || !isPartyB) {
                            Button(
                                onClick = onFulfill,
                                colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
                            ) { Text("Исполнил") }
                        }
                        if (isPartyB) {
                            Button(
                                onClick = { onConfirm(false) },
                                colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
                            ) { Text("Подтвердить") }
                        }
                        OutlinedButton(onClick = onDispute) { Text("Спор", color = DangerRed) }
                    }
                    AgreementStatus.FULFILLED -> {
                        if (isPartyB || (isPartyA && deal.partyBId == null)) {
                            Button(
                                onClick = { onConfirm(deal.partyBId == null) },
                                colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
                            ) { Text(if (deal.partyBId == null) "Завершить (офлайн)" else "Подтвердить") }
                        }
                        OutlinedButton(onClick = onDispute) { Text("Спор", color = DangerRed) }
                    }
                    AgreementStatus.DISPUTED -> {
                        Text(
                            "Спор разбирают независимые судьи (уровень ${deal.juryTier.coerceAtLeast(1)}).",
                            style = MaterialTheme.typography.labelSmall,
                            color = GoldAccent,
                        )
                    }
                    AgreementStatus.APPEALABLE -> {
                        Button(
                            onClick = onFinalize,
                            colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
                        ) { Text("Завершить") }
                        OutlinedButton(onClick = onAppeal) { Text("Апелляция →17", color = GoldAccent) }
                    }
                    else -> {}
                }
            }
        }
    }
}

@Composable
private fun CreateDealDialog(
    initialDraft: McpImportDraft?,
    poolStakeUsdc: Double,
    onDismiss: () -> Unit,
    onSubmit: (CreateAgreementRequest) -> Unit,
) {
    var title by remember(initialDraft) { mutableStateOf(initialDraft?.title ?: "") }
    var exchangeType by remember(initialDraft) { mutableStateOf(initialDraft?.exchangeType ?: "GOODS") }
    var currency by remember(initialDraft) { mutableStateOf(initialDraft?.currency ?: "RUB") }
    var valueA by remember(initialDraft) { mutableStateOf(initialDraft?.valueA ?: "") }
    var valueB by remember(initialDraft) { mutableStateOf(initialDraft?.valueB ?: "") }
    var amountStr by remember(initialDraft) {
        mutableStateOf(
            if (initialDraft != null && initialDraft.amount > 0) initialDraft.amount.toInt().toString()
            else "1000",
        )
    }
    var daysStr by remember(initialDraft) { mutableStateOf((initialDraft?.deadlineDays ?: 7).toString()) }
    var description by remember(initialDraft) { mutableStateOf(initialDraft?.description ?: "") }

    val effectiveAmount = if (currency == "BARTER") 0.0 else (amountStr.toDoubleOrNull() ?: 0.0)
    val stakeCheck = NoKingEngine.checkStakeCeiling(effectiveAmount, poolStakeUsdc, currency)

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text(if (initialDraft != null) "Оформить из mcp-rooms" else "Новая сделка NoKing")
        },
        text = {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("GOODS" to "Товар", "SERVICE" to "Услуга", "BARTER" to "Бартер").forEach { (type, label) ->
                        FilterChip(
                            selected = exchangeType == type,
                            onClick = {
                                exchangeType = type
                                if (type == "BARTER") currency = "BARTER"
                            },
                            label = { Text(label) },
                        )
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("RUB" to "₽ Рубли", "USDC" to "$ USDC", "BARTER" to "Без денег").forEach { (cur, label) ->
                        FilterChip(
                            selected = currency == cur,
                            onClick = { currency = cur },
                            label = { Text(label) },
                        )
                    }
                }
                OutlinedTextField(value = title, onValueChange = { title = it }, label = { Text("Название (кратко)") }, singleLine = true)
                OutlinedTextField(value = valueA, onValueChange = { valueA = it }, label = { Text("Что вы отдаёте / делаете?") }, singleLine = true)
                OutlinedTextField(value = valueB, onValueChange = { valueB = it }, label = { Text("Что получаете взамен?") }, singleLine = true)
                if (currency != "BARTER") {
                    OutlinedTextField(
                        value = amountStr,
                        onValueChange = { amountStr = it },
                        label = { Text("Сумма (${if (currency == "RUB") "₽" else "$"})") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        singleLine = true,
                    )
                }
                OutlinedTextField(
                    value = daysStr,
                    onValueChange = { daysStr = it },
                    label = { Text("Срок (дней)") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    singleLine = true,
                )
                OutlinedTextField(value = description, onValueChange = { description = it }, label = { Text("Условия / доказательства") })
                Text(
                    stakeCheck.reason,
                    style = MaterialTheme.typography.bodySmall,
                    color = if (stakeCheck.allowed) TealBright else DangerRed,
                )
            }
        },
        confirmButton = {
            Button(
                enabled = valueA.trim().length >= 2 && stakeCheck.allowed,
                onClick = {
                    onSubmit(
                        CreateAgreementRequest(
                            title = title.trim().ifEmpty { valueA.trim() },
                            exchangeType = exchangeType,
                            currency = currency,
                            amount = effectiveAmount,
                            valueA = valueA.trim(),
                            valueB = valueB.trim().ifEmpty {
                                if (effectiveAmount > 0) "$effectiveAmount ${if (currency == "RUB") "₽" else currency}" else "Встречное обязательство"
                            },
                            description = description.trim(),
                            deadlineDays = (daysStr.toIntOrNull() ?: 7).coerceIn(1, 365),
                            mcpRoomId = initialDraft?.mcpRoomId,
                            mcpListingId = initialDraft?.mcpListingId,
                        ),
                    )
                },
            ) { Text("Создать (0.5%)") }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Отмена") }
        },
    )
}

@Composable
private fun JoinByCodeDialog(onDismiss: () -> Unit, onJoin: (String) -> Unit) {
    var code by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Войти в сделку по коду") },
        text = {
            Column {
                Text("Введите 6-значный код приглашения от партнёра:", style = MaterialTheme.typography.bodySmall, color = MutedBlue)
                Spacer(Modifier.height(12.dp))
                OutlinedTextField(
                    value = code,
                    onValueChange = { code = it.uppercase() },
                    label = { Text("Код приглашения") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        },
        confirmButton = {
            Button(
                enabled = code.trim().length >= 4,
                onClick = { onJoin(code.trim()) },
                colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
            ) { Text("Присоединиться") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Отмена") } },
    )
}

@Composable
private fun DisputeDialog(onDismiss: () -> Unit, onSubmit: (String) -> Unit) {
    var reason by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Открыть спор") },
        text = {
            Column {
                Text("Опишите причину (минимум 4 символа). Спор попадёт на разбор независимому жюри.", style = MaterialTheme.typography.bodySmall, color = MutedBlue)
                Spacer(Modifier.height(12.dp))
                OutlinedTextField(
                    value = reason,
                    onValueChange = { reason = it },
                    label = { Text("Причина спора") },
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        },
        confirmButton = {
            Button(
                enabled = reason.trim().length >= 4,
                onClick = { onSubmit(reason.trim()) },
                colors = ButtonDefaults.buttonColors(containerColor = DangerRed),
            ) { Text("Передать в жюри") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Отмена") } },
    )
}
