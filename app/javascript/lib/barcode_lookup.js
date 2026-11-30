// Mirrors Barcodes::Normalizer on the server so offline scans match the same
// items: strip control characters, and pad valid GTINs (EAN-8, UPC-A, EAN-13,
// GTIN-14) to 14 digits so UPC-A and EAN-13 forms are equal.
export function clean(raw) {
  return String(raw ?? "").replace(/[\u0000-\u001f\u007f]/g, "").trim()
}

function validCheckDigit(digits) {
  const body = digits.slice(0, -1).split("").map(Number).reverse()
  const sum = body.reduce((acc, d, i) => acc + (i % 2 === 0 ? d * 3 : d), 0)
  return (10 - (sum % 10)) % 10 === Number(digits.at(-1))
}

export function lookupCandidates(raw) {
  const value = clean(raw)
  const candidates = []
  if (/^\d+$/.test(value) && [8, 12, 13, 14].includes(value.length) && validCheckDigit(value)) candidates.push(value.padStart(14, "0"))
  candidates.push(value, value.toUpperCase().replace(/O/g, "0"))
  // QR labels contain a URL ending in /s/<code>
  const match = value.match(/\/s\/([0-9A-Z]{10})\b/i)
  if (match) candidates.push(match[1].toUpperCase())
  return [...new Set(candidates.filter(Boolean))]
}

export function indexLines(lines) {
  const index = new Map()
  const add = (code, line) => { if (!code) return; const list = index.get(code) || []; list.push(line); index.set(code, list) }
  for (const line of lines) {
    add(line.item_code, line)
    for (const barcode of line.barcodes || []) for (const c of lookupCandidates(barcode)) add(c, line)
  }
  return index
}
