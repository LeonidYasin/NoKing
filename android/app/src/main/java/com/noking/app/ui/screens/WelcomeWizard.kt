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
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.Gavel
import androidx.compose.material.icons.filled.Handshake
import androidx.compose.material.icons.filled.Shield
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noking.app.ui.theme.GoldAccent
import com.noking.app.ui.theme.MutedBlue
import com.noking.app.ui.theme.NavyBg
import com.noking.app.ui.theme.NavyBorder
import com.noking.app.ui.theme.NavyCard
import com.noking.app.ui.theme.TealAccent
import com.noking.app.ui.theme.TealBright
import kotlinx.coroutines.launch

/**
 * 3-step welcome wizard shown on first launch:
 * 1. What is NoKing (value proposition)
 * 2. How does it work (3-step flow)
 * 3. Enter your name → register
 */
@Composable
fun WelcomeWizard(onComplete: (String) -> Unit) {
    val pagerState = rememberPagerState(pageCount = { 3 })
    val scope = rememberCoroutineScope()
    var displayName by remember { mutableStateOf("") }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(24.dp),
    ) {
        // ── Page indicator ───────────────────────────────────────────────────
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 16.dp),
            horizontalArrangement = Arrangement.Center,
        ) {
            repeat(3) { idx ->
                val color = if (idx == pagerState.currentPage) TealBright else NavyBorder
                Text(
                    if (idx == pagerState.currentPage) "●" else "○",
                    color = color,
                    modifier = Modifier.padding(horizontal = 4.dp),
                )
            }
        }

        Spacer(Modifier.height(16.dp))

        // ── Pager ────────────────────────────────────────────────────────────
        HorizontalPager(
            state = pagerState,
            modifier = Modifier.weight(1f),
        ) { page ->
            when (page) {
                0 -> WizardPage1()
                1 -> WizardPage2()
                2 -> WizardPage3(
                    displayName = displayName,
                    onNameChange = { displayName = it },
                )
            }
        }

        // ── Bottom buttons ───────────────────────────────────────────────────
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            if (pagerState.currentPage > 0) {
                OutlinedButton(onClick = {
                    scope.launch { pagerState.animateScrollToPage(pagerState.currentPage - 1) }
                }) { Text("Назад", color = Color.White) }
            } else {
                Spacer(Modifier.weight(1f))
            }

            if (pagerState.currentPage < 2) {
                Button(
                    onClick = {
                        scope.launch { pagerState.animateScrollToPage(pagerState.currentPage + 1) }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
                ) { Text("Далее") }
            } else {
                Button(
                    onClick = {
                        val name = displayName.trim().ifEmpty { "Участник" }
                        onComplete(name)
                    },
                    enabled = displayName.trim().length >= 2,
                    colors = ButtonDefaults.buttonColors(containerColor = TealAccent, contentColor = NavyBg),
                    modifier = Modifier.height(48.dp),
                ) { Text("Начать", fontWeight = FontWeight.Bold) }
            }
        }

        Spacer(Modifier.height(16.dp))
    }
}

@Composable
private fun WizardPage1() {
    Column(
        modifier = Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Icon(Icons.Default.Bolt, null, tint = TealBright, modifier = Modifier.padding(bottom = 16.dp))
        Text(
            "NoKing",
            style = MaterialTheme.typography.headlineLarge,
            fontWeight = FontWeight.ExtraBold,
            color = Color.White,
        )
        Spacer(Modifier.height(8.dp))
        Text(
            "Честный обмен без «короля»",
            style = MaterialTheme.typography.titleMedium,
            color = TealBright,
            textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(24.dp))
        WizardInfoCard(
            icon = Icons.Default.Shield,
            title = "Почему NoKing?",
            points = listOf(
                "Комиссия 0.5% вместо 15–30% площадок",
                "Ваш аккаунт нельзя заблокировать",
                "Репутация принадлежит вам навсегда",
                "Независимые судьи вместо модераторов",
            ),
        )
    }
}

@Composable
private fun WizardPage2() {
    Column(
        modifier = Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            "Как это работает?",
            style = MaterialTheme.typography.headlineSmall,
            fontWeight = FontWeight.Bold,
            color = Color.White,
        )
        Spacer(Modifier.height(24.dp))
        StepItem(Icons.Default.Handshake, "1. Находите", "Лента mcp-rooms или прямое создание сделки из любого чата.")
        Spacer(Modifier.height(12.dp))
        StepItem(Icons.Default.Shield, "2. Фиксируете", "Создаёте соглашение и отправляете партнёру код-приглашение.")
        Spacer(Modifier.height(12.dp))
        StepItem(Icons.Default.Gavel, "3. Защищены", "При споре — жюри 5 судей (тайное голосование). Апелляция → 17 судей.")
        Spacer(Modifier.height(24.dp))
        Text(
            "Расчёт P2P — деньги переводятся напрямую.\nNoKing координирует, а не хранит средства.",
            style = MaterialTheme.typography.bodySmall,
            color = MutedBlue,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun WizardPage3(displayName: String, onNameChange: (String) -> Unit) {
    Column(
        modifier = Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            "Как вас зовут?",
            style = MaterialTheme.typography.headlineSmall,
            fontWeight = FontWeight.Bold,
            color = Color.White,
        )
        Spacer(Modifier.height(8.dp))
        Text(
            "Имя или псевдоним — будет виден партнёрам по сделке",
            style = MaterialTheme.typography.bodySmall,
            color = MutedBlue,
            textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(24.dp))
        OutlinedTextField(
            value = displayName,
            onValueChange = onNameChange,
            label = { Text("Имя или псевдоним") },
            singleLine = true,
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(12.dp),
        )
        Spacer(Modifier.height(16.dp))
        Text(
            "Принимая, вы соглашаетесь с Кодексом чести:\nчестность, прозрачные условия, соблюдение сроков",
            style = MaterialTheme.typography.bodySmall,
            color = GoldAccent,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun WizardInfoCard(icon: ImageVector, title: String, points: List<String>) {
    Card(
        colors = CardDefaults.cardColors(containerColor = NavyCard),
        border = BorderStroke(1.dp, NavyBorder),
        shape = RoundedCornerShape(16.dp),
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(icon, null, tint = GoldAccent)
                Text("  $title", fontWeight = FontWeight.Bold, color = GoldAccent)
            }
            points.forEach { point ->
                Text("• $point", color = Color.White, style = MaterialTheme.typography.bodySmall)
            }
        }
    }
}

@Composable
private fun StepItem(icon: ImageVector, title: String, desc: String) {
    Card(
        colors = CardDefaults.cardColors(containerColor = NavyCard),
        border = BorderStroke(1.dp, NavyBorder),
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp),
    ) {
        Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, null, tint = TealBright, modifier = Modifier.padding(end = 12.dp))
            Column {
                Text(title, fontWeight = FontWeight.Bold, color = Color.White, style = MaterialTheme.typography.bodyMedium)
                Text(desc, color = MutedBlue, style = MaterialTheme.typography.bodySmall)
            }
        }
    }
}
