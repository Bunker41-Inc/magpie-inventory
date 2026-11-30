// Small fetch helpers that always send the CSRF token and expect JSON.
export function csrfToken() {
  return document.querySelector('meta[name="csrf-token"]')?.content
}

export async function postJSON(url, body, { signal } = {}) {
  const response = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": csrfToken() },
    body: JSON.stringify(body),
    credentials: "same-origin",
    signal
  })
  let data = null
  try { data = await response.json() } catch { data = null }
  return { ok: response.ok, status: response.status, data }
}

export function uuid() {
  if (crypto.randomUUID) return crypto.randomUUID()
  return "10000000-1000-4000-8000-100000000000".replace(/[018]/g, c =>
    (c ^ (crypto.getRandomValues(new Uint8Array(1))[0] & (15 >> (c / 4)))).toString(16))
}
