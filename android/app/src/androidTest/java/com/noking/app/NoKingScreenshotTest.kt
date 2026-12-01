package com.noking.app

import android.content.ContentValues
import android.graphics.Bitmap
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Gavel
import androidx.compose.material.icons.filled.Handshake
import androidx.compose.material.icons.filled.HelpOutline
import androidx.compose.material.icons.filled.Public
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Badge
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.noking.app.model.Agreement
import com.noking.app.model.DaoProposal
import com.noking.app.model.McpRoomListing
import com.noking.app.ui.screens.CommunityScreen
import com.noking.app.ui.screens.DealsScreen
import com.noking.app.ui.screens.FeedScreen
import com.noking.app.ui.screens.WelcomeWizard
import com.noking.app.ui.theme.NavyBg
import com.noking.app.ui.theme.NavyCard
import com.noking.app.ui.theme.NoKingTheme
import com.noking.app.ui.theme.TealAccent
import com.noking.app.ui.theme.TealBright
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class NoKingScreenshotTest {

    @get:Rule
    val composeTestRule = createComposeRule()

    @Test
    fun capture01_WelcomeWizard() {
        composeTestRule.setContent {
            NoKingTheme {
                Surface(modifier = Modifier.fillMaxSize(), color = NavyBg) {
                    WelcomeWizard(onComplete = {})
                }
            }
        }
        saveScreenshot("01_welcome_wizard.png")
    }

    @Test
    fun capture02_WizardSteps() {
        composeTestRule.setContent {
            NoKingTheme {
                Surface(modifier = Modifier.fillMaxSize(), color = NavyBg) {
                    WelcomeWizard(onComplete = {})
                }
            }
        }
        composeTestRule.onNodeWithText("Далее").performClick()
        saveScreenshot("02_wizard_how_it_works.png")
    }

    @Test
    fun capture03_FeedMcpRooms() {
        val sampleListings = listOf(
            McpRoomListing(
                id = "listing-1793",
                title = "Аудит и настройка Linux-сервера с Caddy и Docker",
                description = "Проверю порты, настрою обратный прокси с TLS и автодеплой из GitHub Actions.",
                category = "services",
                kind = "offer",
                locality = "Онлайн",
                priceRubles = 5000,
                authorName = "Антон Р.",
                roomId = "MCR-408",
                modes = listOf("p2p", "mcp-rooms"),
            ),
            McpRoomListing(
                id = "listing-1804",
                title = "Ноутбук ThinkPad X1 Carbon Gen 9 (i7, 16 ГБ)",
                description = "Отличное состояние, фото серийного номера и проверка по видео перед отправкой.",
                category = "goods",
                kind = "offer",
                locality = "Москва",
                priceRubles = 42000,
                authorName = "Марина В.",
                roomId = "MCR-512",
                modes = listOf("доставка"),
            ),
            McpRoomListing(
                id = "listing-1812",
                title = "Соседский обмен: перфоратор Bosch на помощь с электрикой",
                description = "Одолжу перфоратор на выходные взамен установки 3 розеток в подъезде.",
                category = "barter",
                kind = "request",
                locality = "ЖК Союз",
                priceRubles = 0,
                authorName = "Илья С.",
                modes = listOf("сота ЖК"),
            ),
        )
        composeTestRule.setContent {
            NoKingTheme {
                AppChromePreview(selectedTab = 0) {
                    FeedScreen(
                        listings = sampleListings,
                        mcpOnline = true,
                        nokingOnline = true,
                        onImportToNoKing = {},
                        onGoToCreateDeal = {},
                        onRefresh = {},
                    )
                }
            }
        }
        saveScreenshot("03_feed_mcp_rooms.png")
    }

    @Test
    fun capture04_DealsDashboard() {
        val sampleDeals = listOf(
            Agreement(
                id = "NK-7F3A19",
                title = "Настройка Docker-сервера и HTTPS",
                exchangeType = "SERVICE",
                currency = "RUB",
                amount = 5000.0,
                fee = 25.0,
                valueA = "Развернуть Docker-контейнер и настроить TLS",
                valueB = "5000 ₽ на карту (P2P)",
                description = "Оплата после проверки GET /api/health по HTTPS.",
                deadlineDays = 3,
                partyAId = "nk_me",
                partyAName = "Антон Р.",
                partyBId = "nk_bob",
                partyBName = "Дмитрий К.",
                mcpRoomId = "MCR-408",
                status = "FULFILLED",
            ),
            Agreement(
                id = "NK-92C410",
                title = "ThinkPad X1 Carbon Gen 9",
                exchangeType = "GOODS",
                currency = "RUB",
                amount = 42000.0,
                fee = 210.0,
                valueA = "Ноутбук + чек + видео упаковки",
                valueB = "42000 ₽ напрямую после осмотра",
                deadlineDays = 7,
                partyAId = "nk_me",
                partyAName = "Антон Р.",
                inviteCode = "NK48XP",
                status = "PENDING",
            ),
        )
        composeTestRule.setContent {
            NoKingTheme {
                AppChromePreview(selectedTab = 1) {
                    DealsScreen(
                        agreements = sampleDeals,
                        myIdentityId = "nk_bob",
                        displayName = "Дмитрий К.",
                        reputationScore = 4.9,
                        completedCount = 12,
                        poolStakeUsdc = 12500.0,
                        isLoggedIn = true,
                        pendingDraft = null,
                        onClearPendingDraft = {},
                        onRegister = {},
                        onCreateAgreement = {},
                        onJoinByCode = {},
                        onFulfill = {},
                        onConfirm = { _, _ -> },
                        onDispute = { _, _ -> },
                        onAppeal = {},
                        onFinalize = {},
                        onCancel = {},
                        onRefresh = {},
                        onLogout = {},
                    )
                }
            }
        }
        saveScreenshot("04_deals_dashboard.png")
    }

    @Test
    fun capture05_CommunityDao() {
        val proposals = listOf(
            DaoProposal(
                id = "NK-DAO-01",
                title = "Потолок сделки привязан к залогу судей (87.5%)",
                description = "Не принимать в арбитраж сделки дороже цены подкупа большинства судейского пула.",
                category = "Безопасность",
                forVotes = 84,
                againstVotes = 11,
                myVotes = 3,
                myCost = 9,
                daysLeft = 6,
            ),
            DaoProposal(
                id = "NK-DAO-02",
                title = "Обязательная закрытая урна (Commit-Reveal + ZK) в спорах",
                description = "Скрывать голоса судей до окончания окна голосования против сговора.",
                category = "Суд присяжных",
                forVotes = 92,
                againstVotes = 7,
                myVotes = 2,
                myCost = 4,
                daysLeft = 5,
            ),
        )
        val disputes = listOf(
            Agreement(
                id = "NK-D104F2",
                title = "Несовпадение комплектации при доставке",
                exchangeType = "GOODS",
                currency = "RUB",
                amount = 8500.0,
                valueA = "Набор инструментов",
                valueB = "8500 ₽",
                partyAId = "nk_a",
                partyAName = "Сергей М.",
                partyBId = "nk_b",
                partyBName = "Елена Т.",
                status = "DISPUTED",
                disputeReason = "В посылке отсутствуют 2 насадки из списка в описании.",
                juryVerdict = "Идёт тайное голосование жюри (3/5 голосов запечатано).",
            ),
        )
        composeTestRule.setContent {
            NoKingTheme {
                AppChromePreview(selectedTab = 2) {
                    CommunityScreen(
                        proposals = proposals,
                        remainingCredits = 87,
                        publicDisputes = disputes,
                        isLoggedIn = true,
                        onVoteDao = { _, _ -> },
                    )
                }
            }
        }
        saveScreenshot("05_community_dao.png")
    }

    private fun saveScreenshot(filename: String) {
        composeTestRule.waitForIdle()
        val bitmap: Bitmap = composeTestRule.onRoot().captureToImage().asAndroidBitmap()
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, filename)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/NoKing")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
        }
        val resolver = context.contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: error("Unable to create MediaStore entry for $filename")
        resolver.openOutputStream(uri)?.use { stream ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
        } ?: error("Unable to open output stream for $filename")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AppChromePreview(
    selectedTab: Int,
    content: @Composable () -> Unit,
) {
    Scaffold(
        containerColor = NavyBg,
        topBar = {
            TopAppBar(
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("⚡ NoKing", fontWeight = FontWeight.Bold, color = Color.White)
                        Spacer(Modifier.width(8.dp))
                        Badge(containerColor = TealAccent) { Text("ONLINE", color = NavyBg) }
                    }
                },
                actions = {
                    IconButton(onClick = {}) {
                        Icon(Icons.Default.HelpOutline, "Помощь", tint = TealBright)
                    }
                    IconButton(onClick = {}) {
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
                        onClick = {},
                        icon = { Icon(icon, contentDescription = label) },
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
            content()
        }
    }
}
