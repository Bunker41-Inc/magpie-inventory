// The time zone the server shows times in (DisplayZone): the person's own if they picked one, else their
// organization's. Pages the server writes name it in a meta tag; without one (a page kept for offline use from before),
// times follow the device.
export function displayZone() {
  const zone = document.querySelector("meta[name='time-zone']")?.content
  if (!zone) return undefined
  try { new Intl.DateTimeFormat(undefined, { timeZone: zone }); return zone } catch { return undefined }
}

// "8:16 PM" today, "Dec 9, 8:16 PM" on another day, on the server's clock.
export function shortTime(date, { alwaysDay = false } = {}) {
  const timeZone = displayZone()
  const day = (d) => d.toLocaleDateString("en-CA", { timeZone })
  if (!alwaysDay && day(date) === day(new Date())) return date.toLocaleTimeString([], { hour: "numeric", minute: "2-digit", timeZone })
  return date.toLocaleString([], { month: "short", day: "numeric", hour: "numeric", minute: "2-digit", timeZone })
}
