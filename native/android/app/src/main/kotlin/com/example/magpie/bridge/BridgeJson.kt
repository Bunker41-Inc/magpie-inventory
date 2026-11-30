package com.example.magpie.bridge

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull

/** Tolerant helpers for reading bridge message `jsonData` (payloads stay opaque JsonElements). */
internal object BridgeJson {
    private val json = Json { ignoreUnknownKeys = true }

    fun objectOf(jsonData: String): JsonObject = try {
        json.parseToJsonElement(jsonData) as? JsonObject ?: JsonObject(emptyMap())
    } catch (_: Exception) {
        JsonObject(emptyMap())
    }

    fun JsonObject.string(key: String): String? = (this[key] as? JsonPrimitive)?.takeUnless { it is JsonNull }?.contentOrNull

    fun JsonObject.boolean(key: String): Boolean? = (this[key] as? JsonPrimitive)?.booleanOrNull

    fun JsonObject.element(key: String): JsonElement = this[key] ?: JsonNull
}
