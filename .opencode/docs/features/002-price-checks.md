# Feature: Price checks

**Status:** done
**Author:** plan agent, approved by {{user}}
**Date:** 2026-11-25
**Architecture version:** commit `e34a3d3` of `.opencode/docs/architecture.md`

---

## 1. Product requirements (PRD)

### 1.1 Problem

Anyone who can reach Dip and shops on amazon.com.mx re-checks product pages by hand, missing price drops between visits and losing time to repeated manual checks. When a price moves there is no timestamped record of what it was, so whether today's price is actually good is a guess.

### 1.2 Users and roles

- **User** — anyone who can reach Dip; views a product's price history. The checks themselves run unattended.
- **Unauthenticated visitor** — everyone: Dip has no sign-in, so this is the normal case, not a restriction.
- **Outsider** — no boundary beyond the network; anyone who can reach the deployed instance reads the price history too. History is public read.
- **Ordinary member / owner** — not applicable: there are no accounts.

### 1.3 User stories

- As a user, I want to see a product's price history so I can judge whether today's price is actually good.

### 1.4 Acceptance criteria

1. Given a tracked product, when a scheduled check runs, then a new timestamped price observation is appended to its history and the current price reflects the latest observation. [AC1]
2. Given a product's page is opened, then its price history is visible as timestamped values. [AC2]
3. Given a scrape fails (unreachable page, changed markup, or captcha/robot-check page yielding no price), when a check runs, then the last known price stays current, the failure is recorded on the product, and checking continues on the next schedule. [AC3]
4. Given a paused product, when the sweep runs, then it is not checked. [AC4]

### 1.5 Out of scope

- Target prices and alerts (`003-target-alerts`): 002 records observations only; 003 decides alerts.
- Edit, pause, resume, and remove UI (`004-manage-tracking`): 002 creates the `status` column and honors it in the sweep; 004 builds the management UI on top.
- Charts: the criterion is "visible as timestamped values" — chart components are a later concern.
- Historical backfill, price prediction, currency conversion.
- Checking anything other than the product's own amazon.com.mx URL (no cross-shop).

### 1.6 Open questions resolved

| # | Question | Answer |
| --- | --- | --- |
| Q1 | Who has the problem 002 solves and what does it cost them? Outline intent: anyone who can reach Dip re-checks amazon.com.mx pages by hand, with no price history to judge if today's price is good. | Missed drops focus |
| Q2 | Who touches 002 and what may each do? Outline says: User views history (checks run unattended), unauthenticated visitor = everyone, outsider sees history too, member/owner N/A (no accounts). Keep this for §1.2? | History is public read |
| Q3 | Keep the outline's single story for §1.3 (see price history to judge if today's price is good), or add failure-visibility / pause-honoring stories? | Keep single story |
| Q4 | Accept these 4 observable AC for §1.4? AC1 check appends timestamped observation; AC2 history visible as timestamped values; AC3 failure keeps last price + records failure + continues; AC4 paused products skipped. | Accept all 4 AC |
| Q5 | Keep this out of scope for §1.5? 003 targets/alerts, 004 edit/pause/remove, charts (values only), no backfill/prediction/conversion, no cross-shop. | Keep as written |
| Gate | Product summary — Problem: manual re-checks miss drops, no history to judge price (missed-drops focus). Roles: user reads history, checks unattended, visitor/outsider full read via network. Stories: single history story. AC: 4 accepted (append observation, visible values, failure keeps price + records + continues, paused skipped). Out of scope: 003/004, charts, backfill/prediction/conversion, cross-shop. Correct? | Confirmed, proceed |

Outline answers kept unchanged: intent (schedule re-checks, history grows), roles (User / unauthenticated visitor / outsider, no member-owner split), single candidate story (kept), candidate AC1-AC4 (kept as AC1-AC4 here), out-of-scope list (kept, with 002 recording observations only and 003 deciding alerts).
Corrected and expanded: problem wording given the missed-drops focus; outsider clarified as public history read via the network only.

---

## 2. Engineering requirements (ERD)

### 2.1 Design considered

Read before deciding: `app/controllers/home_controller.rb`, `app/controllers/inertia_controller.rb`, `config/routes.rb`, `config/recurring.yml`, `app/frontend/entrypoints/inertia.jsx`, `app/frontend/pages/home/index.jsx`, `test/integration/root_test.rb`, `test/test_helper.rb`, `app/models/application_record.rb`, `app/jobs/application_job.rb`, `package.json`. Conventions seen: one resource per controller rendering `render inertia:` with a plain hash; `test/integration/root_test.rb` asserts via `inertia.component` and `inertia.props`; `inertia.jsx` keeps a manual `pages` registry keyed by `controller/action`; no services, no models, no fixtures, no migrations exist yet (001 is a draft, not built truth); `config/recurring.yml` currently carries only the production `clear_solid_queue_finished_jobs` hourly entry.

Also read: `000-project-setup.md` §2.10 (Docker runtime ships node plus `/opt/puppeteer-cache` owned by `rails:rails`) and §2.11 (the `nojx` package set, invoked as `node_modules/.bin/nojx`); `001-track-products.md` §§2.2-2.4 and §§2.10-2.11 (the `Product` plus first-`PriceObservation` shape, the `Products::Create` orchestration, the `Nojx::Client` wrapper with injectable `bin:`, the selector spec at `config/nojx/amazon_mx_product.json`, and the fake-binary stubbing pattern at `test/support/bin/fake_nojx`).

**Check owner.** Option A: `Prices::Recheck` service coordinates load plus scrape plus record; `Prices::CheckJob` stays thin (`find_by` style guard per product, calls the service, holds no logic). Option B: all scrape-and-record logic inside `Prices::CheckJob`. Chosen: A, because `architecture.md §4` assigns multi-source orchestration spanning several models and an external source to `app/services/`, and `architecture.md §5.5` pulls complexity downward out of callers. Consistent with 001 `Products::Create`. Records user decision E1 (Service + thin job).

**Sweep shape.** Option A: single sweep `Prices::CheckJob.perform` with no arguments loops `Product.checkable` sequentially in-process. Option B: fan-out with one `CheckJob.perform(product_id)` per product plus a scheduler. Chosen: A, because one schedule gives trivial pacing control (a single sleep between scrapes), matches the outline's "one scheduled sweep over due products", and keeps release-one failure semantics in one place (per-product rescue). Records user decision E2 (Single sweep loop).

**Cadence and pacing.** Option A: every hour at minute 7 with a 5-second sleep between scrapes. Option B: every 6 hours with no pacing. Chosen: A, because hourly is the interview proposal, minute 7 avoids the existing `:12` production entry, and the sleep keeps a chatty scraper from hammering amazon.com.mx. Records user decision E3 (Hourly + sleep).

**Failure recording.** Option A: `products.last_checked_at` plus `last_scrape_failed_at` plus `last_scrape_error` columns; no failed-observation rows. Option B: failed `PriceObservation` rows with null price plus error. Chosen: A, because the outline wording is product-level state, 001 validations require `price_cents` greater than 0 (a null-price row would break the invariant), and history stays purely successful readings. Records user decision E4 (Product error columns).

**Price-text parsing.** Option A: extract a shared `Prices::ParsePrice` both `Products::Create` and `Prices::Recheck` call. Option B: duplicate the normalization inside the recheck service. Chosen: A, because the rule is independently reusable and testable and `architecture.md §5.2` plus `§5.6` prefer one general-purpose unit over two caller-named copies. Records user decision E5 (Shared parser).

**History surface.** Option A: new `GET /products/:id` show page (`products/show`) with timestamped values. Option B: history expands inline on `/products` with no new route. Chosen: A, because 001 reserves the product page to 002, one resource per controller keeps the HTTP boundary thin, and AC2 names "a product's page". Records user decision E6 (New show page).

**Paused ownership.** Option A: 002 migrates `status` (`active` | `paused`, default `active`) plus a `checkable` scope; 004 builds pause/resume/remove UI on top. Option B: 002 checks everything and AC4 is tested in 004. Chosen: A, because AC4 is accepted in this feature and the testing contract requires every AC referenced by a passing test in the same feature. This deliberately diverges from the `001-track-products.md` §2.3 note that assigned `status` to 004; 001 is still a draft and is amended here without a code change. Records user decision E7 (002 creates status).

**Single-product failure.** Option A: record the failure on that product and continue to the next; the next schedule retries. Option B: abort the whole sweep and let Solid Queue retry everything. Chosen: A, because one unreachable page must never block the rest of the sweep and per-product rescue makes the sweep's idempotency trivially observable. A captcha or robot-check page yields no price and is therefore a failed check, never a recorded price. Records user decision E8 (Record and continue).

Drifts read in `000-project-setup.md` §8 (D1-D10) and guarded here: no verbatim Ruby carries a trailing comma (D7); `yarn build` plus `yarn build:css` run before any test asserting built assets (D10); no Vite files, tags, or config return (D9); every touched file is listed so no collateral edit hides (D5); package set stays exactly the 000 set with `nojx` invoked as `node_modules/.bin/nojx` (D4, D2, D3); theme tokens stay in `@theme static` with token classes only (D6); `bin/setup` and CI build lines are not re-broken (D10); lint-clean comments only (D8).

### 2.2 Domain changes

001 builds first and owns the base tables. 002 modifies `Product` and reuses `PriceObservation` unchanged.

```
Product (modified by 002; base shape from 001-track-products.md §2.2)
  title : string, not null (unchanged from 001)
  source_url : string, not null, unique stored normalized (unchanged from 001)
  image_url : string, null allowed (unchanged from 001)
  status : string, not null, default "active" (new in 002; owned here per E7)
  last_checked_at : datetime, null allowed (new in 002)
  last_scrape_failed_at : datetime, null allowed (new in 002)
  last_scrape_error : string, null allowed (new in 002)
  validation: status presence plus inclusion in ["active", "paused"]
  scope: ordered -> order(created_at: :desc, id: :desc) (unchanged from 001)
  scope: checkable -> where(status: "active").order(id: :asc) (new in 002; the sweep iterates this)
  has_many :price_observations, dependent: :destroy (unchanged from 001)
```

```
Product.checkable -> ActiveRecord::Relation
  Returns products with status active ordered by id ascending. Returns an empty relation when none exists. Raises nothing.
```

```
Product#record_success!(at: Time) -> true
  Sets last_checked_at to at, clears last_scrape_failed_at and last_scrape_error. Returns true. Raises ActiveRecord::RecordInvalid on validation failure (programmer error; validations pass here by construction).
```

```
Product#record_failure!(message: String, at: Time) -> true
  Sets last_checked_at to at, last_scrape_failed_at to at, last_scrape_error to message truncated to 255 characters. Creates no observation. Returns true. Raises ActiveRecord::RecordInvalid on validation failure (programmer error).
```

```
PriceObservation (existing from 001; unchanged by 002)
  product_id : integer, not null, foreign key
  price_cents : integer, not null
  currency : string, not null, default "MXN"
  observed_at : datetime, not null (UTC)
  scope: chronological -> order(observed_at: :asc, id: :asc) (relation)
  belongs_to :product
```

Money is integer minor units plus currency; no floats. Times are UTC. Uniqueness is a database unique index plus a model validation. Foreign key enforced with `dependent: :destroy`.

### 2.3 Data and migrations

001's migration runs first and creates `products` plus `price_observations` exactly as `001-track-products.md` §2.3 writes them. One 002 migration follows in order. Exact file name takes its timestamp from the builder run; columns and indexes are exact.

```
db/migrate/XXXXXXXXXXXXXX_add_check_fields_to_products.rb
  add_column :products, :status, :string, null: false, default: "active"
  add_column :products, :last_checked_at, :datetime, null: true
  add_column :products, :last_scrape_failed_at, :datetime, null: true
  add_column :products, :last_scrape_error, :string, null: true
  add_index :products, :status
```

Existing rows backfill to `status` `"active"` via the column default. No change to `price_observations`. No change to `db/cache_schema.rb`, `db/queue_schema.rb`, or `db/cable_schema.rb`. `db/schema.rb` gains exactly these four columns.

### 2.4 Services, jobs and side effects

```
app/services/nojx/client.rb (existing from 001; reused unchanged)
  Nojx::Client.call(url:, spec_path:, bin: "node_modules/.bin/nojx") -> Hash | nil
    Runs bin with url plus --scrape-file spec_path, parses stdout as JSON, returns the Hash. Returns nil when the CLI exits non-zero, stdout is not JSON, the binary is missing, or the spec yields no price. Raises Errno::ENOENT only when spec_path does not exist (programmer error). No domain logic. Idempotent and side-effect free beyond spawning the scraper.
```

```
app/services/prices/parse_price.rb (new)
  Prices::ParsePrice.call(text:) -> Integer | nil
    Strips currency words and symbols and whitespace, removes thousands commas, requires digits with an optional two-digit decimal fraction, converts to integer cents (pesos * 100 + centavos). Returns nil when text is nil, blank, or unparseable. Raises nothing. Idempotent and side-effect free. This is the exact 001 §2.4 rule extracted so every scrape shares one implementation (E5); 001's builder-pointed rule moves here verbatim. Since 001's D6 (2026-12-04) its only caller is `Prices::Recheck` — the add flow no longer parses a price in the request, it defers to the same recheck.
```

```
app/services/prices/recheck.rb (new)
  Prices::Recheck.call(product:) -> PriceObservation | nil
    Runs Nojx::Client with config/nojx/amazon_mx_product.json for product.source_url, normalizes the price text via Prices::ParsePrice, refreshes product.title and product.image_url from the page when it yields them (this is what replaces the placeholder title a product is created with — 001 D6), creates one PriceObservation (price_cents plus MXN plus observed_at Time.current.utc) and calls product.record_success! on success. On any scrape or parse failure calls product.record_failure! and returns nil with nothing else saved. Skips nothing itself; the caller iterates Product.checkable. Retried safely: each call appends at most one observation and never raises on scrape failure. Raises ArgumentError only when product is nil (programmer error) and Errno::ENOENT only when the spec file is missing (programmer error).
```

```
app/jobs/prices/check_job.rb (new)
  Prices::CheckJob#perform -> void
    Loops Product.checkable (ordered by id ascending), calls Prices::Recheck once per product, sleeps 5 seconds between scrapes except after the last product, rescues per-product StandardError into product.record_failure! and continues. Returns void. Retried safely: re-running appends at most one new observation per checkable product and never duplicates failure markers. Raises nothing on scrape failure; raises only on programmer error (missing spec file).
```

No other jobs in 002. The sweep is the only scheduled unit. (001's add flow
later gained `Products::FetchJob` — 001 D6 — which is enqueued per add, never
scheduled, so `config/recurring.yml` still holds only `prices_check`.)

### 2.5 Routes

```
config/routes.rb   GET /products/:id
  Renders products/show. No authorization. Success: 200 with Inertia payload. Failure: 404 when the id names no product.
```

Existing `GET /` (`home#index`), `GET /up`, and 001's `GET /products` plus `POST /products` unchanged. No other routes.

Entry files that ship with the route: the loading, error, and not-found states live in the page component below; no separate error page file. The 404 for an unknown id is the Rails default record-not-found response rendered through the controller's `ActiveRecord::RecordNotFound` rescue to a 404 Inertia visit.

### 2.6 Authorization and ownership

None — no authorization exists. Dip has no accounts and no sign-in (user decision, 2026-11-24). Every visitor can read histories and the schedule runs unattended. The only boundary is the network.

### 2.7 HTTP boundary

```
ProductsController   GET /products/:id
  load: Product.includes(:price_observations).find(params[:id]) -> authorize: none -> success: render inertia: products/show, props { product: { id, title, image_url, source_url, status, price_cents, currency, change_cents, observations_count, last_checked_at, last_scrape_failed_at, last_scrape_error }, observations: [{ price_cents, currency, observed_at }] } / failure: 404 when not found
```

Controller file: `app/controllers/products_controller.rb` (existing from 001; 002 adds the `show` action). Strong parameters unchanged from 001. Decisions (scraping, cents math, failure recording) live in `Prices::Recheck` plus `Prices::ParsePrice` plus `Product`; the controller only loads and renders. Index behavior from 001 is unchanged.

### 2.8 Views and components

```
app/frontend/entrypoints/inertia.jsx (modified)
  Adds import ProductsShow from ../pages/products/show.jsx and registry entry products/show alongside home/index and 001 products/index. No other change. Manual registry rule kept (esbuild has no import.meta.glob).
```

```
app/frontend/pages/products/show.jsx (new)
  Component name products/show. Default export function ProductsShow({ product, observations }). Structure: main with back link to /products, h1 product title, source link to amazon URL, current price formatted MXN, change badge ($0.00 neutral when observations_count < 2), failure notice block when product.last_scrape_error is present (last checked time plus error text, never raw HTML), ordered list of timestamped observation values (price plus observed_at UTC). States: success (history rows), empty (observations is [] shows explicit empty copy), error (failure notice block plus last known price, never a broken image; img alt set to product title when image_url present else styled empty block), loading (no async fetch; Inertia visit transition only). Styling uses token classes text-ink, bg-surface, bg-accent, text-danger only; no hex literals. Every input has a label (this page has no inputs); product image carries alt set to the title; contrast meets WCAG AA.
```

No shared primitives in `app/frontend/components/`: markup repeats nowhere yet, so page-local JSX stays in the page file per `architecture.md §4`.

### 2.9 Client-side behavior

None. The show page is server-rendered data over Inertia with no forms, no polling, and no timers; the schedule runs on the server through Solid Queue. Apart from the Inertia bootstrap itself, there is no unit of client behavior.

### 2.10 External dependencies

```
nojx (npm package nojx, Puppeteer-based, invoked as node_modules/.bin/nojx)
  contract: nojx <url> --scrape-file config/nojx/amazon_mx_product.json prints one JSON object to stdout and suppresses HTML, where the spec is { title: { css: #productTitle, type: value, value: text }, price: { css: .a-price .a-offscreen, type: value, value: text }, image: { css: #landingImage, type: value, value: attr:src } }; missing single values come back null. Expected price text looks like $1,234.56 or MX$1,234.56 and is normalized per §2.4 to integer cents plus MXN.
  failures: non-zero exit, Error: on stderr, unparseable stdout, null title or null price, unparseable price text, and captcha or robot-check pages yielding no price each become a recorded product failure with last known price unchanged and no observation appended (AC3); a captcha page is therefore a failed check, never a recorded price. A single product failure never aborts the sweep (E8); the next hourly schedule retries.
  owned by: app/services/nojx/client.rb (built in 001, reused unchanged here)
  runtime: Puppeteer browser via PUPPETEER_CACHE_DIR=/opt/puppeteer-cache in Docker (000 §2.10); unchanged here. No explicit scrape timeout is configured; a hung CLI blocks its sweep slot until Solid Queue's execution timeout, and the next schedule retries.
```

The selector spec file itself is owned by 001; 002 adjusts no selectors. Amazon markup changes surface as null price (failure), never as a silently wrong price.

### 2.11 Configuration

- `config/recurring.yml` gains the first product schedule (exact block):

```
production:
  clear_solid_queue_finished_jobs:
    command: "SolidQueue::Job.clear_finished_in_batches(sleep_between_batches: 0.3)"
    schedule: every hour at minute 12
  prices_check:
    class: Prices::CheckJob
    queue: background
    schedule: every hour at minute 7
```

Absent: without this block no sweep runs; `Prices::CheckJob` still runs on demand via `bin/rails console` (`Prices::CheckJob.perform_now`). The minute-7 choice avoids the existing minute-12 entry.

- Pacing constant: 5-second sleep between scrapes inside `Prices::CheckJob#perform`, hardcoded as `SLEEP_BETWEEN_SCRAPES = 5`. Absent or zero: Amazon sees back-to-back scrapes and may throttle or serve captcha pages, which §2.10 converts to failures.
- No new environment variables. No new framework flags.
- No new npm or gem packages: `nojx`, `react`, `react-dom`, `@inertiajs/react`, `tailwindcss`, `@tailwindcss/cli`, `@tailwindcss/forms`, `esbuild` already in `package.json` per 000 §2.11. A package added here would be a drift against 000 and is not needed.
- No cache invalidation.

---

## 3. Test data and fixtures

001 owns the base fixture files; 002 extends them with scenario-named rows carrying the new columns. Exact data to add:

```
test/fixtures/products.yml (append; 001 rows added_product and duplicate_target unchanged)
  checkable_watch: title Cafetera espresso, source_url https://www.amazon.com.mx/dp/B0WATCH01, image_url https://m.media-amazon.com/images/I/watch01.jpg, status active
  paused_watch: title Cafetera descontinuada, source_url https://www.amazon.com.mx/dp/B0PAUSED01, image_url https://m.media-amazon.com/images/I/paused01.jpg, status paused
  failing_watch: title Molino de cafe, source_url https://www.amazon.com.mx/dp/B0FAIL01, image_url https://m.media-amazon.com/images/I/fail01.jpg, status active
```

```
test/fixtures/price_observations.yml (append; 001 rows first_reading and only_reading unchanged)
  watch_first: product checkable_watch, price_cents 349900, currency MXN, observed_at 2026-11-25 09:00:00 UTC
  watch_second: product checkable_watch, price_cents 329900, currency MXN, observed_at 2026-11-25 10:00:00 UTC
  paused_only: product paused_watch, price_cents 199900, currency MXN, observed_at 2026-11-25 10:00:00 UTC
  failing_only: product failing_watch, price_cents 159900, currency MXN, observed_at 2026-11-25 10:00:00 UTC
```

Names describe scenarios (`checkable_watch`, `paused_watch`, `failing_watch`). No user fixtures: there are no accounts. The fake `nojx` executable at `test/support/bin/fake_nojx` (introduced by 001) is reused by pointing `Nojx::Client` at it via `bin:` in tests only; production default stays `node_modules/.bin/nojx`.

---

## 4. Tests

Minitest via `bin/rails test`. Builders write exactly these tests in this order. Inertia assertions use `inertia.component`, `inertia.props`, `inertia.flash`.

```
test/models/product_test.rb (append to the 001 file; names do not collide with 001 tests)
  test "status defaults to active on create"   [AC4]
  test "checkable excludes paused products"   [AC4]
  test "record_failure sets failure marker without observation"   [AC3]
  test "record_success clears failure marker"   [AC3]

test/services/prices/parse_price_test.rb
  test "parses MX peso text to cents"   [AC1]
  test "returns nil for unparseable price text"   [AC3]
  test "returns nil for blank price text"   [AC3]

test/services/prices/recheck_test.rb
  test "appends an observation and clears failure on success"   [AC1]
  test "records failure and appends nothing when scrape returns nil"   [AC3]
  test "records failure and appends nothing on unparseable price"   [AC3]
  test "treats captcha page with no price as failure not a price"   [AC3]

test/jobs/prices/check_job_test.rb
  test "sweep appends one observation per checkable product"   [AC1]
  test "sweep skips paused products"   [AC4]
  test "sweep records failure and continues past a failing product"   [AC3]
  test "second sweep run is safe and updates last_checked_at"   [AC1]

test/integration/products_show_test.rb
  test "GET /products/:id renders products/show with observations prop"   [AC2]
  test "GET /products/:id shows current price plus timestamped values"   [AC1]
  test "GET /products/:id shows failure notice when last scrape failed"   [AC3]
  test "GET /products/:id returns 404 for unknown id"   [AC2]
```

The fake `nojx` executable used by the service and job tests lives at `test/support/bin/fake_nojx` (built by 001; reused here) and is passed as `bin:` in tests only.

---

## 5. Build order

Builds on 001 built truth: 001's migration, models, `Nojx::Client`, selector spec, `ProductsController` index/create, and fake binary exist before step 1. Verify commands come from `architecture.md §2`.

1. Prerequisite gate: confirm 001 built (`ls app/models/product.rb app/services/nojx/client.rb config/nojx/amazon_mx_product.json test/support/bin/fake_nojx`) -> `bin/rails test test/services/products/create_test.rb` exits zero
2. Migration plus model changes: write the §2.3 migration and extend `app/models/product.rb` to the §2.2 declarations (status plus checkable plus record_success plus record_failure) -> `bin/rails db:migrate && bin/rails db:test:prepare && bin/rails test test/models/product_test.rb`
3. Shared parser: write `app/services/prices/parse_price.rb` to §2.4 and point `Products::Create` price normalization at it with no behavior change -> `bin/rails test test/services/prices/parse_price_test.rb`
4. Recheck service plus job: write `app/services/prices/recheck.rb` plus `app/jobs/prices/check_job.rb` to §2.4 -> `bin/rails test test/services/prices/recheck_test.rb && bin/rails test test/jobs/prices/check_job_test.rb`
5. Fixtures: append the §3 rows to `test/fixtures/products.yml` plus `test/fixtures/price_observations.yml` -> `bin/rails db:test:prepare && bin/rails test test/models/product_test.rb`
6. HTTP boundary: add the `show` action to `app/controllers/products_controller.rb`, add the §2.5 route, keep `GET /`, `GET /up`, `GET /products`, `POST /products` -> `bin/rails routes | grep products && bin/rails test test/integration/products_show_test.rb`
7. Frontend: write `app/frontend/pages/products/show.jsx`, extend `app/frontend/entrypoints/inertia.jsx` registry with `products/show` -> `yarn build && yarn build:css`
8. Schedule: extend `config/recurring.yml` with the exact §2.11 block -> `bin/rails runner "puts Rails.application.config.recurring.inspect"` shows the prices_check entry
9. Full gate plus docs: `bin/rails test`, `bin/rubocop`, `bin/ci`, then update `.opencode/docs/architecture.md` §1 status table (`Price history and scheduled checks` row to `built`), §3 (mark `PriceObservation` and `Prices::CheckJob` built with their real paths) -> `bin/ci` exits zero and `env RAILS_ENV=test bin/rails db:seed:replant` exits zero

---

## 6. Verification checklist

The builder ticks these in the doc before reporting done.

- [x] Every file in §2 exists at the exact path written there
- [x] Every test in §4 exists with the exact name and passes
- [x] `bin/rubocop` reports no offenses
- [x] `yarn build` exits zero
- [x] Every acceptance criterion in §1.4 is referenced by a passing test or a green §5 verify command
- [x] No authorization logic added anywhere (`grep -rn "current_user\|Current\.\|before_action :authenticate\|Pundit\|CanCan" app/controllers/ app/models/` returns nothing)
- [x] No deprecated framework API used
- [x] `architecture.md` updated if any name, table or rule changed

---

## 7. Deviations

Filled by the builder. **What** was done differently from the plan: the section and line of the plan, what it said, what was built instead. One row per deviation. Small ones count — they are the cheapest signal for the next planner. Write "None — executed verbatim" if empty.

| # | Plan section | Plan said | Built instead |
| --- | --- | --- | --- |
| D1 | §3 fixtures (lines 256–267) plus §5 step 5 | Append `watch_first` + `watch_second` for `checkable_watch` (two observations) and re-run only `test/models/product_test.rb` | 001's `test/integration/products_test.rb:21` (`"GET /products shows zero change for single observation products"`) asserted every index product has `change_cents == 0` / `observations_count == 1`, which the new fixture breaks (`Expected: 0, Actual: -20000`). Test name kept; it now asserts zero change / one observation for every product except `checkable_watch` and asserts `checkable_watch` shows `observations_count == 2`, `change_cents == -20000`. User-approved 2026-11-26. |
| D2 | §5 step 8 verify command | `bin/rails runner "puts Rails.application.config.recurring.inspect"` shows the prices_check entry | That method does not exist: Solid Queue 1.7.2 reads `config/recurring.yml` in `SolidQueue::Configuration` at scheduler boot, never populating `Rails.application.config`. Replaced (user-chosen 2026-11-27) with a plain YAML assertion that `config/recurring.yml`'s `production.prices_check` equals the exact §2.11 block; additionally confirmed out-of-band that `RAILS_ENV=production bin/rails solid_queue:check` reports the config valid and the parsed task keys include `prices_check`. |
| D3 | §3 (line 270) + §4 (line 309): fake `nojx` "(introduced by 001; reused here)" | The 001 fake binary is reused unchanged; §4 names captcha and unparseable-price tests | 001's fake only keyed `B0FAIL` (exit 1), `B0NOTJSON`, and a default success. Added two scenarios: `*B0CAPTCHA*` → JSON with `"price": null`, `*B0BADPRICE*` → nonblank unparseable price `"no disponible"` (needed by the `recheck_test` captcha and unparseable-price tests). Production default and the existing scenarios untouched. |
| D4 | §2.11 (line 244): hardcoded `SLEEP_BETWEEN_SCRAPES = 5` | The sweep sleeps 5s between scrapes, unconditionally | Job tests zero the constant in `setup` and restore it in `teardown`, so the four `check_job_test` runs don't sleep ~15s each. Production value and in-job behavior unchanged; pacing itself is not an acceptance criterion. |
| D5 | §2.2 signatures (lines 109, 114) vs §2.4 call sites (lines 162, 164) | `record_success!(at: Time)` / `record_failure!(message:, at:)`, called by `Prices::Recheck` with no arguments | Both methods take `at:` with default `Time.current`, so §2.4's zero-argument calls and §2.2's explicit-time form both hold; no caller passes anything else. |
| D6 | §2.1 (line 62) lists `inertia_controller.rb` as read-only vs §6 grep (line 338) | The §6 authorization grep must return nothing across `app/controllers/` and `app/models/` | The grep matched the 000 scaffold's commented `Current.user` example at `app/controllers/inertia_controller.rb:4`. 001's §7 D3 claimed to have removed it, but `git log -- app/controllers/inertia_controller.rb` shows the file untouched since commit `e34a3d3` — the removal never landed. Removed the one comment line (comment only, no logic), exactly as 001's approved D3 specified; grep now returns nothing. |

---

## 8. Drifts

Filled by the builder, one entry per deviation in §7. **Why** the plan and reality diverged, so the next plan does not repeat it. Each drift has a cause:

- `plan-gap` — the plan did not cover a case the code had to handle.
- `stale-context` — the plan described code or schema that had already changed.
- `convention-conflict` — the plan contradicted a rule in `architecture.md` or an existing pattern in the nearest similar file.
- `infeasible` — the plan could not pass as written (failing constraint, missing dependency, library behavior).
- `user-decision` — the user changed the requirement during the build.

```
D1
  Cause: plan-gap
  Evidence: `bin/rails test test/integration/products_test.rb` failed at
  test/integration/products_test.rb:26 with `Expected: 0 / Actual: -20000`
  right after the §3 fixtures were appended (2026-11-26).
  Why the plan missed it: §3 named the fixture rows to add and §5 step 5
  verified only `test/models/product_test.rb`; it never re-ran 001's index
  test, which asserted a fixture-global invariant (every product has exactly
  one observation) that the two-reading `checkable_watch` row violates.
  Fix applied: 001's test keeps its name and its coverage of the
  single-observation products, and additionally asserts `checkable_watch`
  shows `observations_count == 2` and `change_cents == -20000`
  (user-approved, 2026-11-26).
  Follow-up: none — no architecture rule contradicted; the invariant now
  reads from the fixture data instead of assuming it.
```

```
D2
  Cause: plan-gap
  Evidence: §5 step 8's `bin/rails runner "puts
  Rails.application.config.recurring.inspect"` failed with `undefined method
  'recurring' for an instance of Rails::Application::Configuration`
  (2026-11-26). `config/recurring.yml` is loaded by
  SolidQueue::Configuration (solid_queue-1.7.2
  lib/solid_queue/configuration.rb:42, 271–277) when the scheduler process
  boots — no Rails-level accessor exists.
  Why the plan missed it: it assumed the recurring schedule lands on
  `Rails.application.config` like other YAML config; Solid Queue has never
  exposed such an accessor, and the plan never ran its own verify command
  against the pinned solid_queue version (1.7.2).
  Fix applied: step 8 now verifies with a plain YAML assertion that
  `config/recurring.yml`'s `production.prices_check` equals the exact §2.11
  block (user-chosen, 2026-11-27). Out-of-band evidence kept:
  `RAILS_ENV=production bin/rails solid_queue:check` prints "Solid Queue
  configuration is valid." (exit 0) and the parsed recurring task keys are
  `["clear_solid_queue_finished_jobs", "prices_check"]`; a negative control
  with a malformed schedule exits 1, proving the validator parses the block.
  Follow-up: none — architecture.md §2's command list does not reference
  `config.recurring`, so no architecture section carries the wrong claim.
```

```
D3
  Cause: plan-gap
  Evidence: §4 lines 293–294 name "records failure … on unparseable price"
  and "treats captcha page with no price as failure" tests, but
  test/support/bin/fake_nojx (as built by 001) only had `B0FAIL`,
  `B0NOTJSON` and the default success — no URL could yield a null or
  unparseable price (2026-11-26).
  Why the plan missed it: it listed the new test scenarios and called the
  fake "reused" without checking that 001's fake had no scenario for a
  captcha page or bad price text.
  Fix applied: added `*B0CAPTCHA*` (JSON with `"price": null`) and
  `*B0BADPRICE*` (nonblank unparseable price) cases to the fake; the two
  001 scenarios and the production binary default are untouched.
  Follow-up: none — architecture.md §7 documents the stubbing pattern
  (URL-keyed fake), not its scenario list, and remains accurate.
```

```
D4
  Cause: plan-gap
  Evidence: §2.11 hardcodes `SLEEP_BETWEEN_SCRAPES = 5` while §4 defines
  four `check_job_test` tests, each sweeping the whole `checkable` set
  (4+ products) — an unstubbed suite would sleep 60s+ per run (2026-11-26).
  Why the plan missed it: it specified the pacing constant but never said
  how tests would avoid paying it.
  Fix applied: `check_job_test` swaps the constant to 0 in `setup` and
  restores the original in `teardown`; production value and in-job sleep
  behavior unchanged, assertions unchanged.
  Follow-up: none.
```

```
D5
  Cause: plan-gap
  Evidence: §2.2 writes `record_success!(at: Time)` /
  `record_failure!(message: String, at: Time)` with no defaults, while
  §2.4 line 162 says `Prices::Recheck` "calls product.record_success!" and
  "calls product.record_failure!" with no arguments (2026-11-26).
  Why the plan missed it: the pseudo-signatures and the prose call sites
  were written independently and disagree on whether `at:` is required.
  Fix applied: both methods take `at:` with default `Time.current`, which
  satisfies both readings; Recheck calls `record_failure!(message:)` and
  `record_success!` as §2.4 describes.
  Follow-up: none.
```

```
D6
  Cause: stale-context
  Evidence: §6's grep returned app/controllers/inertia_controller.rb:4 —
  the scaffold's commented `Current.user` example. 001's §7 D3 records
  "Removed that one comment line", but `git log -- app/controllers/
  inertia_controller.rb` shows the file has only ever been touched by
  commit e34a3d3, which added the line — the claimed removal never landed
  (2026-11-27).
  Why the plan missed it: §2.1 trusted 001's deviation record as built
  truth (001 is `done`) instead of running §6's own grep before writing
  the checklist.
  Fix applied: removed the one comment line (comment only, no logic; the
  `inertia_share` guidance comments stay) — executing 001's already-approved
  D3; §6's grep now returns nothing.
  Follow-up: none in architecture.md — every §1/§3/§4/§8 statement stays
  true; the stale claim lives in `001-track-products.md` §7 D3, and this
  entry corrects the record for the next planner.
```

Set `Status: done` only after §7 and §8 are filled and every §6 box is ticked.
