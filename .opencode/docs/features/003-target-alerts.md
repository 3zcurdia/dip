# Feature: Target alerts

**Status:** building
**Author:** plan agent, approved by {{user}}
**Date:** 2026-11-25
**Architecture version:** commit `e34a3d3` of `.opencode/docs/architecture.md`

---

## 1. Product requirements (PRD)

### 1.1 Problem

Anyone who can reach Dip and shops on amazon.com.mx sets a buy price in their head, then re-checks product pages by hand and misses the moment the price actually drops to it. There is no record of what the target was and no signal when it is hit, so "buy now or wait" is a guess made between manual visits.

### 1.2 Users and roles

- **User** — anyone who can reach Dip; sets a target price per product at add time or on its page, changes or clears it later, sees alerts and the unread badge, reads alerts. There are no roles.
- **Unauthenticated visitor** — everyone: Dip has no sign-in, so this is the normal case, not a restriction.
- **Outsider** — no boundary beyond the network; assume every visitor can read and change everything this feature builds, including targets and alerts.
- **Ordinary member / owner** — not applicable: there are no accounts.

### 1.3 User stories

- As a user, I want to set a target price per product at add time or on its page so that Dip knows my buy price.
- As a user, I want to get an unread in-app alert with a badge when a check records a price at or below my target so that I buy at the right moment.
- As a user, I want to change or clear the target later so that future alerts follow my current intent.

### 1.4 Acceptance criteria

1. Given a tracked product with no target, when a valid target price is set through the add form or the product page, then the target is saved and shown on the product. [AC1]
2. Given a product with a target, when a scheduled check records a price at or below the target and no unread alert exists for that product, then one unread in-app alert exists for that product. [AC2]
3. Given a product with an existing unread alert, when the next scheduled check records another price at or below the target, then no second unread alert is created for that product. [AC3]
4. Given unread alerts exist, when the alerts list is opened, then the badge counted the unread alerts before viewing and the viewed alerts become read with the badge cleared on the next visit. [AC4]
5. Given a product with a target, when the target is changed or cleared, then future checks compare against the new target and a cleared target raises no further alerts. [AC5]
6. Given a product, when a check records a price above the target or the scrape fails, then no new alert is created and the last known price stays current. [AC6]
7. Given the target input, when a zero, negative, or non-numeric target is submitted, then nothing is saved and an inline error reports the target must be a positive price. [AC7]

### 1.5 Out of scope

- Email, push, or SMS notification channels (in-app only, interview decision).
- Pause, resume, and remove UI (`004-manage-tracking`); 003 honors the paused state by never raising alerts for paused products but builds no pause controls.
- Deal scoring, price prediction, "any drop" alerts — the trigger stays reaching the user's target only.
- Multiple targets per product, or targets expressed as percentages.
- Alert deletion: read alerts persist as history; product removal in 004 cascades to its alerts.
- Charts: alerts link to the 002 product page values; no new chart components.

### 1.6 Open questions resolved

| # | Question | Answer |
| --- | --- | --- |
| Q1 | Where is the target price first set? The release-one flow says "paste a product URL (optionally with a target price)", so the 001 add form would gain the optional field in this feature. | Add form + show page (Recommended) |
| Q2 | When price stays at or below target across sweeps, how many alerts? Open question arch §1.2 #4: one per hit vs one per drop, and how it re-arms after price rises. | One unread per product (Recommended) — new alert only if no unread alert exists; reading re-arms, rise needs no special case |
| Q3 | How does an unread alert become read? Outline says unread badge reflects unread alerts and alerts are readable in-app, but not the read transition. | Auto-read on view |
| Q4 | Does 003 allow changing a target after it is set, or only setting it? Outline out-of-scope says edits belong to 004, but show-page set/edit was chosen. | Set + edit in 003 (Recommended) — show page allows set, change, and clear; 004 keeps pause/remove only |
| Q5 | Keep the outline's single story, or use 3 stories (S1 set target, S2 alert plus badge, S3 change/clear target)? | Use all 3 (Recommended) |
| Q6 | Accept 7 observable AC (set shown; hit creates unread; no duplicate while unread; badge plus auto-read; edit retargets; failure/above creates none; bad target rejected)? | Accept all 7 (Recommended) |
| Q7 | Keep §1.5 out of scope (email/push/SMS; 004 pause/remove UI; scoring/prediction/any-drop; multi-targets; no alert delete)? | Keep as written (Recommended) |
| Gate | Product summary locked before engineering? Problem manual re-checks miss the buy moment; roles User/visitor/outsider full access, no accounts; 3 stories; 7 AC; out of scope as listed. | Locked, go engineering (Recommended) |
| E1 | Where does the at/below-target check create the Alert? Recheck inline with the observation in one transaction, or a separate Alerts::Raise service? | Recheck inline (Recommended) |
| E2 | Alert stores triggering price plus target snapshot plus read_at timestamp, and products gain target_price_cents nullable plus target_currency MXN? Or minimal flag with no snapshot? | Snapshot + read_at (Recommended) |
| E3 | Routes PATCH /products/:id plus GET /alerts. For auto-read, GET /alerts marks displayed alerts read during render, or GET stays pure plus POST /alerts/mark_read on mount? | GET marks read (Recommended) |
| E4 | Public model API: small model API (Product target check, Alert scopes plus bulk read) with Recheck calling it, or all branching inline in Recheck? | Small model API (Recommended) |
| E5 | Interface: separate alerts/index page plus header badge plus target inputs on both product surfaces, or alerts embedded in products/index only? | Separate alerts page (Recommended) |

Outline answers kept unchanged: intent (price hits target yields unread alert, in-app only), roles (User plus unauthenticated visitor plus outsider, no member-owner split), in-app-only channel, MXN integer minor units comparisons.
Corrected and expanded: single candidate story expanded to 3 stories; 2 candidate criteria expanded to 7 criteria; out-of-scope editing moved into 003 (set plus change plus clear) with 004 keeping pause plus remove only; alert semantics fixed to one unread per product with read-to-rearm; read transition fixed to auto-read on viewing the alerts list.

---

## 2. Engineering requirements (ERD)

### 2.1 Design considered

Read before deciding: `app/controllers/home_controller.rb`, `app/controllers/inertia_controller.rb`, `config/routes.rb`, `config/recurring.yml`, `app/frontend/entrypoints/inertia.jsx`, `app/frontend/pages/home/index.jsx`, `test/integration/root_test.rb`, `test/test_helper.rb`, `app/models/application_record.rb`, `app/jobs/application_job.rb`, `package.json`. Conventions seen: one resource per controller rendering `render inertia:` with a plain hash; `test/integration/root_test.rb` asserts via `inertia.component` and `inertia.props`; `inertia.jsx` keeps a manual `pages` registry keyed by `controller/action`; forms use `useForm` with `withAllErrors: true`; no models, no services, no fixtures, no migrations exist yet on this checkout (001 and 002 are drafts, not built truth; 002 reserves `GET /products/:id` and the `status` plus failure columns; 001 reserves `GET /products` plus `POST /products`, the `Nojx::Client` wrapper with injectable `bin:`, the selector spec at `config/nojx/amazon_mx_product.json`, and the fake-binary stubbing pattern at `test/support/bin/fake_nojx`).

Also read: `000-project-setup.md` §2.10 (Docker runtime ships node plus `/opt/puppeteer-cache`) and §2.11 (the `nojx` package set, invoked as `node_modules/.bin/nojx`); `001-track-products.md` §§2.2-2.4 and §§2.10-2.11 (the `Product` plus first-`PriceObservation` shape, `Products::Create` orchestration, price-text normalization rule, selector spec shape); `002-price-checks.md` §§2.2-2.4 and §2.11 (the `status` plus `checkable` plus `record_success!` plus `record_failure!` shape, `Prices::ParsePrice`, `Prices::Recheck`, `Prices::CheckJob` sweep with 5-second pacing, hourly `prices_check` schedule at minute 7).

**Alert creation owner.** Option A: `Prices::Recheck` creates the alert inline with the observation in one transaction (one sweep place, no new service). Option B: separate `Alerts::Raise` service called by `Recheck` or `CheckJob` (general-purpose, independently testable). Chosen: A, because a public method that only delegates to another object is a red flag (`architecture.md §5.1`) and the sweep already coordinates models plus an external source in one place (`architecture.md §4`); a second service would split one coherent check into two caller-named units. Records E1.

**Data shape.** Option A: `alerts` holds the triggering `price_cents` plus a `target_cents` snapshot plus nullable `read_at`, and `products` gains nullable `target_price_cents` plus `target_currency` default MXN. Option B: alerts hold only the price plus a boolean `read` flag with no target snapshot. Chosen: A, because `read_at` is the general-purpose form of a flag (it answers when as well as whether, `architecture.md §5.6`) and the snapshot keeps history meaningful after a retarget (`architecture.md §5.2`, independently testable display). Records E2.

**Auto-read mechanism.** Option A: `GET /alerts` marks its displayed unread alerts read during render (one visit; GET mutates view state). Option B: GET stays pure plus the page fires `POST /alerts/mark_read` on mount (RESTful, two visits). Chosen: A per user decision E3, because marking viewed alerts read is idempotent (`architecture.md §5.4`: re-running changes nothing once read) and it pulls the transition downward out of the client so there is no timer or mount effect to test (`architecture.md §5.5`); the tradeoff (GET with a write) is stated here and covered by an explicit integration test. Records E3.

**Model API.** Option A: small model API — `Product#target_hit_by?` pure check, `Product#has_unread_alert?` dedupe query, `Alert` `unread` plus `ordered` scopes with `Alert.mark_viewed!` bulk update; `Recheck` calls them. Option B: all branching inline in `Recheck` with direct `alerts` queries. Chosen: A, because the model owns its invariants so callers need not know its columns (`architecture.md §5.3`) and the callee carries the query complexity (`architecture.md §5.5`). Records E4.

**Interface.** Option A: separate `alerts/index` page plus a shared header badge fed by `unread_alerts_count` plus target inputs on the add form and on `products/show`. Option B: alerts render as a section atop `products/index` with no new route. Chosen: A, because one resource per controller keeps the HTTP boundary thin (`architecture.md §4`) and the badge repeats on three pages so a shared header primitive is warranted the third time it repeats. Records E5.

Drifts read in `000-project-setup.md` §8 (D1-D10) and guarded here: no verbatim Ruby carries a trailing comma (D7); `yarn build` plus `yarn build:css` run before any test asserting built assets (D10); no Vite files, tags, or config return (D9); every touched file is listed so no collateral edit hides (D5); package set stays exactly the 000 set with `nojx` invoked as `node_modules/.bin/nojx` (D4, D2, D3); theme tokens stay in `@theme static` with token classes only (D6); `bin/setup` and CI build lines are not re-broken (D10); lint-clean comments only (D8).

### 2.2 Domain changes

003 builds on 001 plus 002 built truth: 001 owns `products.title` plus `source_url` plus `image_url` and `price_observations`; 002 owns `products.status` plus `checkable` plus `record_success!` plus `record_failure!` and the `show` surface. 003 modifies `Product` with target columns and the target virtual attribute, and adds `Alert` unchanged by any other feature.

```
Product (modified by 003; base shape from 001-track-products.md §2.2 plus 002-price-checks.md §2.2)
  title : string, not null (unchanged)
  source_url : string, not null, unique stored normalized (unchanged)
  image_url : string, null allowed (unchanged)
  status : string, not null, default "active" (unchanged from 002)
  last_checked_at : datetime, null allowed (unchanged from 002)
  last_scrape_failed_at : datetime, null allowed (unchanged from 002)
  last_scrape_error : string, null allowed (unchanged from 002)
  target_price_cents : integer, null allowed (new in 003; nil means no target)
  target_currency : string, not null, default "MXN" (new in 003; always MXN)
  validation: target_price_cents numericality greater_than 0 allow_nil, target_currency presence
  validate: target_text_valid adds error on target_text when the virtual setter saw unparseable input
  scope: ordered -> order(created_at: :desc, id: :desc) (unchanged)
  scope: checkable -> where(status: "active").order(id: :asc) (unchanged)
  has_many :alerts, dependent: :destroy (new in 003)
  has_many :price_observations, dependent: :destroy (unchanged)
```

```
Product#target_text -> String | nil
  Formats target_price_cents as decimal pesos with two digits (for example 300000 becomes "3000.00"). Returns nil when no target is set. Raises nothing.
```

```
Product#target_text=(raw String | nil) -> void
  Blank or nil clears target_price_cents to nil. Otherwise parses raw via Prices::ParsePrice; on success sets target_price_cents plus target_currency MXN; on failure records an invalid-target flag so validation adds an inline error instead of saving. Raises nothing.
```

```
Product#target_set? -> true | false
  Returns true when target_price_cents is present. Returns false otherwise. Raises nothing.
```

```
Product#target_hit_by?(price_cents Integer | nil) -> true | false
  Returns false when no target is set or price_cents is nil. Returns true when price_cents is less than or equal to target_price_cents. Raises nothing.
```

```
Product#has_unread_alert? -> true | false
  Returns true when at least one alert with read_at nil exists for the product. Returns false otherwise. Raises nothing.
```

```
Alert (new)
  product_id : integer, not null, foreign key
  price_cents : integer, not null
  currency : string, not null, default "MXN"
  target_cents : integer, not null (snapshot of Product target_price_cents at trigger time)
  read_at : datetime, null allowed (nil means unread)
  validation: price_cents presence plus numericality greater_than 0, currency presence, target_cents presence plus numericality greater_than 0
  scope: unread -> where(read_at: nil) (relation)
  scope: ordered -> order(created_at: :desc, id: :desc) (relation)
  belongs_to :product
```

```
Alert.mark_viewed!(ids Array<Integer>) -> Integer
  Sets read_at to Time.current.utc on unread alerts whose id is in ids. Returns the count marked. Returns 0 when ids is empty. Raises nothing.
```

Money is integer minor units plus currency; no floats. Times are UTC. Uniqueness needs no new index: at most one unread alert per product is enforced in code via the `unread` scope (read history keeps every triggered alert). Foreign key enforced with `dependent: :destroy` so 004 product removal cascades to its alerts.

### 2.3 Data and migrations

001's migration runs first, then 002's `add_check_fields_to_products`, then one 003 migration. Exact file name takes its timestamp from the builder run; columns and indexes are exact.

```
db/migrate/XXXXXXXXXXXXXX_add_targets_and_create_alerts.rb
  add_column :products, :target_price_cents, :integer, null: true
  add_column :products, :target_currency, :string, null: false, default: "MXN"

  create_table :alerts do |t|
    t.references :product, null: false, foreign_key: true
    t.integer :price_cents, null: false
    t.string :currency, null: false, default: "MXN"
    t.integer :target_cents, null: false
    t.datetime :read_at, null: true
    t.timestamps
  end
  add_index :alerts, [:product_id, :read_at]
```

Existing rows keep `target_price_cents` nil (no target) via the nullable column. No change to `price_observations`. No change to `db/cache_schema.rb`, `db/queue_schema.rb`, or `db/cable_schema.rb`. `db/schema.rb` gains the two product columns plus the `alerts` table.

### 2.4 Services, jobs and side effects

```
app/services/nojx/client.rb (existing from 001; reused unchanged)
  Nojx::Client.call(url:, spec_path:, bin: "node_modules/.bin/nojx") -> Hash | nil
    Runs bin with url plus --scrape-file spec_path, parses stdout as JSON, returns the Hash. Returns nil when the CLI exits non-zero, stdout is not JSON, the binary is missing, or the spec yields no price. Raises Errno::ENOENT only when spec_path does not exist (programmer error). No domain logic. Idempotent and side-effect free beyond spawning the scraper.
```

```
app/services/prices/parse_price.rb (existing from 002; reused unchanged)
  Prices::ParsePrice.call(text:) -> Integer | nil
    Strips currency words and symbols and whitespace, removes thousands commas, requires digits with an optional two-digit decimal fraction, converts to integer cents. Returns nil when text is nil, blank, or unparseable. Raises nothing. Idempotent and side-effect free. 003 reuses it for user-typed target text so add-time and target parsing share one implementation.
```

```
app/services/products/create.rb (existing from 001; extended by 003; deferred read since 001 D6)
  Products::Create.call(url:, target_text: nil) -> Product
    Normalizes url via Product.normalize_url, assigns target via Product#target_text= when target_text is present, and assigns the /dp/ or /gp/ segment as a placeholder title. Runs no scrape: on invalid url or target it returns an unpersisted Product with errors on :source_url or :target_text and saves nothing (AC7 target path behaves like AC3 in 001); on valid input it saves the Product, enqueues Products::FetchJob and returns the persisted Product, so the first observation, title and image arrive from Prices::Recheck in the background (001 D6, 2026-12-04). Retried safely: duplicate retry hits the unique index and returns the duplicate error instead of a second row. Returns nil never; raises only on programmer error.
```

```
app/services/prices/recheck.rb (existing from 002; extended by 003 per E1)
  Prices::Recheck.call(product:) -> PriceObservation | nil
    Runs Nojx::Client with config/nojx/amazon_mx_product.json for product.source_url, normalizes the price text via Prices::ParsePrice, creates one PriceObservation plus product.record_success! on success. When the observation succeeds and product.target_hit_by?(observation.price_cents) is true and product.has_unread_alert? is false, creates one Alert (price_cents plus currency MXN plus target_cents product.target_price_cents) in the same transaction. On any scrape or parse failure calls product.record_failure! and returns nil with no observation and no alert (AC6). Skips paused products never itself; the caller iterates Product.checkable so paused targets raise nothing. Retried safely: each call appends at most one observation and creates at most one unread alert per product. Raises ArgumentError only when product is nil (programmer error) and Errno::ENOENT only when the spec file is missing (programmer error).
```

```
app/jobs/prices/check_job.rb (existing from 002; reused unchanged)
  Prices::CheckJob#perform -> void
    Loops Product.checkable ordered by id ascending, calls Prices::Recheck once per product, sleeps 5 seconds between scrapes except after the last product, rescues per-product StandardError into product.record_failure! and continues. Returns void. Retried safely: re-running appends at most one new observation per checkable product and creates at most one new unread alert per product. Raises nothing on scrape failure; raises only on programmer error.
```

No new jobs. No schedule change. `config/recurring.yml` untouched by 003.

### 2.5 Routes

```
config/routes.rb   PATCH /products/:id
  Updates the product target via ProductsController#update. No authorization. Success: redirect to /products/:id with status 303 see_other. Failure: renders products/show with errors hash and preserved input with status 422 unprocessable_content.
```

```
config/routes.rb   GET /alerts
  Renders alerts/index. No authorization. Success: 200 with Inertia payload after marking the displayed unread alerts read (E3 auto-read). Failure: none (empty list renders the empty state, not an error).
```

Existing `GET /` (`home#index`), `GET /up`, 001 `GET /products` plus `POST /products`, and 002 `GET /products/:id` unchanged in path; their payloads gain the target fields named in §2.7. No other routes.

Entry files that ship with the routes: the loading, error, and not-found states live in the page components below; no separate error page file.

### 2.6 Authorization and ownership

None — no authorization exists. Dip has no accounts and no sign-in (user decision, 2026-11-24). Every visitor can set targets and read alerts. The only boundary is the network.

### 2.7 HTTP boundary

```
ProductsController   POST /products (existing from 001; extended by 003)
  load: none -> authorize: none -> success: redirect to /products, status: :see_other / failure: render inertia: products/index with products plus errors hash, status: :unprocessable_content
  Change: strong parameters become params.require(:product).permit(:url, :target_text); invalid target text renders the add form inline error on target_text with nothing saved [AC7]; valid optional target is saved with the product and shown in the list [AC1].
```

```
ProductsController   GET /products (existing from 001; extended by 003)
  load: Product.ordered includes(:price_observations, :alerts) -> authorize: none -> success: render inertia: products/index, props { products: [{ id, title, image_url, source_url, price_cents, currency, change_cents, observations_count, target_price_cents, target_currency, has_unread_alert }] } / failure: none (empty list renders the empty state)
```

```
ProductsController   GET /products/:id (existing from 002; extended by 003)
  load: Product.includes(:price_observations, :alerts).find(params[:id]) -> authorize: none -> success: render inertia: products/show, props { product: { id, title, image_url, source_url, status, pending, price_cents, currency, change_cents, observations_count, last_checked_at, last_scrape_failed_at, last_scrape_error, target_price_cents, target_currency, has_unread_alert }, observations: [{ price_cents, currency, observed_at }] } / failure: 404 when not found
```

```
ProductsController   PATCH /products/:id (new in 003)
  load: Product.find(params[:id]) -> authorize: none -> success: assign target_text then save, redirect to /products/:id, status: :see_other / failure: render inertia: products/show with product plus errors hash, status: :unprocessable_content
  Strong parameters: params.require(:product).permit(:target_text). Blank target_text clears the target [AC5]. Decisions (parsing, validation) live in Product#target_text=; the controller only assigns and branches on save.
```

```
AlertsController   GET /alerts (new in 003)
  load: Alert.ordered.includes(:product) -> authorize: none -> success: mark displayed unread alerts read via Alert.mark_viewed!(unread_ids) then render inertia: alerts/index, props { alerts: [{ id, price_cents, currency, target_cents, read_at, created_at, product: { id, title, image_url, source_url } }] } / failure: none (empty list renders the empty state)
  Controller file: app/controllers/alerts_controller.rb inheriting InertiaController. The badge count on this and every page comes from the shared prop below, computed after the mark so this response already shows zero.
```

Shared props file: `app/controllers/inertia_controller.rb` (existing from 000; extended by 003) gains `inertia_share unread_alerts_count: -> { Alert.unread.count }` so every Inertia response carries the badge count with default 0 when the table is empty.

### 2.8 Views and components

```
app/frontend/entrypoints/inertia.jsx (modified)
  Adds import ProductsIndex (existing from 001), ProductsShow (existing from 002), AlertsIndex from ../pages/alerts/index.jsx, SiteHeader from ../components/site_header.jsx, and registry entries products/index plus products/show plus alerts/index alongside home/index. No other change. Manual registry rule kept (esbuild has no import.meta.glob).
```

```
app/frontend/components/site_header.jsx (new)
  Component name SiteHeader. Default export function SiteHeader({ unread_alerts_count }). Structure: header with nav links to /products and /alerts plus a badge showing unread_alerts_count when greater than 0 (aria-label unread alerts count). States: badge shown, badge hidden at zero. Styling uses token classes text-ink, bg-surface, bg-accent, text-danger only; no hex literals. Nav links are keyboard reachable with a visible focus ring.
```

```
app/frontend/pages/products/index.jsx (existing from 001; extended by 003)
  Component name products/index. Default export function ProductsIndex({ products, errors }). Change: add form gains an optional labelled target input posting target_text alongside url (useForm, inline errors.target_text rendered, submit disabled while processing, typed values preserved on failure); each product card shows the target price when set (formatted MXN) and a target-hit style when has_unread_alert is true. States: empty (products is [] shows explicit empty copy), error (inline field errors, no navigation), loading (submit disabled while processing), success (list rows). Styling uses token classes only; every input has a label; product images carry alt set to the title; contrast meets WCAG AA.
```

```
app/frontend/pages/products/show.jsx (existing from 002; extended by 003)
  Component name products/show. Default export function ProductsShow({ product, observations, errors }). Change: target section with a labelled target input plus save button and a clear button submitting blank target_text; invalid input renders errors.target_text inline with status 422 and preserves input; hit notice block when product.has_unread_alert is true (target plus current price, never raw HTML); failure notice block from 002 kept. States: success (history rows plus target), empty (observations is [] shows explicit empty copy), error (target inline error plus failure notice block, never a broken image; img alt set to product title when image_url present else styled empty block), loading (submit disabled while processing). Styling uses token classes only.
```

```
app/frontend/pages/alerts/index.jsx (new)
  Component name alerts/index. Default export function AlertsIndex({ alerts }). Structure: SiteHeader plus main with h1 alerts, list of alert cards (product title link to /products/:id, triggering price formatted MXN, target snapshot formatted MXN, created_at UTC, read state text), explicit empty copy when alerts is []. States: success (alert rows), empty (alerts is []), loading (Inertia visit transition only; no async fetch). Because GET marks viewed alerts read server-side, this page performs no mark-read request of its own. Styling uses token classes only; product images carry alt set to the title when shown; contrast meets WCAG AA.
```

No other shared primitives in `app/frontend/components/`: the header is shared only because the badge repeats on three pages per `architecture.md §4`.

### 2.9 Client-side behavior

Two units, both form posts in the product surfaces using Inertia `useForm` (configured globally with `withAllErrors: true`): the add-form optional target input in `app/frontend/pages/products/index.jsx` posts to `/products` and renders inline field errors with the typed URL plus target preserved and the submit disabled while the visit is in flight; the target set plus clear form in `app/frontend/pages/products/show.jsx` patches to `/products/:id` with the same inline-error plus disabled-submit behavior. Auto-read needs no client unit: `GET /alerts` marks viewed alerts read on the server before render. Price math, hit checks, and dedupe run on the server. Apart from these forms plus the Inertia bootstrap itself, None.

### 2.10 External dependencies

None new in 003. The only external system stays the `nojx` CLI owned by `app/services/nojx/client.rb` (built in 001, reused unchanged here with the `config/nojx/amazon_mx_product.json` spec from 001 §2.10): missing values, unparseable price text, and captcha or robot-check pages yielding no price each become a recorded product failure with no observation and no alert (AC6). Amazon markup changes surface as null price (failure), never as a silently wrong price and never as an alert.

### 2.11 Configuration

- No new environment variables. No new framework flags.
- No new npm or gem packages: `nojx`, `react`, `react-dom`, `@inertiajs/react`, `tailwindcss`, `@tailwindcss/cli`, `@tailwindcss/forms`, `esbuild` already in `package.json` per 000 §2.11. A package added here would be a drift against 000 and is not needed.
- No cache invalidation. No background schedule change: the 002 hourly `prices_check` sweep at minute 7 raises alerts inline; absent that 002 block no sweep runs and no alerts are raised.
- Shared badge prop: `unread_alerts_count` shared in `app/controllers/inertia_controller.rb` via `inertia_share`; absent the share line pages render without the badge.

---

## 3. Test data and fixtures

001 owns `test/fixtures/products.yml` plus `test/fixtures/price_observations.yml`; 002 appends `checkable_watch`, `paused_watch`, `failing_watch` plus their observations. 003 appends scenario-named rows carrying the new columns plus one new fixture file. Exact data to add:

```
test/fixtures/products.yml (append; 001 plus 002 rows unchanged)
  target_watch: title Pantalla de oferta, source_url https://www.amazon.com.mx/dp/B0TARGET01, image_url https://m.media-amazon.com/images/I/target01.jpg, status active, target_price_cents 300000, target_currency MXN
  no_target_watch: title Teclado simple, source_url https://www.amazon.com.mx/dp/B0NOTARGET1, image_url https://m.media-amazon.com/images/I/notarget01.jpg, status active
  paused_target_watch: title Bocina pausada, source_url https://www.amazon.com.mx/dp/B0PAUSED02, image_url https://m.media-amazon.com/images/I/paused02.jpg, status paused, target_price_cents 200000, target_currency MXN
```

```
test/fixtures/price_observations.yml (append; 001 plus 002 rows unchanged)
  target_watch_first: product target_watch, price_cents 329900, currency MXN, observed_at 2026-11-25 09:00:00 UTC
  no_target_first: product no_target_watch, price_cents 129900, currency MXN, observed_at 2026-11-25 10:00:00 UTC
  paused_target_first: product paused_target_watch, price_cents 159900, currency MXN, observed_at 2026-11-25 10:00:00 UTC
```

```
test/fixtures/alerts.yml (new)
  unread_hit: product target_watch, price_cents 279900, currency MXN, target_cents 300000, read_at nil, created_at 2026-11-25 10:05:00 UTC
  read_hit: product target_watch, price_cents 289900, currency MXN, target_cents 300000, read_at 2026-11-25 09:30:00 UTC, created_at 2026-11-25 09:05:00 UTC
```

Names describe scenarios (`target_watch`, `no_target_watch`, `paused_target_watch`, `unread_hit`, `read_hit`). No user fixtures: there are no accounts. The fake `nojx` executable at `test/support/bin/fake_nojx` (introduced by 001) is reused by pointing `Nojx::Client` at it via `bin:` in tests only; production default stays `node_modules/.bin/nojx`.

---

## 4. Tests

Minitest via `bin/rails test`. Builders write exactly these tests in this order. Inertia assertions use `inertia.component`, `inertia.props`, `inertia.flash`.

```
test/models/product_test.rb (append to the 001 plus 002 file; names do not collide)
  test "target_text setter parses valid price to cents"   [AC1]
  test "target_text blank clears the target"   [AC5]
  test "target rejects zero and negative cents"   [AC7]
  test "target_hit_by? hits at or below target only"   [AC2]
  test "has_unread_alert? reflects unread alerts"   [AC3]

test/models/alert_test.rb
  test "unread scope returns only unread alerts"   [AC3]
  test "ordered scope sorts newest first"   [AC4]
  test "mark_viewed! marks given ids read and counts them"   [AC4]

test/services/products/create_test.rb (append to the 001 file)
  test "creates product with valid optional target"   [AC1]
  test "saves nothing and errors on invalid target text"   [AC7]

test/services/prices/recheck_test.rb (append to the 002 file)
  test "creates one unread alert when price hits target"   [AC2]
  test "creates no duplicate while an unread alert exists"   [AC3]
  test "creates a new alert after the prior alert was read"   [AC3]
  test "creates no alert when price is above target"   [AC6]
  test "creates no alert and records failure on scrape failure"   [AC6]
  test "creates no alert for a product with no target"   [AC2]

test/jobs/prices/check_job_test.rb (append to the 002 file)
  test "sweep raises alerts only for checkable hits"   [AC2]

test/integration/products_test.rb (append to the 001 file)
  test "POST /products with valid target saves and shows target"   [AC1]
  test "POST /products with invalid target renders errors unprocessable_content"   [AC7]
  test "PATCH /products/:id changes the target and retargets future checks"   [AC5]
  test "PATCH /products/:id with blank target clears the target"   [AC5]

test/integration/alerts_test.rb
  test "GET /alerts renders alerts/index with alerts prop"   [AC4]
  test "GET /alerts marks viewed alerts read and clears the badge"   [AC4]
  test "GET /alerts shows empty state when no alerts exist"   [AC4]
  test "GET /products/:id shows target and hit notice"   [AC1]
```

The fake `nojx` executable used by the service and job tests lives at `test/support/bin/fake_nojx` (built by 001; reused here) and is passed as `bin:` in tests only.

---

## 5. Build order

Builds on 001 plus 002 built truth: 001 migration, models, `Nojx::Client`, selector spec, `ProductsController` index plus create, fake binary, and 002 check fields, `Prices::ParsePrice`, `Prices::Recheck`, `Prices::CheckJob`, `products/show`, and schedule exist before step 1. Verify commands come from `architecture.md §2`.

1. Prerequisite gate: confirm 001 plus 002 built (`ls app/models/product.rb app/services/nojx/client.rb app/services/prices/recheck.rb app/jobs/prices/check_job.rb config/nojx/amazon_mx_product.json test/support/bin/fake_nojx`) -> `bin/rails test test/services/prices/recheck_test.rb` exits zero
2. Migration plus model changes: write the §2.3 migration and extend `app/models/product.rb` plus create `app/models/alert.rb` to the §2.2 declarations -> `bin/rails db:migrate && bin/rails db:test:prepare && bin/rails test test/models/product_test.rb && bin/rails test test/models/alert_test.rb`
3. Creation service target support: extend `app/services/products/create.rb` to the §2.4 `target_text` contract with no behavior change when absent -> `bin/rails test test/services/products/create_test.rb`
4. Recheck alert branch: extend `app/services/prices/recheck.rb` to the §2.4 alert contract -> `bin/rails test test/services/prices/recheck_test.rb && bin/rails test test/jobs/prices/check_job_test.rb`
5. Fixtures: append the §3 rows to `test/fixtures/products.yml` plus `test/fixtures/price_observations.yml` and write `test/fixtures/alerts.yml` -> `bin/rails db:test:prepare && bin/rails test test/models/product_test.rb`
6. HTTP boundary: extend `app/controllers/inertia_controller.rb` with the shared badge count, add `update` to `app/controllers/products_controller.rb`, create `app/controllers/alerts_controller.rb`, add the §2.5 routes, keep `GET /`, `GET /up`, `GET /products`, `POST /products`, `GET /products/:id` -> `bin/rails routes | grep products && bin/rails routes | grep alerts && bin/rails test test/integration/alerts_test.rb`
7. Frontend: write `app/frontend/pages/alerts/index.jsx` plus `app/frontend/components/site_header.jsx`, extend `app/frontend/pages/products/index.jsx` plus `app/frontend/pages/products/show.jsx`, extend `app/frontend/entrypoints/inertia.jsx` registry with `alerts/index` -> `yarn build && yarn build:css`
8. Full gate plus docs: `bin/rails test`, `bin/rubocop`, `bin/ci`, then update `.opencode/docs/architecture.md` §1 status table (`Target-price alerts (in-app)` row to `built`), §1.2 open question 4 (alert semantics) to resolved by 003, §3 (mark `Alert` built with its real path), §6 (record the shared `unread_alerts_count` badge convention), §7 (no new stubbing pattern; fake binary reused) -> `bin/ci` exits zero and `env RAILS_ENV=test bin/rails db:seed:replant` exits zero

Step 8 verify uses `env RAILS_ENV=test bin/rails db:seed:replant` (the `architecture.md §2` full pipeline line).

---

## 6. Verification checklist

The builder ticks these in the doc before reporting done.

- [ ] Every file in §2 exists at the exact path written there
- [ ] Every test in §4 exists with the exact name and passes
- [ ] `bin/rubocop` reports no offenses
- [ ] `yarn build` exits zero
- [ ] Every acceptance criterion in §1.4 is referenced by a passing test or a green §5 verify command
- [ ] No authorization logic added anywhere (`grep -rn "current_user\|Current\.\|before_action :authenticate\|Pundit\|CanCan" app/controllers/ app/models/` returns nothing)
- [ ] No hex or rgb literals in JSX (`grep -rn "#[0-9a-fA-F]\{3,6\}\|rgb(" app/frontend/pages/ app/frontend/components/` returns nothing)
- [ ] No deprecated framework API used
- [ ] `architecture.md` updated if any name, table or rule changed

---

## 7. Deviations

Filled by the builder. **What** was done differently from the plan: the section and line of the plan, what it said, what was built instead. One row per deviation. Small ones count — they are the cheapest signal for the next planner. Write "None — executed verbatim" if empty.

| # | Plan section | Plan said | Built instead |
| --- | --- | --- | --- |
| D1 | | | |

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
  Cause: {{one of the five}}
  Evidence: {{file, line, and the failure or conflict that exposed it}}
  Why the plan missed it: {{the specific assumption that was wrong}}
  Fix applied: {{what was changed}}
  Follow-up: {{none | update architecture.md §N | re-plan as NNN}}
```

Set `Status: done` only after §7 and §8 are filled and every §6 box is ticked.
