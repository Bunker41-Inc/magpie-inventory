package com.example.magpie.offline

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.IOException
import java.util.concurrent.TimeUnit

/** Seam between the replay logic and HTTP, so tests can use MockWebServer or a fake. */
interface SyncTransport {
    suspend fun postJson(url: String, bearerToken: String, body: String): TransportResponse
}

sealed interface TransportResponse {
    /** The server answered (any status). */
    data class Http(val code: Int, val body: String) : TransportResponse

    /** No HTTP answer: DNS, connect, TLS, timeout, connection reset… */
    data class NetworkFailure(val error: IOException) : TransportResponse
}

class OkHttpSyncTransport(
    private val client: OkHttpClient = defaultClient(),
    private val userAgent: String? = null,
) : SyncTransport {

    override suspend fun postJson(url: String, bearerToken: String, body: String): TransportResponse =
        withContext(Dispatchers.IO) {
            val request = Request.Builder()
                .url(url)
                .post(body.toRequestBody(JSON))
                .header("Authorization", "Bearer $bearerToken")
                .header("Accept", "application/json")
                .apply { userAgent?.let { header("User-Agent", it) } }
                .build()
            try {
                client.newCall(request).execute().use { response ->
                    TransportResponse.Http(response.code, response.body.string())
                }
            } catch (e: IOException) {
                TransportResponse.NetworkFailure(e)
            }
        }

    companion object {
        private val JSON = "application/json; charset=utf-8".toMediaType()

        fun defaultClient(): OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .writeTimeout(30, TimeUnit.SECONDS)
            .callTimeout(60, TimeUnit.SECONDS)
            .build()
    }
}
