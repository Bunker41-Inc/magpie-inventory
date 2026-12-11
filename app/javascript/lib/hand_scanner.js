// Hand scanners that type like a keyboard, USB or Bluetooth (HID) or built into a rugged Android phone in keyboard
// mode (ADR-091). Nothing to install: a scan is a burst of characters typed much faster than a person can, ending in
// Enter or Tab (or, for a scanner set to send nothing after a code, a pause). These settings belong to the device, not
// the person, since it's the device the scanner is paired with: Your account → Hand scanner.
export const SETTINGS_KEY = "magpie:hand-scanner"
export const USED_KEY = "magpie:hand-scanner-used"

export const ENDINGS = {
  "enter-or-tab": { keys: ["Enter", "Tab"], label: "Enter or Tab" },
  enter: { keys: ["Enter"], label: "Enter" },
  tab: { keys: ["Tab"], label: "Tab" },
  pause: { keys: [], label: "Nothing (a short pause)" }
}

// gap: the most time between characters, on average, for a burst to be a scanner's (ms). A person typing manages
// 100 ms or more; scanners send a character every few ms, Bluetooth ones in uneven batches. shortest: codes shorter
// than this are taken as typing.
export const DEFAULTS = Object.freeze({ ending: "enter-or-tab", prefix: "", suffix: "", gap: 45, shortest: 4 })
export const LIMITS = Object.freeze({ gap: [10, 150], shortest: [2, 40], affix: 20 })

const clamp = (value, [low, high], fallback) => {
  const number = Math.round(Number(value))
  return Number.isFinite(number) ? Math.min(high, Math.max(low, number)) : fallback
}

export function normalizeSettings(raw = {}) {
  const affix = (value) => String(value ?? "").slice(0, LIMITS.affix)
  return {
    ending: ENDINGS[raw.ending] ? raw.ending : DEFAULTS.ending,
    prefix: affix(raw.prefix),
    suffix: affix(raw.suffix),
    gap: clamp(raw.gap, LIMITS.gap, DEFAULTS.gap),
    shortest: clamp(raw.shortest, LIMITS.shortest, DEFAULTS.shortest)
  }
}

export function loadSettings() {
  try { return normalizeSettings(JSON.parse(localStorage.getItem(SETTINGS_KEY) || "{}")) } catch { return { ...DEFAULTS } }
}

// Saved settings take effect straight away on this page (hand-scanner:settings) and on the next one.
export function saveSettings(settings) {
  const clean = normalizeSettings(settings)
  try {
    const same = Object.keys(DEFAULTS).every(key => clean[key] === DEFAULTS[key])
    same ? localStorage.removeItem(SETTINGS_KEY) : localStorage.setItem(SETTINGS_KEY, JSON.stringify(clean))
  } catch {}
  window.dispatchEvent(new CustomEvent("hand-scanner:settings", { detail: clean }))
  return clean
}

export const endKeys = (settings) => ENDINGS[settings.ending].keys

// Once a hand scanner has scanned on this device, the scanners on screen say they're ready for it.
export function markUsed() {
  try { localStorage.setItem(USED_KEY, "1") } catch {}
  document.documentElement.dataset.handScanner = "used"
}

export function wasUsed() {
  try { return localStorage.getItem(USED_KEY) === "1" } catch { return false }
}

// The characters of one burst, and how fast they came. add() each typed character with the time it was typed; finish()
// says whether it was a scan, and the code without the scanner's prefix and suffix.
export class HandScanReader {
  constructor(settings = DEFAULTS) {
    this.settings = normalizeSettings(settings)
    this.reset()
  }

  reset() {
    this.chars = ""
    this.gaps = []
    this.lastAt = 0
  }

  get started() { return this.chars.length > 0 }

  // Too long since the last character for this to be the same burst.
  stale(at) { return this.started && at - this.lastAt > this.settings.gap * 3 }

  // True once the burst is coming faster than a person types (two characters or more). Whether a slow character starts
  // a new burst (stale) is the caller's to decide: the scanner test keeps measuring.
  add(text, at) {
    for (const char of text) {
      if (this.started) this.gaps.push(Math.max(0, at - this.lastAt))
      this.chars += char
      this.lastAt = at
    }
    return this.fast()
  }

  average() {
    return this.gaps.length ? this.gaps.reduce((sum, gap) => sum + gap, 0) / this.gaps.length : null
  }

  fast() {
    const average = this.average()
    return average !== null && average < this.settings.gap
  }

  code() {
    let code = this.chars
    const { prefix, suffix } = this.settings
    if (prefix && code.startsWith(prefix)) code = code.slice(prefix.length)
    if (suffix && code.endsWith(suffix) && code.length > suffix.length) code = code.slice(0, -suffix.length)
    return code
  }

  // The code when what was read is a scan, else null (a person typing).
  finish() {
    const code = this.code()
    return this.fast() && code.trim().length >= this.settings.shortest ? code : null
  }

  // What was read, for the scanner test on Your account.
  report() {
    const average = this.average()
    return { raw: this.chars, code: this.code(), characters: this.chars.length, average: average === null ? null : Math.round(average * 10) / 10,
             scan: this.finish() !== null }
  }
}
