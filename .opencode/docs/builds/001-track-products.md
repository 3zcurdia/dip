# Build: 001 — Track products

<!--
File name: .opencode/docs/builds/001-track-products.md, same NNN and name as
the product doc. Written after both interviews. Executed by implement-feature.
-->

**Product doc:** `.opencode/docs/features/001-track-products.md`
**Planned:** 2026-12-08 at commit `ecc75a2`
**Steps:** 8

> **Read this before anything else.** Feature 001 is `done`. This doc records
> its built surface in the cumulative checkout at `HEAD`; it is the reference
> `implement-feature` checks the feature against, not a from-scratch bootstrap
> of the repository. The product doc's §2 was written for the Inertia frontend
> that was replaced on 2026-12-04 (commit `e66b56a`) by classic ERB views on
> Hotwire. Where they disagree, this doc governs. Where a file also carries
> code owned by a later feature, the step names the part 001 owns and says so.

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

Let the user paste an amazon.com.mx product URL and keep the product in a
tracked list that shows its title, image, current price and change since the
first reading, with every page read running in the background. The user is
whoever can reach Dip: there are no accounts and no sign-in.

### 2.2 Read before step 1

- `.opencode/docs/architecture.md` §2, §4–§8 — the command list, the layer
  rules, the money/UTC rules, the ERB conventions and the Minitest contract.
- `app/models/application_record.rb` — the abstract base every model inherits.
- `app/controllers/application_controller.rb` — `allow_browser`, the pagy
  include and the alert badge helper.
- `app/jobs/application_job.rb` — the abstract Active Job base.
- `test/test_helper.rb` — `parallelize` and `fixtures :all`.
- `config/routes.rb` — the existing `GET /up` route, written out in step 5.
- `app/views/layouts/application.html.erb` — the layout every view renders in.
- `.opencode/docs/builds/000-project-setup.md` §2.3 and §2.4 — the commands
  and conventions this build reuses.

The nearest implementation of the same shape comes from 000: one controller
action per route, one ERB template per action, Minitest with `assert_select`.

### 2.3 Commands

| Purpose | Command | Pass |
| --- | --- | --- |
| Run one test file | `bin/rails test test/models/product_test.rb` | exit 0, all tests in the file pass |
| Run all tests | `bin/rails test` | exit 0, summary reads `0 failures, 0 errors` |
| Migrate | `bin/rails db:migrate` | exit 0 |
| Reset test database | `bin/rails db:test:prepare` | exit 0 |
| Lint | `bin/rubocop` | exit 0, `no offenses detected` |
| Build CSS | `yarn build:css` | exit 0 |
| Full pipeline | `bin/ci` | exit 0, every step passed |
| nojx smoke | `node_modules/.bin/nojx <url> --scrape-file config/nojx/amazon_mx_product.json` | exit 0, one JSON object on stdout |

### 2.4 Conventions

1. **Money is integer minor units plus a currency.** Never a float. Tell:
   every price column ends in `_cents`, every money column has a sibling
   `currency`.
2. **Times are stored and displayed in UTC.** Tell: `observed_at` is written
   with `Time.current.utc` and displayed with `format_timestamp`.
3. **Uniqueness is a database index and a validation.** Tell:
   `add_index :products, :source_url, unique: true` plus
   `validates :source_url, uniqueness: true`.
4. **Redirect after a mutation uses `see_other`; a failed form uses
   `unprocessable_content`.** Tell: `redirect_to ... status: :see_other` and
   `render :new, status: :unprocessable_content`.
5. **Controllers stay thin.** Tell: `index` sets `@products` and paginates;
   `create` calls `Products::Create` and branches on `persisted?`.
6. **Pages are ERB on Hotwire.** Tell: every action has
   `app/views/<controller>/<action>.html.erb`; forms are `form_with`; the
   list subscribes to `"products"` with `turbo_stream_from`.
7. **No accounts, no authorization.** Tell: no `authenticate`, no `Current`,
   no user columns.
8. **The selector spec is a file, not a string in code.** Tell:
   `config/nojx/amazon_mx_product.json` exists and is passed as `spec_path:`.

## 3. Preconditions

| Check | Command | Expect |
| --- | --- | --- |
| Clean working tree | `git status --short` | empty output |
| Scaffold is green | `bin/ci` | exit 0 |
| 000 is built | `grep -n "root \"home#index\"" config/routes.rb` | one line prints |
| Products table absent | `grep -n "create_table \"products\"" db/schema.rb` | prints no lines |
| nojx installed | `test -x node_modules/.bin/nojx` | exit 0 |
| CSS built | `test -f app/assets/builds/application.css` | exit 0 |

## 4. Steps

### Step 1 — Migration and models

**Covers:** AC2, AC3, AC4
**Files:**
- create `db/migrate/<timestamp>_create_products_and_price_observations.rb`
- create `app/models/product.rb`
- create `app/models/price_observation.rb`
- create `test/models/product_test.rb`

**Do:**
1. Create the migration with these exact contents (the timestamp is the
   builder's run time):

```ruby
class CreateProductsAndPriceObservations < ActiveRecord::Migration[8.1]
  def change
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
    add_index :price_observations, [ :product_id, :observed_at ]
  end
end
```

2. Create `app/models/price_observation.rb`:

```ruby
class PriceObservation < ApplicationRecord
  belongs_to :product

  scope :chronological, -> { order(observed_at: :asc, id: :asc) }

  validates :price_cents, presence: true, numericality: { greater_than: 0 }
  validates :currency, presence: true
  validates :observed_at, presence: true
end
```

3. Create `app/models/product.rb` with exactly these members (no `status`,
   no target members, no `record_success!`/`record_failure!`; later features
   add those):

```ruby
class Product < ApplicationRecord
  has_many :price_observations, dependent: :destroy

  scope :ordered, -> { order(created_at: :desc, id: :desc) }

  # Rails applies this on assignment and before validation.
  normalizes :source_url, with: ->(source_url) { Product.normalize_url(source_url) if source_url.present? }

  validates :title, presence: true
  validates :source_url, presence: true, uniqueness: true
  validate :source_url_is_amazon_mx_product_page

  def self.normalize_url(raw)
    raise ArgumentError, "url is required" if raw.blank?

    candidate = raw.strip
    uri = URI.parse(candidate)
    path = uri.path.to_s
    canonical = path.match(%r{(/dp/|/gp/(?:product/)?)([^/?#]+)})
    canonical_path = canonical ? "#{canonical[1]}#{canonical[2]}" : path

    "https://#{uri.host.to_s.downcase}#{canonical_path}"
  rescue URI::InvalidURIError
    raw
  end

  def store_url
    source_url if URI.parse(source_url.to_s).is_a?(URI::HTTPS)
  rescue URI::InvalidURIError
    nil
  end

  def current_observation
    price_observations.chronological.last
  end

  def current_price_cents
    current_observation&.price_cents
  end

  def price_change_cents
    first = price_observations.chronological.first
    last = price_observations.chronological.last
    return 0 if first.nil? || last.nil? || first.id == last.id

    last.price_cents - first.price_cents
  end

  # 001 definition: a product is pending until its first reading lands.
  # 002 extends this with the last_checked_at check.
  def pending?
    price_observations.empty?
  end

  private

  def source_url_is_amazon_mx_product_page
    return if source_url.blank?

    uri = URI.parse(source_url)
    host = uri.host.to_s.downcase
    amazon_mx = host == "amazon.com.mx" || host.end_with?(".amazon.com.mx")
    product_path = uri.path.to_s.match?(%r{/(?:dp|gp)/[^/]+})
    errors.add(:source_url, "must be an amazon.com.mx product page URL") unless amazon_mx && product_path
  rescue URI::InvalidURIError
    errors.add(:source_url, "must be an amazon.com.mx product page URL")
  end
end
```

4. Create `test/models/product_test.rb` with these tests and assertions:

```ruby
require "test_helper"

class ProductTest < ActiveSupport::TestCase
  test "normalize_url canonicalizes dp URLs" do
    raw = "http://WWW.amazon.com.mx/Silla-Gamer/dp/B0MT01?tag=aff-20&ref=sr_1_1#reviews"
    assert_equal "https://www.amazon.com.mx/dp/B0MT01", Product.normalize_url(raw)

    gp = "https://amazon.com.mx/gp/product/B0MT02?psc=1"
    assert_equal "https://amazon.com.mx/gp/product/B0MT02", Product.normalize_url(gp)
  end

  test "source_url is normalized on assignment and before validation" do
    product = Product.new(title: "La silla gamer", source_url: "http://WWW.amazon.com.mx/Silla/dp/B0MT06?tag=aff")
    assert_equal "https://www.amazon.com.mx/dp/B0MT06", product.source_url

    product.source_url << "?ref=other"
    product.valid?

    assert_equal "https://www.amazon.com.mx/dp/B0MT06", product.source_url
  end

  test "source_url uniqueness rejects normalized duplicates" do
    Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/Silla/dp/B0MT03?tag=aff")

    duplicate = Product.new(title: "Otra silla", source_url: "https://www.amazon.com.mx/Otra/dp/B0MT03?ref=other")

    refute duplicate.valid?
    assert duplicate.errors.of_kind?(:source_url, :taken)
  end

  test "price_change_cents is zero with one observation" do
    product = Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/dp/B0MT04")
    product.price_observations.create!(price_cents: 249_900, currency: "MXN", observed_at: Time.utc(2026, 11, 24, 10))

    assert_equal 0, product.price_change_cents
  end

  test "current_price_cents follows latest observation" do
    product = Product.create!(title: "La silla gamer", source_url: "https://www.amazon.com.mx/dp/B0MT05")
    newest = product.price_observations.create!(price_cents: 239_900, currency: "MXN", observed_at: Time.utc(2026, 11, 25, 10))
    product.price_observations.create!(price_cents: 249_900, currency: "MXN", observed_at: Time.utc(2026, 11, 24, 10))

    assert_equal 239_900, product.current_price_cents
    assert_equal newest, product.current_observation
  end

  test "pending? is true while the product has no reading" do
    product = Product.create!(title: "B0PEND01", source_url: "https://www.amazon.com.mx/dp/B0PEND01")

    assert product.pending?

    product.price_observations.create!(price_cents: 123_456, currency: "MXN", observed_at: Time.utc(2026, 12, 4, 10))

    refute product.pending?
  end

  test "store_url returns only https URLs" do
    product = Product.new(title: "La silla gamer", source_url: "https://www.amazon.com.mx/dp/B0MT07")

    assert_equal "https://www.amazon.com.mx/dp/B0MT07", product.store_url
  end
end
```

**Red check:** `bin/rails test test/models/product_test.rb` must fail with an
error naming `Product` or `price_observations` before the migration and models
exist.

**Validate:** `bin/rails db:migrate && bin/rails db:test:prepare && bin/rails test test/models/product_test.rb`

**Expect:** the migration prints `create_table(:products)` and
`create_table(:price_observations)`; the run reads `7 runs, 0 failures, 0
errors`.

**If it fails:** `NameError: uninitialized constant Product` means the model
file name or class name is wrong (Zeitwerk expects `product.rb` → `Product`).
A uniqueness failure without an index means the migration was not re-run.

### Step 2 — Selector spec, nojx client and fake binary

**Covers:** AC1, AC5
**Files:**
- create `config/nojx/amazon_mx_product.json`
- create `app/services/nojx/client.rb`
- create `test/support/bin/fake_nojx`
- create `test/services/nojx/client_test.rb`

**Do:**
1. Create `config/nojx/amazon_mx_product.json`:

```json
{
  "title": { "css": "#productTitle", "type": "value", "value": "text" },
  "price": { "css": ".a-price .a-offscreen", "type": "value", "value": "text" },
  "image": { "css": "#landingImage", "type": "value", "value": "attr:src" }
}
```

2. Create `app/services/nojx/client.rb` exactly as it exists at `HEAD`: the
   class-level `DEFAULT_BIN = "node_modules/.bin/nojx"`, the `attr_writer
   :default_bin`, `call(url:, spec_path:, bin: default_bin)` returning the
   parsed Hash or `nil` (non-zero exit, non-JSON stdout, missing binary, a
   non-Hash payload), raising `Errno::ENOENT` only when `spec_path` does not
   exist, and `default_bin` returning `@default_bin || DEFAULT_BIN`.
3. Create `test/support/bin/fake_nojx` as an executable shell script
   (`chmod +x`) that keys on `$1`: `*B0FAIL*` prints an error to stderr and
   exits 1; `*B0NOTJSON*` prints HTML and exits 0; `*B0CAPTCHA*` prints
   `{"title": "Robot Check", "price": null, "image": null}`; the default
   prints `{"title": "La silla gamer", "price": "$1,234.56", "image":
   "https://m.media-amazon.com/images/I/example1.jpg"}`.
4. Create `test/services/nojx/client_test.rb` with these tests:

```ruby
require "test_helper"

class Nojx::ClientTest < ActiveSupport::TestCase
  SPEC = Rails.root.join("config/nojx/amazon_mx_product.json")
  FAKE = Rails.root.join("test/support/bin/fake_nojx").to_s

  test "returns parsed hash for a successful scrape" do
    data = Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0GOOD", spec_path: SPEC, bin: FAKE)

    assert_equal "La silla gamer", data["title"]
    assert_equal "$1,234.56", data["price"]
  end

  test "returns nil when the binary exits non-zero" do
    assert_nil Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0FAIL", spec_path: SPEC, bin: FAKE)
  end

  test "returns nil when stdout is not JSON" do
    assert_nil Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0NOTJSON", spec_path: SPEC, bin: FAKE)
  end

  test "returns the parsed hash when the scrape has no price key" do
    data = Nojx::Client.call(url: "https://www.amazon.com.mx/dp/B0CAPTCHA", spec_path: SPEC, bin: FAKE)

    refute_nil data
    assert_nil data["price"]
  end
end
```

**Red check:** `bin/rails test test/services/nojx/client_test.rb` must fail
with `uninitialized constant Nojx` before the client exists.

**Validate:** `bin/rails test test/services/nojx/client_test.rb`

**Expect:** `4 runs, 0 failures, 0 errors`.

**If it fails:** `Errno::ENOENT` means `FAKE` is not executable; run
`chmod +x test/support/bin/fake_nojx`. A JSON parse failure means the script
prints a trailing shell banner; keep only the `printf` line on stdout.

### Step 3 — Products::Create

**Covers:** AC1, AC3, AC4
**Files:**
- create `app/services/products/create.rb`
- create `test/services/products/create_test.rb`

**Do:**
1. Create `app/services/products/create.rb` with exactly the 001 members:
   `self.call(url:)`, `initialize(url)`, `call` that builds `Product.new`,
   returns an unpersisted product with the error
   `"must be an amazon.com.mx product page URL"` when `url` is blank, assigns
   `source_url`, sets `title` to the last path segment, returns the product
   when invalid, `save!`s it, enqueues `Products::FetchJob.perform_later(id)`
   and returns it; `rescue ActiveRecord::RecordNotUnique` adds
   `"has already been tracked"` on `:source_url`. No `target_text:` keyword
   in 001; 003 adds it.
2. Create `test/services/products/create_test.rb` with these tests and
   assertions:

```ruby
require "test_helper"

class Products::CreateTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "saves the product with a placeholder title and enqueues its first read" do
    product = nil

    assert_difference "Product.count", 1 do
      assert_no_difference "PriceObservation.count" do
        assert_enqueued_with(job: Products::FetchJob) do
          product = Products::Create.call(url: "https://www.amazon.com.mx/Silla-Gamer/dp/B0GOOD?tag=aff")
        end
      end
    end

    assert product.persisted?
    assert_equal "B0GOOD", product.title
    assert_equal "https://www.amazon.com.mx/dp/B0GOOD", product.source_url
    assert product.pending?
  end

  test "saves nothing and errors on duplicate URL" do
    Product.create!(title: "Duplicado existente", source_url: "https://www.amazon.com.mx/dp/B0DUPE99")
    product = nil

    assert_no_difference "Product.count" do
      assert_no_enqueued_jobs do
        product = Products::Create.call(url: "https://www.amazon.com.mx/Otra-Silla/dp/B0DUPE99?ref=dup")
      end
    end

    refute product.persisted?
    assert_match(/already/, product.errors[:source_url].join(" "))
  end

  test "saves nothing and errors on malformed URL" do
    product = nil

    assert_no_difference "Product.count" do
      product = Products::Create.call(url: "not a valid url")
    end

    refute product.persisted?
    assert_match(/amazon\.com\.mx product page/, product.errors[:source_url].join(" "))
  end

  test "saves nothing and errors on non amazon mx URL" do
    product = nil

    assert_no_difference "Product.count" do
      product = Products::Create.call(url: "https://example.com/dp/B0GOOD")
    end

    refute product.persisted?
    assert_match(/amazon\.com\.mx product page/, product.errors[:source_url].join(" "))
  end
end
```

**Red check:** run the file before the service exists; it must fail with
`uninitialized constant Products`.

**Validate:** `bin/rails test test/services/products/create_test.rb`

**Expect:** `4 runs, 0 failures, 0 errors`.

**If it fails:** `Products::FetchJob` undefined means the checkout is not at the
commit this record describes (`ecc75a2`); stop and report. Do not create the
job here: step 6 owns `app/jobs/products/fetch_job.rb`.

### Step 4 — Display helpers and fixtures

**Covers:** AC2
**Files:**
- create `app/helpers/application_helper.rb` — add `format_money`,
  `format_signed_change`, `format_timestamp`, `change_class`
- create `test/fixtures/products.yml`
- create `test/fixtures/price_observations.yml`
- create `test/helpers/application_helper_test.rb`

**Do:**
1. Write the four helper methods exactly as they exist at `HEAD`:
   `format_money(cents, currency = "MXN")` returns `"—"` for nil, uses `$`
   for MXN and `"#{currency} "` otherwise, and `number_to_currency` with
   `delimiter: ","`, `separator: "."`, `precision: 2`;
   `format_signed_change(cents, currency = "MXN")` prefixes `+` or `-`;
   `format_timestamp(time)` returns `"—"` for nil and
   `"%Y-%m-%d %H:%M:%S UTC"`; `change_class(cents)` returns `text-accent` for
   negative, `text-danger` for positive, `text-ink/70` for zero.
   At `HEAD` the file also carries `local_time_tag(time, format: "datetime",
   prefix: nil)`, added on 2026-12-07 (commit `7a519eb`): it emits a `<time
   datetime="…Z">` whose UTC text is the no-JavaScript fallback, and the
   Stimulus `local-time` controller rewrites it in the viewer's timezone.
   002 step 5 and 003 step 5 render it on the product and alerts pages.
2. Create `test/fixtures/products.yml` with `added_product`
   (`La silla gamer`, `https://www.amazon.com.mx/dp/B0EXAMPLE1`, image
   `https://m.media-amazon.com/images/I/example1.jpg`) and `duplicate_target`
   (`Duplicado existente`, `https://www.amazon.com.mx/dp/B0DUPE01`).
3. Create `test/fixtures/price_observations.yml` with `first_reading`
   (product `added_product`, 249900, MXN, `2026-11-24 10:00:00 UTC`) and
   `only_reading` (product `duplicate_target`, 99900, MXN, same time).
4. Create `test/helpers/application_helper_test.rb` with six tests named
   `"format_money"`, `"format_signed_change"`, `"format_timestamp"`,
   `"local_time_tag carries the UTC instant for the frontend local_time
   controller"`, `"local_time_tag takes a local format and a prefix for chart
   tooltips"` and `"local_time_tag renders a dash with no element when the
   time is missing"`, asserting:
   `format_money(249_900)` == `"$2,499.00"`, `format_money(nil)` == `"—"`,
   `format_money(123_456, "USD")` == `"USD 1,234.56"`;
   `format_signed_change(2_000)` == `"+$20.00"`,
   `format_signed_change(-2_000)` == `"-$20.00"`,
   `format_signed_change(0)` == `"$0.00"`;
   `format_timestamp(Time.utc(2026, 11, 25, 9))` ==
   `"2026-11-25 09:00:00 UTC"` and `format_timestamp(nil)` == `"—"`;
   `local_time_tag(Time.utc(2026, 11, 25, 9))` produces a `<time
   datetime="2026-11-25T09:00:00Z" data-controller="local-time"
   data-local-time-format-value="datetime">2026-11-25 09:00:00 UTC</time>`;
   `local_time_tag(..., format: "short-seconds", prefix: "$3,499.00")` renders
   that format and prefix with the text
   `"$3,499.00 — 2026-11-25 09:00:00 UTC"`; `local_time_tag(nil)` == `"—"`.

**Validate:** `bin/rails db:test:prepare && bin/rails test test/helpers/application_helper_test.rb`

**Expect:** `6 runs, 0 failures, 0 errors`.

**If it fails:** `number_to_currency` output with a comma decimal means
`separator:` was left at its default; set `separator: "."`.

### Step 5 — List, add form, routes and views

**Covers:** AC1, AC2, AC3, AC4, AC5
**Files:**
- create `app/controllers/products_controller.rb` — only `index`, `new`,
  `create` and `product_params`
- edit `config/routes.rb`
- create `app/views/products/index.html.erb`
- create `app/views/products/new.html.erb`
- create `app/views/products/_form.html.erb` — the URL field only; 003 adds
  the target field
- create `app/views/products/_product.html.erb` — the price, thumbnail and
  amazon link; 002 adds the failure note, 003 the target line, 004 the paused
  badge
- create `app/views/products/_price.html.erb`
- create `app/views/products/_thumbnail.html.erb`
- create `app/views/products/_field_error.html.erb`
- create `test/integration/products_test.rb` — the 001 tests

**Do:**
1. Add to `config/routes.rb`, above the `namespace :admin` block:

```ruby
  root "products#index"

  resources :products, only: [ :index, :new, :create ]
```

2. Write `ProductsController` with `index` (`Product.ordered.includes(
   :price_observations)`, paginated in step 7; before then `@products =
   Product.ordered.includes(:price_observations)`), `new` (`Product.new`),
   `create` (calls `Products::Create.call(url: product_params[:url])`; when
   persisted, `redirect_to products_path, notice: "Product added. Dip is
   reading its first price.", status: :see_other`; otherwise
   `render :new, status: :unprocessable_content`), and the private
   `product_params` permitting `:url` under `params.require(:product)`.
3. Write the views with these stable contracts:
   - `index`: `content_for :title, "Tracked products"`, an `h1`
     `Tracked products`, a link `Add product` to `new_product_path`, an empty
     state paragraph, `turbo_stream_from "products"` and a `ul#products`
     rendering `_product` for each product.
   - `_product`: `li#dom_id(product).card`, thumbnail, title linking to
     `product_path` (002 owns that route; it exists in the checkout this
     record describes), `_price`, and `View on amazon.com.mx` linking to
     `product.store_url` with `target: "_blank"` and `rel: "noreferrer"`.
   - `_price`: when `product.pending?` renders `Reading first price…`;
     otherwise `format_money(current_observation&.price_cents,
     current_observation&.currency)` inside the class passed as
     `price_class`, plus `format_signed_change(price_change_cents,
     currency)` in `change_class(change)`.
   - `_thumbnail`: renders `image_tag product.image_url, alt: product.title,
     class: "thumb #{size}"` when present, an `aria-hidden` div otherwise.
   - `new`: `content_for :title, "Add a product"`, back link, `h1`, the
     explanatory paragraph, and `render "products/form", product: @product`.
   - `_form`: `form_with url: products_path, scope: :product, id:
     "new_product"`, a label and `text_field :url` with id `product-url`,
     `aria-invalid` when the source URL has errors, a `products/field_error`
     with id `product-url-error`, a submit `Add product` with
     `data-turbo-submits-with "Adding…"`, and `Cancel` to `products_path`.
4. Create `test/integration/products_test.rb` with these 001 tests:
   `"GET / renders the tracked products list"` (asserts response success and
   `assert_select "h1", "Tracked products"`),
   `"GET /products subscribes the list to the products stream"` (asserts
   `turbo_stream_from "products"` is rendered),
   `"GET /products lists every product with a link to its page"`,
   `"GET /products links to the add page"` (asserts a link to
   `new_product_path`; the import link is 005's),
   `"GET /products/new renders the add form nested under product"` (asserts
   `form#new_product` and `input[name="product[url]"]`),
   `"GET /products shows the price and change since the first reading"`,
   `"POST /products with valid URL saves the product and enqueues its first
   read"` (asserts `assert_enqueued_with(job: Products::FetchJob)` and a
   redirect to `products_path` with `:see_other`),
   `"POST /products with bad URL renders errors unprocessable_content"`,
   `"POST /products with duplicate URL renders errors unprocessable_content"`,
   `"POST /products without the product key answers 400"`.

**Validate:** `bin/rails routes | grep products && bin/rails test test/integration/products_test.rb`

**Expect:** `bin/rails routes` prints `products GET /products(.:format)`
and the run reads `10 runs, 0 failures, 0 errors`.

**If it fails:** a `MissingTemplate` error means the template file name does
not match the action (`index.html.erb`, `new.html.erb`). A 422 where 303 was
expected means the `status: :see_other` option is missing on the redirect.

### Step 6 — First background read

**Covers:** AC1, AC5
**Files:**
- create `app/jobs/products/fetch_job.rb`
- create `test/jobs/products/fetch_job_test.rb`

**Do:**
1. Create `Products::FetchJob` exactly as at `HEAD`:

```ruby
class Products::FetchJob < ApplicationJob
  def perform(product_id)
    product = Product.find_by(id: product_id)
    return unless product

    Prices::Recheck.call(product: product)
  end
end
```

2. Create `test/jobs/products/fetch_job_test.rb` with four tests named
   `"replaces the placeholder with the scraped title, image and first
   observation"`, `"records the failure and keeps the product when the page
   cannot be read"`, `"records the failure when the page yields no readable
   price"`, `"does nothing when the product was removed while queued"`. Each
   sets `Nojx::Client.default_bin` to
   `Rails.root.join("test/support/bin/fake_nojx").to_s` in `setup` and resets
   it in `teardown`; the first asserts the placeholder is replaced, one
   observation exists and `last_checked_at` is set; the failure tests assert
   `last_scrape_error` is present and the price history is unchanged; the last
   asserts no raise for an unknown id.

**Validate:** `bin/rails test test/jobs/products/fetch_job_test.rb`

**Expect:** `4 runs, 0 failures, 0 errors`.

**If it fails:** `uninitialized constant Prices` means 002's
`Prices::Recheck` is not built. `Prices::Recheck` is 002's service; 001 owns
only the job that defers the first read (D6). Install the 002 service from
`.opencode/docs/builds/002-price-checks.md` before validating this step.

### Step 7 — Pagination on the list

**Covers:** AC1
**Files:**
- edit `Gemfile` — add `gem "pagy"`
- edit `app/controllers/application_controller.rb` — add `include Pagy::Method`
- create `app/assets/stylesheets/pagy.css`
- edit `app/assets/stylesheets/application.tailwind.css` — add
  `@import "./pagy.css";` as the second line
- edit `app/controllers/products_controller.rb` — paginate `index`
- edit `app/views/products/index.html.erb` — render `@pagy.series_nav`

**Do:**
1. Add `gem "pagy"` to the `Gemfile` and run `bundle install`.
2. Add `include Pagy::Method` to `ApplicationController` with the comment that
   collections are paginated with the gem defaults (20 per page).
3. Generate the stylesheet with
   `bin/rails runner 'Pagy.sync(:stylesheet, "app/assets/stylesheets", "pagy.css")'`
   and import it from `application.tailwind.css`.
4. Change `index` to:

```ruby
  def index
    @products = Product.ordered.includes(:price_observations)
    @pagy, @products = pagy(:offset, @products)
  end
```

5. Add `<%== @pagy.series_nav %>` after the `ul#products` in the list view.

**Validate:** `bin/rails test test/integration/products_test.rb`

**Expect:** `10 runs, 0 failures, 0 errors`, including the 20-per-page test.

**If it fails:** `uninitialized constant Pagy` means `bundle install` did not
run after the Gemfile edit. A missing stylesheet at boot means
`pagy.css` was not generated or not imported.

### Step 8 — Gate and architecture

**Covers:** docs
**Files:**
- edit `.opencode/docs/architecture.md` — confirm §1 and §3

**Do:**
1. Confirm the §1 row `Product tracking (add an amazon.com.mx URL, list with
   current price)` reads `built`.
2. Confirm §3 lists `Product`, `PriceObservation`, `Nojx::Client`,
   `Products::Create`, `Products::FetchJob` with the paths written in step 1
   and step 6.

**Validate:** `grep -n "Product tracking (add an amazon.com.mx URL" .opencode/docs/architecture.md`

**Expect:** one line prints and ends with `| built |`.

**If it fails:** write the row exactly as quoted above with `built`.

## 5. Final validation

| # | Command | Expect |
| --- | --- | --- |
| 1 | `bin/rubocop` | exit 0, `no offenses detected` |
| 2 | `yarn build:css` | exit 0 |
| 3 | `bin/rails test` | exit 0, `0 failures, 0 errors` |
| 4 | `bin/ci` | exit 0, every step passed |
| 5 | `grep -rn "class Product" app/models/product.rb` | one line prints |
| 6 | `grep -rn "app/frontend" app/ config/` | prints no lines |

Acceptance criteria.

| AC | Proven by | Command | Expect |
| --- | --- | --- | --- |
| AC1 | list shows a product; POST saves and enqueues the read | `bin/rails test test/integration/products_test.rb` | all pass |
| AC2 | single-observation product shows `$0.00` change | `bin/rails test test/models/product_test.rb` | all pass |
| AC3 | bad or non-amazon URL saves nothing with an inline error | `bin/rails test test/services/products/create_test.rb` | all pass |
| AC4 | duplicate normalized URL saves nothing with an inline error | `bin/rails test test/models/product_test.rb test/services/products/create_test.rb` | all pass |
| AC5 | a failed first read keeps the product and records the failure | `bin/rails test test/jobs/products/fetch_job_test.rb` | all pass |
