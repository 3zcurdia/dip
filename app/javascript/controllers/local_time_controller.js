import { Controller } from "@hotwired/stimulus"

// Re-renders a server-emitted UTC timestamp in the browser's own timezone.
//
// The server always writes the UTC instant — a `datetime` attribute on
// <time> elements, a `data-local-time-utc-value` on SVG text/title nodes —
// along with the UTC string as the no-JavaScript fallback. On connect this
// controller parses that instant and swaps the string for the same moment
// formatted against the OS timezone, so readers see their local time without
// the server having to know it.
export default class extends Controller {
  static values = {
    utc: String,                                   // ISO 8601 UTC instant; <time> falls back to its datetime
    format: { type: String, default: "datetime" }, // datetime | short | short-seconds
    prefix: { type: String, default: "" }          // text kept in front of the time, e.g. a price
  }

  connect() {
    const utc = this.hasUtcValue ? this.utcValue : this.element.getAttribute("datetime")
    if (!utc) return

    const date = new Date(utc)
    if (Number.isNaN(date.getTime())) return

    const local = this.formatLocal(date)
    this.element.textContent = this.prefixValue ? `${this.prefixValue} — ${local}` : local
  }

  formatLocal(date) {
    if (this.formatValue === "short") return dayOfMonth(date, false)
    if (this.formatValue === "short-seconds") return dayOfMonth(date, true)

    return fullStamp(date)
  }
}

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

// "2026-11-25 09:00:00" — `format_timestamp`'s shape without the trailing
// "UTC", because the value is now the viewer's own timezone.
function fullStamp(date) {
  const day = `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
  return `${day} ${timeOfDay(date, true)}`
}

// "25 Nov 09:00" — the chart axis shape, with seconds when the chart's whole
// span is under five minutes. English short months keep labels identical to
// the server's fallback text.
function dayOfMonth(date, withSeconds) {
  const day = `${pad(date.getDate())} ${MONTHS[date.getMonth()]}`
  return `${day} ${timeOfDay(date, withSeconds)}`
}

function timeOfDay(date, withSeconds) {
  const hhmm = `${pad(date.getHours())}:${pad(date.getMinutes())}`
  return withSeconds ? `${hhmm}:${pad(date.getSeconds())}` : hhmm
}

function pad(value) {
  return String(value).padStart(2, "0")
}
