# Build: 004 — Manage tracking

<!--
File name: .opencode/docs/builds/004-manage-tracking.md, same NNN and name as
the product doc.
-->

**Product doc:** `.opencode/docs/features/004-manage-tracking.md`
**Planned:** 2026-12-08 at commit `ecc75a2`
**Steps:** 5

> **Read this before anything else.** Feature 004 is `done`. This doc records
> its built surface in the cumulative checkout at `HEAD`; it is the reference
> `implement-feature` checks the feature against. The product doc's §2 was
> written for the Inertia frontend replaced on 2026-12-04 (commit `e66b56a`).
> Where they disagree, this doc governs.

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

Let the user pause and resume a product's scheduled checks, and remove a
product together with its price history and alerts, directly from the product
page. The user is whoever can reach Dip: there are no accounts.

### 2.2 Read before step 1

- `app/models/product.rb` — already carries `status` and `checkable` from 002.
- `app/jobs/prices/check_job.rb` — the sweep that reads `checkable`.
- `app/controllers/products_controller.rb` — the actions this feature extends.
- `app/views/products/show.html.erb` — where the management section goes.
- `app/views/products/_product.html.erb` — where the paused badge goes.
- `config/routes.rb` — the `resources :products` block.
- `test/integration/products_manage_test.rb` — does not exist yet; create it.
- `.opencode/docs/builds/002-price-checks.md` §2.3 and §2.4.

### 2.3 Commands

| Purpose | Command | Pass |
| --- | --- | --- |
| Run one test file | `bin/rails test test/integration/products_manage_test.rb` | exit 0, all tests pass |
| Run all tests | `bin/rails test` | exit 0, `0 failures, 0 errors` |
| Lint | `bin/rubocop` | exit 0 |
| Full pipeline | `bin/ci` | exit 0 |

### 2.4 Conventions

1. **Pause and resume are idempotent.** Tell: `pause!` on a paused product
   saves unchanged; `resume!` on an active product saves unchanged.
2. **Removal is a hard delete with history.** Tell: `destroy` cascades through
   `dependent: :destroy` to observations and alerts; there is no archive.
3. **A deleted product frees its URL.** Tell: the unique index on `source_url`
   no longer blocks re-adding it.
4. **Mutations redirect with 303.** Tell: both actions use
   `status: :see_other`.
5. **A pausing product stays listed.** Tell: the list renders the product with
   a `Paused` badge, not a filtered-out row.
6. **Destructive buttons confirm.** Tell: the remove button carries
   `data-turbo-confirm`.
7. **No accounts.** Tell: no user column and no ownership check.

## 3. Preconditions

| Check | Command | Expect |
| --- | --- | --- |
| Clean working tree | `git status --short` | empty output |
| 002 is built | `grep -n "add_column :products, :status" db/migrate/*.rb` | one line prints |
| pause route absent | `grep -n "pause" config/routes.rb` | prints no lines |

## 4. Steps

### Step 1 — Product transitions

**Covers:** AC1, AC2
**Files:**
- edit `app/models/product.rb` — add `pause!` and `resume!`
- edit `test/models/product_test.rb` — add the transition tests

**Do:**
1. Add to `Product`:

```ruby
  def pause!
    update!(status: "paused")
  end

  def resume!
    update!(status: "active")
  end
```

2. Add the tests `"pause! moves active to paused"`,
   `"resume! moves paused to active"`,
   `"pause! is idempotent on already paused"`, and
   `"destroy removes observations and alerts"` (creates a product with one
   observation and one alert, asserts both counts drop to zero inside
   `assert_difference`).

**Validate:** `bin/rails test test/models/product_test.rb`

**Expect:** `21 runs, 0 failures, 0 errors`.

**If it fails:** `ActiveRecord::RecordInvalid` on `pause!` means the 002
`status` validation is missing; restore
`inclusion: { in: [ "active", "paused" ] }`.

### Step 2 — Controller actions and routes

**Covers:** AC1, AC2, AC3, AC5
**Files:**
- edit `app/controllers/products_controller.rb` — add `pause`, `resume`,
  `destroy`, and extend `set_product`
- edit `config/routes.rb` — add the member routes and `:destroy`
- create `test/integration/products_manage_test.rb`

**Do:**
1. Add to `ProductsController`:

```ruby
  def pause
    @product.pause!
    redirect_to product_path(@product), notice: "Tracking paused.", status: :see_other
  end

  def resume
    @product.resume!
    redirect_to product_path(@product), notice: "Tracking resumed.", status: :see_other
  end

  def destroy
    @product.destroy
    redirect_to products_path, notice: "Product removed.", status: :see_other
  end
```

2. Extend `set_product` to
   `[ :show, :edit, :update, :pause, :resume, :destroy ]`.
3. Change the products resource to:

```ruby
  resources :products, only: [ :index, :show, :new, :create, :edit, :update, :destroy ] do
    member do
      patch :pause
      patch :resume
    end
  end
```

4. Create `test/integration/products_manage_test.rb` with nine tests:
   `"PATCH pause marks paused and redirects see_other"`,
   `"PATCH resume marks active and redirects see_other"`,
   `"GET products list shows paused badge only on paused products"`,
   `"GET product page offers pause for active and resume for paused"`,
   `"GET product page has a confirmed remove button"`,
   `"DELETE removes product plus alerts and redirects"`,
   `"GET removed product returns 404"`,
   `"PATCH pause unknown id returns 404"`,
   `"DELETE unknown id returns 404"`.

**Validate:** `bin/rails test test/integration/products_manage_test.rb`

**Expect:** `9 runs, 0 failures, 0 errors`.

**If it fails:** a `404` for `pause` on a known product means `pause` was not
added to `set_product`; a `200` for an unknown id means the action does not
call `set_product` first.

### Step 3 — Paused badge on both surfaces

**Covers:** AC4
**Files:**
- edit `app/views/products/_product.html.erb`
- edit `app/views/products/show.html.erb`

**Do:**
1. In `_product.html.erb`, after the title link:

```erb
      <% if product.status == "paused" %>
        <span class="badge badge-muted">Paused</span>
      <% end %>
```

2. In `show.html.erb`, inside the title header block, add the same conditional
   badge next to the `h1`.

**Validate:** `bin/rails test test/integration/products_manage_test.rb`

**Expect:** `9 runs, 0 failures, 0 errors`, including the paused-badge test.

**If it fails:** the badge renders on active products means the condition uses
`status != "active"`; use `== "paused"`.

### Step 4 — Management section on the product page

**Covers:** AC1, AC2, AC3
**Files:**
- edit `app/views/products/show.html.erb` — the `Tracking` section

**Do:**
1. Add the `Tracking` section after the price history section:
   - an `h2` `Tracking`;
   - a sentence: when paused, `Paused — Dip skips this product on every
     scheduled check.`; otherwise `Active — Dip checks this product on every
     scheduled run.`;
   - a `button_to "Pause tracking"` to `pause_product_path` with
     `method: :patch` for active products, or `button_to "Resume tracking"`
     to `resume_product_path` for paused ones;
   - a `button_to "Remove product"` to `product_path` with
     `method: :delete` and
     `form: { data: { turbo_confirm: "Remove \"<title>\" and its entire
     price history? This cannot be undone." } }`.
2. Confirm the sweep tests still pass.

**Validate:** `bin/rails test test/integration/products_manage_test.rb test/jobs/prices/check_job_test.rb`

**Expect:** `9 runs` and `7 runs`, both `0 failures, 0 errors`.

**If it fails:** `button_to` renders a `form` with method `post` because
`method: :delete` was left off; Rails needs it to emit the hidden
`_method=delete` input.

### Step 5 — Gate and architecture

**Covers:** docs
**Files:**
- edit `.opencode/docs/architecture.md` — confirm §1 and §3

**Do:**
1. Confirm the §1 row `Tracking management (edit, pause, remove)` reads
   `built`.
2. Confirm §3 says `Product` carries `pause!`/`resume!` and the `checkable`
   scope the sweep iterates.

**Validate:** `grep -n "Tracking management (edit, pause, remove)" .opencode/docs/architecture.md`

**Expect:** one line prints and ends with `| built |`.

**If it fails:** write the row exactly as quoted with `built`.

## 5. Final validation

| # | Command | Expect |
| --- | --- | --- |
| 1 | `bin/rubocop` | exit 0 |
| 2 | `bin/rails test` | exit 0, `0 failures, 0 errors` |
| 3 | `bin/ci` | exit 0 |
| 4 | `grep -rn "archive\|soft.delete" app/` | prints no lines |
| 5 | `grep -n "dependent: :destroy" app/models/product.rb` | two lines print |

Acceptance criteria.

| AC | Proven by | Command | Expect |
| --- | --- | --- | --- |
| AC1 | pause sets paused and the sweep skips it | `bin/rails test test/integration/products_manage_test.rb test/jobs/prices/check_job_test.rb` | all pass |
| AC2 | resume sets active and the sweep checks it | `bin/rails test test/jobs/prices/check_job_test.rb` | all pass |
| AC3 | remove deletes row, history and alerts; later GET 404 | `bin/rails test test/integration/products_manage_test.rb test/models/product_test.rb` | all pass |
| AC4 | paused badge on list and page | `bin/rails test test/integration/products_manage_test.rb` | all pass |
| AC5 | unknown id returns 404 and changes nothing | `bin/rails test test/integration/products_manage_test.rb` | all pass |
