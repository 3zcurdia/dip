# Build: 002 — Price checks

<!--
File name: .opencode/docs/builds/002-price-checks.md, same NNN and name as the
product doc.
-->

**Product doc:** `.opencode/docs/features/002-price-checks.md`
**Planned:** 2026-12-08 at commit `ecc75a2`
**Steps:** 8

> **Read this before anything else.** Feature 002 is `done`. This doc records
> its built surface in the cumulative checkout at `HEAD`; it is the reference
> `implement-feature` checks the feature against. The product doc's §2 was
> written for the Inertia frontend replaced on 2026-12-04 (commit `e66b56a`).
> The price chart (commit `4eab642`) and pagination (`48b9969`) landed after
> 002 and are documented here because the product page carries them today.
> Feature 006 (commit `7d27e30`) later moved observation creation into
> `PriceObservation.record_reading`; step 3 names the call this surface uses.
> Where the product doc and this doc disagree, this doc governs.

---

## 1. Rules for the executor

1. Do the steps in §4 in order, one at a time. Do not skip, reorder or merge
   steps.
2. Do exactly what a step says. Do not add files, dependencies, refactors or
   improvements that the step does not name.
3. Change only the files that the step lists under **Files**.
4. When a step has tests, write the tests first.
5. After each step, run its **Validate** command and paste the last lines of
   its output.
6. The step passes only when the output matches **Expect**. Any other result
   is a fail.
7. On a fail, read **If it fails**, fix the code you wrote in this step, and
   validate again. After 3 failed attempts, stop and report.
8. To get a pass, never rename or delete a test, weaken an assertion, edit a
   **Validate** command, or change a name or signature that this doc writes
   out.
9. Stop and report, without guessing, when: an instruction is unclear; an
   instruction conflicts with the code you find; a file, function, column or
   route that the step expects does not exist; a step needs a file or a
   dependency it does not list; a validation fails 3 times; a step asks for a
   human check.
10. A report gives: the step number, the instruction, what you found (file and
    line, or the command output), and the smallest change that would fix it.
    Then wait for the user.
11. Function bodies are the only thing you design. Keep them short, readable
    top to bottom, and in the style of the files in §2.2.

## 2. Context

### 2.1 Goal

Re-check every tracked product on a recurring schedule, append each reading to
a timestamped price history, and keep the last known price when a page cannot
be read. The user is whoever can reach Dip: there are no accounts.

### 2.2 Read before step 1

- `app/models/product.rb` — the 001 model this feature extends.
- `app/services/nojx/client.rb` — the scraper wrapper this feature calls.
- `app/jobs/application_job.rb` — the job base class.
- `config/recurring.yml` — the Solid Queue schedule file.
- `app/controllers/products_controller.rb` — `index`, `new`, `create`.
- `app/views/products/index.html.erb` and `_product.html.erb` — the list this
  feature extends with the failure note.
- `test/models/product_test.rb` — the model test style to copy.
- `test/support/bin/fake_nojx` — the canned scrapes this feature extends.
- `.opencode/docs/builds/001-track-products.md` §2.3 and §2.4 — commands and
  conventions.

### 2.3 Commands

| Purpose | Command | Pass |
| --- | --- | --- |
| Run one test file | `bin/rails test test/services/prices/parse_price_test.rb` | exit 0, all tests pass |
| Run all tests | `bin/rails test` | exit 0, `0 failures, 0 errors` |
| Migrate | `bin/rails db:migrate` | exit 0 |
| Lint | `bin/rubocop` | exit 0 |
| Full pipeline | `bin/ci` | exit 0 |
| Schedule check | `ruby -ryaml -e 'puts YAML.load_file("config/recurring.yml")["production"]["prices_check"].inspect'` | prints the `Prices::CheckJob` task |

### 2.4 Conventions

1. **Each check appends at most one observation.** Tell: `Prices::Recheck`
   creates one `PriceObservation` per call.
2. **A failure never deletes the last price.** Tell: `record_failure!`
   updates product timestamps and never touches observations.
3. **The sweep never aborts on one product.** Tell: `Prices::CheckJob`
   rescues `StandardError` per product and continues.
4. **Scrapes are paced.** Tell: `SLEEP_BETWEEN_SCRAPES = 5` between products,
   zeroed in tests.
5. **Enums are strings.** Tell: `status` holds `"active"` or `"paused"`.
6. **Times are UTC.** Tell: observations are written with
   `Time.current.utc`.
7. **The chart and the history share one observation list.** Tell: `@observations`
   is chronological and feeds the chart; `@page_observations` feeds the rows.
8. **Do not edit `db/cache_schema.rb`, `db/queue_schema.rb` or
   `db/cable_schema.rb`.** Tell: `git status --short` lists only
   `db/schema.rb` after the migration.

## 3. Preconditions

| Check | Command | Expect |
| --- | --- | --- |
| Clean working tree | `git status --short` | empty output |
| 001 is built | `grep -n "class Product" app/models/product.rb` | one line prints |
| Check columns absent | `grep -n "last_checked_at" db/schema.rb` | prints no lines |
| nojx present | `test -x node_modules/.bin/nojx` | exit 0 |

## 4. Steps

### Step 1 — Check fields and product transitions

**Covers:** AC3, AC4
**Files:**
- create `db/migrate/<timestamp>_add_check_fields_to_products.rb`
- edit `app/models/product.rb` — add `checkable`, the `status` validation,
  `record_success!`, `record_failure!`, and change `pending?`
- edit `test/models/product_test.rb` — add the 002 tests

**Do:**
1. Create the migration with these exact contents:

```ruby
class AddCheckFieldsToProducts < ActiveRecord::Migration[8.1]
  def change
    add_column :products, :status, :string, null: false, default: "active"
    add_column :products, :last_checked_at, :datetime, null: true
    add_column :products, :last_scrape_failed_at, :datetime, null: true
    add_column :products, :last_scrape_error, :string, null: true
    add_index :products, :status
  end
end
```

2. In `app/models/product.rb`:
   - add `scope :checkable, -> { where(status: "active").order(id: :asc) }`
     next to `ordered`;
   - add
     `validates :status, presence: true, inclusion: { in: [ "active", "paused" ] }`;
   - add `record_success!(at: Time.current)` as at `HEAD`: `update!(last_checked_at: at, last_scrape_failed_at: nil, last_scrape_error: nil)` then `true`;
   - add `record_failure!(message:, at: Time.current)` as at `HEAD`:
     `update!(last_checked_at: at, last_scrape_failed_at: at, last_scrape_error: message.to_s.truncate(255))` then `true`;
   - replace `pending?` with
     `last_checked_at.nil? && price_observations.empty?`.
3. Add these tests to `test/models/product_test.rb`:
   `"status defaults to active on create"` (`assert_equal "active", product.status`),
   `"checkable excludes paused products"` (creates one active and one paused,
   asserts `Product.checkable` is a relation, includes the active, excludes the
   paused),
   `"record_failure sets failure marker without observation"` (uses
   `current_time_usec`, asserts no `PriceObservation` difference and the three
   product columns),
   `"record_success clears failure marker"` (records a failure first, then
   asserts `last_scrape_failed_at` and `last_scrape_error` are nil),
   `"pending? is false once a failed check is recorded"`.

**Validate:** `bin/rails db:migrate && bin/rails db:test:prepare && bin/rails test test/models/product_test.rb`

**Expect:** the migration prints four `add_column` lines and one
`add_index`; the run reads `12 runs, 0 failures, 0 errors`.

**If it fails:** a `NOT NULL` failure on `status` means the default was
written as `default: nil`; keep `default: "active"`.

### Step 2 — Shared price parser

**Covers:** AC1
**Files:**
- create `app/services/prices/parse_price.rb`
- create `test/services/prices/parse_price_test.rb`

**Do:**
1. Create the parser exactly as at `HEAD`:

```ruby
class Prices::ParsePrice
  def self.call(text:)
    digits = text.to_s.gsub(/[[:alpha:]\s$]/, "").delete(",")
    match = digits.match(/\A(\d+)(?:\.(\d{2}))?\z/)
    return nil unless match

    match[1].to_i * 100 + match[2].to_i
  end
end
```

2. Create `test/services/prices/parse_price_test.rb` with three tests:
   `"parses MX peso text to cents"` (`"$1,234.56"` and `"MX$1,234.56"` both
   `123_456`), `"returns nil for unparseable price text"` (`"no disponible"`),
   `"returns nil for blank price text"` (`nil` and `""`).

**Validate:** `bin/rails test test/services/prices/parse_price_test.rb`

**Expect:** `3 runs, 0 failures, 0 errors`.

**If it fails:** `"$1,234.56"` parsing to nil means the regex lost the `\A`/
`\z` anchors; without them the trailing `?` from a URL is accepted as text.

### Step 3 — One re-check

**Covers:** AC1, AC3
**Files:**
- create `app/services/prices/recheck.rb`
- edit `test/support/bin/fake_nojx` — add the `B0CAPTCHA` and `B0BADPRICE`
  scenarios
- create `test/services/prices/recheck_test.rb`

**Do:**
1. Create `Prices::Recheck` with `SPEC_PATH =
   Rails.root.join("config/nojx/amazon_mx_product.json")`, `self.call(product:)`,
   `self.broadcast_update(product)` calling `product.broadcast_replace_to(
   "products")` and `product.broadcast_refresh`, `initialize` raising
   `ArgumentError` for nil, and `call` exactly as at `HEAD`: scrape once; on
   nil data call `record_failure!(message: "Scrape failed: the product page
   could not be read.")`, broadcast and return nil; on unparseable price call
   `record_failure!(message: "Scrape failed: the price could not be read.")`,
   broadcast and return nil; otherwise in one transaction record the reading
   through `PriceObservation.record_reading(product:, price_cents:, currency:
   "MXN", observed_at: Time.current.utc)` — 006 replaces the direct
   `price_observations.create!` with this call and owns the run rule; 002
   owns the transaction and the rest of the check — refresh
   title and image when present, `record_success!`, and, when
   `target_hit_by?` and no unread alert exists, create the alert carrying the
   triggering price and a snapshot of the target. The branch calls 003's
   `target_hit_by?` and `has_unread_alert?`; those methods exist in the
   checkout this record describes. Then broadcast and return the
   observation.
2. Add to `test/support/bin/fake_nojx` the `*B0CAPTCHA*` scenario
   (`{"title": "Robot Check", "price": null, "image": null}`) and the
   `*B0BADPRICE*` scenario
   (`{"title": "Cafetera espresso", "price": "no disponible", "image": "..."}`).
3. Create `test/services/prices/recheck_test.rb` with the 002 tests:
   `"appends an observation and clears failure on success"`,
   `"refreshes title and image from the page"`,
   `"records failure and appends nothing when scrape returns nil"`,
   `"records failure and appends nothing on unparseable price"`,
   `"treats captcha page with no price as failure not a price"`,
   `"broadcasts a replace of the product card to the products stream on
   success"`, `"broadcasts a refresh of the product show page on success"`,
   `"broadcasts the failure on the products and product streams"`. Each sets
   `Nojx::Client.default_bin` to the fake in `setup` and resets it in
   `teardown`.

**Validate:** `bin/rails test test/services/prices/recheck_test.rb`

**Expect:** `8 runs, 0 failures, 0 errors`.

**If it fails:** `NoMethodError: target_hit_by?` means the checkout is not at
the commit this record describes (`ecc75a2`); stop and report.

### Step 4 — The scheduled sweep

**Covers:** AC1, AC3, AC4
**Files:**
- create `app/jobs/prices/check_job.rb`
- edit `config/recurring.yml`
- create `test/jobs/prices/check_job_test.rb`

**Do:**
1. Create `Prices::CheckJob` exactly as at `HEAD`: `SLEEP_BETWEEN_SCRAPES = 5`,
   `perform` takes `Product.checkable.to_a`, calls `Prices::Recheck.call(
   product:)` per product, re-raises `Errno::ENOENT`, rescues
   `StandardError` into `product.record_failure!(message: "Check failed:
   #{e.message}")` plus `Prices::Recheck.broadcast_update(product)`, and sleeps
   between products except after the last.
2. Add to `config/recurring.yml` under `production`:

```yaml
  prices_check:
    class: Prices::CheckJob
    queue: background
    schedule: every hour at minute 7
```

3. Create `test/jobs/prices/check_job_test.rb` with four tests:
   `"sweep appends one observation per checkable product"`,
   `"sweep skips paused products"`,
   `"sweep records failure and continues past a failing product"`,
   `"second sweep run is safe and updates last_checked_at"`. `setup` sets
   `Nojx::Client.default_bin` to the fake and `Prices::CheckJob::
   SLEEP_BETWEEN_SCRAPES` to `0`; `teardown` restores both.

**Validate:** `bin/rails test test/jobs/prices/check_job_test.rb`

**Expect:** `4 runs, 0 failures, 0 errors`, finishing in under 5 seconds.

**If it fails:** the run takes ~15 seconds per test, the sleep constant was
not zeroed; restore it in `teardown` too, so later tests are not paced.

### Step 5 — Product page and history

**Covers:** AC2, AC3
**Files:**
- edit `config/routes.rb` — add `:show`
- edit `app/controllers/products_controller.rb` — add `show` and
  `set_product`
- create `app/views/products/show.html.erb`
- edit `app/views/products/_product.html.erb` — add the failure note
- create `test/integration/products_show_test.rb`

**Do:**
1. Add `:show` to the `resources :products` list and a `before_action
   :set_product, only: [ :show ]`.
2. Add `show` as at `HEAD`: `@observations =
   @product.price_observations.chronological`; before pagination lands, the
   view iterates `@observations` directly.
3. Create `show.html.erb` with these stable contracts: `content_for :title,
   @product.title`; `turbo_stream_from @product`; a back link; an `h1` with
   the title; the thumbnail and `_price` with `price_class: "text-2xl
   font-bold text-ink"`; when `last_scrape_error` is present a
   `div[role=alert]` with `Last check failed`, the message and
   `Last checked: <local_time_tag(@product.last_checked_at)> — keeping the
   last known price.`; the amazon link; and a `Price history` section that
   renders the empty state or an `ol#price-history` with one `li` per
   observation showing `format_money(observation.price_cents,
   observation.currency)` and `local_time_tag(observation.observed_at)`.
   `local_time_tag` was added on 2026-12-07 (commit `7a519eb`): it emits a
   `<time datetime="…Z">` whose UTC text is the no-JavaScript fallback, and
   the Stimulus `local-time` controller rewrites it in the viewer's timezone.
4. In `_product.html.erb` add, after `_price`:

```erb
      <% if !product.pending? && product.current_observation.nil? && product.last_scrape_error.present? %>
        <p role="alert" class="text-sm text-danger">Couldn't read this page yet — Dip retries it on every scheduled check.</p>
      <% end %>
```

5. Create `test/integration/products_show_test.rb` with the 002 tests:
   `"GET /products/:id renders the product with its price history"`,
   `"GET /products/:id subscribes the page to the product stream"`,
   `"GET /products/:id shows current price, change and timestamped values"`,
   `"GET /products/:id shows failure notice when last scrape failed"`,
   `"GET /products/:id returns 404 for unknown id"`.

**Validate:** `bin/rails test test/integration/products_show_test.rb`

**Expect:** `5 runs, 0 failures, 0 errors`.

**If it fails:** a 404 from `set_product` means the fixture id is not the one
the route resolved; use `products(:checkable_watch)` in the URL helper.

### Step 6 — Price chart

**Covers:** AC2
**Files:**
- create `app/helpers/price_chart_helper.rb`
- create `app/views/products/_price_chart.html.erb`
- edit `app/views/products/show.html.erb` — render the chart above the history
  rows
- create `test/helpers/price_chart_helper_test.rb`
- edit `test/integration/products_show_test.rb` — add the chart tests

**Do:**
1. Create `PriceChartHelper` exactly as at `HEAD`: the geometry constants
   (`WIDTH = 720`, `HEIGHT = 300`, `PAD_LEFT = 96`, `PAD_RIGHT = 16`,
   `PAD_TOP = 16`, `PAD_BOTTOM = 44`), `price_chart(observations:,
   target_cents: nil, currency: nil, target_currency: "MXN")` returning nil
   for an empty list, and the private `y_domain`, `x_positions`,
   `x_axis_ticks`, `chart_time_label`, `y_axis_ticks`, `nice_step`,
   `chart_summary` helpers. Since commit `7a519eb` (2026-12-07) every
   x-axis tick also carries `utc` (ISO 8601) and `format` (`short` or
   `short-seconds`), and every point carries `utc` and `prefix` (the money
   string), so the chart can re-render in the viewer's timezone. The
   `aria_label` summary stays server-rendered UTC.
2. Create `_price_chart.html.erb` rendering a `figure#price-chart` with an
   `svg[role=img]` carrying the helper's `aria_label`, grid lines and money
   labels, a time axis, an optional dashed target line labelled
   `Target <money>`, a `polyline` for the series and one labelled dot per
   reading, with a ring on readings at or below the target. Each x-axis
   `<text>` and each point `<title>` carries
   `data-controller="local-time"` plus `data-local-time-utc-value` and
   `data-local-time-format-value`; a point `<title>` also carries
   `data-local-time-prefix-value`.
3. In `show.html.erb`, inside the history section and only when
   `@observations.any?`, render
   `render "products/price_chart", product: @product, observations: @observations`
   before `ol#price-history`. `_price_chart` resolves the target as
   `@product.target_price_cents || @product.alerts.maximum(:target_cents)`
   and passes `nil` to the helper when neither exists.
4. Create `test/helpers/price_chart_helper_test.rb` with the tests
   `"returns nil without observations"`, `"spans the plot from the first to
   the last observation"`, `"summarizes the series in the aria label"`,
   `"keeps the target line inside the plot domain"`, `"marks readings at or
   below the target as hits"`, `"centers a single reading with one time
   tick"`, `"spreads identical timestamps evenly across the plot"`,
   `"labels ticks with seconds when the span is under five minutes"`,
   `"labels the axis in the requested currency"`, `"carries the UTC instant
   and the price prefix on every reading's tooltip"`.
5. Add to `test/integration/products_show_test.rb` the chart tests
   `"GET /products/:id renders the price chart with a dot per reading"`,
   `"GET /products/:id draws the target line for a product with a target"`,
   `"GET /products/:id draws the target line from an alert after the target
   was cleared"`, `"GET /products/:id marks readings at or below the target"`,
   `"GET /products/:id shows the chart without a target line when no target
   is set"`, `"GET /products/:id omits the chart while there are no readings"`,
   `"GET /products/:id hands the browser the UTC instants to render in local
   time"`, `"GET /products/:id hands the browser the chart's UTC instants to
   render in local time"`. The target-line tests read
   `products.target_price_cents`, which 003 owns; the column exists in the
   checkout this record describes.

**Validate:** `bin/rails test test/helpers/price_chart_helper_test.rb test/integration/products_show_test.rb`

**Expect:** `10 runs` and `13 runs`, both `0 failures, 0 errors`.

**If it fails:** a `ZeroDivisionError` means the flat-domain guard (`range
.zero?`) was dropped; restore the 5% padding branch.

### Step 7 — History pagination

**Covers:** AC2
**Files:**
- edit `app/controllers/products_controller.rb` — add `@pagy,
  @page_observations`
- edit `app/views/products/show.html.erb` — iterate `@page_observations` and
  render the nav

**Do:**
1. Change `show` to:

```ruby
  def show
    @observations = @product.price_observations.chronological
    @pagy, @page_observations = pagy(:offset, @observations)
  end
```

2. In `show.html.erb` iterate `@page_observations` for the history rows and
   render `<%== @pagy.series_nav %>` after `ol#price-history`. Keep the chart
   on `@observations` so it draws every reading.

**Validate:** `bin/rails test test/integration/products_show_test.rb`

**Expect:** `14 runs, 0 failures, 0 errors`, including
`"GET /products/:id shows one page of 20 readings with a nav while the chart
keeps every reading"`.

**If it fails:** the chart draws 20 points instead of every reading means
`_price_chart` was passed `@page_observations`; pass `@observations`.

### Step 8 — Gate and architecture

**Covers:** docs
**Files:**
- edit `.opencode/docs/architecture.md` — confirm §1, §2 and §3

**Do:**
1. Confirm the §1 row `Price history and scheduled checks` reads `built`.
2. Confirm §2 lists `config/recurring.yml` as the schedule home and §3 lists
   `Prices::ParsePrice`, `Prices::Recheck` and `Prices::CheckJob`.

**Validate:** `grep -n "Price history and scheduled checks" .opencode/docs/architecture.md`

**Expect:** one line prints and ends with `| built |`.

**If it fails:** write the row exactly as quoted with `built`.

## 5. Final validation

| # | Command | Expect |
| --- | --- | --- |
| 1 | `bin/rubocop` | exit 0 |
| 2 | `bin/rails test` | exit 0, `0 failures, 0 errors` |
| 3 | `bin/ci` | exit 0 |
| 4 | `ruby -ryaml -e 'puts YAML.load_file("config/recurring.yml")["production"]["prices_check"].inspect'` | prints `class: Prices::CheckJob` and `schedule: every hour at minute 7` |
| 5 | `grep -rn "sleep 5" app/jobs` | prints one line in `check_job.rb` |

Acceptance criteria.

| AC | Proven by | Command | Expect |
| --- | --- | --- | --- |
| AC1 | sweep appends one observation per active product | `bin/rails test test/jobs/prices/check_job_test.rb test/services/prices/recheck_test.rb` | all pass |
| AC2 | product page shows timestamped history and the chart | `bin/rails test test/integration/products_show_test.rb` | all pass |
| AC3 | failure recorded, last price kept, sweep continues | `bin/rails test test/services/prices/recheck_test.rb test/jobs/prices/check_job_test.rb` | all pass |
| AC4 | paused products are skipped | `bin/rails test test/jobs/prices/check_job_test.rb` | all pass |
