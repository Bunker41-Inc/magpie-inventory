// Scan feedback: haptics (where supported), a short tone, and a visual flash.
let audioContext

export function scanFeedback(ok = true, element = document.body) {
  if (window.MagpieNative?.haptic) {
    window.MagpieNative.haptic(ok ? "success" : "error")
  } else {
    try { navigator.vibrate?.(ok ? 40 : [60, 40, 60]) } catch {}
  }
  try {
    audioContext ||= new (window.AudioContext || window.webkitAudioContext)()
    const osc = audioContext.createOscillator()
    const gain = audioContext.createGain()
    osc.frequency.value = ok ? 1046 : 220
    gain.gain.setValueAtTime(0.08, audioContext.currentTime)
    gain.gain.exponentialRampToValueAtTime(0.0001, audioContext.currentTime + (ok ? 0.09 : 0.25))
    osc.connect(gain).connect(audioContext.destination)
    osc.start()
    osc.stop(audioContext.currentTime + (ok ? 0.1 : 0.26))
  } catch {}
  if (element) {
    const cls = ok ? "scan-ok" : "scan-bad"
    element.classList.remove(cls)
    void element.offsetWidth
    element.classList.add(cls)
  }
}

// While the scanner sheet covers the page, its status line is where people
// look: continuous scans (count, pick, receive) report their result there too.
export function scanStatus(text, ok = true) {
  const status = document.querySelector("[data-scanner-target='dialog'][open] [data-scanner-target='status']")
  if (!status) return
  status.textContent = text
  status.classList.toggle("text-danger", !ok)
  status.classList.toggle("text-muted", ok)
}
