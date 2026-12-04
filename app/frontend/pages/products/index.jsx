import { useForm } from '@inertiajs/react'
import SiteHeader from '../../components/site_header.jsx'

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

function errorMessages(errors, key) {
  const value = errors?.[key]
  if (!value) return null
  return Array.isArray(value) ? value.join(' ') : value
}

export default function ProductsIndex({ products = [], errors = {}, unread_alerts_count = 0 }) {
  // The controller reads params.require(:product), so the form data must be
  // nested under "product": Inertia sends this object as
  // product[url]=...&product[target_text]=...
  const { data, setData, post, processing, reset } = useForm({
    product: { url: '', target_text: '' },
  })

  // Same nesting rule for the import form: params.require(:import).
  const {
    data: importData,
    setData: setImportData,
    post: postImport,
    processing: importing,
    reset: resetImport,
  } = useForm({
    import: { source_url: '' },
  })

  const submit = (e) => {
    e.preventDefault()
    post('/products', {
      preserveScroll: true,
      preserveState: true,
      onSuccess: () => reset(),
    })
  }

  const submitImport = (e) => {
    e.preventDefault()
    postImport('/products/import', {
      preserveScroll: true,
      preserveState: true,
      onSuccess: () => resetImport(),
    })
  }

  const urlError = errorMessages(errors, 'source_url')
  const targetError = errorMessages(errors, 'target_text')
  const baseError = errorMessages(errors, 'base')
  const importUrlError = errorMessages(errors?.import, 'source_url')

  return (
    <div className="flex min-h-screen flex-col">
      <SiteHeader unread_alerts_count={unread_alerts_count} />

      <main className="mx-auto flex w-full max-w-2xl flex-1 flex-col gap-6 p-8">
        <h1 className="text-3xl font-bold text-ink">Tracked products</h1>

        <form onSubmit={submit} className="flex flex-col gap-3">
          <label htmlFor="product-url" className="text-sm font-medium text-ink">
            amazon.com.mx product URL
          </label>
          <input
            id="product-url"
            name="product[url]"
            type="text"
            value={data.product.url}
            onChange={(e) => setData('product.url', e.target.value)}
            placeholder="https://www.amazon.com.mx/dp/..."
            aria-invalid={urlError ? 'true' : undefined}
            aria-describedby={urlError ? 'product-url-error' : undefined}
            className="rounded-md border border-ink/20 bg-surface px-3 py-2 text-ink focus:outline-none focus:ring-2 focus:ring-accent"
          />
          {urlError && (
            <p id="product-url-error" role="alert" className="text-sm text-danger">
              {urlError}
            </p>
          )}

          <label htmlFor="product-target" className="text-sm font-medium text-ink">
            Target price (optional, MXN)
          </label>
          <input
            id="product-target"
            name="product[target_text]"
            type="text"
            value={data.product.target_text}
            onChange={(e) => setData('product.target_text', e.target.value)}
            placeholder="3000.00"
            aria-invalid={targetError ? 'true' : undefined}
            aria-describedby={targetError ? 'product-target-error' : undefined}
            className="rounded-md border border-ink/20 bg-surface px-3 py-2 text-ink focus:outline-none focus:ring-2 focus:ring-accent"
          />
          {targetError && (
            <p id="product-target-error" role="alert" className="text-sm text-danger">
              {targetError}
            </p>
          )}

          {baseError && (
            <p role="alert" className="text-sm text-danger">
              {baseError}
            </p>
          )}
          <button
            type="submit"
            disabled={processing}
            className="self-start rounded-md bg-accent px-4 py-2 font-medium text-surface hover:opacity-90 focus:outline-none focus:ring-2 focus:ring-accent focus:ring-offset-2 disabled:opacity-50"
          >
            {processing ? 'Adding…' : 'Add product'}
          </button>
        </form>

        <form onSubmit={submitImport} className="flex flex-col gap-3">
          <h2 className="text-xl font-bold text-ink">Import a wish list</h2>

          <label htmlFor="wish-list-url" className="text-sm font-medium text-ink">
            Public wish list URL
          </label>
          <input
            id="wish-list-url"
            name="import[source_url]"
            type="text"
            value={importData.import.source_url}
            onChange={(e) => setImportData('import.source_url', e.target.value)}
            placeholder="https://www.amazon.com.mx/hz/wishlist/ls/..."
            aria-invalid={importUrlError ? 'true' : undefined}
            aria-describedby={importUrlError ? 'wish-list-url-error' : undefined}
            className="rounded-md border border-ink/20 bg-surface px-3 py-2 text-ink focus:outline-none focus:ring-2 focus:ring-accent"
          />
          {importUrlError && (
            <p id="wish-list-url-error" role="alert" className="text-sm text-danger">
              {importUrlError}
            </p>
          )}
          <button
            type="submit"
            disabled={importing}
            className="self-start rounded-md bg-accent px-4 py-2 font-medium text-surface hover:opacity-90 focus:outline-none focus:ring-2 focus:ring-accent focus:ring-offset-2 disabled:opacity-50"
          >
            {importing ? 'Importing…' : 'Import wish list'}
          </button>
        </form>

        {products.length === 0 ? (
          <p className="text-ink/70">
            No products tracked yet. Paste an amazon.com.mx product URL above
            to start watching its price.
          </p>
        ) : (
          <ul className="flex flex-col gap-4">
            {products.map((product) => (
              <li
                key={product.id}
                className="flex flex-col gap-3 rounded-lg border border-ink/10 bg-surface p-4"
              >
                <div className="flex gap-4">
                  {product.image_url ? (
                    <img
                      src={product.image_url}
                      alt={product.title}
                      className="h-20 w-20 shrink-0 rounded object-cover"
                    />
                  ) : (
                    <div aria-hidden="true" className="h-20 w-20 shrink-0 rounded bg-ink/5" />
                  )}
                  <div className="flex min-w-0 flex-col gap-1">
                    <p className="font-semibold text-ink">{product.title}</p>
                    {product.status === 'paused' && (
                      <span className="self-start rounded-full border border-ink/20 bg-surface px-2 py-0.5 text-xs font-bold text-ink">
                        Paused
                      </span>
                    )}
                    <p className="text-lg font-bold text-ink">
                      {product.pending
                        ? 'Reading first price…'
                        : formatMoney(product.price_cents, product.currency)}
                    </p>
                    {!product.pending && (
                      <>
                        {product.observations_count < 2 ? (
                          <span className="text-sm text-ink/70">$0.00 (0%)</span>
                        ) : (
                          <span
                            className={
                              product.change_cents < 0
                                ? 'text-sm text-accent'
                                : 'text-sm text-danger'
                            }
                          >
                            {formatSignedChange(product.change_cents, product.currency)}
                          </span>
                        )}
                      </>
                    )}
                    {!product.pending && product.price_cents == null && product.last_scrape_error && (
                      <p role="alert" className="text-sm text-danger">
                        Couldn't read this page yet — Dip retries it on every scheduled
                        check.
                      </p>
                    )}
                    {product.target_price_cents != null && (
                      <span className="text-sm text-ink/70">
                        Target: {formatMoney(product.target_price_cents, product.target_currency)}
                      </span>
                    )}
                    {product.has_unread_alert && (
                      <span className="self-start rounded-full bg-accent px-2 py-0.5 text-xs font-bold text-surface">
                        Target reached
                      </span>
                    )}
                  </div>
                </div>
                <a
                  href={product.source_url}
                  target="_blank"
                  rel="noreferrer"
                  className="text-sm text-accent underline"
                >
                  View on amazon.com.mx
                </a>
              </li>
            ))}
          </ul>
        )}
      </main>
    </div>
  )
}
