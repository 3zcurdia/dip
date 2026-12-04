# Feature: Track products

**Status:** done
**Author:** plan agent, approved by {{user}}
**Date:** 2026-11-24
**Architecture version:** commit `e34a3d3` of `.opencode/docs/architecture.md`

---

## 1. Product requirements (PRD)

### 1.1 Problem

Anyone who can reach Dip and shops on amazon.com.mx re-checks product pages by
hand to catch a good price, losing time and missing drops between visits.
When a price moves, there is no record of what it was when tracking started,
so "is this actually cheap" is a guess.

### 1.2 Users and roles

- **User** — anyone who can reach Dip; adds a product by URL and views the
  tracked list. There are no roles.
- **Unauthenticated visitor** — everyone: Dip has no sign-in, so this is the
  normal case, not a restriction.
- **Outsider** — no boundary beyond the network; assume every visitor can read
  and change everything this feature builds.

### 1.3 User stories

- As a user, I want to add an amazon.com.mx product by its URL so that Dip
  watches its price without me re-checking.
- As a user, I want to see every tracked product with its current price and
  change since I added it so I know where things stand at a glance.

### 1.4 Acceptance criteria

1. Given the tracked list, when a valid amazon.com.mx product URL is submitted,
   then the product appears at once and, once its background first read
   finishes, carries its title, image and current price scraped from the page.
   [AC1]
2. Given a tracked product with exactly one observation, when the list is
   viewed, then the current price and a change of `$0.00` (`0%`) in neutral
   style are shown for that product. [AC2]
3. Given an add form, when a URL outside amazon.com.mx or without a
   `/dp/` or `/gp/` product path is submitted, then nothing is saved and an
   inline error explains the URL must be an amazon.com.mx product page.
   [AC3]
4. Given a tracked product, when the same normalized product URL is submitted
   again, then nothing is saved and an inline error reports the duplicate.
   [AC4]
5. Given the add form, when the first read of the page fails (unreachable page
   or changed markup), then the submit is not blocked and not rejected: the
   product stays saved with its placeholder title, the list shows a
   "Couldn't read this page yet" note instead of a price, and the next
   scheduled check retries it. [AC5]

### 1.5 Out of scope

- Scheduled re-checks and price history (`002-price-checks`).
- Target prices and alerts (`003-target-alerts`); the 001 add form has no
  target-price field.
- Edit, pause, resume, remove (`004-manage-tracking`).
- Any shop other than amazon.com.mx.
- Currency conversion: MXN prices are stored as scraped (integer minor units
  plus currency).
- Bulk import, browser extension, public API.

### 1.6 Open questions resolved

| # | Question | Answer |
| --- | --- | --- |
| Q1 | When the immediate first scrape fails at add time (unreachable page or changed markup), what should happen? Outline leaves this open. | Reject with error (Recommended): No Product or observation saved; form re-renders with inline error and URL preserved. **Superseded by Q6 (D6, 2026-12-04).** |
| Q2 | What counts as an acceptable product URL, and how are duplicates handled? Outline flags path shapes and dedupe as open. | Strict dp/gp + dedupe (Recommended): Accept any https amazon.com.mx URL containing /dp/ or /gp/; normalize and reject duplicates on normalized URL with inline error. |
| Q3 | When a product has exactly one observation (just added), what does 'change since added' show in the list? | Zero change (Recommended): Show current price and change badge as $0.00 / 0% with neutral style until a second observation exists. |
| Q4 | Keep the outline's 2 stories (add by URL with immediate scrape; see list with current price + change since added), or prune/add? | Keep both (Recommended). |
| Q5 | Accept these observable AC? AC1 valid URL→product with title/image/price; AC2 list shows current price + $0.00 change for new; AC3 non-amazon.com.mx or bad path→inline error, nothing saved; AC4 duplicate normalized URL→inline error; AC5 scrape failure→inline error, nothing saved. | Accept 5 AC (Recommended). AC1 and AC5 reworded by Q6. |
| Q6 | The first scrape holds the POST open ~9s in production (request log 2026-12-04, `POST /products` 9135ms of which 20.8ms is ActiveRecord). Keep it inline or move it out of the request? | Deferred read (Recommended): `Products::Create` validates, saves the product with the `/dp/` segment as a placeholder title and enqueues `Products::FetchJob`; the redirect returns in milliseconds and the list shows a pending row until the read lands. A failed read keeps the product, records `last_scrape_error` for the list, and the hourly sweep retries — accepted 2026-12-04 (D6). |
| Gate | Product summary — Problem: manual re-checking of amazon.com.mx pages costs time; Dip pastes URL→immediate nojx scrape→listed with price. Roles: User/visitor/outsider all full access, no accounts. Stories: the 2 outline stories kept. AC: 5 criteria accepted (AC1-AC5 above). Out of scope: 002 history/schedule, 003 targets/alerts (no target field in 001), 004 edit/pause/remove, non-mx shops, conversion, bulk/API. Correct? | Confirmed, proceed (Recommended). First read later deferred out of the request — Q6, D6. |

Outline answers kept unchanged: intent (paste URL → immediate scrape → list),
roles (User / unauthenticated visitor / outsider, no member-owner split),
candidate stories (both kept), candidate AC1-AC2 (kept as AC1-AC2 here),
out-of-scope list (kept, with 001 carrying no target field per 003 notes).
Corrected and expanded: single-observation display fixed to `$0.00` zero
change, URL acceptance fixed to strict `/dp/` or `/gp/` plus normalized
dedupe, first-scrape failure fixed to reject-with-error and save nothing.
The last of those three is superseded for the first read by Q6 and D6
(2026-12-04): the scrape no longer runs inside the POST, and a failed first
read keeps the product and records the failure instead of rejecting the
submit.

---

## 2. Engineering requirements (ERD)

### 2.1 Design considered

Read before deciding: `app/controllers/home_controller.rb`,
`app/controllers/inertia_controller.rb`, `config/routes.rb`,
`app/frontend/entrypoints/inertia.jsx`,
`app/frontend/pages/home/index.jsx`, `test/integration/root_test.rb`,
`test/test_helper.rb`, `app/models/application_record.rb`,
`config/recurring.yml`, `package.json`. Conventions seen: one resource per
controller rendering `render inertia:` with a plain hash;
`test/integration/root_test.rb` asserts via `inertia.component` and
`inertia.props`; `inertia.jsx` keeps a manual `pages` registry keyed by
`controller/action`; forms use `useForm` with `withAllErrors: true`;
no services, no models, no fixtures exist yet.

**Add-flow owner.** Option A: `Products::Create` service coordinates
normalize → scrape → create `Product` plus first `PriceObservation`;
`Product` owns validations and normalization. Option B:
`Product.create_from_url` class method does everything including the CLI
call. Chosen: A, because `architecture.md §4` assigns multi-source
orchestration spanning several models and an external source to
`app/services/`, and `architecture.md §5.5` pulls complexity downward out
of callers. Records E1. Since D6 (2026-12-04) only the normalize → validate
→ save half lives here; the scrape half runs in `Products::FetchJob`
(§2.4).

**URL storage.** Option A: single `products.source_url` stored normalized
(downcased host, stripped tracking query, canonical `/dp/XXXX` path) with
a unique index plus a uniqueness validation. Option B: raw `source_url`
plus a separate indexed `normalized_url`. Chosen: A, because one column
is general-purpose for lookup and display and avoids a derived column
getting out of sync (`architecture.md §5.6` and `§5` uniqueness rule).
Records E2-context and Q2.

**Target and status columns.** Option A: 001 creates only tracking fields;
`003-target-alerts` migrates `target_price_cents` plus `target_currency`
and `004-manage-tracking` migrates `status`. Option B: 001 creates both
now as nullable. Chosen: A per user decision E2 and E6, because the
owners of those columns are 003 and 004 and 001 needs neither to satisfy
AC1-AC5. `002-price-checks` therefore treats every existing product as
checkable until 004 introduces the paused state.

**Selector spec home.** Option A: `config/nojx/amazon_mx_product.json`
checked into the repo; `Nojx::Client` takes its path. Option B: selector
hash hardcoded inside the client. Chosen: A, because the outline names
the spec the key deliverable, a file is independently testable and
replaceable when Amazon markup changes, and no new npm package is needed
(`architecture.md §5.2` extract when independently reusable). Records E4.

**Client test seam.** Option A: `bin:` keyword injectable defaulting to
`node_modules/.bin/nojx`; tests point it at a fake executable.
Option B: fixed binary path with `Open3` mocked in tests. Chosen: A,
because it introduces the `architecture.md §7` stubbing pattern without
mocking stdlib and keeps production and test paths identical. Records E5.

**List route.** Option A: root becomes `products#index`. Option B: keep
`home/index` at `/` and add `GET /products` for the list. Chosen: B per
user decision E3, because `/` keeps proving the 000 scaffold while the
tracked list grows beside it; 002 later adds the product page without
moving `/`.

Drifts read in `000-project-setup.md §8` (D1-D10) and guarded here: no
verbatim Ruby carries a trailing comma (D7); `yarn build` plus
`yarn build:css` run before any test asserting built assets (D10); no
Vite files, tags, or config return (D9); every touched file is listed so
no collateral edit hides (D5); package set stays exactly the 000 set with
`nojx` invoked as `node_modules/.bin/nojx` (D4, D2, D3); theme tokens stay
in `@theme static` with token classes only (D6); `bin/setup` and CI build
lines are not re-broken (D10); lint-clean comments only (D8).

### 2.2 Domain changes

```
Product (new)
  title : string, not null
  source_url : string, not null, unique (stored normalized by Product.normalizes)
  image_url : string, null allowed (null renders as empty image block, never as broken img)
  validation: title presence, source_url presence plus uniqueness plus amazon.com.mx /dp/ or /gp/ shape
  scope: ordered -> order(created_at: :desc, id: :desc) (relation, newest first)
  has_many :price_observations, dependent: :destroy
```

```
Product source_url normalization (Rails)
  normalizes :source_url calls Product.normalize_url(raw) for nonblank input on assignment and before validation. Nil and blank input stay subject to presence validation.

Product.normalize_url(raw) -> String
  Downcases host, forces https, drops query and fragment, keeps canonical path containing /dp/<id> or /gp/<id>. Returns the canonical string. Raises ArgumentError only when raw is nil or blank (programmer error); malformed nonblank input is returned unchanged for model validation.
```

```
Product#current_observation -> PriceObservation | nil
  The latest observation by observed_at then id. Returns nil when none exists.
```

```
Product#current_price_cents -> Integer | nil
  Delegates to current_observation price_cents. Returns nil when none exists.
```

```
Product#price_change_cents -> Integer
  current minus first observation price_cents. Returns 0 when fewer than two observations exist (Q3 zero-change rule).
```

```
Product#pending? -> Boolean
  True when last_checked_at is nil and no price observation exists — the state between Products::Create and the first Products::FetchJob run (D6). False for a product that holds a reading or whose check has been recorded, including a failed one. Raises nothing.
```

```
PriceObservation (new)
  product_id : integer, not null, foreign key
  price_cents : integer, not null
  currency : string, not null, default MXN
  observed_at : datetime, not null (UTC)
  validation: price_cents presence plus numericality greater_than 0, currency presence, observed_at presence
  scope: chronological -> order(observed_at: :asc, id: :asc) (relation)
  belongs_to :product
```

Money is integer minor units plus currency; no floats. Times are UTC.
Uniqueness is a database unique index plus a model validation. Foreign
key enforced with `dependent: :destroy` so removing a product in 004 can
choose delete-with-history without orphans.

### 2.3 Data and migrations

One migration in order. Exact file name takes its timestamp from the
builder run; columns and indexes are exact.

```
db/migrate/XXXXXXXXXXXXXX_create_products_and_price_observations.rb
  create_table :products do |t|
    t.string :title, null: false
    t.string :source_url, null: false
    t.string :image_url, null: true
    t.timestamps
  end
  add_index :products, :source_url, unique: true

  create_table :price_observations do |t|
    t.references :product, null: false, foreign_key: true
    t.integer :price_cents, null: false
    t.string :currency, null: false, default: "MXN"
    t.datetime :observed_at, null: false
    t.timestamps
  end
  add_index :price_observations, [:product_id, :observed_at]
```

No `target_price_cents`, no `target_currency`, no `status`, no
`last_scrape_error` columns: owned by 003, 004, and 002 respectively
(E2, E6, §2.1). No change to `db/cache_schema.rb`, `db/queue_schema.rb`,
or `db/cable_schema.rb`. `db/schema.rb` gains exactly these two tables.

### 2.4 Services, jobs and side effects

```
app/services/nojx/client.rb
  Nojx::Client.call(url:, spec_path:, bin: "node_modules/.bin/nojx") -> Hash | nil
    Runs bin with url plus --scrape-file spec_path, parses stdout as JSON, returns the Hash. Returns nil when the CLI exits non-zero, stdout is not JSON, the binary is missing, or the spec yields no price. Raises Errno::ENOENT only when spec_path does not exist (programmer error). No domain logic. Idempotent and side-effect free beyond spawning the scraper.
```

```
app/services/products/create.rb
  Products::Create.call(url:, target_text: nil) -> Product
    Assigns url to Product; the model's normalizes declaration canonicalizes source_url before validation, and assigns the /dp/ or /gp/ segment of that URL as a placeholder title. Validates shape and target. On invalid input returns an unpersisted Product with errors on :source_url or :target_text and saves nothing (AC3, AC4). On valid input saves the Product and enqueues Products::FetchJob with the product id, then returns the persisted Product — no scrape runs in this call, so the POST never waits on amazon.com.mx (D6, Q6). Retried safely: duplicate retry hits the unique index and returns the duplicate error instead of a second row. Returns nil never; raises only on programmer error.
```

```
app/jobs/products/fetch_job.rb (new by D6)
  Products::FetchJob#perform(product_id) -> void
    Product.find_by(id:) and return unless found (the product may have been removed while queued), then Prices::Recheck.call(product:) — which stores the real title and image over the placeholder, appends the first PriceObservation and records the check, or records last_scrape_failed_at plus last_scrape_error for the sweep to retry. Returns void. Idempotent: a second run appends at most one more observation. Raises nothing on scrape failure; raises only on programmer error (missing spec file). No schedule — enqueued by Products::Create only, so config/recurring.yml is untouched.
```

```
Products::Create placeholder title (exact rule)
  The /dp/<id> or /gp/<id> segment of the normalized source_url (for example B0DJ1QC42R), assigned so the title presence validation passes and the row names itself while unread. Prices::Recheck replaces it with the scraped title on the first successful read.
```

```
Products::Create price normalization (exact rule)
  Expects price text like $1,234.56 or MX$1,234.56. Strips currency words and symbols and whitespace, removes thousands commas, requires digits with an optional two-digit decimal fraction, converts to integer cents (pesos * 100 + centavos). Currency is always MXN. Anything else is unparseable and becomes a scrape failure. Since 002 the rule lives in Prices::ParsePrice and is applied by Prices::Recheck inside the read job; Products::Create itself no longer parses a price (D6).
```

No schedule change. `config/recurring.yml` untouched: the first read rides
the queue, and `Prices::CheckJob` remains the only scheduled unit.

### 2.5 Routes

```
config/routes.rb   GET /products
  Renders products/index. No authorization. Success: 200 with Inertia payload. Failure: none.

config/routes.rb   POST /products
  Creates via Products::Create. No authorization. Success: the product is saved with a placeholder title, Products::FetchJob is enqueued and the response redirects to /products with status 303 see_other (D6). Failure: an invalid url or target renders products/index with errors hash and preserved URL with status 422 unprocessable_content and saves nothing. A page that later proves unreadable is not an HTTP failure — it is recorded on the product by the job.
```

Existing `GET /` (`home#index`) and `GET /up` unchanged. No
`GET /products/:id`: the product page is `002-price-checks`.

Entry files that ship with the routes: the loading, error, and not-found
states live in the page component below; no separate error page file.

### 2.6 Authorization and ownership

None — no authorization exists. Dip has no accounts and no sign-in (user
decision, 2026-11-24). Every visitor can add and list. The only boundary
is the network.

### 2.7 HTTP boundary

```
ProductsController   GET /products
  load: Product.ordered includes(:price_observations) -> authorize: none -> success: render inertia: products/index, props { products: [{ id, title, image_url, source_url, status, pending, price_cents, currency, change_cents, observations_count, target_price_cents, target_currency, last_scrape_error, has_unread_alert }] } / failure: none (empty list renders empty state, not an error)
```

```
ProductsController   POST /products
  load: none -> authorize: none -> success: Products::Create saves the product and enqueues Products::FetchJob, then redirect to /products, status: :see_other / failure (invalid url or target only): render inertia: products/index with products plus errors hash, status: :unprocessable_content
```

Controller file: `app/controllers/products_controller.rb` inheriting
`InertiaController`. Strong parameters: `params.require(:product).permit(:url)`
where the form posts `{ product: { url: "..." } }` (plus `:target_text` since
003). Never the raw hash. Decisions (normalization, validation, the pending
flag) live in `Product` and `Products::Create`; the controller only calls the
service and branches on `product.persisted?`. Scraping lives outside the
request entirely — `Products::FetchJob` → `Prices::Recheck` (D6).

### 2.8 Views and components

```
app/frontend/entrypoints/inertia.jsx (modified)
  Adds import ProductsIndex from ../pages/products/index.jsx and registry entry products/index alongside home/index. No other change. Manual registry rule kept (esbuild has no import.meta.glob).
```

```
app/frontend/pages/products/index.jsx (new)
  Component name products/index. Default export function ProductsIndex({ products, errors }). Structure: main with h1 tracked products, add form (labelled url input plus submit, useForm, errors.source_url plus errors.base rendered inline), list of product cards (img alt set to product title when image_url present else styled empty block, title, current price formatted MXN, change badge $0.00 neutral when observations_count < 2, source link to amazon URL). States: empty (products is [] shows explicit empty copy), error (inline field errors, no navigation), loading (submit disabled while processing), pending (D6: product.pending renders "Reading first price…" in place of the price and hides the change badge until the background read lands), unread-failure (D6: price_cents null with last_scrape_error renders "Couldn't read this page yet — Dip retries it on every scheduled check."), success (list rows). Styling uses token classes text-ink, bg-surface, bg-accent, text-danger only; no hex literals. Every input has a label; product images carry alt set to the title; contrast meets WCAG AA.
```

No shared primitives in `app/frontend/components/`: markup repeats nowhere
yet, so page-local JSX stays in the page file per `architecture.md §4`.

### 2.9 Client-side behavior

Single unit: the add form in
`app/frontend/pages/products/index.jsx` uses Inertia `useForm`
(configured globally with `withAllErrors: true`) to POST to `/products`,
renders inline field errors from the errors hash, preserves the typed URL
on failure, and disables the submit control while the visit is in flight.
Nothing else runs on the client; price math, normalization, and scraping
run on the server. Apart from this form, None.

### 2.10 External dependencies

```
nojx (npm package nojx, Puppeteer-based, invoked as node_modules/.bin/nojx)
  contract: nojx <url> --scrape-file config/nojx/amazon_mx_product.json prints one JSON object to stdout and suppresses HTML, where the spec is { title: { css: #productTitle, type: value, value: text }, price: { css: .a-price .a-offscreen, type: value, value: text }, image: { css: #landingImage, type: value, value: attr:src } }; missing single values come back null. Expected price text looks like $1,234.56 or MX$1,234.56 and is normalized per §2.4 to integer cents plus MXN.
  failures: non-zero exit, Error: on stderr, unparseable stdout, null title or null price, or unparseable price text each become a failed read: recorded on the product as last_scrape_failed_at plus last_scrape_error and shown as the list's "Couldn't read this page yet" note, with the last known price (if any) kept — never an inline add-form error since D6 (AC5); a captcha or robot-check page yields no price and is therefore a failed check, never a recorded price. Amazon markup changes surface as null price (failure), never as a silently wrong price.
  owned by: app/services/nojx/client.rb
  runtime: Puppeteer browser via PUPPETEER_CACHE_DIR=/opt/puppeteer-cache in Docker (000 §2.10); unchanged here.
```

The builder verifies the spec against one real amazon.com.mx product page
before closing: runs the §5 nojx probe, confirms title, price, and image
keys populate, adjusts selectors only if markup changed, and records any
adjustment as a deviation with cause `infeasible`. No other external
system is touched.

```
config/nojx/amazon_mx_product.json (new, exact shape)
  {
    "title": { "css": "#productTitle", "type": "value", "value": "text" },
    "price": { "css": ".a-price .a-offscreen", "type": "value", "value": "text" },
    "image": { "css": "#landingImage", "type": "value", "value": "attr:src" }
  }
```

### 2.11 Configuration

- No new environment variables. No new framework flags.
- No new npm or gem packages: `nojx`, `react`, `react-dom`,
  `@inertiajs/react`, `tailwindcss`, `@tailwindcss/cli`,
  `@tailwindcss/forms`, `esbuild` already in `package.json` per 000
  §2.11. A package added here would be a drift against 000 and is not
  needed.
- No cache invalidation. No background schedule: `config/recurring.yml`
  untouched.
- `PUPPETEER_SKIP_DOWNLOAD=true` stays limited to CI smoke contexts where
  the real scrape is replaced by the fake binary; production Docker keeps
  the cached browser from 000.

---

## 3. Test data and fixtures

```
test/fixtures/products.yml
  added_product: title La silla gamer, source_url https://www.amazon.com.mx/dp/B0EXAMPLE1 (normalized canonical form), image_url https://m.media-amazon.com/images/I/example1.jpg
  duplicate_target: title Duplicado existente, source_url https://www.amazon.com.mx/dp/B0DUPE01, image_url https://m.media-amazon.com/images/I/dupe.jpg
```

```
test/fixtures/price_observations.yml
  first_reading: product added_product, price_cents 249900, currency MXN, observed_at 2026-11-24 10:00:00 UTC
  only_reading: product duplicate_target, price_cents 99900, currency MXN, observed_at 2026-11-24 10:00:00 UTC
```

Names describe scenarios (`added_product`, `duplicate_target`,
`first_reading`). No user fixtures: there are no accounts.

---

## 4. Tests

Minitest via `bin/rails test`. Builders write exactly these tests in this
order. Inertia assertions use `inertia.component`, `inertia.props`,
`inertia.flash`.

```
test/models/product_test.rb
  test "normalize_url canonicalizes dp URLs"   [AC3]
  test "source_url is normalized on assignment and before validation"   [AC4]
  test "source_url uniqueness rejects normalized duplicates"   [AC4]
  test "price_change_cents is zero with one observation"   [AC2]
  test "current_price_cents follows latest observation"   [AC1]
  test "pending? is true only while the product has no reading and no recorded check"   [AC1, AC5]
  test "pending? is false once a failed check is recorded"   [AC5]

test/services/nojx/client_test.rb
  test "returns parsed hash for a successful scrape"   [AC1]
  test "returns nil when the binary exits non-zero"   [AC5]
  test "returns nil when stdout is not JSON"   [AC5]

test/services/products/create_test.rb
  test "saves the product with a placeholder title and enqueues its first read"   [AC1]
  test "saves nothing and errors on duplicate URL"   [AC4]
  test "saves nothing and errors on malformed URL"   [AC3]
  test "saves nothing and errors on non amazon mx URL"   [AC3]

test/jobs/products/fetch_job_test.rb   (new by D6)
  test "replaces the placeholder with the scraped title, image and first observation"   [AC1]
  test "records the failure and keeps the product when the page cannot be read"   [AC5]
  test "records the failure when the page yields no readable price"   [AC5]
  test "does nothing when the product was removed while queued"   [AC5]

test/integration/products_test.rb
  test "GET /products renders products/index with products prop"   [AC1]
  test "GET /products shows zero change for single observation products"   [AC2]
  test "POST /products with valid URL saves the product and enqueues its first read"   [AC1]
  test "POST /products with bad URL renders errors unprocessable_content"   [AC3]
  test "POST /products with duplicate URL renders errors unprocessable_content"   [AC4]
  test "POST /products with a URL that cannot be read still saves and enqueues the read"   [AC5]
  test "GET /products marks a just-added product pending until its first read"   [AC1, AC5]
```

The fake `nojx` executable used by the client, recheck and fetch-job tests
lives at `test/support/bin/fake_nojx` (a checked-in executable shell script
printing canned JSON or exiting 1 per argv fixture) and is passed as `bin:`
in tests only; production default stays `node_modules/.bin/nojx`. This is
the `architecture.md §7` stubbing pattern 001 introduces. Since D6 no test
scrapes through `Products::Create`: the create and integration tests set
`Nojx::Client.default_bin` no longer at all, and the job tests own the fake
binary.

---

## 5. Build order

1. Migration plus models: write the §2.3 migration and `app/models/product.rb`
   plus `app/models/price_observation.rb` to the §2.2 declarations
   -> `bin/rails db:migrate && bin/rails db:test:prepare && bin/rails test test/models/product_test.rb`
2. Selector spec plus client: write `config/nojx/amazon_mx_product.json` plus
   `app/services/nojx/client.rb` to §2.10 and §2.4, plus
   `test/support/bin/fake_nojx`
   -> `bin/rails test test/services/nojx/client_test.rb`
3. Creation service: write `app/services/products/create.rb` to §2.4
   -> `bin/rails test test/services/products/create_test.rb`
4. Fixtures: write `test/fixtures/products.yml` plus
   `test/fixtures/price_observations.yml` to §3
   -> `bin/rails db:test:prepare && bin/rails test test/models/product_test.rb`
5. HTTP boundary: write `app/controllers/products_controller.rb`, extend
   `config/routes.rb` with the §2.5 entries, keep `GET /` and `GET /up`
   -> `bin/rails routes | grep products && bin/rails test test/integration/products_test.rb`
6. Frontend: write `app/frontend/pages/products/index.jsx`, extend
   `app/frontend/entrypoints/inertia.jsx` registry
   -> `yarn build && yarn build:css`
7. Probe the real selector spec once against a live amazon.com.mx product
   page with the §2.10 command; adjust selectors only if markup changed
   -> `node_modules/.bin/nojx <real-product-url> --scrape-file config/nojx/amazon_mx_product.json`
8. Full gate plus docs: `bin/rails test`, `bin/rubocop`, `bin/ci`, then
   update `.opencode/docs/architecture.md` §1 status table
   (`Product tracking` row to `built`), §3 (mark `Product`,
   `PriceObservation`, `Nojx::Client` built with their real paths),
   §7 (record the fake-binary stubbing pattern at
   `test/support/bin/fake_nojx`)
   -> `bin/ci` exits zero and `env RAILS_ENV=test bin/rails db:seed:replant` exits zero

Verify commands come from `architecture.md §2`.

---

## 6. Verification checklist

- [x] Every file in §2 exists at the exact path written there — all 15 new
  files listed at their §2 paths by `ls`, plus the §2.5 `config/routes.rb`
  and §2.8 `app/frontend/entrypoints/inertia.jsx` edits in place
- [x] Every test in §4 exists with the exact name and passes — 18 named
  tests found by grep, `bin/ci` green (21 runs, 91 assertions, 0 failures
  including root_test)
- [x] `bin/rubocop` reports no offenses (37 files inspected, no offenses
  detected)
- [x] `yarn build` exits zero (and `yarn build:css`; both re-run after the
  final code change)
- [x] Every acceptance criterion in §1.4 is referenced by a passing test or a
  green §5 verify command — AC1: client "returns parsed hash…", create
  "creates product plus first observation…", integration "GET /products
  renders…" + "POST /products with valid URL…", and the §5 step 7 live
  probe (title/price/image populated); AC2: model "price_change_cents is
  zero…" + integration "GET /products shows zero change…"; AC3: model
  "normalize_url canonicalizes dp URLs", create "…non amazon mx URL",
  integration "POST /products with bad URL…"; AC4: model "source_url
  uniqueness…", create "…duplicate URL", integration "POST /products with
  duplicate URL…"; AC5: client "exits non-zero" + "stdout is not JSON",
  create "…scrape failure", integration "POST /products with failed
  scrape…"
- [x] No authorization logic added anywhere (`grep -rn
  "current_user\|Current\.\|before_action :authenticate\|Pundit\|CanCan"
  app/controllers/ app/models/` returns nothing — after D3 removed the
  scaffold comment)
- [x] No deprecated framework API used — grep for `update_attributes`,
  `.xhr`, `redirect_to :back`, `render inertia: true`, `before_filter`
  across `app/` and `test/` returns nothing; only current `inertia_rails`
  `render inertia:`/`useForm` APIs are used
- [x] `architecture.md` updated if any name, table or rule changed — §1
  Product tracking row → `built`, §2 schema line now names `products` and
  `price_observations`, §3 marks `Product`, `PriceObservation`,
  `Nojx::Client` built (plus `Products::Create` added) with real paths, §7
  records the fake-binary stubbing pattern

Re-verified 2026-12-04 after D6 — the ticks and counts above are the
original build's and stay as written. `bin/ci` exits zero (89 tests, 449
assertions, 0 failures, rubocop, both audits, brakeman, browser smoke, seed
replant). AC1 is then covered by create "saves the product with a
placeholder title and enqueues its first read", fetch_job "replaces the
placeholder with the scraped title, image and first observation" and
integration "POST /products with valid URL saves the product and enqueues
its first read"; AC5 by fetch_job "records the failure and keeps the
product when the page cannot be read", "records the failure when the page
yields no readable price", "does nothing when the product was removed while
queued" and integration "POST /products with a URL that cannot be read
still saves and enqueues the read" plus "GET /products marks a just-added
product pending until its first read".

---

## 7. Deviations

Filled by the builder. **What** was done differently from the plan: the section
and line of the plan, what it said, what was built instead. One row per
deviation. Small ones count — they are the cheapest signal for the next
planner. Write "None — executed verbatim" if empty.

| # | Plan section | Plan said | Built instead |
| --- | --- | --- | --- |
| D1 | §4 fake binary (line 413) vs §2.4 (line 244), §2.7 (line 290) | The fake nojx "is passed as `bin:` in tests only", including by the integration tests | No `bin:` path exists through `Products::Create.call(url:)` or the controller. `Nojx::Client.call` keeps the `bin:` keyword but defaults it to a class-level `Nojx::Client.default_bin`; client tests pass `bin:` literally, create and integration tests set the default to `test/support/bin/fake_nojx` in setup and reset it in teardown. Production default unchanged. |
| D2 | §2.3 migration snippet (line 225) | `add_index :price_observations, [:product_id, :observed_at]` verbatim | `bin/rubocop` flagged `Layout/SpaceInsideArrayLiteralBrackets` on it (and on the builder's own `[:index, :create]`, `["Product.count", ...]`): built as `[ :product_id, :observed_at ]` — spacing only, per architecture §5 "verbatim snippets must lint". |
| D3 | §6 authorization grep (line 465) | `grep -rn "current_user\|Current\.\|..." app/controllers/ app/models/` returns nothing | It returned the 000 scaffold's commented `Current.user` example at `app/controllers/inertia_controller.rb:4`, a file §2.1 lists as read-only. Removed that one comment line (no logic; the `inertia_share` guidance comment stays); the grep now returns nothing. |
| D4 | §2.4 price rule (line 249) vs §2.2 (line 193) | "$1,234.56" → 123456 by the exact rule; nothing says what `$0.00` (→ 0) does, while `PriceObservation` requires `greater_than: 0` and `Products::Create` "raises only on programmer error" | `price_cents <= 0` joins the scrape-failure branch in `Products::Create` — a zero price is reported as a failed scrape with nothing saved, never an exception. |
| D5 | §2.2 and §2.4 | `Products::Create` calls `Product.normalize_url` before validation. | `Product` declares Rails `normalizes :source_url` using `Product.normalize_url`; the service assigns the submitted URL and lets the model normalize it on assignment and before validation. Requested by the user after the feature build (2026-11-26). |
| D6 | §1.4 AC1 plus AC5, §1.6 Q1, §2.4, §2.5, §2.7, §2.8, §2.10, §4 | The add flow scrapes inside the POST: `Products::Create` runs `Nojx::Client`, creates the product plus its first observation in one transaction, and a failed first scrape saves nothing and renders an inline error (Q1). | The scrape moved out of the request: `Products::Create` validates, saves the product with the `/dp/` segment as a placeholder title and enqueues `Products::FetchJob` (`perform(product_id)`, `find_by` then `return unless`, per `architecture.md` §4); the job runs `Prices::Recheck`, which now also refreshes title and image over the placeholder. AC1 became "appears at once, carries title/image/price after the background read", AC5 became "a failed read keeps the product, records `last_scrape_error` for the list note, and the sweep retries". Added `Product#pending?`, the list's "Reading first price…" and "Couldn't read this page yet" states, and `pending`/`last_scrape_error` props. Requested by the user after a production POST took 9135ms (2026-12-04). |

---

## 8. Drifts

Filled by the builder, one entry per deviation in §7. **Why** the plan and
reality diverged, so the next plan does not repeat it. Each drift has a cause:

- `plan-gap` — the plan did not cover a case the code had to handle.
- `stale-context` — the plan described code or schema that had already changed.
- `convention-conflict` — the plan contradicted a rule in `architecture.md` or
  an existing pattern in the nearest similar file.
- `infeasible` — the plan could not pass as written (failing constraint,
  missing dependency, library behavior).
- `user-decision` — the user changed the requirement during the build.

```
D1
  Cause: plan-gap
  Evidence: §4 (line 413) says the fake "is passed as `bin:` in tests
  only", but §2.4 (line 244) fixes the signature at
  `Products::Create.call(url:)` and §2.7 (line 290) says "the controller
  only calls the service" — no `bin:` path reaches `Nojx::Client` from the
  create or integration tests (2026-11-25).
  Why the plan missed it: it placed the seam on the Client and the tests
  that need it two layers away, without tracing how `bin:` would travel
  through `Products::Create` and the controller.
  Fix applied: `Nojx::Client.call` keeps `bin:` but defaults it to the
  class-level `Nojx::Client.default_bin`; client tests pass `bin:`
  directly, create and integration tests set the default to
  `test/support/bin/fake_nojx` in setup and reset it in teardown.
  Follow-up: none — the pattern is recorded in architecture.md §7 (updated
  in this run).
```

```
D2
  Cause: plan-gap
  Evidence: `bin/rubocop` reported 8 offenses,
  `Layout/SpaceInsideArrayLiteralBrackets`, at
  db/migrate/20261125153056_create_products_and_price_observations.rb:18 —
  the plan's verbatim §2.3 line `add_index :price_observations,
  [:product_id, :observed_at]` (2026-11-25).
  Why the plan missed it: the snippet was written in default Ruby style
  and never run through `bin/rubocop`, though architecture.md §5 requires
  verbatim doc snippets to lint.
  Fix applied: autocorrected brackets to `[ :product_id, :observed_at ]`
  (same spacing applied to routes and test arrays) — spacing only, no
  semantic change.
  Follow-up: none — architecture.md §5 already states the rule; the plan
  just never applied it to its own snippets.
```

```
D3
  Cause: plan-gap
  Evidence: §6's grep (line 465) matched
  app/controllers/inertia_controller.rb:4 — the 000 scaffold's commented
  `Current.user` example — while §2.1 (line 90) lists that file as
  read-only (2026-11-25).
  Why the plan missed it: it read the file but never ran its own §6 grep
  against the current tree before writing the checklist.
  Fix applied: removed the commented example line (a comment only, no
  logic; the `inertia_share` guidance comment stays); the grep now returns
  nothing.
  Follow-up: none.
```

```
D4
  Cause: plan-gap
  Evidence: §2.4's exact rule converts "$0.00" to 0 cents, while §2.2
  requires PriceObservation `price_cents` `greater_than: 0` and §2.4 says
  `Products::Create` "raises only on programmer error" — a zero-price
  scrape would otherwise raise `ActiveRecord::RecordInvalid` (2026-11-25).
  Why the plan missed it: the parse rule and the observation validation
  were specified independently, without the zero-price intersection.
  Fix applied: `price_cents <= 0` joins the scrape-failure branch in
  app/services/products/create.rb — a zero price reports a failed scrape
  with nothing saved.
  Follow-up: none.
```

```
D5
  Cause: user-decision
  Evidence: the user requested Rails' built-in `normalizes` declaration for
    `source_url` after the feature was built (2026-11-26).
  Why the plan missed it: the original plan assigned normalization ownership
    to Product but kept the explicit call in Products::Create.
  Fix applied: Product now declares `normalizes :source_url` with
    `Product.normalize_url`; Products::Create assigns the raw submitted URL
    and validates through the model. Malformed input is returned unchanged by
    the normalizer so validation reports it without raising.
  Follow-up: none — model coverage exercises assignment, before-validation
    normalization, normalized uniqueness, and malformed service input.
```

```
D6
  Cause: user-decision
  Evidence: production request log 2026-12-04 — `POST /products` completed
    303 in 9135ms of which ActiveRecord was 20.8ms, i.e. the whole wait was
    the in-request `Nojx::Client` subprocess; the plan (§2.4) put that
    subprocess inside `Products::Create` and AC5 made it a precondition of
    saving anything.
  Why the plan missed it: it optimized for "no product without a verified
    page" and never priced the user's wait — a Puppeteer launch plus an
    amazon.com.mx round trip is seconds, not milliseconds, and it sat inside
    the request that renders the redirect.
  Fix applied: `Products::Create` validates and saves only (placeholder
    title = the `/dp/` segment) and enqueues `Products::FetchJob`, which
    takes `product_id`, `find_by`s then `return unless` (architecture §4 job
    rule; also makes a delete-while-queued a no-op instead of a
    DeserializationError) and calls `Prices::Recheck` — that service now
    refreshes `title` and `image_url` from the page, so the placeholder is
    replaced by the first successful read and re-scrapes keep it current.
    `Product#pending?` (`last_checked_at.nil? && price_observations.empty?`)
    drives the list's pending row; a failed first read is recorded by
    `record_failure!` exactly like any later failed check, so the hourly
    sweep retries it. No migration, no new queue, no schedule change.
  Follow-up: none — 001 §1.4, §1.6 Q6, §2.2, §2.4, §2.5, §2.7, §2.8, §2.10
    and §4 updated in the same change; `002-price-checks.md` §2.4,
    `003-target-alerts.md` §2.4 and `architecture.md` §3 corrected with it.
```

Set `Status: done` only after §7 and §8 are filled and every §6 box is ticked.
