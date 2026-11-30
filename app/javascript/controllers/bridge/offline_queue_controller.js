import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { csrfToken } from "lib/http"

// Web half of the native "offline-queue" component.
//
// The native app keeps its own durable, protected copy of every pending
// operation and replays it to /api/v1/sync/mutations with a device token —
// even if the web view is closed or the app was killed. The web outbox and the
// native queue use the SAME operation id, which the server treats as the
// idempotency key, so whichever path delivers first wins and the other is a
// harmless replay.
//
// Contract (see docs/NATIVE.md):
//   web → native  "status"     {}                         → reply { configured, organization, pending }
//   web → native  "device"     {}                         → reply { device_id, device_name, platform, app_version }
//   web → native  "configure"  { token, api_base, organization, expires_at }
//   web → native  "enqueue"    { id, type, payload, recorded_at }
//   web → native  "clear"      {}                         (sign-out / account switch)
//   native → web  reply to "enqueue": { id, status: "stored" }
export default class extends BridgeComponent {
  static component = "offline-queue"
  static values = { organization: String, tokenUrl: String }

  async connect() {
    super.connect()
    window.MagpieNative ||= {}
    window.MagpieNative.enqueue = (op) => this.send("enqueue", op)
    window.MagpieNative.clearOffline = () => this.send("clear", {})
    this.ensureConfigured()
  }

  disconnect() {
    if (window.MagpieNative) { delete window.MagpieNative.enqueue; delete window.MagpieNative.clearOffline }
    super.disconnect()
  }

  ensureConfigured() {
    this.send("status", {}, ({ data }) => {
      if (data?.configured && data.organization === this.organizationValue) return
      this.send("device", {}, async ({ data: device }) => {
        const response = await fetch(this.tokenUrlValue, {
          method: "POST",
          headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": csrfToken() },
          body: JSON.stringify(device || {}),
          credentials: "same-origin"
        })
        if (!response.ok) return
        const token = await response.json()
        this.send("configure", { token: token.token, api_base: token.api_base, organization: token.organization, expires_at: token.expires_at })
      })
    })
  }
}
