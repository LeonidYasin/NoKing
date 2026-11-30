package com.noking.app.model

import kotlinx.serialization.Serializable
import kotlin.math.ln
import kotlin.math.min
import kotlin.math.roundToInt

// ── Exchange types (matches server ALLOWED_EXCHANGE_TYPES) ───────────────────
@Serializable
enum class ExchangeType(val wireName: String, val label: String) {
    GOODS("GOODS", "Товар"),
    SERVICE("SERVICE", "Услуга"),
    RENTAL("RENTAL", "Аренда"),
    SUBSCRIPTION("SUBSCRIPTION", "Подписка"),
    BARTER("BARTER", "Бартер"),
    OTHER("OTHER", "Другое"),
}

// ── Agreement status (matches server FSM) ────────────────────────────────────
@Serializable
enum class AgreementStatus(val label: String) {
    PENDING("Ожидает партнёра"),
    ACTIVE("Активно"),
    FULFILLED("Исполнено"),
    DISPUTED("Спор"),
    APPEALABLE("Апелляция (72ч)"),
    COMPLETED("Завершено"),
    CANCELLED("Отменено"),
}

// ── Server identity ──────────────────────────────────────────────────────────
@Serializable
data class Identity(
    val id: String,
    val displayName: String,
    val hasPublicKey: Boolean = false,
    val publicKeySpki: String? = null,
    val isArbitrator: Boolean = false,
    val arbitratorStakeUsdc: Double = 0.0,
    val completedCount: Int = 0,
    val totalVolumeUsdc: Double = 0.0,
    val reputationScore: Double = 0.0,
    val honorAccepted: Boolean = true,
    val createdAt: Long = 0,
)

@Serializable
data class RegisterResponse(
    val token: String,
    val identity: Identity,
)

// ── Agreement (server JSON shape) ────────────────────────────────────────────
@Serializable
data class Agreement(
    val id: String,
    val title: String = "",
    val exchangeType: String = "GOODS",
    val currency: String = "RUB",
    val amount: Double = 0.0,
    val fee: Double = 0.0,
    val valueA: String = "",
    val valueB: String = "",
    val description: String = "",
    val deadlineDays: Int = 7,
    val deadlineAt: Long = 0,
    val partyAId: String = "",
    val partyAName: String = "",
    val partyBId: String? = null,
    val partyBName: String? = null,
    val inviteCode: String = "",
    val mcpRoomId: String? = null,
    val mcpListingId: String? = null,
    val jurorPoolStakeUsdc: Double = 5000.0,
    val status: String = "PENDING",
    val disputeReason: String? = null,
    val juryTier: Int = 0,
    val juryVerdict: String? = null,
    val appealDeadlineAt: Long? = null,
    val signedByA: Boolean = false,
    val signedByB: Boolean = false,
    val createdAt: Long = 0,
    val updatedAt: Long = 0,
    val events: List<AgreementEvent>? = null,
    val juryCommitsCount: Int? = null,
    val juryRevealsCount: Int? = null,
) {
    val statusEnum: AgreementStatus
        get() = try {
            AgreementStatus.valueOf(status)
        } catch (_: Exception) {
            AgreementStatus.ACTIVE
        }

    val currencyLabel: String
        get() = when (currency) {
            "RUB" -> "₽"
            "USDC" -> "$"
            "BARTER" -> ""
            else -> currency
        }

    val amountDisplay: String
        get() = if (amount <= 0 || currency == "BARTER") "бартер"
        else "${amount.roundToInt()} $currencyLabel".trim()
}

@Serializable
data class AgreementEvent(
    val id: String = "",
    val actorId: String = "",
    val actorName: String = "",
    val eventType: String = "",
    val text: String = "",
    val attachmentUrl: String? = null,
    val signed: Boolean = false,
    val createdAt: Long = 0,
)

@Serializable
data class CreateAgreementResponse(
    val agreement: Agreement,
    val ceiling: ServerCeilingCheck? = null,
)

@Serializable
data class ServerCeilingCheck(
    val allowed: Boolean = true,
    val maxSafeUsdc: Double = 0.0,
    val dealUsdcEquivalent: Double = 0.0,
    val reason: String = "",
)

// ── MCP Rooms listing (normalized from live mcp-rooms API) ───────────────────
@Serializable
data class McpRoomListing(
    val id: String = "",
    val title: String = "",
    val description: String = "",
    val category: String = "other",
    val kind: String = "offer",
    val locality: String = "Онлайн",
    val priceRubles: Int = 0,
    val authorName: String = "Участник",
    val roomId: String? = null,
    val modes: List<String> = emptyList(),
)

@Serializable
data class McpImportDraft(
    val source: String = "mcp-rooms",
    val mcpRoomId: String? = null,
    val mcpListingId: String? = null,
    val title: String = "",
    val valueA: String = "",
    val valueB: String = "",
    val currency: String = "RUB",
    val amount: Double = 0.0,
    val exchangeType: String = "GOODS",
    val deadlineDays: Int = 7,
    val description: String = "",
)

// ── DAO proposals & responses ────────────────────────────────────────────────
@Serializable
data class DaoProposal(
    val id: String,
    val title: String,
    val description: String,
    val category: String = "Протокол",
    val forVotes: Int = 0,
    val againstVotes: Int = 0,
    val myVotes: Int = 0,
    val myCost: Int = 0,
    val daysLeft: Int = 7,
)

@Serializable
data class DaoProposalsResponse(
    val budget: Int = NoKingEngine.ANNUAL_QV_BUDGET,
    val creditsUsed: Int = 0,
    val remaining: Int = NoKingEngine.ANNUAL_QV_BUDGET,
    val proposals: List<DaoProposal> = emptyList(),
)

@Serializable
data class DaoVoteResponse(
    val ok: Boolean = true,
    val proposalId: String = "",
    val votes: Int = 0,
    val creditsUsed: Int = 0,
    val remaining: Int = NoKingEngine.ANNUAL_QV_BUDGET,
)

// ── Health check & Pool Stats ────────────────────────────────────────────────
@Serializable
data class HealthResponse(
    val status: String = "",
    val service: String = "",
    val protocolVersion: String = "",
    val uptimeSec: Long = 0,
    val mcpRoomsUrl: String = "",
    val settlementMode: String = "",
    val arbitratorsCount: Int = 0,
    val totalPoolStakeUsdc: Double = 5000.0,
    val maxSafeDealUsdc: Double = 4375.0,
    val totalAgreements: Int = 0,
    val activeCount: Int = 0,
    val disputeCount: Int = 0,
    val completedCount: Int = 0,
)

// ── Request DTOs ─────────────────────────────────────────────────────────────
@Serializable
data class RegisterRequest(
    val displayName: String,
    val honorAccepted: Boolean = true,
)

@Serializable
data class CreateAgreementRequest(
    val title: String,
    val exchangeType: String = "GOODS",
    val currency: String = "RUB",
    val amount: Double = 0.0,
    val valueA: String,
    val valueB: String,
    val description: String = "",
    val deadlineDays: Int = 7,
    val mcpRoomId: String? = null,
    val mcpListingId: String? = null,
)

@Serializable
data class JoinAgreementRequest(val inviteCode: String)

@Serializable
data class FulfillAgreementRequest(val note: String)

@Serializable
data class ConfirmAgreementRequest(val offlineCounterpartyConfirmed: Boolean = true)

@Serializable
data class DisputeAgreementRequest(val reason: String)

@Serializable
data class AppealAgreementRequest(val reason: String? = null)

@Serializable
data class MessageAgreementRequest(val text: String)

@Serializable
data class ImportMcpRequest(
    val roomId: String? = null,
    val listingId: String? = null,
)

@Serializable
data class DaoVoteRequest(
    val proposalId: String,
    val votes: Int,
)

// ── Local engine structs ─────────────────────────────────────────────────────
data class StakeCheckResult(
    val allowed: Boolean,
    val maxSafeDealUsdc: Double,
    val dealUsdcEquivalent: Double,
    val reason: String,
)

data class JurySimulationResult(
    val poolSize: Int,
    val honestMajority: Boolean,
    val errorRatePercent: Double,
    val summary: String,
)

// ── NoKing protocol engine (pure logic, synced with server/protocol.mjs) ─────
object NoKingEngine {
    const val PROTOCOL_FEE_RATE = 0.005 // 0.5%
    const val ANNUAL_QV_BUDGET = 100

    fun calculateFee(amount: Double): Double =
        if (amount <= 0.0) 0.0 else ((amount * PROTOCOL_FEE_RATE) * 100.0).roundToInt() / 100.0

    fun toUsdEquivalent(amount: Double, currency: String = "USDC"): Double {
        val value = amount.coerceAtLeast(0.0)
        if (currency == "BARTER" || value == 0.0) return 0.0
        if (currency == "USDC") return value
        return ((value / 100.0) * 100.0).roundToInt() / 100.0
    }

    fun checkStakeCeiling(
        amount: Double,
        jurorStakeUsdc: Double,
        currency: String = "USDC",
    ): StakeCheckResult {
        val usdEq = toUsdEquivalent(amount, currency)
        val maxSafe = ((jurorStakeUsdc.coerceAtLeast(0.0) * 0.875) * 100.0).roundToInt() / 100.0
        if (usdEq <= 0.0) {
            return StakeCheckResult(
                allowed = true,
                maxSafeDealUsdc = maxSafe,
                dealUsdcEquivalent = 0.0,
                reason = "Бартер или безденежное соглашение допустимо при наличии кодекса чести.",
            )
        }
        return if (usdEq <= maxSafe) {
            StakeCheckResult(
                allowed = true,
                maxSafeDealUsdc = maxSafe,
                dealUsdcEquivalent = usdEq,
                reason = "Сумма (~$$usdEq) в пределах порога подкупа жюри (до $$maxSafe).",
            )
        } else {
            StakeCheckResult(
                allowed = false,
                maxSafeDealUsdc = maxSafe,
                dealUsdcEquivalent = usdEq,
                reason = "Сделка (~$$usdEq) превышает потолок пула судей ($$maxSafe). Разбейте на этапы.",
            )
        }
    }

    fun computeBayesianRating(completedCount: Int, totalVolumeUsdc: Double): Double {
        if (completedCount <= 0) return 0.0
        val effectiveWeight = completedCount * ln(1.0 + totalVolumeUsdc.coerceAtLeast(0.0)) / 5.0
        val priorWeight = 4.0
        val priorScore = 3.5
        val raw = (priorWeight * priorScore + effectiveWeight * 5.0) / (priorWeight + effectiveWeight)
        return (min(5.0, raw) * 10.0).roundToInt() / 10.0
    }

    fun quadraticCost(votes: Int): Int = votes * votes

    fun totalQuadraticCreditsUsed(proposals: List<DaoProposal>): Int =
        proposals.sumOf { quadraticCost(it.myVotes) }

    fun simulateArbitration(
        maliciousFraction: Double,
        commitRevealEnabled: Boolean,
        appealEnabled: Boolean,
        provableBribeEnabled: Boolean,
    ): JurySimulationResult {
        if (provableBribeEnabled) {
            return JurySimulationResult(
                poolSize = if (appealEnabled) 17 else 5,
                honestMajority = false,
                errorRatePercent = 100.0,
                summary = "Атака p+ε (открытый чек голоса): без ZK-тайны урны рациональные судьи берут взятку — 100% споров сломано.",
            )
        }
        if (!commitRevealEnabled && maliciousFraction >= 0.30) {
            return JurySimulationResult(
                poolSize = if (appealEnabled) 17 else 5,
                honestMajority = false,
                errorRatePercent = 39.3,
                summary = "Без фазы Commit-Reveal срабатывает стадный эффект и Сивиллы: ~39.3% ошибочных вердиктов.",
            )
        }
        val err = when {
            appealEnabled && maliciousFraction <= 0.30 -> 1.1
            !appealEnabled && maliciousFraction <= 0.30 -> 21.7
            else -> 44.0
        }
        return JurySimulationResult(
            poolSize = if (appealEnabled) 17 else 5,
            honestMajority = err < 10.0,
            errorRatePercent = err,
            summary = if (appealEnabled) {
                "Commit-Reveal + апелляция 5→17 в широком пуле снижают долю ошибок до $err%."
            } else {
                "Без апелляции в более широкий пул доля ошибок при ${(maliciousFraction * 100).roundToInt()}% жуликов — ~$err%."
            },
        )
    }
}
