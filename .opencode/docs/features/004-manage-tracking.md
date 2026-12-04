# Feature: 004 — Manage tracking

**Status:** done
**Author:** plan agent, approved by {{user}}
**Date:** 2026-11-25
**Architecture version:** commit `e34a3d3` of `.opencode/docs/architecture.md`

---

## 1. Product requirements (PRD)

### 1.1 Problem

Anyone who can reach Dip and tracks several amazon.com.mx products loses control of what is watched: a product that is no longer wanted keeps getting checked, and a product that should be ignored for a while has no pause. Manual re-checking returns through the back door because the tracked list cannot be curated, and every unwanted check wastes a scrape.

### 1.2 Users and roles

- **User** — anyone who can reach Dip; pauses or resumes tracking per product and removes products entirely. There are no roles.
- **Unauthenticated visitor** — everyone: Dip has no sign-in, so this is the normal case, not a restriction.
- **Outsider** — no boundary beyond the network; assume every visitor can read and change everything this feature builds, including pausing and removing.
- **Ordinary member / owner** — not applicable: there are no accounts.

### 1.3 User stories

- As a user, I want to pause or resume a tracked product so that Dip skips it while paused and watches it again after resume.
- As a user, I want to remove a tracked product with its history so that Dip stops watching it entirely.

### 1.4 Acceptance criteria

1. Given an active tracked product, when the user pauses it, then its status becomes `paused` immediately and the next scheduled sweep does not check it. [AC1]
2. Given a paused tracked product, when the user resumes it, then its status becomes `active` immediately and it is checked on the next schedule again. [AC2]
3. Given a tracked product with observations and alerts, when the user removes it, then the product row plus its price observations plus its alerts are hard-deleted, the user is redirected to `/products`, and opening the product page afterwards returns 404. [AC3]
4. Given a paused product, when the tracked list or the product page is viewed, then the product is still listed with an explicit paused badge. [AC4]
5. Given an id that names no product, when pause, resume, or remove is requested for it, then the response is 404 and nothing changes. [AC5]

### 1.5 Out of scope

- Archive, history export, bulk operations, undo or restore.
- Changing a product URL or replacing a product with a different product.
- Target set, change, or clear UI — owned by `003-target-alerts.md`; 004 builds pause, resume, and remove only.
- Scheduled-check cadence or alert semantics — owned by `002-price-checks.md` and `003-target-alerts.md`.
- Any account, role, or sharing management — there are no accounts at all.

### 1.6 Open questions resolved

| # | Question | Answer |
| --- | --- | --- |
| Q1 | When the user removes a product, what should removal mean? Outline and arch §1.2 #5 leave this open. | Hard delete with history (Recommended) |
| Q2 | What happens to existing alerts when a product is removed or its target is edited? Outline leaves this open and 003 says removal cascades. | Cascade delete, keep history (Recommended) |
| Q3 | Who owns editing the target price? 003 draft already builds set/change/clear on the add form and show page, while the 004 outline still lists 'edit target price' as in scope. | Edit stays in 003 (Recommended) |
| Q4 | The outline proposes one story: edit, pause or remove a product. Since target edit stays in 003, should §1.3 keep pause/resume/remove only? | Pause + remove only (Recommended) |
| Q5 | Proposed §1.4: AC1 pause→status paused immediately + skipped by sweep; AC2 resume→active + checked next schedule; AC3 remove→row + observations + alerts hard-deleted + redirect, later GET 404; AC4 paused product stays listed with paused badge; AC5 unknown id for pause/resume/remove→404, nothing changed. Accept? | Accept 5 AC (Recommended) |
| Q6 | Proposed §1.5: no archive/export, no bulk, no undo/restore, no URL change/replace, no target set/change/clear (owned by 003), no accounts. Keep? | Keep as listed (Recommended) |
| Gate | Product summary: problem = staying in control of watched products costs manual re-checks; roles = user/visitor/outsider full access, no accounts; stories = pause/resume + remove only; AC = 5 accepted (pause-skips, resume-rechecks, remove-deletes+cascades, paused-badge, unknown-id-404); out-of-scope = archive/bulk/undo/URL-change/003-targets/accounts. Remove = hard delete, alerts cascade, edits stay in 003. Correct? | Locked, go engineering (Recommended) |

Outline answers kept unchanged: intent (stay in control of what Dip watches, changes take effect immediately, paused and removed stop being checked on the next schedule), roles (User plus unauthenticated visitor plus outsider, no member-owner split), out-of-scope account management.
Corrected and expanded: single candidate story narrowed to pause plus resume plus remove (target edit stays in 003); 2 candidate criteria expanded to 5 criteria (paused badge and unknown-id 404 added); remove semantics fixed to hard delete with history; alerts fixed to cascade delete with history kept otherwise.

---

## 2. Engineering requirements (ERD)

### 2.1 Design considered

Read before deciding: `app/controllers/home_controller.rb`, `app/controllers/inertia_controller.rb`, `config/routes.rb`, `config/recurring.yml`, `app/frontend/entrypoints/inertia.jsx`, `app/frontend/pages/home/index.jsx`, `test/integration/root_test.rb`, `test/test_helper.rb`, `app/models/application_record.rb`, `app/jobs/application_job.rb`, `package.json`. Conventions seen: one resource per controller rendering `render inertia:` with a plain hash; `test/integration/root_test.rb` asserts via `inertia.component` and `inertia.props`; `inertia.jsx` keeps a manual `pages` registry keyed by `controller/action`; forms use `useForm` with `withAllErrors: true`; no services, no models, no fixtures, no migrations exist yet on this checkout (001, 002, and 003 are drafts, not built truth; 002 reserves `GET /products/:id` plus the `status` and failure columns; 001 reserves `GET /products` plus `POST /products`, the `Nojx::Client` wrapper with injectable `bin:`, the selector spec at `config/nojx/amazon_mx_product.json`, and the fake-binary stubbing pattern at `test/support/bin/fake_nojx`; 003 reserves target columns, the `alerts` table, `PATCH /products/:id`, and `GET /alerts`).

Also read: `000-project-setup.md` §2.10 (Docker runtime ships node plus `/opt/puppeteer-cache`) and §2.11 (the `nojx` package set, invoked as `node_modules/.bin/nojx`); `001-track-products.md` §§2.2-2.4 and §§2.10-2.11 (the `Product` plus first-`PriceObservation` shape, the `Products::Create` orchestration, the price-text rule, the selector spec shape); `002-price-checks.md` §§2.2-2.4 and §2.11 (the `status` plus `checkable` plus `record_success!` plus `record_failure!` shape, `Prices::ParsePrice`, `Prices::Recheck`, `Prices::CheckJob` sweep with 5-second pacing, hourly `prices_check` schedule at minute 7); `003-target-alerts.md` §§2.2-2.4 and §2.7 (target columns plus `target_text` plus `target_hit_by?` plus `has_unread_alert?`, `Alert` plus `unread` plus `ordered` plus `mark_viewed!`, `Products::Create` `target_text` extension, `Recheck` alert branch, `PATCH /products/:id` target update, `GET /alerts` auto-read).

**Pause and resume owner.** Option A: `Product#pause!` plus `Product#resume!` own the transition; controllers only call and redirect. Option B: controllers assign the `status` string directly. Chosen: A, because the model owns its invariants so callers need not know its columns (`architecture.md §5.3`) and the callee carries the transition complexity (`architecture.md §5.5`). Records E3.

**Route shape.** Option A: explicit member routes `PATCH /products/:id/pause` plus `PATCH /products/:id/resume` calling `Product#pause!` and `Product#resume!`. Option B: single `PATCH /products/:id` accepting a `status` param shared with the 003 target update. Chosen: A, because explicit verbs avoid mass-assignment of tracking state and keep 003 target ownership separate (general-purpose over caller-named, `architecture.md §5.6`). Records E1.

**Interface placement.** Option A: `products/show` only holds the pause plus resume toggle and the delete control; `products/index` shows a paused badge and links. Option B: inline pause plus resume plus remove on every `products/index` card too. Chosen: A, because one mutation surface keeps the HTTP boundary thin (`architecture.md §4`) and a shared control is not warranted until it repeats (`architecture.md §5.2`, independently reusable only on repeat). Records E2.

**Response and idempotency.** Option A: pause plus resume redirect to `/products/:id` with status 303, remove redirects to `/products` with status 303; repeating pause on a paused product (or resume on an active one) is idempotent success; unknown id returns 404. Option B: repeat transitions render errors. Chosen: A, because idempotent entry points are preferred over raise-and-retry (`architecture.md §5.4`: return the steady state for nothing-to-do). Records E4.

**Delete shape.** Option A: hard `destroy` with `dependent: :destroy` removing observations plus alerts and freeing the normalized URL for reuse. Option B: soft archive flag keeping history readable. Chosen: A per user decision Q1, because the outline plus `architecture.md §1.2 #5` decision is hard delete and `dependent: :destroy` leaves no orphans (foreign keys always with deliberate `dependent:`, `architecture.md §5`).

Drifts read in `000-project-setup.md` §8 (D1-D10) and guarded here: no verbatim Ruby carries a trailing comma (D7); `yarn build` plus `yarn build:css` run before any test asserting built assets (D10); no Vite files, tags, or config return (D9); every touched file is listed so no collateral edit hides (D5); package set stays exactly the 000 set with `nojx` invoked as `node_modules/.bin/nojx` (D4, D2, D3); theme tokens stay in `@theme static` with token classes only (D6); `bin/setup` and CI build lines are not re-broken (D10); lint-clean comments only (D8).

### 2.2 Domain changes

004 builds on 001 plus 002 plus 003 built truth: 001 owns `products.title` plus `source_url` plus `image_url` and `price_observations`; 002 owns `products.status` plus `checkable` plus `record_success!` plus `record_failure!` and the show surface; 003 owns target columns plus `Alert` and the target plus alerts surfaces. 004 adds no columns and no tables; it adds two transition methods to `Product` and relies on the existing `dependent: :destroy` cascade for hard delete.

```
Product (modified by 004; base shape from 001-track-products.md §2.2 plus 002-price-checks.md §2.2 plus 003-target-alerts.md §2.2)
  title : string, not null (unchanged)
  source_url : string, not null, unique stored normalized (unchanged)
  image_url : string, null allowed (unchanged)
  status : string, not null, default "active" (unchanged from 002)
  last_checked_at : datetime, null allowed (unchanged from 002)
  last_scrape_failed_at : datetime, null allowed (unchanged from 002)
  last_scrape_error : string, null allowed (unchanged from 002)
  target_price_cents : integer, null allowed (unchanged from 003)
  target_currency : string, not null, default "MXN" (unchanged from 003)
  validation: status presence plus inclusion in ["active", "paused"] (unchanged from 002)
  scope: ordered -> order(created_at: :desc, id: :desc) (unchanged)
  scope: checkable -> where(status: "active").order(id: :asc) (unchanged from 002)
  has_many :price_observations, dependent: :destroy (unchanged)
  has_many :alerts, dependent: :destroy (unchanged from 003)
```

```
Product#pause! -> true
  Sets status to paused. Returns true when the record saves. Succeeds idempotently when already paused. Raises ActiveRecord::RecordInvalid on validation failure (programmer error; the transition always validates by construction).
```

```
Product#resume! -> true
  Sets status to active. Returns true when the record saves. Succeeds idempotently when already active. Raises ActiveRecord::RecordInvalid on validation failure (programmer error).
```

```
Product.checkable -> ActiveRecord::Relation
  Returns products with status active ordered by id ascending (unchanged from 002). Returns an empty relation when none exists. Raises nothing. The sweep iterates this, so paused products are skipped with no sweep code change.
```

```
PriceObservation (existing from 001; unchanged by 004)
  product_id : integer, not null, foreign key
  price_cents : integer, not null
  currency : string, not null, default "MXN"
  observed_at : datetime, not null (UTC)
  scope: chronological -> order(observed_at: :asc, id: :asc) (relation)
  belongs_to :product
```

```
Alert (existing from 003; unchanged by 004)
  product_id : integer, not null, foreign key
  price_cents : integer, not null
  currency : string, not null, default "MXN"
  target_cents : integer, not null
  read_at : datetime, null allowed (nil means unread)
  scope: unread -> where(read_at: nil) (relation)
  scope: ordered -> order(created_at: :desc, id: :desc) (relation)
  belongs_to :product
```

Money is integer minor units plus currency; no floats. Times are UTC. Uniqueness stays the 001 `source_url` unique index plus validation; a removed URL is reusable because the row is gone. Foreign keys enforced with `dependent: :destroy` so `Product#destroy` removes its observations plus its alerts with no orphans (Q1 plus Q2).

### 2.3 Data and migrations

None. 004 adds no migration file and no schema change: `status` plus failure columns arrive in the 002 migration, target columns plus the `alerts` table arrive in the 003 migration, and hard delete uses the existing `dependent: :destroy` cascade. No change to `price_observations`. No change to `db/cache_schema.rb`, `db/queue_schema.rb`, or `db/cable_schema.rb`. `db/schema.rb` gains nothing in the 004 change itself.

### 2.4 Services, jobs and side effects

No new service and no new job in 004: pause, resume, and remove touch one model and no external source, so `architecture.md §4` keeps them in the model plus the controller with no orchestration service.

```
app/services/nojx/client.rb (existing from 001; reused unchanged)
  Nojx::Client.call(url:, spec_path:, bin: "node_modules/.bin/nojx") -> Hash | nil
    Runs bin with url plus --scrape-file spec_path, parses stdout as JSON, returns the Hash. Returns nil when the CLI exits non-zero, stdout is not JSON, the binary is missing, or the spec yields no price. Raises Errno::ENOENT only when spec_path does not exist (programmer error). No domain logic. Idempotent and side-effect free beyond spawning the scraper.
```

```
app/services/prices/recheck.rb (existing from 002 as extended by 003; reused unchanged)
  Prices::Recheck.call(product:) -> PriceObservation | nil
    Unchanged behavior: creates one observation plus alert branch from 003 on success, records failure with no observation and no alert on scrape or parse failure. Skips nothing itself; the caller iterates Product.checkable so paused products raise no alert and append no observation.
```

```
app/jobs/prices/check_job.rb (existing from 002; reused unchanged)
  Prices::CheckJob#perform -> void
    Loops Product.checkable ordered by id ascending, calls Prices::Recheck once per product, sleeps 5 seconds between scrapes except after the last product, rescues per-product StandardError into product.record_failure! and continues. Returns void. Retried safely: re-running appends at most one new observation per checkable product. Paused and removed products are never visited because they are not checkable or no longer exist.
```

No schedule change. `config/recurring.yml` untouched by 004; the 002 hourly `prices_check` entry keeps running and honors the paused state automatically.

### 2.5 Routes

```
config/routes.rb   PATCH /products/:id/pause
  Calls ProductsController#pause then Product#pause!. No authorization. Success: redirect to /products/:id with status 303 see_other. Failure: 404 when the id names no product.
```

```
config/routes.rb   PATCH /products/:id/resume
  Calls ProductsController#resume then Product#resume!. No authorization. Success: redirect to /products/:id with status 303 see_other. Failure: 404 when the id names no product.
```

```
config/routes.rb   DELETE /products/:id
  Calls ProductsController#destroy then Product#destroy (cascades to observations plus alerts). No authorization. Success: redirect to /products with status 303 see_other. Failure: 404 when the id names no product.
```

Existing `GET /` (`home#index`), `GET /up`, 001 `GET /products` plus `POST /products`, 002 `GET /products/:id`, 003 `PATCH /products/:id` plus `GET /alerts` unchanged in path.

Entry files that ship with the routes: the loading, error, and not-found states live in the page components below; no separate error page file. The 404 for an unknown id is the Rails default record-not-found response.

### 2.6 Authorization and ownership

None — no authorization exists. Dip has no accounts and no sign-in (user decision, 2026-11-24). Every visitor can pause, resume, and remove. The only boundary is the network.

### 2.7 HTTP boundary

```
ProductsController   PATCH /products/:id/pause (new in 004)
  load: Product.find(params[:id]) -> authorize: none -> success: product.pause! then redirect to /products/:id, status: :see_other / failure: 404 when not found
  Controller file: app/controllers/products_controller.rb (existing from 001; 004 adds pause plus resume plus destroy actions). No strong parameters: the transition takes no input. Decision lives in Product#pause!; the controller only calls and redirects. Idempotent: pausing an already paused product still redirects success [AC1].
```

```
ProductsController   PATCH /products/:id/resume (new in 004)
  load: Product.find(params[:id]) -> authorize: none -> success: product.resume! then redirect to /products/:id, status: :see_other / failure: 404 when not found
  No strong parameters. Decision lives in Product#resume!. Idempotent: resuming an already active product still redirects success [AC2].
```

```
ProductsController   DELETE /products/:id (new in 004)
  load: Product.find(params[:id]) -> authorize: none -> success: product.destroy then redirect to /products, status: :see_other / failure: 404 when not found
  Cascade: has_many dependent destroy removes price_observations plus alerts in the same destroy; the normalized source_url becomes reusable [AC3]. No confirmation on the server; the client confirms before sending.
```

```
ProductsController   GET /products (existing from 001 as extended by 003; behavior kept, badge guaranteed by 004)
  load: Product.ordered includes(:price_observations, :alerts) -> authorize: none -> success: render inertia: products/index, props { products: [{ id, title, image_url, source_url, status, pending, price_cents, currency, change_cents, observations_count, target_price_cents, target_currency, last_scrape_error, has_unread_alert }] } / failure: none (empty list renders the empty state, paused products render with status paused plus badge [AC4])
```

```
ProductsController   GET /products/:id (existing from 002 as extended by 003; behavior kept, controls guaranteed by 004)
  load: Product.includes(:price_observations, :alerts).find(params[:id]) -> authorize: none -> success: render inertia: products/show with the 003 props including status plus target fields / failure: 404 when not found (including after removal [AC3])
```

### 2.8 Views and components

```
app/frontend/entrypoints/inertia.jsx (modified)
  Registry entries products/index plus products/show plus alerts/index already exist from 001 through 003 alongside home/index. No new registry entry in 004. No other change. Manual registry rule kept (esbuild has no import.meta.glob).
```

```
app/frontend/pages/products/index.jsx (existing from 001 as extended by 003; extended by 004)
  Component name products/index. Change: each product card shows an explicit paused badge when product.status is paused. No mutation controls are added here (E2). States: empty (products is [] shows explicit empty copy), paused badge shown, error (inline field errors from 001 plus 003 kept, no navigation), loading (submit disabled while processing for the add and target forms), success (list rows). Styling uses token classes text-ink, bg-surface, bg-accent, text-danger only; no hex literals. Every input keeps its label; product images carry alt set to the title; contrast meets WCAG AA.
```

```
app/frontend/pages/products/show.jsx (existing from 002 as extended by 003; extended by 004)
  Component name products/show. Change: management section with a pause button when product.status is active plus a resume button when paused plus a remove button with a client confirm step before sending DELETE. Pause plus resume send PATCH to /products/:id/pause plus /products/:id/resume; remove sends DELETE to /products/:id. Invalid or unknown id renders the Rails 404 surface. States: success (history rows plus target plus management section), empty (observations is [] shows explicit empty copy), error (target inline error plus failure notice block from 002 kept, never a broken image; img alt set to product title when image_url present else styled empty block), loading (buttons disabled while the Inertia visit is in flight). Styling uses token classes only.
```

No new shared primitives in `app/frontend/components/`: the existing `app/frontend/components/site_header.jsx` from 003 is reused unchanged; markup repeats nowhere new, so page-local JSX stays in the page files per `architecture.md §4`.

### 2.9 Client-side behavior

Two units, both Inertia visits from `app/frontend/pages/products/show.jsx` with no extra libraries: the pause plus resume buttons send `PATCH` visits to `/products/:id/pause` plus `/products/:id/resume` and disable while the visit is in flight; the remove button confirms on the client and then sends a `DELETE` visit to `/products/:id`, disabling while in flight. Paused state, badge text, and history math render from server props; no polling and no timers exist here because the schedule runs on the server. Apart from these visits plus the 001 add form, the 003 target forms, and the Inertia bootstrap itself, None.

### 2.10 External dependencies

None new in 004. The only external system stays the `nojx` CLI owned by `app/services/nojx/client.rb` (built in 001, reused unchanged here with the `config/nojx/amazon_mx_product.json` spec from 001 §2.10): paused products are never scraped because the sweep iterates `Product.checkable`, and removed products are never scraped because their rows no longer exist. Amazon markup changes surface as null price (failure) in `Recheck`, never as a silently wrong price and never as an alert, exactly as 002 plus 003 state.

```
nojx (npm package nojx, Puppeteer-based, invoked as node_modules/.bin/nojx)
  contract: unchanged from 001 §2.10 plus 002 §2.10
  failures: unchanged from 002 plus 003 (failed check records failure, appends no observation, raises no alert)
  owned by: app/services/nojx/client.rb
```

### 2.11 Configuration

- No new environment variables. No new framework flags.
- No new npm or gem packages: `nojx`, `react`, `react-dom`, `@inertiajs/react`, `tailwindcss`, `@tailwindcss/cli`, `@tailwindcss/forms`, `esbuild` already in `package.json` per 000 §2.11. A package added here would be a drift against 000 and is not needed.
- No cache invalidation. No background schedule change: the 002 hourly `prices_check` sweep at minute 7 keeps running; absent that 002 block no sweep runs, and pause plus resume have no observable scheduling effect to verify.
- Pacing constant `SLEEP_BETWEEN_SCRAPES = 5` inside `Prices::CheckJob` unchanged from 002.

---

## 3. Test data and fixtures

001 owns `test/fixtures/products.yml` plus `test/fixtures/price_observations.yml`; 002 appends `checkable_watch`, `paused_watch`, `failing_watch` plus their observations; 003 appends `target_watch`, `no_target_watch`, `paused_target_watch` plus their observations and `test/fixtures/alerts.yml`. 004 appends scenario-named rows carrying no new columns. Exact data to add:

```
test/fixtures/products.yml (append; 001 plus 002 plus 003 rows unchanged)
  pausable_watch: title Bocina pausable, source_url https://www.amazon.com.mx/dp/B0PAUSABLE1, image_url https://m.media-amazon.com/images/I/pausable01.jpg, status active
  removable_watch: title Consola para remover, source_url https://www.amazon.com.mx/dp/B0REMOVE01, image_url https://m.media-amazon.com/images/I/remove01.jpg, status active, target_price_cents 500000, target_currency MXN
```

```
test/fixtures/price_observations.yml (append; 001 plus 002 plus 003 rows unchanged)
  pausable_first: product pausable_watch, price_cents 89900, currency MXN, observed_at 2026-11-25 10:00:00 UTC
  removable_first: product removable_watch, price_cents 499900, currency MXN, observed_at 2026-11-25 10:00:00 UTC
```

```
test/fixtures/alerts.yml (append; 003 rows unread_hit and read_hit unchanged)
  removable_unread: product removable_watch, price_cents 479900, currency MXN, target_cents 500000, read_at nil, created_at 2026-11-25 10:05:00 UTC
```

Names describe scenarios (`pausable_watch`, `removable_watch`, `removable_unread`). No user fixtures: there are no accounts. The fake `nojx` executable at `test/support/bin/fake_nojx` (introduced by 001) is reused by pointing `Nojx::Client` at it via `bin:` in tests only; production default stays `node_modules/.bin/nojx`.

---

## 4. Tests

Minitest via `bin/rails test`. Builders write exactly these tests in this order. Inertia assertions use `inertia.component`, `inertia.props`, `inertia.flash`.

```
test/models/product_test.rb (append to the 001 plus 002 plus 003 file; names do not collide)
  test "pause! moves active to paused"   [AC1]
  test "resume! moves paused to active"   [AC2]
  test "pause! is idempotent on already paused"   [AC1]
  test "destroy removes observations and alerts"   [AC3]

test/jobs/prices/check_job_test.rb (append to the 002 plus 003 file; names do not collide)
  test "sweep skips a product paused in 004"   [AC1]
  test "sweep checks a resumed product again"   [AC2]

test/integration/products_manage_test.rb (new)
  test "PATCH pause marks paused and redirects see_other"   [AC1]
  test "PATCH resume marks active and redirects see_other"   [AC2]
  test "GET products list shows paused badge"   [AC4]
  test "DELETE removes product plus alerts and redirects"   [AC3]
  test "GET removed product returns 404"   [AC3]
  test "PATCH pause unknown id returns 404"   [AC5]
  test "DELETE unknown id returns 404"   [AC5]
```

The fake `nojx` executable used by the service and job tests lives at `test/support/bin/fake_nojx` (built by 001; reused here) and is passed as `bin:` in tests only.

---

## 5. Build order

Builds on 001 plus 002 plus 003 built truth: 001 migration, models, `Nojx::Client`, selector spec, `ProductsController` index plus create, and fake binary; 002 check fields, `Prices::ParsePrice`, `Prices::Recheck`, `Prices::CheckJob`, `products/show`, and schedule; 003 target columns, `Alert`, target update, `alerts/index`, and badge share exist before step 1. Verify commands come from `architecture.md §2`.

1. Prerequisite gate: confirm 001 plus 002 plus 003 built (`ls app/models/product.rb app/models/alert.rb app/services/nojx/client.rb app/services/prices/recheck.rb app/jobs/prices/check_job.rb config/nojx/amazon_mx_product.json test/support/bin/fake_nojx`) -> `bin/rails test test/services/prices/recheck_test.rb` exits zero
2. Model transitions: add `Product#pause!` plus `Product#resume!` to `app/models/product.rb` to the §2.2 contracts with no migration -> `bin/rails test test/models/product_test.rb`
3. Fixtures: append the §3 rows to `test/fixtures/products.yml` plus `test/fixtures/price_observations.yml` plus `test/fixtures/alerts.yml` -> `bin/rails db:test:prepare && bin/rails test test/models/product_test.rb`
4. HTTP boundary: add `pause` plus `resume` plus `destroy` to `app/controllers/products_controller.rb` and the three §2.5 routes to `config/routes.rb`, keep `GET /`, `GET /up`, `GET /products`, `POST /products`, `GET /products/:id`, `PATCH /products/:id`, `GET /alerts` -> `bin/rails routes | grep products && bin/rails test test/integration/products_manage_test.rb`
5. Frontend: extend `app/frontend/pages/products/show.jsx` with the §2.8 management section and `app/frontend/pages/products/index.jsx` with the paused badge, reuse `app/frontend/components/site_header.jsx` unchanged -> `yarn build && yarn build:css`
6. Full gate plus docs: `bin/rails test`, `bin/rubocop`, `bin/ci`, then update `.opencode/docs/architecture.md` §1 status table (`Tracking management` row to `built`), §1.2 open question 5 (remove semantics) to resolved by 004, §3 (mark `Product` tracking state built with its real path) -> `bin/ci` exits zero and `env RAILS_ENV=test bin/rails db:seed:replant` exits zero

---

## 6. Verification checklist

The builder ticks these in the doc before reporting done.

- [x] Every file in §2 exists at the exact path written there
- [x] Every test in §4 exists with the exact name and passes
- [x] `bin/rubocop` reports no offenses
- [x] `yarn build` exits zero
- [x] Every acceptance criterion in §1.4 is referenced by a passing test or a green §5 verify command
- [x] No authorization logic added anywhere (`grep -rn "current_user\|Current\.\|before_action :authenticate\|Pundit\|CanCan" app/controllers/ app/models/` returns nothing)
- [x] No hex or rgb literals in JSX (`grep -rn "#[0-9a-fA-F]\{3,6\}\|rgb(" app/frontend/pages/ app/frontend/components/` returns nothing)
- [x] No deprecated framework API used
- [x] `architecture.md` updated if any name, table or rule changed

---

## 7. Deviations

Filled by the builder. **What** was done differently from the plan: the section and line of the plan, what it said, what was built instead. One row per deviation. Small ones count — they are the cheapest signal for the next planner. Write "None — executed verbatim" if empty.

| # | Plan section | Plan said | Built instead |
| --- | --- | --- | --- |
| D1 | §2.8 `inertia.jsx` (line 229) | "Registry entries products/index plus products/show plus alerts/index already exist from 001 through 003 … No new registry entry in 004. No other change." | No change built (as planned), but the premise is false: the registry in `app/frontend/entrypoints/inertia.jsx:8-12` holds only `home/index`, `products/index`, `products/show` — no `alerts/index`, so `/alerts` cannot resolve. 004 left it untouched; the gap stays with 003 (user decision 2026-12-02). As the stale-context remediation, `architecture.md` §1's `Target-price alerts (in-app)` row was corrected from `not started` to `building (003 in progress)`. |
| D2 | §2.8 `products/show.jsx` (line 239) | show keeps the "target inline error" state, i.e. 003's target form exists on the page | No change built beyond the plan, but the premise is false: `app/frontend/pages/products/show.jsx` has no target form at all. 004 added only the management section and the paused badge; the target form stays with 003 (user decision 2026-12-02). |
| D3 | §3 fixtures ("003 rows unread_hit and read_hit unchanged") | Appending `removable_unread` would leave 003's tests green untouched | 003's `test/integration/alerts_test.rb` hard-codes *global* alert counts, so three assertions were adapted: `alerts.size` 2 → 3, `Alert.unread.count` 1 → 2, and the newest-alert assertions re-pointed (removable_unread now sorts first; the target_watch alert asserted explicitly via `find`). Every assertion stays at least as strict (user decision 2026-12-02). |
| D4 | §3 fixture data vs §5 step 2 (model tests) | The §3 rows (`pausable_watch`, `removable_watch`) would be the model tests' data | The four model tests create their own records inline (`B0PAUSE01`, `B0REMOVE9`) because the fixtures are appended one build step *after* the model tests are written and run; §3's rows are used by the sweep and HTTP tests instead. |
| D5 | §2.8 `products/show.jsx` change list | Change = management section with pause/resume/remove only | Also rendered a Paused badge next to the show-page title, so AC4's "tracked list **or** the product page" holds on both surfaces. |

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
  Cause: stale-context
  Evidence: 004 doc line 229 claims the `alerts/index` registry entry already exists; `app/frontend/entrypoints/inertia.jsx:8-12` registers only home/index, products/index, products/show. Commit eb323f4 (003, 2026-12-02) never touched that file, and 003's doc is `Status: building` with build-order step 7 unfinished.
  Why the plan missed it: 004 was written 2026-11-25 against 003's plan rather than 003's build, and its §5 step 1 prerequisite gate listed only backend files — nothing verified the frontend state §2.8 assumed.
  Fix applied: 004 executed verbatim with no edit to `inertia.jsx` (user decision 2026-12-02); the missing registry entry remains 003's step 7 to finish. As the stale-context remediation required here, architecture.md §1's "Target-price alerts (in-app)" row now reads `building (003 in progress)` instead of `not started`, so the table stops describing 003's committed backend as untouched.
  Follow-up: update architecture.md §1 — done in this run (see Fix applied); 003 completes build-order step 7 (registry entry + show target form).

D2
  Cause: stale-context
  Evidence: 004 doc line 239 assumes 003's target form and its inline error state on `products/show`; `app/frontend/pages/products/show.jsx` contains no target form or target error rendering, and eb323f4's stat omits both `show.jsx` and `inertia.jsx`.
  Why the plan missed it: same assumption as D1 — 004 recorded 003's planned frontend as built truth while 003 was still `building`.
  Fix applied: 004 added only the management section and paused badge to `products/show.jsx`; the target set/clear form remains out of 004's scope per §1.5 (user decision 2026-12-02).
  Follow-up: update architecture.md §1 (same fix as D1, so the table stops describing 003 as untouched) and re-plan the remainder as 003 — 003 resumes and finishes build-order step 7.

D3
  Cause: plan-gap
  Evidence: test/integration/alerts_test.rb:16 (`assert_equal 2, alerts.size`), :19 (newest alert asserted to be unread_hit at 279_900), :28 (`assert_equal 1, Alert.unread.count`) failed after the §3 fixture `removable_unread` was appended — "Expected: 2, Actual: 3" and "Expected: 1, Actual: 2" in `bin/rails test` (78 runs, 2 failures). The alerts list is global (app/controllers/alerts_controller.rb:11).
  Why the plan missed it: §3 only promised to leave 003's fixture *rows* unchanged and never checked 003's assertions, which count every alert in the database rather than one product's alerts.
  Fix applied: adapted the three assertions to the fixture-inclusive truth (3 alerts total, 2 unread) and re-pointed the newest-alert block — `alerts.first` now asserted as removable_unread, the target_watch alert asserted via `find` with its original values (user decision 2026-12-02).
  Follow-up: none — the assertions are at least as strict as before; 003 records them in its own close-out.

D4
  Cause: plan-gap
  Evidence: §5 step 2 runs `bin/rails test test/models/product_test.rb` before §5 step 3 appends the §3 fixtures, so `test/models/product_test.rb:158-197` had to create its records inline with URLs (B0PAUSE01, B0REMOVE9) kept distinct from the fixture URLs (B0PAUSABLE1, B0REMOVE01).
  Why the plan missed it: §3 and §4 present the fixture rows as "the data" without noting the fixtures land one build step after the model tests are written and run.
  Fix applied: model tests create their own records inline (the file's existing style); the §3 fixtures are consumed by the sweep tests and the HTTP tests, which run at steps 4+.
  Follow-up: none — the split is structural to the build order; a future doc that wants fixture-backed model tests should append the fixtures first.

D5
  Cause: plan-gap
  Evidence: §1.4 AC4 requires an explicit paused badge when "the tracked list or the product page is viewed", while §2.8's `products/show.jsx` entry enumerates only the pause/resume/remove controls; the badge was added next to the show-page title (app/frontend/pages/products/show.jsx, title block).
  Why the plan missed it: §2.8 listed the controls to add on show but never named the AC4 badge the same page must render.
  Fix applied: a Paused badge renders next to the show-page title whenever `product.status === 'paused'`, matching the list badge; both surfaces now satisfy AC4.
  Follow-up: none — no name, table, or rule changed.
```

Set `Status: done` only after §7 and §8 are filled and every §6 box is ticked.
