import { Link } from '@inertiajs/react'
import SiteHeader from '../../components/site_header.jsx'

function formatMoney(cents, currency) {
  if (cents == null) return '—'
  return new Intl.NumberFormat('es-MX', {
    style: 'currency',
    currency: currency || 'MXN',
  }).format(cents / 100)
}

function formatTimestamp(iso) {
  if (!iso) return '—'
  return `${new Date(iso).toISOString().replace('T', ' ').slice(0, 19)} UTC`
}

export default function AlertsIndex({ alerts = [], unread_alerts_count = 0 }) {
  return (
    <div className="flex min-h-screen flex-col">
      <SiteHeader unread_alerts_count={unread_alerts_count} />

      <main className="mx-auto flex w-full max-w-2xl flex-1 flex-col gap-6 p-8">
        <h1 className="text-3xl font-bold text-ink">Alerts</h1>

        {alerts.length === 0 ? (
          <p className="text-ink/70">
            No alerts yet. Set a target price on a tracked product and Dip will
            let you know the moment the price reaches it.
          </p>
        ) : (
          <ul className="flex flex-col gap-4">
            {alerts.map((alert) => (
              <li
                key={alert.id}
                className="flex flex-col gap-2 rounded-lg border border-ink/10 bg-surface p-4"
              >
                <div className="flex items-center gap-3">
                  {alert.product.image_url ? (
                    <img
                      src={alert.product.image_url}
                      alt={alert.product.title}
                      className="h-12 w-12 shrink-0 rounded object-cover"
                    />
                  ) : (
                    <div aria-hidden="true" className="h-12 w-12 shrink-0 rounded bg-ink/5" />
                  )}
                  <Link
                    href={`/products/${alert.product.id}`}
                    className="font-semibold text-ink underline focus:outline-none focus:ring-2 focus:ring-accent"
                  >
                    {alert.product.title}
                  </Link>
                </div>

                <p className="text-ink">
                  Reached the target: {formatMoney(alert.price_cents, alert.currency)} (target{' '}
                  {formatMoney(alert.target_cents, alert.currency)})
                </p>
                <p className="text-sm text-ink/70">{formatTimestamp(alert.created_at)}</p>
                <p className="text-sm text-ink/70">{alert.read_at ? 'Read' : 'Unread'}</p>
              </li>
            ))}
          </ul>
        )}
      </main>
    </div>
  )
}
