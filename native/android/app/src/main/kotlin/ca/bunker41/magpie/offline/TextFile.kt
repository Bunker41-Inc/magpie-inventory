package ca.bunker41.magpie.offline

import java.io.File
import java.io.FileOutputStream
import java.io.IOException

/** Minimal persistence seam so the queue can be tested without Android. */
interface TextFile {
    fun read(): String?

    /** Must be atomic: after a crash the file holds either the old or the new contents. */
    @Throws(IOException::class)
    fun write(text: String)

    fun delete()

    /** Moves unreadable contents aside (kept for diagnostics) instead of silently discarding them. */
    fun quarantine()
}

/**
 * Atomic file replacement: write a sibling temp file, fsync it, then rename over the target
 * (rename is atomic within a filesystem). Lives in app-private storage, which Android
 * sandboxes per app and encrypts at rest with file-based encryption.
 */
class AtomicTextFile(private val file: File) : TextFile {
    private val temp = File(file.parentFile, file.name + ".tmp")

    override fun read(): String? = if (file.exists()) file.readText(Charsets.UTF_8) else null

    override fun write(text: String) {
        file.parentFile?.let { if (!it.exists() && !it.mkdirs()) throw IOException("Cannot create ${it.path}") }
        FileOutputStream(temp).use { out ->
            out.write(text.toByteArray(Charsets.UTF_8))
            out.flush()
            out.fd.sync()
        }
        if (!temp.renameTo(file)) {
            temp.delete()
            throw IOException("Cannot replace ${file.path}")
        }
    }

    override fun delete() {
        file.delete()
        temp.delete()
    }

    override fun quarantine() {
        if (file.exists()) file.renameTo(File(file.parentFile, "${file.name}.corrupt-${System.currentTimeMillis()}"))
    }
}
