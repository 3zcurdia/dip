# Build: 006 — Compact price history

<!--
File name: .opencode/docs/builds/006-compact-price-history.md, same NNN and
name as the product doc.
-->

**Product doc:** `.opencode/docs/features/006-compact-price-history.md`
**Planned:** 2026-12-08 at commit `7d27e30`
**Steps:** 7

> **Read this before anything else.** Feature 006 is `done`. This doc records
> its built surface in the cumulative checkout at `HEAD` (commit `7d27e30`);
> it is the reference `implement-feature` checks the feature against. The
> feature changes what a repeated price stores, not the read flow, and adds no
> schema. Where the product doc and this doc disagree, this doc governs.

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

Keep a run of consecutive same-price readings to two rows — the run's first
and its last — so an unchanged hourly price stops growing the history, while
every price change is still captured. The user is whoever can reach Dip: there
are no accounts.

### 2.2 Read before step 1

- `app/models/price_observation.rb` — the model that owns the new invariant.
- `app/models/product.rb` — `has_many :price_observations`, the relation the
  rule reads.
- `app/services/prices/recheck.rb` — the only caller that records a check's
  price.
- `app/jobs/prices/check_job.rb` — the sweep whose contract comment changes.
- `app/jobs/products/fetch_job.rb` — the first read; unchanged, the first
  reading always inserts.
- `test/test_helper.rb` — where the `with_fake_price` seam is added.
- `test/support/bin/fake_nojx` — the fake the seam drives.
- `test/services/prices/recheck_test.rb` — the existing recheck tests this
  feature extends.
- `.opencode/docs/architecture.md` §5 — the invariant belongs to the model
  that owns it; no schema change unless the domain needs one.

### 2.3 Commands

| Purpose | Command | Pass |
| --- | --- | --- |
| Run one test file | `bin/rails test test/models/price_observation_test.rb` | exit 0, all tests pass |
| Run all tests | `bin/rails test` | exit 0, `0 failures, 0 errors` |
| Migrate | `bin/rails db:migrate` | exit 0, prints the deleted count |
| Lint | `bin/rubocop` | exit 0 |
| Full pipeline | `bin/ci` | exit 0 |

### 2.4 Conventions

1. **The model owns the invariant.** Tell: `record_reading` and
   `collapse_runs` live in `PriceObservation`, not in the service or the job.
2. **One creation path.** Tell: `grep -rn "price_observations.create" app/`
   prints exactly one line, inside `app/models/price_observation.rb`.
3. **A run holds at most two rows: first and last.** Tell: a repeated price
   moves the last row's `observed_at` forward; it never inserts a third row.
4. **A returning price starts a new run.** Tell: X, Y, X produces three rows
   and the second X never edits the first X.
5. **No schema change.** Tell: `git diff db/schema.rb` shows only
   `define(version: 2026_12_07_120000)`.
6. **The migration is irreversible by design.** Tell: `down` is a no-op and
   carries the comment that the deleted readings cannot be restored.
7. **The read flow is unchanged.** Tell: title/image refresh, target alert and
   broadcasts still run in the same transaction.
8. **No accounts.** Tell: no user column and no ownership check.

## 3. Preconditions

| Check | Command | Expect |
| --- | --- | --- |
| Clean working tree | `git status --short` | empty output |
| 005 is built | `grep -n "class Wishlists::Import" app/services/wishlists/import.rb` | one line prints |
| Run rule absent | `grep -n "record_reading" app/models/price_observation.rb` | prints no lines |
| Baseline green | `bin/rails test test/services/prices/recheck_test.rb` | exit 0 |

## 4. Steps

### Step 1 — The run rule on PriceObservation

**Covers:** AC1, AC2, AC3, AC4
**Files:**
- edit `app/models/price_observation.rb`
- create `test/models/price_observation_test.rb`

**Do:**
1. Add to `PriceObservation` the class methods `record_reading`,
   `collapse_runs` and the private `carries?`, exactly as at `HEAD`:

```ruby
  def self.record_reading(product:, price_cents:, currency:, observed_at:)
    tail = product.price_observations.chronological.last(2)
    latest = tail.last
    previous = tail[-2]

    if carries?(latest, price_cents, currency) && carries?(previous, price_cents, currency)
      latest.update!(observed_at: observed_at)
      latest
    else
      product.price_observations.create!(
        price_cents: price_cents,
        currency: currency,
        observed_at: observed_at
      )
    end
  end

  def self.collapse_runs
    deleted = 0

    order(:product_id, :observed_at, :id).slice_when do |previous, current|
      previous.product_id != current.product_id ||
        previous.price_cents != current.price_cents ||
        previous.currency != current.currency
    end.each do |run|
      next if run.size <= 2

      where(id: run[1...-1].map(&:id)).delete_all
      deleted += run.size - 2
    end

    deleted
  end

  def self.carries?(observation, price_cents, currency)
    !observation.nil? && observation.price_cents == price_cents && observation.currency == currency
  end
  private_class_method :carries?
```

2. Create `test/models/price_observation_test.rb` with these ten tests:
   `"record_reading inserts the product's first reading"`,
   `"record_reading adds the run's last reading when the price repeats"`,
   `"record_reading moves the run's last reading when the price repeats
   again"`, `"record_reading starts a new run when the price changes"`,
   `"record_reading starts a new run when an earlier price returns"`,
   `"record_reading raises on an invalid reading"`,
   `"collapse_runs keeps the first and last reading of each run"`,
   `"collapse_runs is safe to run twice"`,
   `"collapse_runs leaves runs of one and two readings alone"`,
   `"collapse_runs never merges runs across products"`.

**Red check:** `bin/rails test test/models/price_observation_test.rb` must
fail with `NoMethodError` for `record_reading` before the methods exist.

**Validate:** `bin/rails test test/models/price_observation_test.rb`

**Expect:** `10 runs, 0 failures, 0 errors`.

**If it fails:** the repeat test reports three rows, the `previous` element of
`tail[-2]` was not consulted; both the last and the second-to-last readings
must carry the price before the last row moves.

### Step 2 — The price-change test seam

**Covers:** AC2
**Files:**
- edit `test/support/bin/fake_nojx`
- edit `test/test_helper.rb`

**Do:**
1. In `test/support/bin/fake_nojx`, add before the `case`:

```sh
default_price='$1,234.56'
price="${FAKE_NOJX_PRICE:-$default_price}"
```

   and change the default branch's JSON to print `"price": "%s"` with
   `"$price"`.
2. In `test/test_helper.rb`, inside `ActiveSupport::TestCase`, add:

```ruby
    # Runs the block with the fake nojx serving `price` as the product price
    # instead of its default one, so a test can move a product's price
    # between two checks of the same product. Restores the default price
    # afterwards even when the block raises.
    def with_fake_price(price)
      ENV["FAKE_NOJX_PRICE"] = price
      yield
    ensure
      ENV.delete("FAKE_NOJX_PRICE")
    end
```

**Validate:** `bin/rails test test/services/nojx/client_test.rb`

**Expect:** `5 runs, 0 failures, 0 errors`; the default scrape still prints
`$1,234.56`.

**If it fails:** `$price` inside single quotes does not expand; the `printf`
format string must be double-quoted.

### Step 3 — Record checks through the run rule

**Covers:** AC1, AC2, AC5
**Files:**
- edit `app/services/prices/recheck.rb` — replace the direct observation
  creation with `PriceObservation.record_reading`
- edit `test/services/prices/recheck_test.rb` — add the 006 tests

**Do:**
1. In the success transaction, replace
   `product.price_observations.create!(...)` with:

```ruby
      recorded = PriceObservation.record_reading(
        product: product,
        price_cents: price_cents,
        currency: "MXN",
        observed_at: Time.current.utc
      )
```

   Keep `product.title = ...`, `product.image_url = ...`,
   `product.record_success!`, the target-alert branch and the broadcasts
   unchanged.
2. Add to `test/services/prices/recheck_test.rb` the six tests
   `"keeps the first and last observation while the price is unchanged"`,
   `"records a new observation when the price changes"`,
   `"clears a recorded failure when the price is unchanged"`,
   `"creates no second alert while an unread alert exists and the price is
   unchanged"`, `"creates a new alert for a repeated price after the prior
   alert was read"`, `"broadcasts a replace of the product card when the price
   is unchanged"`. Use `travel_to ... do ... end` with a block, never
   `travel_to Time.utc(...) { ... }`.

**Validate:** `bin/rails test test/services/prices/recheck_test.rb`

**Expect:** `20 runs, 0 failures, 0 errors`.

**If it fails:** a test that expected two observations reports one, or the
reverse, means the block form bound to `Time.utc` instead of `travel_to`; use
`do ... end`.

### Step 4 — Sweep contract and test

**Covers:** AC1
**Files:**
- edit `app/jobs/prices/check_job.rb` — the contract comment
- edit `test/jobs/prices/check_job_test.rb` — replace the second-sweep test

**Do:**
1. Update the `Prices::CheckJob#perform` contract comment to read: each
   product gets at most one recorded reading — a new observation, or its
   latest same-price observation moved forward — or one failure marker per
   sweep. Behavior does not change.
2. Replace the test
   `"second sweep run is safe and updates last_checked_at"` with
   `"later sweeps keep the first and last observation while the price is
   unchanged"`: run the sweep twice, then assert the product has two
   observations, the first keeps its original `observed_at`, the second
   carries the second sweep's time, and `last_checked_at` advanced.

**Validate:** `bin/rails test test/jobs/prices/check_job_test.rb`

**Expect:** `7 runs, 0 failures, 0 errors`.

**If it fails:** two observations instead of one extra means the sweep's fake
price changed between runs; the fake must return the same price unless
`FAKE_NOJX_PRICE` is set.

### Step 5 — Collapse the history written before the rule

**Covers:** AC4
**Files:**
- create `db/migrate/20261207120000_collapse_price_observation_runs.rb`

**Do:**
1. Create the data-only migration with these exact contents:

```ruby
class CollapsePriceObservationRuns < ActiveRecord::Migration[8.1]
  # One-off cleanup for the run rule (first + last reading per run of one
  # price): deletes the middle readings of every run that predates it, so the
  # stored history matches what record_reading keeps from now on. Irreversible
  # by design — down is a no-op — so copy the database before running it.
  def up
    say "#{PriceObservation.collapse_runs} same-price middle observations deleted"
  end

  def down
    # intentionally empty: the deleted readings cannot be restored
  end
end
```

**Validate:** `bin/rails db:migrate`

**Expect:** exit 0 and a line reading
`N same-price middle observations deleted` where `N` is the number removed
(`0` on a history that already satisfies the rule).

**If it fails:** `uninitialized constant PriceObservation` means the migration
loads before the model; run it through `bin/rails db:migrate`, which loads the
application, not through raw `sqlite3`.

### Step 6 — Full gate

**Covers:** AC1, AC2, AC3, AC4, AC5
**Files:**
- none

**Do:**
1. Run `bin/ci`.
2. Confirm the one-creation-path grep.

**Validate:** `bin/ci && grep -rn "price_observations.create" app/`

**Expect:** `bin/ci` exits 0; the grep prints exactly one line, inside
`app/models/price_observation.rb`.

**If it fails:** a second grep hit means a caller still creates observations
directly; route it through `PriceObservation.record_reading`.

### Step 7 — Architecture and docs

**Covers:** docs
**Files:**
- edit `.opencode/docs/architecture.md` — the `PriceObservation` and
  `Prices::Recheck` entries

**Do:**
1. Confirm the §3 `PriceObservation` entry says it owns the run rule
   (`record_reading` and `collapse_runs`) and that a run keeps its first and
   last reading.
2. Confirm the `Prices::Recheck` entry says it records the check through
   `PriceObservation.record_reading`.
3. Confirm the §1 row `Price history and scheduled checks` still reads
   `built`.

**Validate:** `grep -n "record_reading" .opencode/docs/architecture.md`

**Expect:** at least one line prints, naming `PriceObservation.record_reading`.

**If it fails:** add the method names to the §3 entries exactly as quoted.

## 5. Final validation

| # | Command | Expect |
| --- | --- | --- |
| 1 | `bin/rubocop` | exit 0 |
| 2 | `bin/rails test` | exit 0, `0 failures, 0 errors` |
| 3 | `bin/ci` | exit 0 |
| 4 | `grep -rn "price_observations.create" app/` | exactly one line, in `app/models/price_observation.rb` |
| 5 | `git diff db/schema.rb` | only the version line changes |

Acceptance criteria.

| AC | Proven by | Command | Expect |
| --- | --- | --- | --- |
| AC1 | two rows per unchanged run, last row moved | `bin/rails test test/models/price_observation_test.rb test/services/prices/recheck_test.rb` | all pass |
| AC2 | a changed price inserts a new row | `bin/rails test test/models/price_observation_test.rb test/services/prices/recheck_test.rb` | all pass |
| AC3 | X, Y, X starts a new run | `bin/rails test test/models/price_observation_test.rb` | all pass |
| AC4 | collapse migration reduces and is repeatable | `bin/rails test test/models/price_observation_test.rb` | all pass |
| AC5 | refresh, alerts and broadcasts unchanged | `bin/rails test test/services/prices/recheck_test.rb` | all pass |
