# Feature: compact price history

**Status:** done
**Author:** plan agent, approved by Luis
**Date:** 2026-12-07
**Architecture version:** commit e66b56a of `.opencode/docs/architecture.md`

---

## 1. Product requirements (PRD)

### 1.1 Problem
The hourly sweep (`Prices::CheckJob`, `config/recurring.yml` — every hour at
minute 7) appends one `PriceObservation` per product per check. A product whose
price does not move — the common case for amazon.com.mx items — therefore grows
its price history by one row an hour: 24 rows a day, ~700 rows a month per
product, every one of them carrying the same price. The show page's history
list paginates through them, the chart draws one dot per hour along a flat
line, and the database stores schedule entries instead of price changes. The
history should record what changed, not how often Dip looked.

### 1.2 Users and roles
- **User** — anyone who can reach Dip; does everything. There are no roles.
- **Unauthenticated visitor** — everyone: Dip has no sign-in, so this is the
  normal case, not a restriction (user decision, 2026-11-24).
- **Outsider** — no boundary beyond the network; assume every visitor can
  read and change everything this feature touches.

### 1.3 User stories
- As a user, I want a repeated price to keep only its first and last reading,
  so that a stable price stops filling the history with identical rows.
- As a user, I want every price change captured as its own reading, so that
  the history and the chart still show exactly when the price moved.

### 1.4 Acceptance criteria
1. Given a product whose latest reading costs 123456 cents, when a check reads
   the same price again, then the run of same-price readings keeps at most two
   rows — its first and its last — and the last row's `observed_at` moves to
   the check's time.
2. Given a product whose latest reading costs 123456 cents, when a check reads
   a different price, then a new observation row is created carrying the new
   price and the earlier run is left as it was.
3. Given a product whose price returns to an earlier value (X, then Y, then X),
   when the third reading arrives, then it starts a new run and is a new row —
   it never reuses the first X row.
4. Given a database written before this feature, when the collapse migration
   runs, then every run of same-price readings is reduced to its first and its
   last reading, and running the migration twice deletes nothing the second
   time.
5. Given an unchanged price, when a recheck completes, then the title/image
   refresh, the success record, the target-hit alert rules and the Turbo
   Stream broadcasts behave exactly as they did before.

### 1.5 Out of scope
- No schema change: no new columns (a single row with a first-seen and a
  last-seen timestamp was rejected; see §2.1 and Q1). The timestamp column
  keeps the name `observed_at` (Q3).
- No view, helper, controller or chart changes: they read the same
  observations as before.
- No change to alert semantics (unread guard, read-then-alert) or to failed
  checks, which still record no reading and leave the last known price
  current.
- No scheduled backfill: `collapse_runs` runs only from the data migration
  (and tests).
- Feature docs 001–005 are untouched; this doc changes only how observations
  are recorded.

### 1.6 Open questions resolved
| # | Question | Answer |
| --- | --- | --- |
| Q1 | How should a run of same-price readings be stored? | Two rows per run — its first and its last (user decision, 2026-12-07). A single row carrying two timestamps (first-seen plus last-seen) was rejected: it needs a schema migration and backfill plus chart and history-list changes for no extra benefit over two rows. |
| Q2 | What happens to the observations already stored? | Collapse once in a data migration on the next `db:migrate` (user decision, 2026-12-07). The migration is irreversible (`down` is a no-op), so the production SQLite file is copied before it runs. |
| Q3 | Is the timestamp renamed to `captured_at`? | No (plan assumption, accepted with the plan): `observed_at` is the timestamp that moves. Renaming would touch schema, helper, views, fixtures and tests for no behavior change. |

---

## 2. Engineering requirements (ERD)

### 2.1 Design considered
**Option A — two rows per run:** a run of consecutive same-price readings
keeps its first row (`observed_at` frozen at the first reading) and its last
row (`observed_at` moved forward on every repeat). No schema change; the
chart's polyline draws a flat segment across the run; `current_observation`,
`price_change_cents` and the history list keep working unchanged.
**Option B — one row with two timestamps:** `observed_at` stays first-seen and
a new `captured_at` column (last-seen) is updated on every repeat. One row per
run instead of two, but it needs a schema migration plus backfill, a chart
that emits two points per row, and history rows that render a range.
**Chosen:** A, because it buys the storage win — history size becomes
O(#price changes) instead of O(#checks) — with no schema migration, no view or
helper changes, and a chart that stays truthful (flat while the price holds,
then one diagonal to the next price). Driven by `architecture.md §5`: the
invariant lives in the model that owns it, and no schema unless the domain
needs it.

### 2.2 Domain changes
```
PriceObservation (modified)
  columns unchanged: product_id, price_cents, currency, observed_at,
                     created_at, updated_at
  invariant: a run of consecutive readings at one price holds at most two
             rows — the run's first and its last
```

Public methods, each with a full signature and a one-line contract:

```
PriceObservation.record_reading(product:, price_cents:, currency:, observed_at:) -> PriceObservation
  Inserts the reading when it differs from the latest one (or none exists
  yet) and starts a run; inserts the run's last reading when the run holds
  only its first; otherwise moves the run's last reading's observed_at to
  observed_at. Returns the persisted observation carrying the reading (new or
  refreshed). Raises ActiveRecord::RecordInvalid when the reading fails
  validation (programmer error). Reads the tail of the history in one indexed
  query.
PriceObservation.collapse_runs -> Integer
  Deletes the middle readings of every run of one price — per product, in
  chronological order — leaving each run's first and last reading. Returns
  the number of observations deleted (0 when the history already satisfies
  the rule, so running it twice is safe). The deleted readings cannot be
  restored. Raises nothing.
PriceObservation.carries?(observation, price_cents, currency) -> true | false   (private)
  True when observation carries exactly this reading; false for nil, which
  stands for "no reading yet".
```

### 2.3 Data and migrations
```
db/migrate/20261207120000_collapse_price_observation_runs.rb   (new, data-only)
  up:   say "#{PriceObservation.collapse_runs} same-price middle observations deleted"
  down: no-op (the deleted readings cannot be restored — copy the database
        before running it in production)
  schema: no change; db/schema.rb only advances its version to 2026_12_07_120000
```

### 2.4 Services, jobs and side effects
```
app/services/prices/recheck.rb
  Prices::Recheck#call
    Records the check's price through PriceObservation.record_reading instead
    of creating a row directly; the title/image refresh, record_success!, the
    target-hit alert and the broadcasts are unchanged. Retried safely: at
    most one reading and at most one unread alert per call.

app/jobs/prices/check_job.rb
  contract comment only — "one recorded reading (a new observation, or its
  latest same-price observation moved forward) or one failure marker per
  sweep". Behavior unchanged.

app/jobs/products/fetch_job.rb
  unchanged: the first reading of a product is always inserted.
```

### 2.5 Routes
None — no route changes.

### 2.6 Authorization and ownership
None — no authorization exists.

### 2.7 HTTP boundary
None — no controller changes; the show page loads the same relation.

### 2.8 Views and components
None — no view changes. The history rows and the chart read the same
observations; a flat run simply shows as two rows (first and last) instead of
one row per hour.

### 2.9 Client-side behavior
None.

### 2.10 External dependencies
None new. The `nojx` contract is unchanged (URL + selector spec in, JSON hash
or nil out). Only the test fake gained a price override — see §3.

### 2.11 Configuration
None. No application environment variable is introduced; `FAKE_NOJX_PRICE`
exists only inside `test/support/bin/fake_nojx` and is set by the test helper
`with_fake_price`.

---

## 3. Test data and fixtures
None — no fixture file changes. Tests build their own readings. The only
test-side seam is `FAKE_NOJX_PRICE`, read by `test/support/bin/fake_nojx`
(the fake keys every scenario off the URL, and a product's URL never changes,
so one URL can never yield two prices for the same product), wrapped by
`with_fake_price` in `test/test_helper.rb`.

---

## 4. Tests
```
test/models/price_observation_test.rb   (new file)
  test "record_reading inserts the product's first reading"   [AC1]
  test "record_reading adds the run's last reading when the price repeats"   [AC1]
  test "record_reading moves the run's last reading when the price repeats again"   [AC1]
  test "record_reading starts a new run when the price changes"   [AC2]
  test "record_reading starts a new run when an earlier price returns"   [AC3]
  test "record_reading raises on an invalid reading"
  test "collapse_runs keeps the first and last reading of each run"   [AC4]
  test "collapse_runs is safe to run twice"   [AC4]
  test "collapse_runs leaves runs of one and two readings alone"   [AC4]
  test "collapse_runs never merges runs across products"   [AC4]

test/services/prices/recheck_test.rb
  test "keeps the first and last observation while the price is unchanged"   [AC1, AC5]
  test "records a new observation when the price changes"   [AC2, AC5]
  test "clears a recorded failure when the price is unchanged"   [AC5]
  test "creates no second alert while an unread alert exists and the price is unchanged"   [AC5]
  test "creates a new alert for a repeated price after the prior alert was read"   [AC5]
  test "broadcasts a replace of the product card when the price is unchanged"   [AC5]

test/jobs/prices/check_job_test.rb
  test "later sweeps keep the first and last observation while the price is unchanged"   [AC1]
    (replaces "second sweep run is safe and updates last_checked_at", which
     asserted the old one-row-per-check rule)
```

---

## 5. Build order
1. `PriceObservation.record_reading` and `collapse_runs` with
   `test/models/price_observation_test.rb` ->
   `bin/rails test test/models/price_observation_test.rb`
2. `Prices::Recheck` records through `record_reading`; contract comment ->
   `bin/rails test test/services/prices/recheck_test.rb`
3. `FAKE_NOJX_PRICE` in `test/support/bin/fake_nojx` plus `with_fake_price`
   in `test/test_helper.rb` (the seam step 2's price-change test needs) ->
   `bin/rails test test/services/prices/recheck_test.rb`
4. Rework the sweep test and the `Prices::CheckJob` contract comment ->
   `bin/rails test test/jobs/prices/check_job_test.rb`
5. Data migration `20261207120000_collapse_price_observation_runs` ->
   `bin/rails db:migrate` (dev) then `bin/rails test`
6. Full gate: `bin/ci` -> all green
7. Update `.opencode/docs/architecture.md` (PriceObservation,
   Prices::Recheck), this doc and the README index

---

## 6. Verification checklist

- [x] Every file in §2 exists at the exact path written there
- [x] Every test in §4 exists with the exact name and passes
- [x] `bin/rubocop` reports no offenses
- [x] `yarn build:css` exits zero (run by `bin/setup` inside `bin/ci`)
- [x] Every acceptance criterion in §1.4 is referenced by a passing test or a
      green §5 verify command
- [x] The only place in `app/` that creates an observation is
      `PriceObservation.record_reading`: `grep -rn "price_observations.create" app/`
      returns exactly one hit, in `app/models/price_observation.rb`
- [x] No deprecated framework API used
- [x] `architecture.md` updated (PriceObservation and Prices::Recheck entries)

---

## 7. Deviations

| # | Plan section | Plan said | Built instead |
| --- | --- | --- | --- |
| D1 | §2.2 | `PriceObservation.collapse_runs!` (bang) | `collapse_runs` (no bang): it deletes nothing when there is nothing to delete and never raises; in this codebase the bang marks methods that raise on validation failure (`record_success!`, `pause!`) |
| D2 | §5 step 3 | a new `fake_nojx` URL marker (e.g. `B0OTHERPRICE` → `$999.00`) returning a different price | a `FAKE_NOJX_PRICE` env override in the default case plus the `with_fake_price` helper: the fake keys every scenario off the URL, and one product URL can never produce two different prices across two checks |
| D3 | §4 | recheck test sketched as `travel_to Time.utc(...) { ... }` one-liners | rewritten to `travel_to ... do ... end` after a red run: Ruby binds `{ }` to `Time.utc`, so `travel_to` ran without a block and the rechecks never executed (the test failed with 0 observations) |

---

## 8. Drifts

D1
  Cause: convention-conflict
  Evidence: `app/models/product.rb` — every bang method (`record_success!`,
    `record_failure!`, `pause!`, `resume!`) raises on validation failure;
    `collapse_runs` never raises
  Why the plan missed it: the plan copied the bang suffix from the neighboring
    methods without checking what the bang means in this codebase
  Fix applied: named it `collapse_runs`
  Follow-up: none

D2
  Cause: plan-gap
  Evidence: `test/support/bin/fake_nojx` keys every scenario off the URL; a
    product's `source_url` never changes, so one marker can only ever return
    one price for one product
  Why the plan missed it: the plan assumed a URL marker could encode a price
    change between two checks of the same product
  Fix applied: `FAKE_NOJX_PRICE` env override in the fake, wrapped by
    `with_fake_price` in `test/test_helper.rb` (restores the default even when
    the block raises, so a failed assertion cannot leak into the next test)
  Follow-up: none

D3
  Cause: plan-gap
  Evidence: `test/services/prices/recheck_test.rb` — `travel_to Time.utc(...)
    { Prices::Recheck.call(...) }` bound the block to `Time.utc`; the test
    failed with `Expected: 2, Actual: 0`
  Why the plan missed it: the plan did not pin the block form, and Ruby binds
    `{ }` to the last method call in the expression (`Time.utc`), not to
    `travel_to`
  Fix applied: `travel_to ... do ... end`, which binds to `travel_to`
  Follow-up: none
