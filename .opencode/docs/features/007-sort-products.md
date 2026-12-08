# Feature: sort products

**Status:** done
**Author:** plan agent, approved by {{user}}
**Date:** 2026-12-08
**Architecture version:** commit b2a64da of `.opencode/docs/architecture.md`
**Build doc:** `.opencode/docs/builds/007-sort-products.md`

---

## 1. Product requirements (PRD)

### 1.1 Problem
The products list (`GET /`) always renders newest-first (`Product.ordered` =
`created_at` descending). A user who watches many products and wants to act on
price movement has to scan the whole list by hand: there is no way to put the
items that dropped the most on top, or to see the cheapest current prices
together. As the tracked catalog grows past one page, that scan gets slower and
a bargain can be missed. The list should be sortable, with the default sort
showing the biggest price drop first and the biggest hike last.

### 1.2 Users and roles
- **User** — anyone who can reach Dip; does everything. There are no roles.
- **Unauthenticated visitor** — everyone: Dip has no sign-in, so this is the
  normal case, not a restriction (user decision, 2026-11-24).
- **Outsider** — no boundary beyond the network; assume every visitor can
  read and change everything this feature touches. Sorting is read-only, so
  it changes nothing about that.

### 1.3 User stories
- As a user, I want the products list ordered by price change by default, so
  that the largest price drop is first and the largest hike is last.
- As a user, I want to click a sort header to reverse the direction, so I can
  also see the biggest hikers first.
- As a user, I want to sort by current price, title, or newest, so I can find
  the cheapest item, a product by name, or what I just added.
- As a user, I want my chosen sort to stick while I page through the list, so
  I do not re-sort on every page.

### 1.4 Acceptance criteria
1. Given a user opens the products list with no sort chosen, when the page
   renders, then the products are ordered by price change ascending — the
   largest drop first, the no-change products in the middle, and the largest
   hike last.
2. Given the list is sorted by price change ascending, when the user clicks the
   "Price change" sort header, then the order reverses to descending (largest
   hike first).
3. Given the user clicks the "Current price", "Title", or "Newest" sort header,
   when the page renders, then the list is sorted by that field in its default
   direction — cheapest first, A→Z, or newest first.
4. Given a sort and direction are active and the list has more than one page,
   when the user navigates to another page, then the same sort and direction
   are kept.
5. Given a product has no reading yet or fewer than two readings, when the list
   is sorted by price change, then that product is treated as a change of 0 —
   it sorts between the drops and the hikes.

### 1.5 Out of scope
- No sorting of the price-history rows on the product page (`products#show`) —
  those stay chronological.
- No persistence of the sort choice across visits (no cookie, no session, no
  per-user preference — Dip has no accounts).
- No client-side re-sorting: every sort change is a server-rendered request.
- No sortable fields beyond change, price, title, and newest.
- No per-product price history is re-computed or stored for sorting: the sort
  reads existing `price_observations` only.

### 1.6 Open questions resolved
| # | Question | Answer |
| --- | --- | --- |
| Q1 | What is the default sort? | Price change ascending — biggest drop first, biggest hike last (user decision, 2026-12-08). |
| Q2 | How does the user change the sort? | Clickable sort headers above the list (user decision, 2026-12-08). |
| Q3 | Which fields are sortable? | Price change, current price, title, newest (user decision, 2026-12-08). |
| Q4 | Where do products with no price change yet sort? | As change 0, in the middle between drops and hikes (user decision, 2026-12-08). |
| Q5 | What is each non-default field's first-click direction? | Current price: cheapest first; title: A→Z; newest: newest first (user decision, 2026-12-08). |
| Q6 | Is the sort computed in SQL or in Ruby? | SQL, via a `Product.sorted_by` scope, so offset pagination keeps working on one query (user decision, 2026-12-08). |

---

## 2. Engineering requirements (ERD)

### 2.1 Design considered
**Option A — SQL sort scope.** Add `Product.sorted_by(sort, direction)` that
builds the `ORDER BY` in SQL with correlated subqueries over
`price_observations` (latest price, and latest minus earliest price per
product), whitelisting `change|price|title|newest`. Pagination stays the
existing SQL offset pagination on one query; no data changes. The "latest −
earliest" arithmetic is written twice (the existing `Product#price_change_cents`
for display, and the scope's expression for ordering) and kept in sync by a
comment.
**Option B — Ruby sort, then paginate the array.** Load every product with its
observations, sort in Ruby with the existing `price_change_cents`, then paginate
the in-memory array. One source of truth for the change rule, but it loads the
whole table on every list view and moves the list off SQL offset pagination.
**Chosen:** A, because it keeps the list on the existing SQL pagination path
(`architecture.md §4`, controllers stay thin and `§5` keeps decisions in the
model), stays correct as the catalog grows, and the only duplicated rule is a
two-line arithmetic expression.

### 2.2 Domain changes
```
Product (modified)
  SORT_FIELDS : constant %w[change price title newest] — the whitelist the
                controller and the sort links share
  sorted_by(sort, direction) -> ActiveRecord::Relation
                orders by the named field in `direction`; "newest" is created_at
                in `direction` (desc = newest first), the rest order by a SQL
                expression with id as the tie-breaker
  default_sort_direction(sort) -> "asc" | "desc"
                "desc" only for "newest"; "asc" otherwise
```

```
ApplicationHelper (modified)
  sort_link(key, label) -> html
                a sort header link to products_path carrying sort and dir; the
                active field toggles its direction and is marked aria-current
```

`ProductsController#index` (modified): reads and whitelists `sort` and `dir`
from the query string, applies `Product.sorted_by`, then paginates — the same
`pagy(:offset, …)` call as today. The view `products/index.html.erb` gains a
sort header bar; `application.tailwind.css` gains a `.sort-link` component
class.

### 2.3 Data and migrations
None — no schema change. The sort reads existing `products` and
`price_observations` rows only.

### 2.4 Services, jobs and side effects
None — no service, job, or background unit changes. Sorting is read-only and
synchronous.

### 2.5 Routes
None — `GET /` and `GET /products` (already routed to `products#index`) gain
two optional query params, `sort` and `dir`, no route entry changes.

### 2.6 Authorization and ownership
None — no authorization exists (user decision, 2026-11-24). Sorting is a
read-only view concern.

### 2.7 HTTP boundary
```
ProductsController   GET /products
  load -> Product.sorted_by(@sort, @dir).includes(:price_observations, :alerts)
  authorize -> none
  success: renders products/index with the sorted, paginated list
  failure: none — @sort and @dir always fall back to "change" and "asc", so an
  unknown value never 400s; it just renders the default sort
```

### 2.8 Views and components
```
app/views/products/index.html.erb
  a <nav aria-label="Sort products"> of four sort links, rendered only when the
  list is non-empty, between the header and the product list. Each link is
  products/_product unchanged.
```

### 2.9 Client-side behavior
None — every sort change is a plain GET (Turbo Drive navigation); no Stimulus
controller, no client-side sorting.

### 2.10 External dependencies
None new. The `nojx` contract is untouched; no scrape happens on the list.

### 2.11 Configuration
None. No environment variable, no cache invalidation, no schedule.

---

## 3. Test data and fixtures
None — no fixture file changes. The sort tests build their own products inline
with unique source URLs (the existing `test/models/product_test.rb` style), so
they do not depend on the shared fixtures' change values.

---

## 4. Tests
```
test/models/product_test.rb   (extended)
  test "sorted_by change ascending puts the biggest drop first"   [AC1]
  test "sorted_by change descending puts the biggest hike first"   [AC2]
  test "sorted_by change treats a single reading as zero change"   [AC5]
  test "sorted_by price ascending puts the cheapest current price first"   [AC3]
  test "sorted_by title ascending sorts alphabetically ignoring case"   [AC3]
  test "sorted_by newest keeps newest first"   [AC3]
  test "default_sort_direction is desc only for newest"   [AC3]

test/integration/products_test.rb   (extended)
  test "GET / sorts by price change ascending by default"   [AC1]
  test "GET / with sort=change&dir=desc orders by price change descending"   [AC2]
  test "GET / with sort=price orders by current price ascending"   [AC3]
  test "GET / with sort=title orders alphabetically"   [AC3]
  test "GET / active sort link toggles direction"   [AC2]
  test "GET / sort links carry the sort into the page nav"   [AC4]
```

---

## 5. Build order
1. `Product.sorted_by` scope, `SORT_FIELDS`, `default_sort_direction` and the
   private SQL helpers, with the model tests -> `bin/rails test test/models/product_test.rb`
2. Integration tests, then `ProductsController#index`, `ApplicationHelper#sort_link`,
   the sort bar in the view, and the `.sort-link` class ->
   `bin/rails test test/integration/products_test.rb`
3. Full gate -> `bin/ci`
4. Update `.opencode/docs/architecture.md` (§1 status table, §3 `Product` and
   `ApplicationHelper` entries) and `.opencode/docs/features/README.md` index

---

## 6. Verification checklist

- [x] Every file in §2 exists at the exact path written there
- [x] Every test in §4 exists with the exact name and passes
- [x] `bin/rubocop` reports no offenses
- [x] `yarn build:css` exits zero (run by `bin/setup` inside `bin/ci`)
- [x] Every acceptance criterion in §1.4 is referenced by a passing test
- [x] No sort key or direction string reaches SQL except through the whitelist:
      `grep -rn "sorted_by\|presence_in" app/` shows the scope and the
      controller, and no `order("` with an interpolated sort value
- [x] No deprecated framework API used
- [x] `architecture.md` updated (§1 table, §3 entries)

---

## 7. Deviations
Filled by the builder.

| # | Plan section | Plan said | Built instead |
| --- | --- | --- | --- |
| D1 | Build doc §4 Step 1, Do item 4 | `private_class_method :latest_price_sql, :earliest_price_sql, :price_change_sql` after the three SQL helpers | The `private_class_method` line was dropped — the three helpers stay public class methods (user decision, 2026-12-08). A `scope` lambda runs with `self` = the relation, which can only delegate *public* class methods; with the line present the scope raised `NameError` on every call. |
| D2 | Build doc §4 Step 1, Do item 1 | Each order test asserts `assert_equal [ …own products… ], Product.sorted_by(…).pluck(:id)` over the whole table | The pluck is filtered to the test's own products: `Product.where(id: [ … ]).sorted_by(…).pluck(:id)` (user decision, 2026-12-08) — same names, same expected arrays, same strict relative order. `test/test_helper.rb` runs `fixtures :all`, so 10 fixture products sit in every test's table and made full-table array equality impossible. |
| D3 | Build doc §4 Step 2, Red check | "the six new tests fail" | Red accepted at 3 of 6 failing (user decision, 2026-12-08). `sort=change&dir=desc`, `sort=title` and the page-nav test pass before any code change: newest-first creation order already matches their asserted order, and pagy's `series_nav` already carries query params. No test was changed. |
| D4 | Build doc §4 Step 3, Do item 4 | README index row for 007 with Status `draft` | Row added verbatim at step 3, then the Status cell synced to `done` at close-out so the index mirrors the product doc (the cell was already stale at step 3 — the doc was `building`, and `README.md` keeps the index in sync, e.g. 003 = `building`). |

---

## 8. Drifts
Filled by the builder.

```
D1
  Cause: infeasible
  Evidence: app/models/product.rb scope :sorted_by — running
    bin/rails test test/models/product_test.rb gave "NameError: undefined
    local variable or method 'price_change_sql' for an instance of
    ActiveRecord::Relation" (raised at app/models/product.rb:30 from
    test/models/product_test.rb:225) in 4 of the 7 new tests.
  Why the plan missed it: it assumed unqualified calls to private class
    helpers inside a scope lambda resolve against the class; Rails evaluates
    the lambda with self = the relation, and the relation only delegates
    class methods that respond_to? reports public.
  Fix applied: removed the `private_class_method` line; the three SQL helpers
    are now public class methods (approved by the user).
  Follow-up: none
```

```
D2
  Cause: plan-gap
  Evidence: test/test_helper.rb:11 loads `fixtures :all`
    (test/fixtures/products.yml defines 10 products); the new test
    "sorted_by title ascending sorts alphabetically ignoring case" expected
    [1031433323, 1031433322] but pluck returned 12 ids (the 2 built products
    plus the 10 fixtures).
  Why the plan missed it: product doc §3 concluded the inline-built products
    would not "depend on the shared fixtures' change values" — true for the
    change values, but the assertions compare the entire sorted table, so
    every fixture row also has to sort into the expected array.
  Fix applied: each order test filters the relation to its own products with
    `Product.where(id: [ … ])` before `sorted_by(...).pluck(:id)` (approved
    by the user); expected arrays, test names and order strictness unchanged.
  Follow-up: none
```

```
D3
  Cause: plan-gap
  Evidence: bin/rails test test/integration/products_test.rb after the Step 2
    test additions → "24 runs … 3 failures"; the Red check (build doc §4
    Step 2) predicted six failures.
  Why the plan missed it: two order tests create their expected-first product
    last, so the current newest-first default already satisfies them, and the
    page-nav test passes regardless of the sort bar because pagy's
    `series_nav` already carries the request's query params.
  Fix applied: none to the tests — red accepted at 3 of 6 with the user's
    approval; no test was renamed, weakened or removed.
  Follow-up: none
```

```
D4
  Cause: unclear-instruction
  Evidence: build doc §4 Step 3 Do item 4 writes the 007 index row with Status
    `draft`, while features/README.md keeps the Status column in sync with the
    product doc (003 = `building`) and 007 was already `building` at that point.
  Why the plan missed it: the build doc specifies no close-out behavior for
    the index row; it froze the status as of planning time.
  Fix applied: row added verbatim as `draft` at step 3 (as instructed), then
    the Status cell set to `done` when the product doc was closed out.
  Follow-up: none
```
