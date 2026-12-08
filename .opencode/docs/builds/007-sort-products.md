# Build: 007 — sort products

**Product doc:** `.opencode/docs/features/007-sort-products.md`
**Planned:** 2026-12-08 at commit b2a64da
**Steps:** 3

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

Give the user of the tracked-products list (`GET /`) a way to sort it, with
the default order putting the biggest price drop first and the biggest hike
last, and the ability to switch to current price, title, or newest. Sorting is
read-only and server-rendered; no data changes.

### 2.2 Read before step 1

- `app/models/product.rb` — the model you extend; copy its scope style
  (`scope :ordered`, `scope :checkable`) and its class-method comment style.
- `app/models/price_observation.rb` — the `chronological` scope (`observed_at
  ASC, id ASC`) the sort expressions mirror.
- `app/controllers/products_controller.rb` — the `index` action you change;
  note the existing `pagy(:offset, …)` call and the contract comment.
- `app/helpers/application_helper.rb` — where `sort_link` is added; copy the
  helper comment style.
- `app/views/products/index.html.erb` — the list view; the sort bar goes
  inside the non-empty branch.
- `app/assets/stylesheets/application.tailwind.css` — the `@layer components`
  block where `.sort-link` is added, next to `.nav-link`.
- `test/models/product_test.rb` and `test/integration/products_test.rb` — the
  test files you extend; copy their style (inline `Product.create!` with unique
  `B0…` URLs, `assert_equal` with spaced array literals `[ :a, :b ]`).

### 2.3 Commands

| Purpose | Command | Pass |
| --- | --- | --- |
| Run one test file | `bin/rails test test/models/product_test.rb` | exit 0, all tests in the file pass |
| Run one test file | `bin/rails test test/integration/products_test.rb` | exit 0, all tests in the file pass |
| Run all tests | `bin/rails test` | exit 0, "0 failures, 0 errors" |
| Build CSS | `yarn build:css` | exit 0 |
| Lint | `bin/rubocop` | exit 0, no offenses |
| Full pipeline | `bin/ci` | exit 0 |

### 2.4 Conventions

1. **Verbatim snippets must lint.** This project runs `rubocop-rails-omakase`
   with zero overrides. Array literals use spaces inside the brackets
   (`[ :a, :b ]`, see `app/models/product.rb` line 15); `%w[…]` literals use no
   spaces; no trailing commas. Write every code block below exactly as given.
2. **Scopes return relations.** `sorted_by` must return an
   `ActiveRecord::Relation`, and `default_sort_direction` is a single-value
   class method (noun, not `get_…`).
3. **Controllers stay thin.** `index` only whitelists two params and delegates
   the ordering to `Product.sorted_by`; it holds no sort logic.
4. **Server-rendered ERB, no client-side behavior.** A sort change is a plain
   GET navigation; do not add a Stimulus controller.
5. **No SQL injection.** The sort key is a whitelist (`Product::SORT_FIELDS`),
   the direction is applied as `:asc`/`:desc` via `public_send` on an
   `Arel.sql` of a static string, and no request value is ever interpolated
   into a SQL string.
6. **Component class for repeated markup.** The four sort links share the
   `.sort-link` class declared in `application.tailwind.css`; do not inline the
   utilities.

## 3. Preconditions

| Check | Command | Expect |
| --- | --- | --- |
| Clean working tree | `git status --short` | empty output |
| Base is green | `bin/rails test` | exit 0, "0 failures, 0 errors" |

## 4. Steps

### Step 1 — Product sort scope

**Covers:** AC1, AC2, AC3, AC5 (model layer)
**Files:**
- edit `test/models/product_test.rb` — add the sort tests and a private helper
- edit `app/models/product.rb` — add `SORT_FIELDS`, `sorted_by`,
  `default_sort_direction`, and the private SQL helpers

**Do:**
1. In `test/models/product_test.rb`, add these seven tests immediately after
   the `test "destroy removes observations and alerts"` block (that is, after
   line 218, still above the existing `private` keyword):

```ruby
  test "sorted_by change ascending puts the biggest drop first" do
    drop = product_with_readings("B0SORT01", 400_000, 300_000)
    flat = product_with_readings("B0SORT02", 150_000)
    hike = product_with_readings("B0SORT03", 100_000, 200_000)

    assert_equal [ drop.id, flat.id, hike.id ], Product.sorted_by("change", "asc").pluck(:id)
  end

  test "sorted_by change descending puts the biggest hike first" do
    drop = product_with_readings("B0SORT04", 400_000, 300_000)
    hike = product_with_readings("B0SORT05", 100_000, 200_000)

    assert_equal [ hike.id, drop.id ], Product.sorted_by("change", "desc").pluck(:id)
  end

  test "sorted_by change treats a single reading as zero change" do
    pending = Product.create!(title: "B0SORT06", source_url: "https://www.amazon.com.mx/dp/B0SORT06")
    single = product_with_readings("B0SORT07", 150_000)
    drop = product_with_readings("B0SORT08", 400_000, 300_000)

    assert_equal [ drop.id, pending.id, single.id ], Product.sorted_by("change", "asc").pluck(:id)
  end

  test "sorted_by price ascending puts the cheapest current price first" do
    cheap = product_with_readings("B0SORT09", 100_000)
    pricey = product_with_readings("B0SORT10", 500_000)

    assert_equal [ cheap.id, pricey.id ], Product.sorted_by("price", "asc").pluck(:id)
  end

  test "sorted_by title ascending sorts alphabetically ignoring case" do
    b = product_with_readings("B0SORT11", 100_000, title: "Banana")
    a = product_with_readings("B0SORT12", 100_000, title: "apple")

    assert_equal [ a.id, b.id ], Product.sorted_by("title", "asc").pluck(:id)
  end

  test "sorted_by newest keeps newest first" do
    older = product_with_readings("B0SORT13", 100_000)
    newer = product_with_readings("B0SORT14", 100_000)

    assert_equal [ newer.id, older.id ], Product.sorted_by("newest", "desc").pluck(:id)
  end

  test "default_sort_direction is desc only for newest" do
    assert_equal "asc", Product.default_sort_direction("change")
    assert_equal "asc", Product.default_sort_direction("price")
    assert_equal "asc", Product.default_sort_direction("title")
    assert_equal "desc", Product.default_sort_direction("newest")
  end
```

2. In `test/models/product_test.rb`, add the `product_with_readings` helper
   immediately after the existing `current_time_usec` method (before the
   `test "store_url returns only https URLs"` block):

```ruby
  def product_with_readings(code, *prices, title: "B0SORT")
    product = Product.create!(title: title, source_url: "https://www.amazon.com.mx/dp/#{code}")
    prices.each_with_index do |cents, i|
      product.price_observations.create!(price_cents: cents, currency: "MXN", observed_at: Time.utc(2026, 12, 1, 10 + i))
    end
    product
  end
```

3. In `app/models/product.rb`, insert immediately after the
   `scope :checkable` line:

```ruby
  # The sort keys the products list accepts; the controller and the sort links
  # share this whitelist.
  SORT_FIELDS = %w[change price title newest].freeze

  # Contract: returns the tracked products ordered by `sort` in `direction`.
  # "newest" orders by created_at in `direction` (desc = newest first); "price"
  # and "change" order by a SQL expression over the product's observations;
  # "title" orders case-insensitively. Every field is tied off with id in the
  # same direction so equal values keep a stable order. Returns an
  # ActiveRecord::Relation.
  scope :sorted_by, ->(sort, direction) {
    dir = direction.to_s == "desc" ? :desc : :asc

    if sort.to_s == "newest"
      order(created_at: dir, id: dir)
    else
      expression =
        case sort.to_s
        when "price" then Arel.sql(latest_price_sql)
        when "title" then Arel.sql("LOWER(products.title)")
        else Arel.sql(price_change_sql)
        end
      order(expression.public_send(dir), id: :asc)
    end
  }

  # Contract: the first-click direction of a sort field — "desc" only for
  # "newest", "asc" otherwise. Raises nothing.
  def self.default_sort_direction(sort)
    sort.to_s == "newest" ? "desc" : "asc"
  end
```

4. In `app/models/product.rb`, add these private class methods immediately
   after the `target_text_is_positive_price` method (just before the class's
   final `end`):

```ruby
  def self.latest_price_sql
    "COALESCE((SELECT po.price_cents FROM price_observations po " \
      "WHERE po.product_id = products.id " \
      "ORDER BY po.observed_at DESC, po.id DESC LIMIT 1), 0)"
  end

  def self.earliest_price_sql
    "COALESCE((SELECT po.price_cents FROM price_observations po " \
      "WHERE po.product_id = products.id " \
      "ORDER BY po.observed_at ASC, po.id ASC LIMIT 1), 0)"
  end

  def self.price_change_sql
    "(#{latest_price_sql} - #{earliest_price_sql})"
  end
  private_class_method :latest_price_sql, :earliest_price_sql, :price_change_sql
```

**Red check:** after Do items 1–2 (the test additions) and before Do items
3–4 (the model code), run `bin/rails test test/models/product_test.rb`; the
seven new tests fail with `NoMethodError: undefined method 'sorted_by'` (or
`'default_sort_direction'`).

**Validate:** `bin/rails test test/models/product_test.rb`

**Expect:** exit 0; the summary line reads "0 failures, 0 errors".

**If it fails:** a failed `sorted_by` order assertion means the SQL expression
or tie-break is wrong — read the failing test's expected array and the actual
`pluck(:id)` in the output. A spacing failure is fixed by matching the
`[ :a, :b ]` spacing exactly as written.

### Step 2 — Wire the sort into the list

**Covers:** AC1, AC2, AC3, AC4 (HTTP + UI layer)
**Files:**
- edit `test/integration/products_test.rb` — add the sort tests and a private
  helper (write these first, see Red check)
- edit `app/controllers/products_controller.rb` — replace the `index` action
  and its contract comment
- edit `app/helpers/application_helper.rb` — add `sort_link`
- edit `app/views/products/index.html.erb` — add the sort bar
- edit `app/assets/stylesheets/application.tailwind.css` — add `.sort-link`

**Do:**
1. In `test/integration/products_test.rb`, add these six tests immediately
   after the `test "PATCH /products/:id with an invalid target re-renders the
   edit form"` block, then a `private` keyword and the helper, all before the
   class's final `end`:

```ruby
  test "GET / sorts by price change ascending by default" do
    drop = product_with_readings("B0LIST01", 400_000, 300_000)
    flat = product_with_readings("B0LIST02", 150_000)
    hike = product_with_readings("B0LIST03", 100_000, 200_000)

    get products_url

    ids = css_select("#products > li").map { |li| li["id"] }
    assert ids.index(dom_id(drop)) < ids.index(dom_id(flat))
    assert ids.index(dom_id(flat)) < ids.index(dom_id(hike))
  end

  test "GET / with sort=change&dir=desc orders by price change descending" do
    drop = product_with_readings("B0LIST04", 400_000, 300_000)
    hike = product_with_readings("B0LIST05", 100_000, 200_000)

    get products_url(sort: "change", dir: "desc")

    ids = css_select("#products > li").map { |li| li["id"] }
    assert ids.index(dom_id(hike)) < ids.index(dom_id(drop))
  end

  test "GET / with sort=price orders by current price ascending" do
    cheap = product_with_readings("B0LIST06", 99_900)
    pricey = product_with_readings("B0LIST07", 999_900)

    get products_url(sort: "price", dir: "asc")

    ids = css_select("#products > li").map { |li| li["id"] }
    assert ids.index(dom_id(cheap)) < ids.index(dom_id(pricey))
  end

  test "GET / with sort=title orders alphabetically" do
    b = product_with_readings("B0LIST08", 100_000, title: "Bocina")
    a = product_with_readings("B0LIST09", 100_000, title: "abanico")

    get products_url(sort: "title", dir: "asc")

    ids = css_select("#products > li").map { |li| li["id"] }
    assert ids.index(dom_id(a)) < ids.index(dom_id(b))
  end

  test "GET / active sort link toggles direction" do
    get products_url

    assert_select "a.sort-link[href=?]", products_path(sort: "change", dir: "desc"), text: /Price change/
    assert_select "a.sort-link[href=?]", products_path(sort: "price", dir: "asc"), text: /Current price/
  end

  test "GET / sort links carry the sort into the page nav" do
    15.times do |i|
      Product.create!(title: "Extra #{i}", source_url: "https://www.amazon.com.mx/dp/B0SORTPAGE#{i}")
    end

    get products_url(sort: "change", dir: "asc")

    assert_select "nav.pagy a[href*='page=2'][href*='sort=change'][href*='dir=asc']"
  end

  private

  def product_with_readings(code, *prices, title: "B0SORT")
    product = Product.create!(title: title, source_url: "https://www.amazon.com.mx/dp/#{code}")
    prices.each_with_index do |cents, i|
      product.price_observations.create!(price_cents: cents, currency: "MXN", observed_at: Time.utc(2026, 12, 1, 10 + i))
    end
    product
  end
```

**Red check:** after Do item 1 (the test additions) and before Do items 2–5
(the implementation), run `bin/rails test test/integration/products_test.rb`;
the six new tests fail — the order assertions fail (the list is still
newest-first) and the `a.sort-link` selector assertions fail (no sort bar
renders). The pre-existing tests still pass.

2. In `app/controllers/products_controller.rb`, replace the `index` action and
   its contract comment with:

```ruby
  # Contract: the tracked products list, sorted by the whitelisted @sort/@dir
  # (default: price change ascending, biggest drop first), one page of the pagy
  # default (20) at a time; @pagy carries the navigation for it.
  def index
    @sort = params[:sort].presence_in(Product::SORT_FIELDS) || "change"
    @dir = params[:dir].presence_in(%w[asc desc]) || "asc"
    @products = Product.sorted_by(@sort, @dir).includes(:price_observations, :alerts)
    @pagy, @products = pagy(:offset, @products)
  end
```

3. In `app/helpers/application_helper.rb`, add after the `change_class` method:

```ruby
  # A sort header link for the products list. `key` is one of
  # Product::SORT_FIELDS. The active field toggles its direction and is marked
  # aria-current; an inactive field activates with its default direction.
  # Returns an <a> to products_path carrying sort and dir.
  def sort_link(key, label)
    active = @sort == key
    dir = active ? (@dir == "asc" ? "desc" : "asc") : Product.default_sort_direction(key)
    arrow = active ? (@dir == "asc" ? " ▲" : " ▼") : ""
    link_to label + arrow, products_path(sort: key, dir: dir),
      class: "sort-link", "aria-current": active ? "true" : nil
  end
```

4. In `app/views/products/index.html.erb`, insert between the
   `<%= turbo_stream_from "products" %>` line and the `<ul id="products" …>`
   line:

```erb
  <nav aria-label="Sort products" class="flex flex-wrap gap-2">
    <%= sort_link "change", "Price change" %>
    <%= sort_link "price", "Current price" %>
    <%= sort_link "title", "Title" %>
    <%= sort_link "newest", "Newest" %>
  </nav>
```

5. In `app/assets/stylesheets/application.tailwind.css`, inside the
   `@layer components` block, immediately after the `.nav-link` rule, add:

```css
  .sort-link {
    @apply text-sm font-medium text-ink/70 underline hover:text-ink focus:outline-none focus:ring-2 focus:ring-accent;
  }

  .sort-link[aria-current="true"] {
    @apply font-semibold text-ink no-underline;
  }
```

**Validate:** `bin/rails test test/integration/products_test.rb`

**Expect:** exit 0; all tests in the file pass ("0 failures, 0 errors"),
including the six new ones.

**If it fails:** the order assertions failing means `Product.sorted_by` is not
applied — check the controller calls `sorted_by`, not `ordered`. The
`a.sort-link` selector failing means `sort_link` is not rendering — check the
helper is defined and the view calls it with the exact keys `"change"`,
`"price"`, `"title"`, `"newest"`. Then run `yarn build:css` and fix any
`@apply` error by matching the class names in §2.4.

### Step 3 — Update architecture.md and README index

**Covers:** docs
**Files:**
- edit `.opencode/docs/architecture.md`
- edit `.opencode/docs/features/README.md`

**Do:**
1. In `architecture.md` §1 status table, add this row after the
   "Wish-list import" row:

```
| Product list sorting (price change default, plus price, title, newest) | built |
```

2. In `architecture.md` §3, in the `Product` entry, change the closing
   "`app/models/product.rb` (built by 001, extended by 002, 003, and 004)." to
   "`app/models/product.rb` (built by 001, extended by 002, 003, 004 and 007;
   007 adds the `sorted_by`/`SORT_FIELDS`/`default_sort_direction` sort
   surface)." and, in the same entry, after the `pending?` sentence, add
   "`sorted_by(sort, direction)` orders the list by a whitelisted field
   (change, price, title, newest) for `products#index` (007)."

3. In `architecture.md` §3, in the `ApplicationHelper` entry, change the
   closing "`format_timestamp` (UTC)." to "`format_timestamp` (UTC),
   `local_time_tag`, `change_class`, and the `sort_link` product-list sort
   control (007)."

4. In `.opencode/docs/features/README.md` index table, add this row after the
   `006` row:

```
| [`007-sort-products.md`](007-sort-products.md) | [`../builds/007-sort-products.md`](../builds/007-sort-products.md) | draft | Sort the products list by price change (default: biggest drop first), current price, title, or newest |
```

**Validate:** `grep -n "Product list sorting" .opencode/docs/architecture.md && grep -n "007-sort-products" .opencode/docs/features/README.md`

**Expect:** the first grep prints the new status row, the second prints the new
README index row.

**If it fails:** stop and report — the exact text above was not found; do not
invent different wording.

## 5. Final validation

Run every check in order after the last step. All must pass. Paste the summary
line of each.

| # | Command | Expect |
| --- | --- | --- |
| 1 | `bin/rubocop` | exit 0, no offenses |
| 2 | `yarn build:css` | exit 0 |
| 3 | `bin/rails test` | exit 0, "0 failures, 0 errors" |
| 4 | `grep -rn 'order("' app/models/product.rb app/controllers/products_controller.rb` | prints nothing — no `order("…")` string literal exists; the only raw SQL is the static `Arel.sql("LOWER(products.title)")`, and `dir` is applied via `public_send`, not interpolation |

Acceptance criteria. Each one must be proven by a check that passed.

| AC | Proven by | Command | Expect |
| --- | --- | --- | --- |
| AC1 | model `sorted_by change ascending puts the biggest drop first`; integration `GET / sorts by price change ascending by default` | `bin/rails test test/models/product_test.rb test/integration/products_test.rb` | pass |
| AC2 | model `sorted_by change descending puts the biggest hike first`; integration `GET / with sort=change&dir=desc …` and `GET / active sort link toggles direction` | `bin/rails test test/models/product_test.rb test/integration/products_test.rb` | pass |
| AC3 | model `sorted_by price …`, `sorted_by title …`, `sorted_by newest …`; integration `GET / with sort=price …` and `GET / with sort=title …` | `bin/rails test test/models/product_test.rb test/integration/products_test.rb` | pass |
| AC4 | integration `GET / sort links carry the sort into the page nav` | `bin/rails test test/integration/products_test.rb` | pass |
| AC5 | model `sorted_by change treats a single reading as zero change` | `bin/rails test test/models/product_test.rb` | pass |
