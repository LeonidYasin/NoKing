package com.noking.app

import com.noking.app.model.CreateAgreementResponse
import com.noking.app.model.DaoProposal
import com.noking.app.model.DaoProposalsResponse
import com.noking.app.model.NoKingEngine
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class NoKingEngineTest {
    private val json = Json { ignoreUnknownKeys = true; isLenient = true }

    @Test
    fun protocolFeeIsHalfPercent() {
        assertEquals(1.75, NoKingEngine.calculateFee(350.0), 0.001)
        assertEquals(0.0, NoKingEngine.calculateFee(0.0), 0.001)
    }

    @Test
    fun stakeCeilingRejectsOverpricedDealAndNormalizesRubles() {
        val ok = NoKingEngine.checkStakeCeiling(amount = 4000.0, jurorStakeUsdc = 5000.0, currency = "USDC")
        assertTrue(ok.allowed)

        val tooHigh = NoKingEngine.checkStakeCeiling(amount = 6000.0, jurorStakeUsdc = 5000.0, currency = "USDC")
        assertFalse(tooHigh.allowed)

        // 15,000 RUB ≈ $150 << $4375 ceiling
        val rubOk = NoKingEngine.checkStakeCeiling(amount = 15000.0, jurorStakeUsdc = 5000.0, currency = "RUB")
        assertTrue(rubOk.allowed)
        assertEquals(150.0, rubOk.dealUsdcEquivalent, 0.01)
    }

    @Test
    fun bayesianRatingResistsMicroTradeExploit() {
        val microRating = NoKingEngine.computeBayesianRating(completedCount = 1, totalVolumeUsdc = 0.01)
        assertTrue("1 micro-trade should stay close to Bayesian prior, got $microRating", microRating < 4.0)

        val realRating = NoKingEngine.computeBayesianRating(completedCount = 15, totalVolumeUsdc = 2500.0)
        assertTrue("Genuine high-volume history should earn high rating, got $realRating", realRating >= 4.5)
    }

    @Test
    fun quadraticVotingSquaresCost() {
        val props = listOf(
            DaoProposal(id = "P-1", title = "A", description = "", forVotes = 10, againstVotes = 5, myVotes = 5),
            DaoProposal(id = "P-2", title = "B", description = "", forVotes = 10, againstVotes = 5, myVotes = -3),
        )
        assertEquals(34, NoKingEngine.totalQuadraticCreditsUsed(props))
    }

    @Test
    fun provableBribeBreaksUnshieldedBallot() {
        val res = NoKingEngine.simulateArbitration(
            maliciousFraction = 0.1,
            commitRevealEnabled = true,
            appealEnabled = true,
            provableBribeEnabled = true,
        )
        assertFalse(res.honestMajority)
        assertEquals(100.0, res.errorRatePercent, 0.01)
    }

    @Test
    fun serverAgreementAndDaoJsonDeserializeCleanly() {
        val createPayload = """
            {
              "agreement": {
                "id": "NK-A1B2C3",
                "title": "Ноутбук",
                "exchangeType": "GOODS",
                "currency": "RUB",
                "amount": 25000,
                "fee": 125,
                "valueA": "Ноутбук",
                "valueB": "25000 ₽",
                "inviteCode": "AB12CD",
                "status": "PENDING"
              },
              "ceiling": { "allowed": true, "maxSafeUsdc": 10937.5, "dealUsdcEquivalent": 250, "reason": "OK" }
            }
        """.trimIndent()
        val parsedCreate = json.decodeFromString<CreateAgreementResponse>(createPayload)
        assertEquals("NK-A1B2C3", parsedCreate.agreement.id)
        assertEquals("AB12CD", parsedCreate.agreement.inviteCode)
        assertEquals("25000 ₽", parsedCreate.agreement.amountDisplay)

        val daoPayload = """
            {
              "budget": 100,
              "creditsUsed": 9,
              "remaining": 91,
              "proposals": [
                { "id": "NK-DAO-01", "title": "Тест", "description": "Опис", "forVotes": 84, "againstVotes": 11, "myVotes": 3, "myCost": 9, "daysLeft": 6 }
              ]
            }
        """.trimIndent()
        val parsedDao = json.decodeFromString<DaoProposalsResponse>(daoPayload)
        assertEquals(91, parsedDao.remaining)
        assertEquals(1, parsedDao.proposals.size)
        assertEquals(3, parsedDao.proposals[0].myVotes)
    }
}
