package com.noking.app.ui.screens

import android.content.Intent
import android.net.Uri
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noking.app.model.Agreement
import com.noking.app.model.DaoProposal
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
 * Tab 3: Community — Quadratic DAO voting + public disputes + protocol model + GitHub links.
 */
@Composable
fun CommunityScreen(
    proposals: List<DaoProposal>,
    remainingCredits: Int,
    publicDisputes: List<Agreement>,
    isLoggedIn: Boolean,
    onVoteDao: (String, Int) -> Unit,
) {
    val context = LocalContext.current

    var commitReveal by remember { mutableStateOf(true) }
    var appealPool by remember { mutableStateOf(true) }
    var provableBribe by remember { mutableStateOf(false) }

    val sim = NoKingEngine.simulateArbitration(
        maliciousFraction = 0.30,
        commitRevealEnabled = commitReveal,
        appealEnabled = appealPool,
        provableBribeEnabled = provableBribe,
    )

    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            Spacer(Modifier.height(8.dp))
            Text(
                "Суд и сообщество",
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold,
                color = Color.White,
            )
        }

        // ── Public Disputes ──────────────────────────────────────────────────
        if (publicDisputes.isNotEmpty()) {
            item {
                Text(
                    "Открытые споры в сети",
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.Bold,
                    color = DangerRed,
                )
            }
            items(publicDisputes, key = { it.id }) { d ->
                Card(
                    colors = CardDefaults.cardColors(containerColor = NavyCard),
                    border = BorderStroke(1.dp, DangerRed),
                    shape = RoundedCornerShape(16.dp),
                ) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text("${d.id} • ${d.title.ifEmpty { d.valueA }}", fontWeight = FontWeight.Bold, color = Color.White)
                        Text("${d.partyAName} ↔ ${d.partyBName ?: "ожидание"} • ${d.amountDisplay}", style = MaterialTheme.typography.bodySmall, color = TealBright)
                        d.disputeReason?.let {
                            Text("Причина: $it", style = MaterialTheme.typography.bodySmall, color = MutedBlue)
                        }
                        d.juryVerdict?.let {
                            Text("Статус жюри: $it", style = MaterialTheme.typography.labelSmall, color = GoldAccent)
                        }
                    }
                }
            }
        }

        // ── DAO Proposals ────────────────────────────────────────────────────
        if (proposals.isNotEmpty()) {
            item {
                Text(
                    "Квадратичное DAO (остаток: $remainingCredits / ${NoKingEngine.ANNUAL_QV_BUDGET} кр.)",
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.Bold,
                    color = GoldAccent,
                )
            }

            items(proposals, key = { it.id }) { prop ->
                val totalVotes = prop.forVotes + prop.againstVotes
                val forShare = prop.forVotes.toFloat() / totalVotes.coerceAtLeast(1)
                val currentCost = NoKingEngine.quadraticCost(prop.myVotes)
                val nextDownDelta = NoKingEngine.quadraticCost(prop.myVotes - 1) - currentCost
                val nextUpDelta = NoKingEngine.quadraticCost(prop.myVotes + 1) - currentCost

                Card(
                    colors = CardDefaults.cardColors(containerColor = NavyCard),
                    border = BorderStroke(1.dp, NavyBorder),
                    shape = RoundedCornerShape(16.dp),
                ) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("${prop.id} • ${prop.title}", fontWeight = FontWeight.Bold, color = Color.White)
                        Text(prop.description, style = MaterialTheme.typography.bodySmall, color = MutedBlue)
                        LinearProgressIndicator(
                            progress = { forShare.coerceIn(0f, 1f) },
                            modifier = Modifier.fillMaxWidth(),
                            color = TealAccent,
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column {
                                Text(
                                    "За: ${prop.forVotes} • Против: ${prop.againstVotes}",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = TealBright,
                                )
                                Text(
                                    "Мой голос: ${prop.myVotes} (цена: $currentCost кр.)",
                                    style = MaterialTheme.typography.labelSmall,
                                    color = GoldAccent,
                                )
                            }
                            if (isLoggedIn) {
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    OutlinedButton(
                                        enabled = prop.myVotes > -10 && remainingCredits >= nextDownDelta,
                                        onClick = { onVoteDao(prop.id, prop.myVotes - 1) },
                                    ) { Text("-1") }
                                    OutlinedButton(
                                        enabled = prop.myVotes < 10 && remainingCredits >= nextUpDelta,
                                        onClick = { onVoteDao(prop.id, prop.myVotes + 1) },
                                    ) { Text("+1") }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── Arbitration Model Explorer ───────────────────────────────────────
        item {
            Spacer(Modifier.height(4.dp))
            Text(
                "Модель устойчивости суда (при 30% жуликов)",
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold,
                color = Color.White,
            )
            Card(
                colors = CardDefaults.cardColors(containerColor = NavyCard),
                border = BorderStroke(1.dp, if (sim.honestMajority) TealAccent else DangerRed),
                shape = RoundedCornerShape(16.dp),
            ) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    ToggleRow("Скрытая фаза (Commit-Reveal)", commitReveal) { commitReveal = it }
                    ToggleRow("Апелляция 5 → 17 в другой пул", appealPool) { appealPool = it }
                    ToggleRow("Атака p+ε (открытый чек для взятки)", provableBribe) { provableBribe = it }
                    Text(
                        "Ошибка жюри (${sim.poolSize} судей): ${sim.errorRatePercent}%",
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.Bold,
                        color = if (sim.honestMajority) TealBright else DangerRed,
                    )
                    Text(sim.summary, style = MaterialTheme.typography.bodySmall, color = Color.White)
                }
            }
        }

        // ── About & Join ─────────────────────────────────────────────────────
        item {
            Card(
                colors = CardDefaults.cardColors(containerColor = NavyCard),
                border = BorderStroke(1.dp, NavyBorder),
                shape = RoundedCornerShape(16.dp),
            ) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Как устроена защита", fontWeight = FontWeight.Bold, color = GoldAccent)
                    Text("• Потолок сделки ≤ 87.5% залога судей → подкуп нерентабелен", color = Color.White, style = MaterialTheme.typography.bodySmall)
                    Text("• Commit-Reveal: голоса скрыты до вскрытия → нет стадного эффекта", color = Color.White, style = MaterialTheme.typography.bodySmall)
                    Text("• Апелляция 5→17: другой пул → защита от сговора", color = Color.White, style = MaterialTheme.typography.bodySmall)
                    Text("• Расчёт P2P: деньги переводятся напрямую (без кастодиального кошелька)", color = TealBright, style = MaterialTheme.typography.bodySmall)
                }
            }
        }

        item {
            Card(
                colors = CardDefaults.cardColors(containerColor = NavyCard),
                border = BorderStroke(1.dp, TealAccent),
                shape = RoundedCornerShape(16.dp),
            ) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("Присоединяйтесь к проекту", fontWeight = FontWeight.Bold, color = GoldAccent)
                    Text(
                        "Нужны тестировщики UX, организаторы пилотов, юристы, экономисты и разработчики.",
                        style = MaterialTheme.typography.bodySmall,
                        color = MutedBlue,
                    )
                    Button(
                        onClick = {
                            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/LeonidYasin/NoKing")))
                        },
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
                    ) {
                        Text("NoKing на GitHub", fontWeight = FontWeight.Bold)
                    }
                    OutlinedButton(
                        onClick = {
                            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/LeonidYasin/mcp-rooms-googleai-2")))
                        },
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text("mcp-rooms на GitHub", color = Color.White)
                    }
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

@Composable
private fun ToggleRow(label: String, checked: Boolean, onChanged: (Boolean) -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = MaterialTheme.typography.bodySmall, color = Color.White, modifier = Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = onChanged)
    }
}
