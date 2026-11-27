import { Link } from '@inertiajs/react'

function formatMoney(cents, currency) {
  if (cents == null) return '—'
  return new Intl.NumberFormat('es-MX', {
    style: 'currency',
    currency: currency || 'MXN',
  }).format(cents / 100)
}

function formatSignedChange(cents, currency) {
  const amount = formatMoney(Math.abs(cents), currency)
  if (cents > 0) return `+${amount}`
  if (cents < 0) return `-${amount}`
  return amount
}

function formatTimestamp(iso) {
  if (!iso) return '—'
  return `${new Date(iso).toISOString().replace('T', ' ').slice(0, 19)} UTC`
}

export default function ProductsShow({ product, observations = [] }) {
  const neutralChange = product.observations_count < 2

  return (
    <main className="mx-auto flex min-h-screen max-w-2xl flex-col gap-6 p-8">
      <Link
        href="/products"
        className="self-start text-sm text-accent underline focus:outline-none focus:ring-2 focus:ring-accent"
      >
        ← Back to tracked products
      </Link>

      <h1 className="text-3xl font-bold text-ink">{product.title}</h1>

      <div className="flex gap-4">
        {product.image_url ? (
          <img
            src={product.image_url}
            alt={product.title}
            className="h-24 w-24 shrink-0 rounded object-cover"
          />
        ) : (
          <div aria-hidden="true" className="h-24 w-24 shrink-0 rounded bg-ink/5" />
        )}
        <div className="flex flex-col gap-1">
          <p className="text-2xl font-bold text-ink">
            {formatMoney(product.price_cents, product.currency)}
          </p>
          {neutralChange ? (
            <span className="text-sm text-ink/70">
              {formatMoney(0, product.currency)}
            </span>
          ) : (
            <span
              className={
                product.change_cents < 0 ? 'text-sm text-accent' : 'text-sm text-danger'
              }
            >
              {formatSignedChange(product.change_cents, product.currency)}
            </span>
          )}
        </div>
      </div>

      {product.last_scrape_error && (
        <div
          role="alert"
          className="rounded-lg border border-danger/30 bg-surface p-4 text-danger"
        >
          <p className="font-semibold">Last check failed</p>
          <p className="text-sm">{product.last_scrape_error}</p>
          <p className="text-sm text-ink/70">
            Last checked: {formatTimestamp(product.last_checked_at)} — keeping the
            last known price.
          </p>
        </div>
      )}

      <a
        href={product.source_url}
        target="_blank"
        rel="noreferrer"
        className="text-sm text-accent underline"
      >
        View on amazon.com.mx
      </a>

      <section className="flex flex-col gap-3">
        <h2 className="text-xl font-semibold text-ink">Price history</h2>
        {observations.length === 0 ? (
          <p className="text-ink/70">
            No price readings yet — the first scheduled check will add one.
          </p>
        ) : (
          <ol className="flex flex-col gap-2">
            {observations.map((observation, index) => (
              <li
                key={index}
                className="flex items-center justify-between rounded-lg border border-ink/10 bg-surface px-4 py-2"
              >
                <span className="font-medium text-ink">
                  {formatMoney(observation.price_cents, observation.currency)}
                </span>
                <span className="text-sm text-ink/70">
                  {formatTimestamp(observation.observed_at)}
                </span>
              </li>
            ))}
          </ol>
        )}
      </section>
    </main>
  )
}
