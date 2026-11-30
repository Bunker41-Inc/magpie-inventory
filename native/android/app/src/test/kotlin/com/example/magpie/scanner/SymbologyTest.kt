package com.example.magpie.scanner

import com.google.mlkit.vision.barcode.common.Barcode
import org.junit.Assert.assertEquals
import org.junit.Test

class SymbologyTest {
    /** The shared vocabulary, verbatim from docs/NATIVE.md. */
    private val documented = listOf(
        "qr_code", "code_128", "code_39", "code_93", "ean_13", "ean_8", "upc_a", "upc_e",
        "itf", "data_matrix", "pdf_417", "aztec", "codabar",
    )

    @Test
    fun `every ML Kit format maps to the shared vocabulary`() {
        val expected = mapOf(
            Barcode.FORMAT_QR_CODE to "qr_code",
            Barcode.FORMAT_CODE_128 to "code_128",
            Barcode.FORMAT_CODE_39 to "code_39",
            Barcode.FORMAT_CODE_93 to "code_93",
            Barcode.FORMAT_EAN_13 to "ean_13",
            Barcode.FORMAT_EAN_8 to "ean_8",
            Barcode.FORMAT_UPC_A to "upc_a",
            Barcode.FORMAT_UPC_E to "upc_e",
            Barcode.FORMAT_ITF to "itf",
            Barcode.FORMAT_DATA_MATRIX to "data_matrix",
            Barcode.FORMAT_PDF417 to "pdf_417",
            Barcode.FORMAT_AZTEC to "aztec",
            Barcode.FORMAT_CODABAR to "codabar",
        )
        expected.forEach { (format, name) -> assertEquals("format $format", name, Symbology.fromMlKit(format)) }
    }

    @Test
    fun `vocabulary matches the documented list exactly`() {
        assertEquals(documented, Symbology.VOCABULARY)
        assertEquals(documented.toSet(), Symbology.mlKitFormats.map(Symbology::fromMlKit).toSet())
    }

    @Test
    fun `scanner is configured for exactly the thirteen shared formats`() {
        assertEquals(13, Symbology.mlKitFormats.distinct().size)
        assertEquals(false, Symbology.mlKitFormats.contains(Barcode.FORMAT_ALL_FORMATS))
    }

    @Test
    fun `unknown formats are reported as unknown`() {
        assertEquals("unknown", Symbology.fromMlKit(Barcode.FORMAT_UNKNOWN))
        assertEquals("unknown", Symbology.fromMlKit(123_456))
    }
}
