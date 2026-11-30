package com.example.magpie.scanner

import com.google.mlkit.vision.barcode.common.Barcode

/**
 * Maps ML Kit barcode formats to the symbology vocabulary shared by the server, the web
 * scanner and both native apps (docs/NATIVE.md):
 * qr_code, code_128, code_39, code_93, ean_13, ean_8, upc_a, upc_e, itf, data_matrix,
 * pdf_417, aztec, codabar.
 */
object Symbology {
    const val QR_CODE = "qr_code"
    const val CODE_128 = "code_128"
    const val CODE_39 = "code_39"
    const val CODE_93 = "code_93"
    const val EAN_13 = "ean_13"
    const val EAN_8 = "ean_8"
    const val UPC_A = "upc_a"
    const val UPC_E = "upc_e"
    const val ITF = "itf"
    const val DATA_MATRIX = "data_matrix"
    const val PDF_417 = "pdf_417"
    const val AZTEC = "aztec"
    const val CODABAR = "codabar"

    /** Only returned for formats outside the configured set (not expected in practice). */
    const val UNKNOWN = "unknown"

    val VOCABULARY: List<String> = listOf(
        QR_CODE, CODE_128, CODE_39, CODE_93, EAN_13, EAN_8, UPC_A, UPC_E, ITF, DATA_MATRIX, PDF_417, AZTEC, CODABAR,
    )

    private val byMlKitFormat: Map<Int, String> = mapOf(
        Barcode.FORMAT_QR_CODE to QR_CODE,
        Barcode.FORMAT_CODE_128 to CODE_128,
        Barcode.FORMAT_CODE_39 to CODE_39,
        Barcode.FORMAT_CODE_93 to CODE_93,
        Barcode.FORMAT_EAN_13 to EAN_13,
        Barcode.FORMAT_EAN_8 to EAN_8,
        Barcode.FORMAT_UPC_A to UPC_A,
        Barcode.FORMAT_UPC_E to UPC_E,
        Barcode.FORMAT_ITF to ITF,
        Barcode.FORMAT_DATA_MATRIX to DATA_MATRIX,
        Barcode.FORMAT_PDF417 to PDF_417,
        Barcode.FORMAT_AZTEC to AZTEC,
        Barcode.FORMAT_CODABAR to CODABAR,
    )

    /** The ML Kit formats the scanner is configured to detect (exactly the shared vocabulary). */
    val mlKitFormats: IntArray = byMlKitFormat.keys.toIntArray()

    fun fromMlKit(format: Int): String = byMlKitFormat[format] ?: UNKNOWN
}
