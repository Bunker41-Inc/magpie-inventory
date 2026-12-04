// Stock changes made with no connection (ADR-049): moves, waste, use and stock updates. Each is kept on the device
// first (an outbox of its own, namespaced per person and organization), handed to the native app's queue too, and
// sent to /o/<org>/offline/mutations when there's a connection (Sync::Mutations). The id is the server's idempotency
// key, so a change sent twice (by the web and the native queue, or after a timeout) is applied once.
//
// Until it's sent, a change counts in what the device shows as on hand (applyPending). What the server refuses is
// kept, with its reason, until the person clears it (the "Waiting to send" page).
import { Outbox } from "lib/outbox"
import { postJSON, uuid } from "lib/http"

export const changesOutbox = (user, org) => new Outbox(`stock:${user}:${org}`)

export async function queueChange({ user, org, type, payload, label }) {
  const id = uuid()
  const recorded_at = new Date().toISOString()
  await changesOutbox(user, org).put({ id, type, payload, label, recorded_at })
  try { window.MagpieNative?.enqueue?.({ id, type, payload, recorded_at }) } catch {}
  window.dispatchEvent(new CustomEvent("offline:change-queued"))
  return id
}

// Sends what's waiting, in order. Stops at the first that can't reach the server, so nothing jumps the queue.
export async function sendChanges(outbox, url) {
  let sent = 0
  for (const op of await outbox.pending()) {
    let response
    try {
      response = await postJSON(url, { mutations: [{ id: op.id, type: op.type, payload: op.payload, recorded_at: op.recorded_at }], sent_at: new Date().toISOString() })
    } catch {
      await outbox.update(op.id, { attempts: (op.attempts || 0) + 1, lastError: "offline" })
      return { sent, stopped: true }
    }
    const result = response.ok ? response.data?.results?.[0] : null
    if (result?.status === "applied") {
      await outbox.remove(op.id)
      sent++
    } else if (result && ["conflict", "rejected"].includes(result.status)) {
      await outbox.update(op.id, { status: "conflict", lastError: result.message || "Couldn't be applied" })
    } else if (response.status === 403 || response.status === 404 || response.status === 422) {
      await outbox.update(op.id, { status: "conflict", lastError: response.data?.error?.message || `Refused (${response.status})` })
    } else {
      await outbox.update(op.id, { attempts: (op.attempts || 0) + 1, lastError: `Error ${response.status}` })
      return { sent, stopped: true } // signed out, rate limited or a server error: try again later
    }
  }
  return { sent, stopped: false }
}

// What a change does to stock, per place it touches: [item, place, lot, "add" | "set", quantity]. A lot is the one
// chosen (lot_id) or a new one being received (lot_number).
function effects(op) {
  const p = op.payload || {}
  const q = Number(p.quantity)
  if (!Number.isFinite(q)) return []
  const lot = { id: p.lot_id ? Number(p.lot_id) : null, number: p.lot_id ? null : (p.lot_number || null) }
  if (op.type === "transfer.create") {
    return [[p.item_id, p.from_location_id, lot, "add", -q], [p.item_id, p.to_location_id, lot, "add", q]]
  }
  if (op.type === "adjustment.create") {
    if (p.change === "set") return [[p.item_id, p.location_id, lot, "set", q]]
    return [[p.item_id, p.location_id, lot, "add", p.change === "remove" ? -q : q]]
  }
  return []
}

// Stock levels with the changes still waiting on top, so on hand here is what this person did, not just what the
// server last said. Levels: { id, item_id, location_id, lot_id, lot_number, quantity }.
export function applyPending(levels, pending) {
  const rows = levels.map(level => ({ ...level }))
  const key = (item, location, lot) => `${Number(item)}:${Number(location)}:${lot.id ? `id:${lot.id}` : lot.number ? `new:${lot.number}` : ""}`
  const index = new Map(rows.map(row => [key(row.item_id, row.location_id, { id: row.lot_id, number: row.lot_number }), row]))
  for (const op of pending) {
    for (const [item, location, lot, change, quantity] of effects(op)) {
      const k = key(item, location, lot)
      let row = index.get(k)
      if (!row) {
        row = { id: `pending:${k}`, item_id: Number(item), location_id: Number(location), lot_id: lot.id, lot_number: lot.number, quantity: "0" }
        rows.push(row)
        index.set(k, row)
      }
      row.quantity = String(change === "set" ? quantity : Number(row.quantity) + quantity)
    }
  }
  return rows.filter(row => Number(row.quantity) !== 0)
}
