package com.noking.app.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

val NavyBg = Color(0xFF0A1A2F)
val NavyCard = Color(0xFF0D213B)
val NavyBorder = Color(0xFF22527C)
val TealAccent = Color(0xFF00B8A9)
val TealBright = Color(0xFF00E0CC)
val GoldAccent = Color(0xFFF6B83D)
val SoftWhite = Color(0xFFE2EEF8)
val MutedBlue = Color(0xFF9EB7CF)
val DangerRed = Color(0xFFEB5F5F)

private val NoKingColorScheme = darkColorScheme(
    primary = TealAccent,
    onPrimary = NavyBg,
    secondary = GoldAccent,
    onSecondary = NavyBg,
    background = NavyBg,
    onBackground = Color.White,
    surface = NavyCard,
    onSurface = SoftWhite,
    surfaceVariant = Color(0xFF132E50),
    onSurfaceVariant = MutedBlue,
    outline = NavyBorder,
    error = DangerRed,
)

@Composable
fun NoKingTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = NoKingColorScheme,
        content = content,
    )
}
