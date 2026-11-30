package com.noking.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Gavel
import androidx.compose.material.icons.filled.Handshake
import androidx.compose.material.icons.filled.HelpOutline
import androidx.compose.material.icons.filled.Public
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Badge
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noking.app.data.NoKingRepository
import com.noking.app.model.Agreement
import com.noking.app.model.DaoProposal
import com.noking.app.model.McpImportDraft
import com.noking.app.model.McpRoomListing
import com.noking.app.model.NoKingEngine
import com.noking.app.ui.screens.CommunityScreen
import com.noking.app.ui.screens.DealsScreen
import com.noking.app.ui.screens.FeedScreen
import com.noking.app.ui.screens.WelcomeWizard
import com.noking.app.ui.theme.DangerRed
import com.noking.app.ui.theme.MutedBlue
import com.noking.app.ui.theme.NavyBg
import com.noking.app.ui.theme.NavyCard
import com.noking.app.ui.theme.NoKingTheme
import com.noking.app.ui.theme.TealAccent
import com.noking.app.ui.theme.TealBright
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val repo = NoKingRepository(applicationContext)
        setContent {
            NoKingTheme {
                NoKingApp(repo)
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NoKingApp(repo: NoKingRepository) {
    var showWizard by remember { mutableStateOf(!repo.isWizardCompleted()) }
    var isLoggedIn by remember { mutableStateOf(repo.isLoggedIn()) }
    var selectedTab by remember { mutableIntStateOf(0) }
    var isLoading by remember { mutableStateOf(false) }

    var nokingOnline by remember { mutableStateOf<Boolean?>(null) }
    var mcpOnline by remember { mutableStateOf<Boolean?>(null) }
    var poolStakeUsdc by remember { mutableDoubleStateOf(12500.0) }
    var remainingCredits by remember { mutableIntStateOf(NoKingEngine.ANNUAL_QV_BUDGET) }

    var showHelpDialog by remember { mutableStateOf(false) }
    var showSettingsDialog by remember { mutableStateOf(false) }
    var pendingDraft by remember { mutableStateOf<McpImportDraft?>(null) }

    val agreements = remember { mutableStateListOf<Agreement>() }
    val publicDisputes = remember { mutableStateListOf<Agreement>() }
    val mcpListings = remember { mutableStateListOf<McpRoomListing>() }
    val proposals = remember { mutableStateListOf<DaoProposal>() }

    val snackbar = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()

    fun refreshAll() {
        scope.launch {
            isLoading = true
            try {
                // 1. Live mcp-rooms feed (works independently even if NoKing VPS is offline)
                try {
                    val listings = repo.getMcpListings()
                    mcpListings.clear()
                    mcpListings.addAll(listings)
                    mcpOnline = true
                } catch (_: Exception) {
                    mcpOnline = false
                }

                // 2. NoKing backend server
                try {
                    val health = repo.healthCheck()
                    nokingOnline = health.status == "ok"
                    if (health.totalPoolStakeUsdc > 0) {
                        poolStakeUsdc = health.totalPoolStakeUsdc
                    }

                    if (repo.isLoggedIn()) {
                        try {
                            val myDeals = repo.getMyAgreements()
                            agreements.clear()
                            agreements.addAll(myDeals)
                            repo.refreshMe()
                        } catch (_: Exception) {
                            // Token expired or invalid on a fresh DB -> allow re-register cleanly
                            repo.clearToken()
                            isLoggedIn = false
                        }
                    }

                    runCatching { repo.getPublicAgreements() }.onSuccess { list ->
                        publicDisputes.clear()
                        publicDisputes.addAll(list.filter { it.status == "DISPUTED" || it.status == "APPEALABLE" })
                    }

                    runCatching { repo.getDaoProposals() }.onSuccess { dao ->
                        proposals.clear()
                        proposals.addAll(dao.proposals)
                        remainingCredits = dao.remaining
                    }
                } catch (_: Exception) {
                    nokingOnline = false
                }
            } finally {
                isLoading = false
            }
        }
    }

    LaunchedEffect(showWizard) {
        if (!showWizard) refreshAll()
    }

    if (showWizard) {
        WelcomeWizard(
            onComplete = { displayName ->
                scope.launch {
                    isLoading = true
                    try {
                        repo.register(displayName)
                        isLoggedIn = true
                    } catch (_: Exception) {
                        // Server may not be deployed yet; proceed cleanly and let user view mcp-rooms feed
                    } finally {
                        repo.setWizardCompleted(true)
                        isLoading = false
                        showWizard = false
                    }
                }
            },
        )
        return
    }

    Scaffold(
        containerColor = NavyBg,
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            "⚡ NoKing",
                            fontWeight = FontWeight.Bold,
                            color = Color.White,
                        )
                        Spacer(Modifier.width(8.dp))
                        when (nokingOnline) {
                            true -> Badge(containerColor = TealAccent) { Text("ONLINE", color = NavyBg) }
                            false -> Badge(containerColor = DangerRed) { Text("OFFLINE", color = Color.White) }
                            null -> {}
                        }
                    }
                },
                actions = {
                    if (isLoading) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(20.dp),
                            strokeWidth = 2.dp,
                            color = TealBright,
                        )
                        Spacer(Modifier.width(8.dp))
                    }
                    IconButton(onClick = { showHelpDialog = true }) {
                        Icon(Icons.Default.HelpOutline, "Помощь", tint = TealBright)
                    }
                    IconButton(onClick = { showSettingsDialog = true }) {
                        Icon(Icons.Default.Settings, "Настройки", tint = Color.White)
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = NavyCard),
            )
        },
        bottomBar = {
            NavigationBar(containerColor = NavyCard) {
                val tabs = listOf(
                    "Лента" to Icons.Default.Public,
                    "Сделки" to Icons.Default.Handshake,
                    "Суд и DAO" to Icons.Default.Gavel,
                )
                tabs.forEachIndexed { idx, (label, icon) ->
                    NavigationBarItem(
                        selected = selectedTab == idx,
                        onClick = { selectedTab = idx },
                        icon = {
                            if (idx == 1 && agreements.any { it.status == "DISPUTED" || it.status == "APPEALABLE" }) {
                                Box {
                                    Icon(icon, contentDescription = label)
                                    Badge(
                                        modifier = Modifier.align(Alignment.TopEnd),
                                        containerColor = DangerRed,
                                    ) { Text("!") }
                                }
                            } else {
                                Icon(icon, contentDescription = label)
                            }
                        },
                        label = { Text(label) },
                        colors = NavigationBarItemDefaults.colors(
                            selectedIconColor = TealBright,
                            selectedTextColor = TealBright,
                        ),
                    )
                }
            }
        },
    ) { padding ->
        Box(
            Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            AnimatedVisibility(
                visible = !isLoading || mcpListings.isNotEmpty() || agreements.isNotEmpty() || selectedTab != 0,
                enter = fadeIn(),
                exit = fadeOut(),
            ) {
                when (selectedTab) {
                    0 -> FeedScreen(
                        listings = mcpListings,
                        mcpOnline = mcpOnline,
                        nokingOnline = nokingOnline,
                        onImportToNoKing = { listing ->
                            pendingDraft = McpImportDraft(
                                source = "mcp-rooms",
                                mcpRoomId = listing.roomId,
                                mcpListingId = listing.id,
                                title = listing.title,
                                valueA = listing.title,
                                valueB = if (listing.priceRubles > 0) "${listing.priceRubles} ₽" else "По договорённости / бартер",
                                currency = if (listing.priceRubles > 0) "RUB" else "BARTER",
                                amount = listing.priceRubles.toDouble(),
                                exchangeType = when {
                                    listing.category == "services" -> "SERVICE"
                                    listing.priceRubles > 0 -> "GOODS"
                                    else -> "BARTER"
                                },
                                deadlineDays = 7,
                                description = listing.description,
                            )
                            selectedTab = 1
                        },
                        onGoToCreateDeal = { selectedTab = 1 },
                        onRefresh = { refreshAll() },
                    )

                    1 -> DealsScreen(
                        agreements = agreements,
                        myIdentityId = repo.getIdentityId(),
                        displayName = repo.getDisplayName(),
                        reputationScore = repo.getReputationScore().toDouble(),
                        completedCount = repo.getCompletedCount(),
                        poolStakeUsdc = poolStakeUsdc,
                        isLoggedIn = isLoggedIn,
                        pendingDraft = pendingDraft,
                        onClearPendingDraft = { pendingDraft = null },
                        onRegister = { name ->
                            scope.launch {
                                try {
                                    isLoading = true
                                    repo.register(name)
                                    isLoggedIn = true
                                    snackbar.showSnackbar("Профиль «$name» подключён!")
                                    refreshAll()
                                } catch (e: Exception) {
                                    snackbar.showSnackbar("Сервер NoKing недоступен: ${e.message}")
                                } finally {
                                    isLoading = false
                                }
                            }
                        },
                        onCreateAgreement = { request ->
                            scope.launch {
                                try {
                                    val deal = repo.createAgreement(request)
                                    agreements.add(0, deal)
                                    snackbar.showSnackbar("Сделка ${deal.id} создана! Код: ${deal.inviteCode}")
                                } catch (e: Exception) {
                                    snackbar.showSnackbar("Ошибка: ${e.message}")
                                }
                            }
                        },
                        onJoinByCode = { code ->
                            scope.launch {
                                try {
                                    val deal = repo.joinByCode(code)
                                    val idx = agreements.indexOfFirst { it.id == deal.id }
                                    if (idx >= 0) agreements[idx] = deal else agreements.add(0, deal)
                                    snackbar.showSnackbar("Вы присоединились к сделке ${deal.id}")
                                } catch (e: Exception) {
                                    snackbar.showSnackbar("Ошибка: ${e.message}")
                                }
                            }
                        },
                        onFulfill = { id ->
                            scope.launch {
                                try {
                                    val deal = repo.fulfill(id)
                                    val idx = agreements.indexOfFirst { it.id == id }
                                    if (idx >= 0) agreements[idx] = deal
                                    snackbar.showSnackbar("Исполнение отмечено. Ждём подтверждения.")
                                } catch (e: Exception) {
                                    snackbar.showSnackbar("Ошибка: ${e.message}")
                                }
                            }
                        },
                        onConfirm = { id, offline ->
                            scope.launch {
                                try {
                                    val deal = repo.confirm(id, offline)
                                    val idx = agreements.indexOfFirst { it.id == id }
                                    if (idx >= 0) agreements[idx] = deal
                                    runCatching { repo.refreshMe() }
                                    snackbar.showSnackbar("Сделка завершена, рейтинг обновлён! ✓")
                                } catch (e: Exception) {
                                    snackbar.showSnackbar("Ошибка: ${e.message}")
                                }
                            }
                        },
                        onDispute = { id, reason ->
                            scope.launch {
                                try {
                                    val deal = repo.dispute(id, reason)
                                    val idx = agreements.indexOfFirst { it.id == id }
                                    if (idx >= 0) agreements[idx] = deal
                                    snackbar.showSnackbar("Спор передан независимому жюри.")
                                } catch (e: Exception) {
                                    snackbar.showSnackbar("Ошибка: ${e.message}")
                                }
                            }
                        },
                        onAppeal = { id ->
                            scope.launch {
                                try {
                                    val deal = repo.appeal(id)
                                    val idx = agreements.indexOfFirst { it.id == id }
                                    if (idx >= 0) agreements[idx] = deal
                                    snackbar.showSnackbar("Подана апелляция (расширенный пул судей).")
                                } catch (e: Exception) {
                                    snackbar.showSnackbar("Ошибка: ${e.message}")
                                }
                            }
                        },
                        onFinalize = { id ->
                            scope.launch {
                                try {
                                    val deal = repo.finalize(id)
                                    val idx = agreements.indexOfFirst { it.id == id }
                                    if (idx >= 0) agreements[idx] = deal
                                    snackbar.showSnackbar("Решение жюри финализировано.")
                                } catch (e: Exception) {
                                    snackbar.showSnackbar("Ошибка: ${e.message}")
                                }
                            }
                        },
                        onCancel = { id ->
                            scope.launch {
                                try {
                                    val deal = repo.cancel(id)
                                    val idx = agreements.indexOfFirst { it.id == id }
                                    if (idx >= 0) agreements[idx] = deal
                                    snackbar.showSnackbar("Сделка отменена.")
                                } catch (e: Exception) {
                                    snackbar.showSnackbar("Ошибка: ${e.message}")
                                }
                            }
                        },
                        onRefresh = { refreshAll() },
                        onLogout = {
                            repo.clearToken()
                            isLoggedIn = false
                            agreements.clear()
                        },
                    )

                    2 -> CommunityScreen(
                        proposals = proposals,
                        remainingCredits = remainingCredits,
                        publicDisputes = publicDisputes,
                        isLoggedIn = isLoggedIn,
                        onVoteDao = { proposalId, votes ->
                            scope.launch {
                                try {
                                    val res = repo.voteDao(proposalId, votes)
                                    remainingCredits = res.remaining
                                    val dao = repo.getDaoProposals()
                                    proposals.clear()
                                    proposals.addAll(dao.proposals)
                                    remainingCredits = dao.remaining
                                } catch (e: Exception) {
                                    snackbar.showSnackbar("Ошибка голосования: ${e.message}")
                                }
                            }
                        },
                    )
                }
            }
        }
    }

    if (showHelpDialog) {
        AlertDialog(
            onDismissRequest = { showHelpDialog = false },
            title = { Text("Как работает NoKing?", fontWeight = FontWeight.Bold) },
            text = {
                Column {
                    HelpLine("1️⃣", "Поиск", "Найдите предложение в ленте mcp-rooms или создайте своё во вкладке «Сделки».")
                    HelpLine("2️⃣", "Сделка", "Отправьте 6-значный код приглашения партнёру. Условия фиксируются криптографически.")
                    HelpLine("3️⃣", "Исполнение", "Исполнитель отмечает «Исполнил», вторая сторона нажимает «Подтвердить».")
                    HelpLine("4️⃣", "Защита", "При споре — закрытое голосование жюри (Commit-Reveal) и апелляция до 17 судей.")
                    Spacer(Modifier.height(6.dp))
                    Text(
                        "Комиссия 0.5% • Расчёт P2P (без кастодиального хранения) • Репутация принадлежит вам",
                        style = MaterialTheme.typography.labelSmall,
                        color = TealBright,
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = { showHelpDialog = false }) { Text("Понятно") }
            },
        )
    }

    if (showSettingsDialog) {
        var serverUrl by remember { mutableStateOf(repo.api.getServerUrl()) }
        var mcpUrl by remember { mutableStateOf(repo.mcp.getMcpUrl()) }
        AlertDialog(
            onDismissRequest = { showSettingsDialog = false },
            title = { Text("Настройки подключения") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = serverUrl,
                        onValueChange = { serverUrl = it },
                        label = { Text("Сервер NoKing") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    OutlinedTextField(
                        value = mcpUrl,
                        onValueChange = { mcpUrl = it },
                        label = { Text("Сервер mcp-rooms") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Text(
                        "По умолчанию используется https://noking-app.duckdns.org и https://leonid-mcp.duckdns.org.",
                        style = MaterialTheme.typography.labelSmall,
                        color = MutedBlue,
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    repo.setServerUrl(serverUrl)
                    repo.setMcpUrl(mcpUrl)
                    showSettingsDialog = false
                    refreshAll()
                }) { Text("Сохранить") }
            },
            dismissButton = {
                TextButton(onClick = { showSettingsDialog = false }) { Text("Отмена") }
            },
        )
    }
}

@Composable
private fun HelpLine(icon: String, title: String, desc: String) {
    Row(Modifier.padding(vertical = 4.dp)) {
        Text(icon)
        Spacer(Modifier.width(8.dp))
        Column {
            Text(title, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.bodyMedium)
            Text(desc, style = MaterialTheme.typography.bodySmall)
        }
    }
}
