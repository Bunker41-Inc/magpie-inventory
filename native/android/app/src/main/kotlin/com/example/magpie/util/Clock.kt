package com.example.magpie.util

import java.time.Instant
import java.time.OffsetDateTime

/** Wall-clock source, injectable for tests. */
fun interface Clock {
    fun nowMs(): Long

    companion object {
        val System = Clock { java.lang.System.currentTimeMillis() }
    }
}

object Timestamps {
    /** ISO-8601 UTC, e.g. 2026-11-11T10:15:30.123Z. */
    fun iso(ms: Long): String = Instant.ofEpochMilli(ms).toString()

    /** Parses ISO-8601 with "Z" or a numeric offset; null when unparseable. */
    fun parseMs(value: String?): Long? {
        if (value.isNullOrBlank()) return null
        return try {
            Instant.parse(value).toEpochMilli()
        } catch (_: Exception) {
            try {
                OffsetDateTime.parse(value).toInstant().toEpochMilli()
            } catch (_: Exception) {
                null
            }
        }
    }
}
