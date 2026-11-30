package com.example.magpie.scanner

/**
 * Continuous-mode duplicate filter: a code is ignored if the same code was accepted less than
 * [windowMs] ago (docs/NATIVE.md: 1.5 s). Tracked per code, because ML Kit can report several
 * barcodes in one frame and alternate between them; different codes are never suppressed.
 * Same semantics as the web scanner (window measured from the last accepted read).
 */
class ScanDebouncer(private val windowMs: Long = DEFAULT_WINDOW_MS) {
    private val lastAccepted = HashMap<String, Long>()

    /** @param nowMs a monotonic clock (SystemClock.elapsedRealtime() in the app). */
    fun accept(code: String, nowMs: Long): Boolean {
        val last = lastAccepted[code]
        if (last != null && nowMs - last < windowMs) return false
        lastAccepted[code] = nowMs
        if (lastAccepted.size > MAX_TRACKED) lastAccepted.entries.removeAll { nowMs - it.value >= windowMs }
        return true
    }

    fun reset() = lastAccepted.clear()

    companion object {
        const val DEFAULT_WINDOW_MS = 1_500L
        private const val MAX_TRACKED = 64
    }
}
