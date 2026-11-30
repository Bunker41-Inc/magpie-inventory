package com.example.magpie.offline

import com.example.magpie.util.Clock
import java.io.IOException

/** In-memory [TextFile] for tests. */
class MemoryTextFile(var contents: String? = null) : TextFile {
    var writes = 0
        private set
    var failWrites = false

    override fun read(): String? = contents

    override fun write(text: String) {
        if (failWrites) throw IOException("disk full")
        contents = text
        writes++
    }

    override fun delete() {
        contents = null
    }

    override fun quarantine() {
        contents = null
    }
}

class MemorySecretStore : SecretStore {
    val values = mutableMapOf<String, String>()
    override fun get(key: String): String? = values[key]
    override fun put(key: String, value: String) {
        values[key] = value
    }
    override fun remove(vararg keys: String) {
        keys.forEach { values.remove(it) }
    }
}

class FakeClock(var now: Long = 1_762_855_200_000L) : Clock {
    override fun nowMs(): Long = now
    fun advance(ms: Long) {
        now += ms
    }
}
