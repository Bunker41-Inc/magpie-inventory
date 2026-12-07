// The hand tally clicker's feel (ADR-058), shared by counting, receiving and picking: a light tap in the hand for each
// step (the native apps' haptics, or a short buzz where the browser has one) and, if it's been turned on while
// counting, a short mechanical click made on the spot (no sound file to download or keep offline).
export const SOUND_KEY = "magpie:count-sound"

let audio

export function soundOn() {
  try { return localStorage.getItem(SOUND_KEY) === "on" } catch { return false }
}

export function buzz() {
  try {
    if (window.MagpieNative?.haptic) window.MagpieNative.haptic("light")
    else navigator.vibrate?.(8)
  } catch {}
  click()
}

export function click() {
  if (!soundOn()) return
  try {
    const Context = window.AudioContext || window.webkitAudioContext
    if (!Context) return
    audio ||= new Context()
    if (audio.state === "suspended") audio.resume()
    const at = audio.currentTime
    const tone = audio.createOscillator()
    const level = audio.createGain()
    tone.type = "square"
    tone.frequency.setValueAtTime(1800, at)
    tone.frequency.exponentialRampToValueAtTime(500, at + 0.025)
    level.gain.setValueAtTime(0.15, at)
    level.gain.exponentialRampToValueAtTime(0.001, at + 0.04)
    tone.connect(level).connect(audio.destination)
    tone.start(at)
    tone.stop(at + 0.05)
  } catch {}
}
