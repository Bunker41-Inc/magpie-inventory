// Normalizes decoder-specific format names to one vocabulary shared with the
// server and native apps: qr_code, code_128, ean_13, upc_a, data_matrix, ...
const ALIASES = { pdf417: "pdf_417", qr: "qr_code", datamatrix: "data_matrix", ean13: "ean_13", ean8: "ean_8", upca: "upc_a", upce: "upc_e", code128: "code_128", code39: "code_39", code93: "code_93" }

export function normalizeFormat(name) {
  if (name === undefined || name === null) return null
  const value = String(name).toLowerCase().replace(/[\s-]/g, "_")
  return ALIASES[value.replace(/_/g, "")] || value
}

export const DETECTOR_FORMATS = [
  "qr_code", "code_128", "code_39", "code_93", "ean_13", "ean_8", "upc_a", "upc_e",
  "itf", "data_matrix", "pdf417", "aztec", "codabar"
]
