// Which camera a scanner head uses (ADR-083), in the apps as much as in a browser.
//
// The iPhone app with the "scan-head" bridge component lays its own camera over the head's window. The Android app has
// no such component: its web view plays the page's own camera (getUserMedia) once the app grants it, as builds from
// ADR-083 on do, so the head is the same as in a browser there. A build that doesn't grant it refuses the camera at
// once; the head then opens the app's full-screen scanner instead, and the page remembers that until it's next loaded.

// Whether the app lists a bridge component in its user agent, as the bridge itself decides.
export const appHas = (component) => (navigator.userAgent.match(/bridge-components: \[(.*?)\]/)?.[1] || "").split(" ").includes(component)

let refused = false

// The Android app, whose web view can play the page's camera, unless it already wouldn't.
export function webCameraInApp() {
  return /Hotwire Native Android/.test(navigator.userAgent) && !appHas("scan-head") && !!navigator.mediaDevices?.getUserMedia && !refused
}

// The web view refused the camera: the app's full-screen scanner from now on.
export function webCameraRefused() { refused = true }
