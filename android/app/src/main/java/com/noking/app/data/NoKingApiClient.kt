package com.noking.app.data

import com.noking.app.model.Agreement
import com.noking.app.model.AppealAgreementRequest
import com.noking.app.model.ConfirmAgreementRequest
import com.noking.app.model.CreateAgreementRequest
import com.noking.app.model.CreateAgreementResponse
import com.noking.app.model.DaoProposalsResponse
import com.noking.app.model.DaoVoteRequest
import com.noking.app.model.DaoVoteResponse
import com.noking.app.model.DisputeAgreementRequest
import com.noking.app.model.FulfillAgreementRequest
import com.noking.app.model.HealthResponse
import com.noking.app.model.Identity
import com.noking.app.model.ImportMcpRequest
import com.noking.app.model.JoinAgreementRequest
import com.noking.app.model.McpImportDraft
import com.noking.app.model.MessageAgreementRequest
import com.noking.app.model.RegisterRequest
import com.noking.app.model.RegisterResponse
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL

/**
 * HTTP client for the NoKing backend server.
 * Uses only java.net.HttpURLConnection + kotlinx.serialization.
 */
class NoKingApiClient(
    private var baseUrl: String = DEFAULT_SERVER_URL,
) {
    companion object {
        const val DEFAULT_SERVER_URL = "https://noking-app.duckdns.org"
        private const val TIMEOUT_MS = 12_000
    }

    private val json = Json {
        ignoreUnknownKeys = true
        isLenient = true
        encodeDefaults = true
    }

    var token: String? = null

    // ── Identity ─────────────────────────────────────────────────────────────

    suspend fun register(displayName: String, honorAccepted: Boolean = true): RegisterResponse {
        val body = json.encodeToString(RegisterRequest(displayName = displayName, honorAccepted = honorAccepted))
        val raw = post("/api/identities/register", body)
        return json.decodeFromString(raw)
    }

    suspend fun getMe(): Identity {
        val raw = get("/api/identities/me")
        return json.decodeFromString(raw)
    }

    // ── Agreements ───────────────────────────────────────────────────────────

    suspend fun getAgreements(scope: String = "mine"): List<Agreement> {
        val raw = get("/api/agreements?scope=$scope")
        return json.decodeFromString(raw)
    }

    suspend fun getAgreement(agreementId: String): Agreement {
        val raw = get("/api/agreements/$agreementId")
        return json.decodeFromString(raw)
    }

    suspend fun createAgreement(request: CreateAgreementRequest): Agreement {
        val body = json.encodeToString(request)
        val raw = post("/api/agreements", body)
        return json.decodeFromString<CreateAgreementResponse>(raw).agreement
    }

    suspend fun joinByCode(inviteCode: String): Agreement {
        val body = json.encodeToString(JoinAgreementRequest(inviteCode = inviteCode.trim()))
        val raw = post("/api/agreements/join", body)
        return json.decodeFromString(raw)
    }

    suspend fun postMessage(agreementId: String, text: String): Agreement {
        val body = json.encodeToString(MessageAgreementRequest(text = text))
        val raw = post("/api/agreements/$agreementId/messages", body)
        return json.decodeFromString(raw)
    }

    suspend fun fulfill(agreementId: String, note: String = "Условия со стороны А выполнены."): Agreement {
        val body = json.encodeToString(FulfillAgreementRequest(note = note))
        val raw = post("/api/agreements/$agreementId/fulfill", body)
        return json.decodeFromString(raw)
    }

    suspend fun confirm(agreementId: String, offlineCounterpartyConfirmed: Boolean = true): Agreement {
        val body = json.encodeToString(ConfirmAgreementRequest(offlineCounterpartyConfirmed))
        val raw = post("/api/agreements/$agreementId/confirm", body)
        return json.decodeFromString(raw)
    }

    suspend fun dispute(agreementId: String, reason: String): Agreement {
        val body = json.encodeToString(DisputeAgreementRequest(reason = reason))
        val raw = post("/api/agreements/$agreementId/dispute", body)
        return json.decodeFromString(raw)
    }

    suspend fun appeal(agreementId: String, reason: String? = null): Agreement {
        val body = json.encodeToString(AppealAgreementRequest(reason = reason))
        val raw = post("/api/agreements/$agreementId/appeal", body)
        return json.decodeFromString(raw)
    }

    suspend fun finalize(agreementId: String): Agreement {
        val raw = post("/api/agreements/$agreementId/finalize", "{}")
        return json.decodeFromString(raw)
    }

    suspend fun cancel(agreementId: String): Agreement {
        val raw = post("/api/agreements/$agreementId/cancel", "{}")
        return json.decodeFromString(raw)
    }

    // ── MCP Import ───────────────────────────────────────────────────────────

    suspend fun importMcpRoom(listingId: String? = null, roomId: String? = null): McpImportDraft {
        val body = json.encodeToString(ImportMcpRequest(roomId = roomId, listingId = listingId))
        val raw = post("/api/import/mcp-room", body)
        return json.decodeFromString(raw)
    }

    // ── DAO ──────────────────────────────────────────────────────────────────

    suspend fun getDaoProposals(): DaoProposalsResponse {
        val raw = get("/api/dao/proposals")
        return json.decodeFromString(raw)
    }

    suspend fun voteDao(proposalId: String, votes: Int): DaoVoteResponse {
        val body = json.encodeToString(DaoVoteRequest(proposalId = proposalId, votes = votes))
        val raw = post("/api/dao/vote", body)
        return json.decodeFromString(raw)
    }

    // ── Health ────────────────────────────────────────────────────────────────

    suspend fun health(): HealthResponse {
        val raw = get("/api/health")
        return json.decodeFromString(raw)
    }

    // ── Configuration ────────────────────────────────────────────────────────

    fun setServerUrl(url: String) {
        baseUrl = url.trim().trimEnd('/')
    }

    fun getServerUrl(): String = baseUrl

    // ── HTTP primitives ──────────────────────────────────────────────────────

    private suspend fun get(path: String): String = withContext(Dispatchers.IO) {
        val conn = (URL("$baseUrl$path").openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = TIMEOUT_MS
            readTimeout = TIMEOUT_MS
            setRequestProperty("Accept", "application/json")
            token?.let { setRequestProperty("Authorization", "Bearer $it") }
        }
        try {
            readResponse(conn)
        } finally {
            conn.disconnect()
        }
    }

    private suspend fun post(path: String, jsonBody: String): String = withContext(Dispatchers.IO) {
        val conn = (URL("$baseUrl$path").openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            doOutput = true
            connectTimeout = TIMEOUT_MS
            readTimeout = TIMEOUT_MS
            setRequestProperty("Content-Type", "application/json; charset=utf-8")
            setRequestProperty("Accept", "application/json")
            token?.let { setRequestProperty("Authorization", "Bearer $it") }
        }
        try {
            OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { it.write(jsonBody) }
            readResponse(conn)
        } finally {
            conn.disconnect()
        }
    }

    private fun readResponse(conn: HttpURLConnection): String {
        val code = conn.responseCode
        val stream = if (code in 200..299) conn.inputStream else conn.errorStream
        val body = if (stream != null) {
            BufferedReader(InputStreamReader(stream, Charsets.UTF_8)).use { it.readText() }
        } else {
            ""
        }
        if (code !in 200..299) {
            val serverMessage = runCatching {
                json.parseToJsonElement(body).jsonObject["message"]?.jsonPrimitive?.content
            }.getOrNull()
            throw ApiException(code, serverMessage ?: "HTTP $code", body)
        }
        return body
    }

    class ApiException(val httpCode: Int, override val message: String, val rawBody: String) : Exception(message)
}
