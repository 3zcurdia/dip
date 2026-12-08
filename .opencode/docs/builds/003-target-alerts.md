# Build: 003 — Target alerts

<!--
File name: .opencode/docs/builds/003-target-alerts.md, same NNN and name as
the product doc.
-->

**Product doc:** `.opencode/docs/features/003-target-alerts.md`
**Planned:** 2026-12-08 at commit `ecc75a2`
**Steps:** 7

> **Read this before anything else.** Feature 003 is `building` in its product
> doc and its code exists in the cumulative checkout at `HEAD`. This doc
> records that surface and is the reference `implement-feature` uses to finish
> and close the feature out. The product doc's §2 was written for the Inertia
> frontend replaced on 2026-12-04 (commit `e66b56a`); timestamps now render
> through `local_time_tag` (commit `7a519eb`) and feature 006 (commit
> `7d27e30`) changes how a repeated price is recorded, which the alert rules
> read. Where they disagree, this doc governs.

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

Let the user set a target price on a product and raise one in-app alert when a
check records a price at or below it, with an unread badge in the header and
an alerts list that clears on view. The user is whoever can reach Dip: there
are no accounts.

### 2.2 Read before step 1

- `app/models/product.rb` — the model this feature extends.
- `app/services/prices/recheck.rb` — the check that raises the alert.
- `app/services/products/create.rb` — the add flow that accepts an optional
  target.
- `app/controllers/products_controller.rb` — `index`, `show`, `new`, `create`.
- `app/views/products/show.html.erb` and `_product.html.erb` — the surfaces
  that show the target and the hit badge.
- `app/views/layouts/_site_header.html.erb` — where the unread badge lives.
- `app/controllers/application_controller.rb` — `helper_method` for the badge.
- `test/models/product_test.rb` — the target test style.
- `.opencode/docs/builds/002-price-checks.md` §2.3 and §2.4 — commands and
  conventions.

### 2.3 Commands

| Purpose | Command | Pass |
| --- | --- | --- |
| Run one test file | `bin/rails test test/models/alert_test.rb` | exit 0, all tests pass |
| Run all tests | `bin/rails test` | exit 0, `0 failures, 0 errors` |
| Migrate | `bin/rails db:migrate` | exit 0 |
| Lint | `bin/rubocop` | exit 0 |
| Full pipeline | `bin/ci` | exit 0 |

### 2.4 Conventions

1. **One unread alert per product at a time.** Tell: `Prices::Recheck`
   creates an alert only when `!product.has_unread_alert?`.
2. **The alert stores a snapshot.** Tell: `alerts` carries `price_cents`,
   `currency` and `target_cents`; it does not read the product later.
3. **The target is money in minor units plus a currency.** Tell:
   `target_price_cents` plus `target_currency` (default `MXN`).
4. **The typed target and the scraped price share one parser.** Tell:
   `Product#target_text=` calls `Prices::ParsePrice.call`.
5. **A failed save re-renders with 422; a success redirects with 303.** Tell:
   `render :new, status: :unprocessable_content` and
   `redirect_to ..., status: :see_other`.
6. **The badge is computed in the layout, after the action.** Tell: the
   alerts action marks alerts read before the layout calls
   `unread_alerts_count`.
7. **No accounts.** Tell: alerts are global; there is no user column.

## 3. Preconditions

| Check | Command | Expect |
| --- | --- | --- |
| Clean working tree | `git status --short` | empty output |
| 002 is built | `grep -n "class Prices::Recheck" app/services/prices/recheck.rb` | one line prints |
| Target columns absent | `grep -n "target_price_cents" db/schema.rb` | prints no lines |
| Alerts table absent | `grep -n "create_table \"alerts\"" db/schema.rb` | prints no lines |

## 4. Steps

### Step 1 — Targets and alerts schema, Alert model

**Covers:** AC2, AC4
**Files:**
- create `db/migrate/<timestamp>_add_targets_and_create_alerts.rb`
- create `app/models/alert.rb`
- edit `app/models/product.rb` — add `has_many :alerts`
- create `test/models/alert_test.rb`

**Do:**
1. Create the migration with these exact contents:

```ruby
class AddTargetsAndCreateAlerts < ActiveRecord::Migration[8.1]
  def change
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

    add_index :alerts, [ :product_id, :read_at ]
  end
end
```

2. Create `app/models/alert.rb` exactly as at `HEAD`:

```ruby
class Alert < ApplicationRecord
  belongs_to :product

  scope :unread, -> { where(read_at: nil) }
  scope :ordered, -> { order(created_at: :desc, id: :desc) }

  validates :price_cents, presence: true, numericality: { greater_than: 0 }
  validates :currency, presence: true
  validates :target_cents, presence: true, numericality: { greater_than: 0 }

  def self.mark_viewed!(ids)
    unread.where(id: ids).update_all(read_at: Time.current.utc)
  end
end
```

3. Add `has_many :alerts, dependent: :destroy` next to
   `has_many :price_observations` in `Product`.
4. Create `test/models/alert_test.rb` with three tests:
   `"unread scope returns only unread alerts"`,
   `"ordered scope sorts newest first"`,
   `"mark_viewed! marks given ids read and counts them"` (asserts the return
   value equals the number of unread ids passed and that `read_at` is set).

**Validate:** `bin/rails db:migrate && bin/rails db:test:prepare && bin/rails test test/models/alert_test.rb`

**Expect:** the migration prints two `add_column` lines and
`create_table(:alerts)`; the run reads `3 runs, 0 failures, 0 errors`.

**If it fails:** a fixture error naming `alerts` before fixtures exist means
`fixtures :all` loads `test/fixtures/alerts.yml` — add that fixture file in
step 3, or create the tests with inline records.

### Step 2 — Target price on the product

**Covers:** AC1, AC5, AC7
**Files:**
- edit `app/models/product.rb` — target validation, virtual attribute and
  predicates
- edit `test/models/product_test.rb` — add the target tests

**Do:**
1. Add to `app/models/product.rb`:
   - `validates :target_price_cents, numericality: { greater_than: 0 }, allow_nil: true`;
   - `validates :target_currency, presence: true`;
   - `validate :target_text_is_positive_price`;
   - `target_text` returning nil or `"<pesos>.<centavos>"`;
   - `target_text=(raw)` clearing on blank, parsing through
     `Prices::ParsePrice.call`, setting `target_currency = "MXN"` on success,
     and setting `@target_text_invalid = true` on nil or non-positive cents;
   - `target_set?` as `target_price_cents.present?`;
   - `target_hit_by?(price_cents)` returning false for nil target or nil
     price and `price_cents <= target_price_cents` otherwise;
   - the private `target_text_is_positive_price` adding
     `"must be a positive price"` on `:target_text`.
2. Add to `test/models/product_test.rb` the tests
   `"target_text setter parses valid price to cents"` (3000.00 → 300000),
   `"target_text blank clears the target"`,
   `"target rejects zero and negative cents"`,
   `"target_hit_by? hits at or below target only"` (equal and below true,
   above false, nil target false),
   `"has_unread_alert? reflects unread alerts"` (true with one unread alert,
   false after it is read).

**Validate:** `bin/rails test test/models/product_test.rb`

**Expect:** `17 runs, 0 failures, 0 errors`.

**If it fails:** `target_text` returning `"3000.0"` means the cents part was
not zero-padded; use `format("%02d", cents % 100)`.

### Step 3 — Raise alerts during a check

**Covers:** AC2, AC3, AC6
**Files:**
- edit `app/services/prices/recheck.rb` — the alert branch inside the
  transaction
- create `test/fixtures/alerts.yml`
- edit `test/fixtures/products.yml` — add `target_watch`,
  `no_target_watch`, `paused_target_watch`
- edit `test/fixtures/price_observations.yml` — add the target fixtures
- edit `test/services/prices/recheck_test.rb` — add the alert tests
- edit `test/jobs/prices/check_job_test.rb` — add the alert sweep test

**Do:**
1. Inside the success transaction in `Prices::Recheck#call`, after
   `record_success!`, add:

```ruby
      if product.target_hit_by?(recorded.price_cents) && !product.has_unread_alert?
        product.alerts.create!(
          price_cents: recorded.price_cents,
          currency: "MXN",
          target_cents: product.target_price_cents
        )
      end
```

2. Create `test/fixtures/alerts.yml` with `unread_hit` (product
   `target_watch`, 279900, MXN, target 300000, `read_at:` nil, created
   `2026-11-25 10:05:00 UTC`) and `read_hit` (same product, 289900, target
   300000, `read_at: 2026-11-25 09:30:00 UTC`, created
   `2026-11-25 09:05:00 UTC`).
3. Add the three product fixtures and their observations exactly as at
   `HEAD` (`target_watch` with `target_price_cents: 300000`,
   `no_target_watch`, `paused_target_watch` with `status: paused` and target
   200000), and the observations `target_watch_first`, `no_target_first`,
   `paused_target_first`.
4. Add to `test/services/prices/recheck_test.rb` the tests
   `"creates one unread alert when price hits target"`,
   `"creates no duplicate while an unread alert exists"`,
   `"creates a new alert after the prior alert was read"`,
   `"creates no alert when price is above target"`,
   `"creates no alert and records failure on scrape failure"`,
   `"creates no alert for a product with no target"`.
5. Add to `test/jobs/prices/check_job_test.rb`
   `"sweep raises alerts only for checkable hits"`.

**Validate:** `bin/rails test test/services/prices/recheck_test.rb test/jobs/prices/check_job_test.rb`

**Expect:** `14 runs and 5 runs`, both `0 failures, 0 errors`.

**If it fails:** a second alert appears after the first, `has_unread_alert?`
is not consulted or the prior alert's `read_at` was set in the fixture; leave
`unread_hit` unread.

### Step 4 — Target on the add form and the edit page

**Covers:** AC1, AC5, AC7
**Files:**
- edit `app/services/products/create.rb` — `target_text:` keyword and
  assignment
- edit `app/controllers/products_controller.rb` — permit `:target_text`, add
  `edit` and `update`, extend `set_product`
- edit `config/routes.rb` — add `:edit, :update`
- edit `app/views/products/_form.html.erb` — the target field
- create `app/views/products/edit.html.erb`
- edit `app/views/products/show.html.erb` — the target section and hit badge
- edit `app/views/products/_product.html.erb` — the target line and hit badge
- edit `test/services/products/create_test.rb` — target tests
- edit `test/integration/products_test.rb` — target add tests
- edit `test/integration/products_show_test.rb` — edit form test

**Do:**
1. Change `Products::Create` to accept `target_text: nil`, assign
   `product.target_text = target_text if target_text.present?`, and keep the
   rest unchanged.
2. In `ProductsController`:
   - `create` passes `target_text: product_params[:target_text]`;
   - add `edit` (empty body) and `update` as at `HEAD`
     (`@product.target_text = product_params[:target_text]`; on save redirect
     to `product_path` with `notice: "Target price updated."` and
     `:see_other`; otherwise `render :edit, status: :unprocessable_content`);
   - permit `:target_text` in `product_params`;
   - extend `set_product` to `[ :show, :edit, :update ]`.
3. Add `:edit, :update` to `resources :products`.
4. Add the target field to `_form.html.erb`: label
   `Target price (optional, MXN)`, `text_field :target_text` with id
   `product-target`, `aria-invalid` on error, and a
   `products/field_error` with id `product-target-error`.
5. Create `edit.html.erb`: `content_for :title, "Target price ·
   #{@product.title}"`, a back link, `h1 Target price`, the product title,
   a `form_with model: @product, scope: :product, method: :patch` with the
   target field (value `params.dig(:product, :target_text) ||
   @product.target_text`), a `Save target` submit and a cancel link.
6. In `show.html.erb` add a `Target price` section: when `target_set?`, the
   sentence `Dip alerts you when the price reaches <money>.`; otherwise
   `No target set.`; a link `Change target` or `Set a target` to
   `edit_product_path`. Add a `Target reached` badge in the header block when
   `has_unread_alert?`.
7. In `_product.html.erb` add the target line when `target_set?` and the
   `Target reached` badge when `has_unread_alert?`.
8. Add the tests: in `create_test.rb`
   `"creates product with valid optional target"` and
   `"saves nothing and errors on invalid target text"`; in
   `products_test.rb` `"POST /products with valid target saves and shows
   target"`, `"POST /products with invalid target renders errors
   unprocessable_content"`, `"PATCH /products/:id changes the target and
   retargets future checks"`, `"PATCH /products/:id with blank target clears
   the target"`, `"PATCH /products/:id with an invalid target re-renders the
   edit form"`; in `products_show_test.rb`
   `"GET /products/:id/edit renders the target form"`.

**Validate:** `bin/rails test test/services/products/create_test.rb test/integration/products_test.rb test/integration/products_show_test.rb`

**Expect:** all files pass, `0 failures, 0 errors`.

**If it fails:** a `ActionController::ParameterMissing` 400 means the form is
not scoped under `:product`; keep `scope: :product`.

### Step 5 — Alerts list, badge and route

**Covers:** AC4
**Files:**
- create `app/controllers/alerts_controller.rb`
- edit `config/routes.rb` — `resources :alerts, only: [ :index ]`
- create `app/views/alerts/index.html.erb`
- edit `app/controllers/application_controller.rb` — `helper_method
  :unread_alerts_count` and the private method
- edit `app/views/layouts/_site_header.html.erb` — the badge
- create `test/integration/alerts_test.rb`

**Do:**
1. Create `AlertsController#index` as at `HEAD`:
   `Alert.mark_viewed!(Alert.unread.pluck(:id))` then
   `@alerts = Alert.ordered.includes(:product)`.
2. Add `resources :alerts, only: [ :index ]` to the routes.
3. Create `alerts/index.html.erb`: `h1 Alerts`, an empty state paragraph, or
   a `ul#alerts` with one `li#dom_id(alert)` per alert showing the product
   thumbnail, a link to the product, `Reached the target: <money> (target
   <money>)` and `local_time_tag(alert.created_at)`.
4. In `ApplicationController` add
   `helper_method :unread_alerts_count` and the private method
   `@unread_alerts_count ||= Alert.unread.count`.
5. In `_site_header.html.erb` add an `Alerts` nav link whose badge
   `span#unread-alerts-badge` renders `unread_alerts_count` when positive,
   with `aria-label="<n> unread alerts"`.
6. Create `test/integration/alerts_test.rb` with the tests
   `"GET /alerts lists the alerts newest first with their product"`,
   `"GET /alerts marks viewed alerts read and clears the badge"`,
   `"other pages show the unread badge"`,
   `"GET /alerts shows empty state when no alerts exist"`,
   `"GET /products/:id shows target and hit notice"`, and
   `"GET /alerts hands the browser the UTC instants to render in local time"`
   (asserts each row has a `time[data-controller="local-time"]` with the
   fixture's UTC `datetime`).

**Validate:** `bin/rails test test/integration/alerts_test.rb`

**Expect:** `6 runs, 0 failures, 0 errors`.

**If it fails:** the badge is still visible after visiting `/alerts` means
`mark_viewed!` ran after the layout rendered; call it at the top of `index`.
A missing `alerts/index` template means the file is `alerts/index.html.erb`,
not `alert/index.html.erb`.

### Step 6 — Paused products never alert

**Covers:** AC6
**Files:**
- edit `test/jobs/prices/check_job_test.rb`

**Do:**
1. Confirm `Product.checkable` selects only `active` products, so a paused
   product never reaches `Prices::Recheck`.
2. Add the test `"sweep raises alerts only for checkable hits"` if it is not
   already present from step 3.

**Validate:** `bin/rails test test/jobs/prices/check_job_test.rb`

**Expect:** `5 runs, 0 failures, 0 errors`.

**If it fails:** a paused target fixture gains an alert means `checkable` uses
`where.not(status: "paused")`; use `where(status: "active")`.

### Step 7 — Gate and architecture

**Covers:** docs
**Files:**
- edit `.opencode/docs/architecture.md` — the §1 alerts row

**Do:**
1. Run the full suite. If every acceptance criterion passes, change the §1
   row to exactly:

| Area | Status |
| --- | --- |
| Target-price alerts (in-app) | built |

2. If any acceptance criterion fails, leave the row as
   `| Target-price alerts (in-app) | building (003 in progress) |` and stop
   and report.

**Validate:** `grep -n "Target-price alerts (in-app)" .opencode/docs/architecture.md`

**Expect:** one line prints and ends with `| built |`.

**If it fails:** the line still reads `building (003 in progress)` because
step 1's condition was not met; report the failing AC.

## 5. Final validation

| # | Command | Expect |
| --- | --- | --- |
| 1 | `bin/rubocop` | exit 0 |
| 2 | `bin/rails test` | exit 0, `0 failures, 0 errors` |
| 3 | `bin/ci` | exit 0 |
| 4 | `grep -rn "authenticate\|Current\." app/` | prints no lines |
| 5 | `grep -n "Target-price alerts (in-app)" .opencode/docs/architecture.md` | `built` |

Acceptance criteria.

| AC | Proven by | Command | Expect |
| --- | --- | --- | --- |
| AC1 | target saved from add form and shown | `bin/rails test test/integration/products_test.rb` | all pass |
| AC2 | one unread alert on a hit | `bin/rails test test/services/prices/recheck_test.rb` | all pass |
| AC3 | no duplicate while unread | `bin/rails test test/services/prices/recheck_test.rb` | all pass |
| AC4 | alerts list clears the badge | `bin/rails test test/integration/alerts_test.rb` | all pass |
| AC5 | target change and clear retarget checks | `bin/rails test test/integration/products_test.rb` | all pass |
| AC6 | above-target and failed checks create no alert | `bin/rails test test/services/prices/recheck_test.rb test/jobs/prices/check_job_test.rb` | all pass |
| AC7 | zero, negative or non-numeric target rejected | `bin/rails test test/models/product_test.rb test/services/products/create_test.rb` | all pass |
