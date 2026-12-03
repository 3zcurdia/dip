import { Link } from '@inertiajs/react'

export default function SiteHeader({ unread_alerts_count = 0 }) {
  return (
    <header className="flex flex-wrap items-center justify-between gap-3 border-b border-ink/10 bg-surface px-8 py-4">
      <nav aria-label="Main" className="flex items-center gap-4">
        <Link
          href="/products"
          className="text-sm font-semibold text-ink underline focus:outline-none focus:ring-2 focus:ring-accent"
        >
          Products
        </Link>
        <Link
          href="/alerts"
          className="flex items-center gap-2 text-sm font-semibold text-ink underline focus:outline-none focus:ring-2 focus:ring-accent"
        >
          Alerts
          {unread_alerts_count > 0 && (
            <span
              aria-label={`${unread_alerts_count} unread alerts`}
              className="rounded-full bg-accent px-2 py-0.5 text-xs font-bold text-surface"
            >
              {unread_alerts_count}
            </span>
          )}
        </Link>
      </nav>
    </header>
  )
}
