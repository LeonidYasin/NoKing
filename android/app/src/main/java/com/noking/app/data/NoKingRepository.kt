package com.noking.app.data

import android.content.Context
import com.noking.app.model.Agreement
import com.noking.app.model.CreateAgreementRequest
import com.noking.app.model.DaoProposalsResponse
import com.noking.app.model.DaoVoteResponse
import com.noking.app.model.HealthResponse
import com.noking.app.model.Identity
import com.noking.app.model.McpImportDraft
import com.noking.app.model.McpRoomListing

/**
 * Central repository bridging SharedPreferences (auth token, profile cache, server URLs)
 * with NoKingApiClient and McpRoomsClient.
 */
class NoKingRepository(context: Context) {
    private val prefs = context.getSharedPreferences("noking_v2", Context.MODE_PRIVATE)

    val api = NoKingApiClient()
    val mcp = McpRoomsClient()

    init {
        getToken()?.let { api.token = it }
        getServerUrl()?.let { api.setServerUrl(it) }
        getMcpUrl()?.let { mcp.setMcpUrl(it) }
    }

    // ── Token & identity persistence ─────────────────────────────────────────

    fun getToken(): String? = prefs.getString("auth_token", null)

    fun saveToken(token: String) {
        api.token = token
        prefs.edit().putString("auth_token", token).apply()
    }

    fun clearToken() {
        api.token = null
        prefs.edit()
            .remove("auth_token")
            .remove("identity_id")
            .remove("display_name")
            .remove("reputation_score")
            .remove("completed_count")
            .apply()
    }

    fun isLoggedIn(): Boolean = getToken() != null

    fun saveIdentity(identity: Identity) {
        prefs.edit()
            .putString("identity_id", identity.id)
            .putString("display_name", identity.displayName)
            .putFloat("reputation_score", identity.reputationScore.toFloat())
            .putInt("completed_count", identity.completedCount)
            .apply()
    }

    fun getDisplayName(): String = prefs.getString("display_name", null) ?: "Участник"
    fun getIdentityId(): String? = prefs.getString("identity_id", null)
    fun getReputationScore(): Float = prefs.getFloat("reputation_score", 0f)
    fun getCompletedCount(): Int = prefs.getInt("completed_count", 0)

    // ── Server URLs ──────────────────────────────────────────────────────────

    fun getServerUrl(): String? = prefs.getString("server_url", null)

    fun setServerUrl(url: String) {
        api.setServerUrl(url)
        prefs.edit().putString("server_url", api.getServerUrl()).apply()
    }

    fun getMcpUrl(): String? = prefs.getString("mcp_url", null)

    fun setMcpUrl(url: String) {
        mcp.setMcpUrl(url)
        prefs.edit().putString("mcp_url", mcp.getMcpUrl()).apply()
    }

    // ── Welcome wizard ───────────────────────────────────────────────────────

    fun isWizardCompleted(): Boolean = prefs.getBoolean("wizard_done", false)

    fun setWizardCompleted(done: Boolean = true) {
        prefs.edit().putBoolean("wizard_done", done).apply()
    }

    // ── Network: Identity ────────────────────────────────────────────────────

    suspend fun register(displayName: String): Identity {
        val resp = api.register(displayName)
        saveToken(resp.token)
        saveIdentity(resp.identity)
        return resp.identity
    }

    suspend fun refreshMe(): Identity {
        val me = api.getMe()
        saveIdentity(me)
        return me
    }

    // ── Network: Agreements ──────────────────────────────────────────────────

    suspend fun getMyAgreements(): List<Agreement> = api.getAgreements("mine")

    suspend fun getPublicAgreements(): List<Agreement> = api.getAgreements("public")

    suspend fun getAgreement(id: String): Agreement = api.getAgreement(id)

    suspend fun createAgreement(request: CreateAgreementRequest): Agreement =
        api.createAgreement(request)

    suspend fun joinByCode(code: String): Agreement = api.joinByCode(code)

    suspend fun postMessage(id: String, text: String): Agreement = api.postMessage(id, text)

    suspend fun fulfill(id: String, note: String = "Условия со стороны А выполнены."): Agreement =
        api.fulfill(id, note)

    suspend fun confirm(id: String, offlineConfirmed: Boolean = true): Agreement =
        api.confirm(id, offlineConfirmed)

    suspend fun dispute(id: String, reason: String): Agreement = api.dispute(id, reason)

    suspend fun appeal(id: String, reason: String? = null): Agreement = api.appeal(id, reason)

    suspend fun finalize(id: String): Agreement = api.finalize(id)

    suspend fun cancel(id: String): Agreement = api.cancel(id)

    // ── Network: MCP Rooms ───────────────────────────────────────────────────

    suspend fun getMcpListings(): List<McpRoomListing> = mcp.getListings()

    suspend fun importMcpListingOrRoom(listingId: String? = null, roomId: String? = null): McpImportDraft =
        api.importMcpRoom(listingId = listingId, roomId = roomId)

    // ── Network: DAO ─────────────────────────────────────────────────────────

    suspend fun getDaoProposals(): DaoProposalsResponse = api.getDaoProposals()

    suspend fun voteDao(proposalId: String, votes: Int): DaoVoteResponse = api.voteDao(proposalId, votes)

    // ── Network: Health ──────────────────────────────────────────────────────

    suspend fun healthCheck(): HealthResponse = api.health()
}
