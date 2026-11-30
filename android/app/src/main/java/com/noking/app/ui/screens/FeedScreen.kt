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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.Badge
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noking.app.model.McpRoomListing
import com.noking.app.ui.theme.DangerRed
import com.noking.app.ui.theme.GoldAccent
import com.noking.app.ui.theme.MutedBlue
import com.noking.app.ui.theme.NavyBg
import com.noking.app.ui.theme.NavyBorder
import com.noking.app.ui.theme.NavyCard
import com.noking.app.ui.theme.TealAccent
import com.noking.app.ui.theme.TealBright

/**
 * Tab 1: Live feed of mcp-rooms listings.
 * User can import any listing into a NoKing deal.
 */
@Composable
fun FeedScreen(
    listings: List<McpRoomListing>,
    mcpOnline: Boolean?,
    nokingOnline: Boolean?,
    onImportToNoKing: (McpRoomListing) -> Unit,
    onGoToCreateDeal: () -> Unit,
    onRefresh: () -> Unit,
) {
    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            Spacer(Modifier.height(8.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(Modifier.weight(1f)) {
                    Text(
                        "Лента mcp-rooms",
                        style = MaterialTheme.typography.titleLarge,
                        fontWeight = FontWeight.Bold,
                        color = Color.White,
                    )
                    Text(
                        "Живые объявления поиска и торга",
                        style = MaterialTheme.typography.bodySmall,
                        color = MutedBlue,
                    )
                }
                IconButton(onClick = onRefresh) {
                    Icon(Icons.Default.Refresh, "Обновить", tint = TealBright)
                }
            }
        }

        // Info card
        item {
            Card(
                colors = CardDefaults.cardColors(containerColor = NavyCard),
                border = BorderStroke(1.dp, GoldAccent),
                shape = RoundedCornerShape(16.dp),
            ) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        "Слой 1 (mcp-rooms) → Слой 2 (NoKing)",
                        fontWeight = FontWeight.Bold,
                        color = GoldAccent,
                        style = MaterialTheme.typography.labelLarge,
                    )
                    Text(
                        "Найдите предложение или договоритесь в mcp-rooms, затем нажмите «Оформить в NoKing», чтобы зафиксировать условия и защиту судей.",
                        color = Color.White,
                        style = MaterialTheme.typography.bodySmall,
                    )
                    if (nokingOnline == false) {
                        Text(
                            "Примечание: сервер NoKing пока не подключён (укажите адрес в настройках ⚙ после деплоя).",
                            color = GoldAccent,
                            style = MaterialTheme.typography.labelSmall,
                        )
                    }
                }
            }
        }

        if (mcpOnline == false) {
            item {
                Card(
                    colors = CardDefaults.cardColors(containerColor = NavyCard),
                    border = BorderStroke(1.dp, DangerRed),
                    shape = RoundedCornerShape(12.dp),
                ) {
                    Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            "Не удалось загрузить ленту mcp-rooms. Проверьте интернет или нажмите обновить.",
                            color = DangerRed,
                            style = MaterialTheme.typography.bodySmall,
                        )
                        Button(
                            onClick = onGoToCreateDeal,
                            colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
                        ) {
                            Text("Создать прямую сделку без ленты")
                        }
                    }
                }
            }
        } else if (listings.isEmpty()) {
            item {
                Text(
                    "Лента объявлений пуста. Нажмите ↻ чтобы обновить, или создайте прямую сделку во вкладке «Сделки».",
                    color = MutedBlue,
                    style = MaterialTheme.typography.bodyMedium,
                    modifier = Modifier.padding(vertical = 24.dp),
                )
            }
        }

        items(listings, key = { it.id }) { listing ->
            McpListingCard(listing = listing, onImport = { onImportToNoKing(listing) })
        }

        item { Spacer(Modifier.height(24.dp)) }
    }
}

@Composable
private fun McpListingCard(listing: McpRoomListing, onImport: () -> Unit) {
    val kindLabel = if (listing.kind == "request") "Ищу" else "Предлагаю"
    val priceLabel = if (listing.priceRubles > 0) "${listing.priceRubles} ₽" else "Бартер / по договорённости"
    val modeLabel = if (listing.modes.isNotEmpty()) listing.modes.joinToString(", ") else listing.locality

    Card(
        colors = CardDefaults.cardColors(containerColor = NavyCard),
        border = BorderStroke(1.dp, NavyBorder),
        shape = RoundedCornerShape(16.dp),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    "$kindLabel • ${listing.category} • $modeLabel",
                    style = MaterialTheme.typography.labelSmall,
                    color = GoldAccent,
                    modifier = Modifier.weight(1f),
                )
                Badge(containerColor = TealAccent) {
                    Text(priceLabel, color = NavyBg, fontWeight = FontWeight.Bold)
                }
            }
            Text(
                listing.title,
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold,
                color = Color.White,
            )
            if (listing.description.isNotBlank()) {
                Text(listing.description, style = MaterialTheme.typography.bodySmall, color = Color.White)
            }
            Text(
                "Автор: ${listing.authorName}" + (listing.roomId?.let { " • Комната #$it" } ?: ""),
                style = MaterialTheme.typography.labelSmall,
                color = MutedBlue,
            )
            Button(
                onClick = onImport,
                modifier = Modifier.fillMaxWidth(),
                colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
                shape = RoundedCornerShape(12.dp),
            ) {
                Text("Оформить в NoKing", fontWeight = FontWeight.Bold)
            }
        }
    }
}
