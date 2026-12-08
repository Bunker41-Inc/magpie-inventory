// Phomemo M110 (and M120/M220) label printers over Bluetooth LE (ADR-063): what to send for one label, as a list of
// writes with the pause after each. The commands are the ones the printer's own app sends, as documented by the
// open-source pyphomemo (MIT) and phomemo-tools projects: ESC/POS-style settings, then the label as a raster image.
// The M110 throws a job away if it all arrives at once, so the settings go one at a time and the image in small
// pieces.
//
//   m110Job(raster, { speed, density, media }) → [{ data: Uint8Array, delay: ms }, …]
//   raster: { bytesPerRow, height, bits } (lib/label_raster.js)

export const M110 = {
  service: "ff00", write: "ff02", notify: "ff03", // GATT service and characteristics
  headDots: 384, // 48 mm at 8 dots per mm
  chunk: 128 // bytes per Bluetooth write
}

export const MEDIA = { gaps: 0x0a, continuous: 0x0b, marks: 0x26 }

export function m110Job(raster, { speed = 5, density = 10, media = MEDIA.gaps } = {}) {
  const { bytesPerRow, height, bits } = raster
  const writes = [
    { data: bytes(0x1b, 0x4e, 0x0d, clamp(speed, 1, 5)), delay: 30 }, // print speed, 1 slow – 5 fast
    { data: bytes(0x1b, 0x4e, 0x04, clamp(density, 1, 15)), delay: 30 }, // darkness, 1 – 15
    { data: bytes(0x1f, 0x11, media), delay: 30 }, // paper: labels with gaps, continuous, or black marks
    // GS v 0: a raster image, bytes across and rows down, each as two bytes, low byte first.
    { data: bytes(0x1d, 0x76, 0x30, 0x00, bytesPerRow & 0xff, bytesPerRow >> 8, height & 0xff, height >> 8), delay: 0 }
  ]
  for (let at = 0; at < bits.length; at += M110.chunk) writes.push({ data: bits.subarray(at, at + M110.chunk), delay: 20 })
  writes[writes.length - 1].delay = 300
  writes.push({ data: bytes(0x1f, 0xf0, 0x05, 0x00, 0x1f, 0xf0, 0x03, 0x00), delay: 500 }) // feed to the next label
  return writes
}

// For the bridge: each write's bytes as base64.
export function toBase64(data) {
  let binary = ""
  for (let i = 0; i < data.length; i++) binary += String.fromCharCode(data[i])
  return btoa(binary)
}

function bytes(...values) { return Uint8Array.from(values) }
function clamp(value, min, max) { return Math.min(Math.max(Math.round(value), min), max) }
