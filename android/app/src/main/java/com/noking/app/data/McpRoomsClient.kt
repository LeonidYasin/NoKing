package com.noking.app.data

import com.noking.app.model.McpRoomListing
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import kotlin.math.roundToInt

/**
 * HTTP client for the live mcp-rooms server (https://leonid-mcp.duckdns.org).
 * Parses the real /api/listings schema used by mcp-rooms (content.title, price_minor, etc.).
 */
class McpRoomsClient(
    private var baseUrl: String = DEFAULT_MCP_URL,
) {
    companion object {
        const val DEFAULT_MCP_URL = "https://leonid-mcp.duckdns.org"
        private const val TIMEOUT_MS = 10_000
    }

    private val json = Json {
        ignoreUnknownKeys = true
        isLenient = true
    }

    suspend fun getListings(limit: Int = 20): List<McpRoomListing> = withContext(Dispatchers.IO) {
        val conn = (URL("$baseUrl/api/listings").openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = TIMEOUT_MS
            readTimeout = TIMEOUT_MS
            setRequestProperty("Accept", "application/json")
        }
        try {
            val code = conn.responseCode
            if (code !in 200..299) {
                throw IllegalStateException("mcp-rooms HTTP $code")
            }
            val body = BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8))
                .use { it.readText() }
            val root = json.parseToJsonElement(body)
            val arr: JsonArray = when (root) {
                is JsonArray -> root
                is JsonObject -> root["items"]?.jsonArray ?: JsonArray(emptyList())
                else -> JsonArray(emptyList())
            }
            arr.take(limit).mapNotNull { elem ->
                val obj = elem as? JsonObject ?: return@mapNotNull null
                val content = obj["content"] as? JsonObject
                val id = obj["id"]?.jsonPrimitive?.contentOrNull ?: return@mapNotNull null
                val title = content?.get("title")?.jsonPrimitive?.contentOrNull
                    ?: obj["title"]?.jsonPrimitive?.contentOrNull
                    ?: "Объявление #$id"
                val description = content?.get("description")?.jsonPrimitive?.contentOrNull
                    ?: obj["description"]?.jsonPrimitive?.contentOrNull
                    ?: ""
                val category = content?.get("category")?.jsonPrimitive?.contentOrNull
                    ?: obj["category"]?.jsonPrimitive?.contentOrNull
                    ?: "other"
                val kind = content?.get("kind")?.jsonPrimitive?.contentOrNull
                    ?: obj["kind"]?.jsonPrimitive?.contentOrNull
                    ?: "offer"
                val locality = content?.get("locality")?.jsonPrimitive?.contentOrNull
                    ?: obj["locality"]?.jsonPrimitive?.contentOrNull
                    ?: "Онлайн"
                val priceMinor = content?.get("price_minor")?.jsonPrimitive?.intOrNull
                val priceRubles = obj["priceRubles"]?.jsonPrimitive?.intOrNull
                    ?: if (priceMinor != null && priceMinor > 0) (priceMinor / 100.0).roundToInt() else 0
                val authorName = obj["author_name"]?.jsonPrimitive?.contentOrNull
                    ?: obj["authorName"]?.jsonPrimitive?.contentOrNull
                    ?: obj["owner"]?.jsonPrimitive?.contentOrNull
                    ?: "Участник"
                val roomId = obj["room_id"]?.jsonPrimitive?.contentOrNull
                val modes = (content?.get("modes") as? JsonArray ?: obj["modes"] as? JsonArray)
                    ?.mapNotNull { it.jsonPrimitive.contentOrNull }
                    ?: emptyList()

                McpRoomListing(
                    id = id,
                    title = title,
                    description = description,
                    category = category,
                    kind = kind,
                    locality = locality,
                    priceRubles = priceRubles,
                    authorName = authorName,
                    roomId = roomId,
                    modes = modes,
                )
            }
        } finally {
            conn.disconnect()
        }
    }

    fun setMcpUrl(url: String) {
        baseUrl = url.trim().trimEnd('/')
    }

    fun getMcpUrl(): String = baseUrl
}
