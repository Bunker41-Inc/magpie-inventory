// Draws a label (Labels::Drawing, ADR-063) at a thermal printer's resolution and turns it into rows of dots: the
// same layout as the PDF labels, a QR code with the name and code beside it, or a barcode with them underneath.
//
//   rasterize(label, { widthMm, heightMm, dotsPerMm: 8, maxWidthDots: 384 })
//     → { width, height, bytesPerRow, bits }   bits: Uint8Array, one row after another, MSB = leftmost dot, 1 = black

const PT_MM = 25.4 / 72

export function labelCanvas(label, { widthMm, heightMm, dotsPerMm = 8, maxWidthDots = 384 }) {
  // Whole bytes across, never wider than the print head.
  const width = Math.min(Math.round(widthMm * dotsPerMm / 8) * 8, maxWidthDots)
  const height = Math.round(heightMm * dotsPerMm)
  const canvas = document.createElement("canvas")
  canvas.width = width
  canvas.height = height
  const ctx = canvas.getContext("2d")
  ctx.fillStyle = "#fff"
  ctx.fillRect(0, 0, width, height)
  ctx.fillStyle = "#000"

  const pt = dotsPerMm * PT_MM // dots per point, as the PDF layout is measured in points
  const pad = Math.min(Math.max(height * 0.08, 3 * pt), 8 * pt)
  const box = { x: pad, y: pad, w: width - 2 * pad, h: height - 2 * pad }
  if (label.qr) drawQrLayout(ctx, label, box, pt)
  else drawBarcodeLayout(ctx, label, box, pt)
  return canvas
}

export function rasterize(label, options) {
  const canvas = labelCanvas(label, options)
  const { width, height } = canvas
  const pixels = canvas.getContext("2d").getImageData(0, 0, width, height).data
  const bytesPerRow = width / 8
  const bits = new Uint8Array(bytesPerRow * height)
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const i = (y * width + x) * 4
      const luma = 0.299 * pixels[i] + 0.587 * pixels[i + 1] + 0.114 * pixels[i + 2]
      if (luma < 128) bits[y * bytesPerRow + (x >> 3)] |= 0x80 >> (x & 7)
    }
  }
  return { width, height, bytesPerRow, bits }
}

function drawQrLayout(ctx, label, box, pt) {
  const size = Math.floor(Math.min(box.h, box.w * 0.42))
  drawQr(ctx, label.qr, box.x, box.y, size)
  const textX = box.x + size + 6 * pt
  fitText(ctx, label, { x: textX, y: box.y, w: box.x + box.w - textX, h: box.h }, pt, "left")
}

function drawBarcodeLayout(ctx, label, box, pt) {
  const textHeight = Math.min(box.h * 0.42, 34 * pt)
  const barHeight = box.h - textHeight
  const unit = box.w / label.modules
  // Whole dots per bar where possible, so a scanner reads crisp edges.
  for (const [x, w] of label.bars) ctx.fillRect(Math.round(box.x + x * unit), box.y, Math.max(1, Math.round(w * unit)), barHeight)
  fitText(ctx, label, { x: box.x, y: box.y + barHeight + 2 * pt, w: box.w, h: textHeight - 2 * pt }, pt, "center")
}

function drawQr(ctx, rows, x, y, size) {
  const n = rows.length + 2 // a module of quiet zone each side
  const cell = Math.floor(size / n) || 1 // whole dots per module, so every module is the same size
  const offset = Math.floor((size - cell * n) / 2)
  rows.forEach((row, r) => {
    for (let c = 0; c < row.length; c++) {
      if (row[c] === "1") ctx.fillRect(x + offset + (c + 1) * cell, y + offset + (r + 1) * cell, cell, cell)
    }
  })
}

// The name in bold (up to two lines), then the code and details, shrunk until they fit, as Labels::Sheet does.
function fitText(ctx, label, box, pt, align) {
  const font = "system-ui, -apple-system, 'Helvetica Neue', Arial, sans-serif"
  let base = Math.min(Math.max(box.h / 3.4, 5 * pt), 11 * pt)
  for (; ; base -= 0.5 * pt) {
    const smallest = base - 0.5 * pt < 4 * pt
    ctx.font = `700 ${base}px ${font}`
    let title = wrap(ctx, label.title, box.w)
    ctx.font = `400 ${base * 0.8}px ${font}`
    const details = label.details.flatMap(line => wrap(ctx, line, box.w))
    const used = Math.min(title.length, 2) * base * 1.1 + details.length * base * 0.8 * 1.15
    // The whole name in up to two lines, and everything in the box; at the smallest size, what fits.
    if ((title.length <= 2 && used <= box.h) || smallest) {
      if (title.length > 2) title = [ title[0], `${title[1]}…` ]
      return draw(ctx, title, details, base, box, align, font)
    }
  }
}

function draw(ctx, title, details, base, box, align, font) {
  ctx.textAlign = align
  ctx.textBaseline = "top"
  const x = align === "center" ? box.x + box.w / 2 : box.x
  let y = box.y
  ctx.font = `700 ${base}px ${font}`
  for (const line of title) { ctx.fillText(line, x, y, box.w); y += base * 1.1 }
  ctx.font = `400 ${base * 0.8}px ${font}`
  for (const line of details) { if (y + base * 0.8 > box.y + box.h + 1) break; ctx.fillText(line, x, y, box.w); y += base * 0.8 * 1.15 }
}

function wrap(ctx, text, width) {
  const lines = []
  let line = ""
  for (const word of String(text).split(/\s+/).filter(Boolean)) {
    const next = line ? `${line} ${word}` : word
    if (ctx.measureText(next).width <= width || !line) line = next
    else { lines.push(line); line = word }
  }
  if (line) lines.push(line)
  return lines
}
