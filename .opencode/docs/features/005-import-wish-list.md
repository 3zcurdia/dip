# Feature: Import a wish list

**Status:** done
**Author:** plan agent, approved by {{user}}
**Date:** 2026-12-03
**Architecture version:** commit `1f0f0d5` of `.opencode/docs/architecture.md`, including its
uncommitted 2026-12-04 revision (D6 deferred read) present in the working
tree when this doc was written

**Revision (2026-12-04, user decision):** the import-record design built earlier
this day was simplified at the user's request — "I don't need an import model,
just a way to trigger and a scraper based on a URL for my wish list". The
`Import` model, its migration, the counts/report banner and the list-page
pricing are gone: the form only triggers `Wishlists::ImportJob` with the list
URL, and every item becomes a tracked product through `Products::Create`, read
independently like a hand-added one. §1.4, §1.5 #6, §2, §4 and §5 carry the
revised design; §1.6 and §2.1 keep the original interview record where marked;
§7 D4 and §8 D4 record the change.

---

## 1. Product requirements (PRD)

### 1.1 Problem

Anyone who can reach Dip and shops on amazon.com.mx already keeps a wish list
as their shortlist — it is the curated list of what they want, edited over
weeks, shared from the phone app, and re-sorted when prices drop. Dip knows
only what has been pasted into it, one product URL per submit, so onboarding a
40-item list is 40 manual submits with nothing watching the other 39 while it
happens. Until every URL is in, those items have no price history, no target
price and no alert — the gap costs exactly the thing Dip exists for.

### 1.2 Users and roles

- **User** — anyone who can reach Dip; pastes a public wish list URL, reads the
  result of the import, and then manages the imported products like any other
  (edit target, pause, remove). There are no roles.
- **Unauthenticated visitor** — everyone: Dip has no sign-in, so this is the
  normal case, not a restriction.
- **Outsider** — no boundary beyond the network; assume every visitor can read
  and change everything this feature builds, including running an import.
- **Ordinary member / owner** — not applicable: there are no accounts
  (`architecture.md` §8).

### 1.3 User stories

- As a user, I want to paste a public amazon.com.mx wish list URL and have
  every product in it become tracked, so that I stop adding items one URL at a
  time.
- As a user, I want the import to run in the background so that pasting the
  URL returns immediately and the products appear as they are read, instead of
  waiting on the list. (Revised 2026-12-04: there is no import report — the
  products themselves are the result.)
- As a user, I want items that are already tracked, unavailable, or not
  product pages to be skipped rather than failing the whole import, so that one
  bad entry does not cost me the rest of the list.
- As a user, I want imported products to behave exactly like ones I added by
  hand — normal scheduled checks, price history from their own page, pausable
  and removable — so that import is not a second-class path.

### 1.4 Acceptance criteria

1. Given a public amazon.com.mx wish list URL, when it is submitted, then the
   request returns immediately: the normalized list URL is handed to a
   background job and nothing is written. [AC1]
2. Given that job runs, then every item of the list's default view
   (unpurchased), from *every* page, becomes a tracked `Product` with a
   normalized `https://www.amazon.com.mx/dp/<ASIN>` source URL, created
   through the same path as a hand-added one — placeholder title,
   `Products::FetchJob` enqueued — so each product is read independently and
   appears on the products page like the rest. [AC2]
3. Given an item whose product page is already tracked, when the import runs,
   then no duplicate is created (`source_url` stays unique), the item is
   skipped silently, and re-submitting the same URL is safe. [AC3]
4. Given an item with or without a price on the list page, when the import
   runs, then it is created the same way — the list page contributes item
   URLs only, and the price arrives from the product's own page through the
   standard first read or the hourly sweep. [AC4]
5. Given an imported product, when its next check runs, then it is re-checked
   exactly like a hand-added one (observation appended, scrape failures
   recorded on the product, target alerts possible). [AC5]
6. Given a URL that is not a valid public amazon.com.mx wish list, when it is
   submitted, then nothing is enqueued and an inline error explains why. [AC6]
7. Given a list that cannot be read (blocked page, private list, bogus id),
   when the job runs, then it fails without creating products for that page —
   and if a later page fails, the products already created are kept. [AC7]
8. Given a valid public list containing zero items, when the job runs, then
   nothing is created and no error is raised. [AC8]

### 1.5 Out of scope

1. Wish lists outside amazon.com.mx (amazon.com and every other locale). The
   item validation on `Product` accepts amazon.com.mx product pages only.
2. Private lists, or any list that requires Amazon sign-in. The scraper is
   unauthenticated and Dip holds no Amazon credentials.
3. Other import sources: CSV, the Amazon cart, a browser extension, "most
   wished for" pages. This crosses the "Bulk import, browser extension, public
   API" line that `001-track-products.md` §1.5 draws — only for wish list URLs,
   and only for this doc.
4. Scheduled re-sync of the list. The import is one-shot per submission;
   items added to the list afterwards are picked up only by running the import
   again (which is safe — see AC3).
5. Storing the wish list itself: no list entity, no list page, no grouping or
   filtering of products by the list they came from.
6. Scraping product pages from inside the list walk. The list page is read
   once, for item URLs only; every product page is read by its own background
   first read (`Products::FetchJob`) and the hourly sweep
   (`002-price-checks`), never by the walk itself. (Revised 2026-12-04: this
   bullet previously kept first prices on the list page too — that is gone
   with the record-based design, §7 D4.)
7. Items Amazon marks as purchased — the default (unpurchased) view is the
   import's boundary.
8. Any write back to Amazon: the import only reads.
9. List-only metadata: quantity, priority, comments, who added the item, and
   the "added to list at" price.

### 1.6 Open questions resolved

| # | Question | Answer |
| --- | --- | --- |
| Q1 | Is the target a fresh plan at 005, ending with a draft and no code? | Confirmed, start the interview (Recommended) |
| Q2 | Whose wish list is this for — yours, or anyone's public list? | My own curated list (Recommended) |
| Q3 | Which user stories should the doc commit to? | S1 import a whole list, S2 see what the import did, S3 skip bad items keep the rest, S4 imported products just work — all four |
| Q4 | Where should each imported product's first price come from? | From the list page itself (Recommended) — one scrape of the list, the hourly sweep corrects it |
| Q5 | Can you give me a public amazon.com.mx wish list URL to test against? | I'll paste a URL (Recommended) — **no URL was pasted**; the plan agent verified against the public list `https://www.amazon.com.mx/hz/wishlist/ls/399JT57IS6EM` ("Na'atik Library Wish List", 150+ items, 2026-12-03) found by search |
| Q6 | Which items should an import actually take? | Default view, price-less items kept (Recommended) — unpurchased items, unavailable ones created with no first observation |
| Q7 | How many items should an import take from one list? | No cap (Recommended) — every page the list serves; the sweep cost is accepted |
| Q8 | Do these eight acceptance criteria cover "import all elements from within the wishlist"? | Accept all eight (Recommended) |
| Q9 | Is this the right out-of-scope list for §1.5? | Accept all nine (Recommended) |
| Q10 | Are these product answers correct as recorded (gate)? | Locked — go read the code (Recommended) |
| E1 | Who runs the import: a background job, or the request itself? | Background job + import record (Recommended) |
| E2 | What does the import record store? | Counts + JSON reasons (Recommended) |
| E3 | What is the import module's public interface? | Service owns the run (Recommended) |
| E4 | How should `Nojx::Client` treat a scrape that has no price? | Drop the price check (Recommended) |
| E5 | Who turns the list's relative href into a tracked source URL? | Teach `normalize_url` (Recommended) |
| E6 | How is the import reached and where is its report shown? | Import action on ProductsController (Recommended) |
| E7 | Who creates the products the import finds? | The import creates items (Recommended) |
| E8 | Where does "is this a public amazon.com.mx list URL" get decided? | Normalize + validate on Import (Recommended) |

Decisions the plan agent made from `architecture.md` and verified code rather
than asking (each is justified in §2.1): only the
`/hz/wishlist/ls/<LISTID>` URL format is accepted, because that is the only
format verified against the live site on 2026-12-03; page fetches are paced by
`Wishlists::Import::SLEEP_BETWEEN_PAGES = 5`, mirroring
`Prices::CheckJob::SLEEP_BETWEEN_SCRAPES`; the list-name field
`list_title` distinguishes an empty list (AC8) from an unreadable page (AC7);
the walk stops on a blank `next_page`, an empty `items` array, or a
`next_page` equal to the URL just fetched (a loop guard, not an item cap).

**Revision note (2026-12-04, user decision §7 D4):** Q4, E1 and E2 are
superseded — no import record, no counts, no list-page pricing. E8's
normalize-and-validate now lives on `Wishlists::Import.normalize_list_url`
(there is no model to hold it); E6, E7 and the rest still hold in the
revised shape.

---

## 2. Engineering requirements (ERD)

### 2.1 Design considered

Read before deciding: `app/services/products/create.rb`,
`app/jobs/products/fetch_job.rb`, `app/services/prices/recheck.rb`,
`app/services/prices/parse_price.rb`, `app/services/nojx/client.rb`,
`app/models/product.rb`, `app/models/price_observation.rb`,
`app/controllers/products_controller.rb`, `app/controllers/inertia_controller.rb`,
`app/controllers/alerts_controller.rb`, `config/routes.rb`,
`config/recurring.yml`, `config/puma.rb`,
`app/frontend/pages/products/index.jsx`, `app/frontend/components/site_header.jsx`,
`app/frontend/entrypoints/inertia.jsx`, `test/test_helper.rb`,
`test/services/products/create_test.rb`, `test/services/nojx/client_test.rb`,
`test/services/prices/recheck_test.rb`, `test/jobs/prices/check_job_test.rb`,
`test/jobs/products/fetch_job_test.rb`, `test/integration/products_test.rb`,
`test/models/product_test.rb`, `test/frontend/page_registry_test.rb`,
`test/support/bin/fake_nojx`, `db/migrate/20261127220430_add_targets_and_create_alerts.rb`.
Conventions seen: one resource per controller rendering `render inertia:`
with a plain hash; `InertiaRails::Testing`'s `inertia` helper in integration
tests; `Nojx::Client.default_bin` swapped to `test/support/bin/fake_nojx` in
setup and reset in teardown by the tests that scrape; `ActiveJob::TestHelper`
included in `test/integration/products_test.rb` with
`assert_enqueued_with(job: ...)`; jobs are `perform(id)` +
`find_by` + `return unless`; forms post a nested hash matching
`params.require(...)`; `product.rb` owns URL normalization through a Rails
`normalizes` declaration; migration snippets use `[ :a, :b ]` spacing and no
trailing comma in a hash literal.

**Revised 2026-12-04 (user decision, §7 D4) — read this first.** The
record-based design below was built and then simplified at the user's
request: there is no `Import` record at all — no migration, no counts, no
banner. The controller only normalizes and validates the URL and enqueues
`Wishlists::ImportJob.perform_later(url)`; `Wishlists::Import` walks the
pages and creates every item through `Products::Create` (placeholder title +
`Products::FetchJob` per product), so each imported product is read
independently and appears like a hand-added one. The deliberations that
follow explain the superseded design; where they contradict this paragraph,
this paragraph wins. Kept as planned: the background-job choice, the page
walk and its guards, the selector-spec discriminator, the `Nojx::Client`
price-rule removal, and every drift guard listed at the end of this section.

**The tree moved during this plan.** HEAD advanced from `4019cf6` to
`1f0f0d5` mid-interview, and `architecture.md` plus four feature docs carry an
uncommitted 2026-12-04 revision (001 D6). Everything above was re-read against
that state: `Products::Create` no longer scrapes — it validates, saves a
placeholder title and enqueues `Products::FetchJob`. The doc is written
against `1f0f0d5`, not against anything read before it.

**Where the import runs.** Option A: a background job plus an `Import` row —
`ProductsController#import` validates and enqueues in milliseconds, the job
walks the pages, the row records the outcome. Option B: walk the pages inside
the POST and render the report in the same response — no migration, no job.
Chosen: A, because an unbounded list (150 items = 15 page fetches ≈ 45s
measured on 2026-12-03) would meet Puma's default 60-second
`request_timeout` (unset in `config/puma.rb`), and 001 Q6/D6 already recorded
this exact failure mode for the add flow — a 9135ms `POST /products` — and
moved that scrape out of the request for the same reason (`architecture.md`
§5.5: pull complexity downward, and consistency beats local elegance §5.8).

**Data shape.** Option A: one `imports` row holding counts plus a JSON
breakdown of skip reasons. Option B: a second `import_items` table with one row
per item. Chosen: A, because AC6 asks for counts and reasons, not a per-item
ledger, and §1.5 #5 forbids retaining list membership — a row per item would
re-create the wish list entity under another name (§5.3: information hiding —
the report should not leak the list's contents back into Dip).

**Service signature.** Option A: `Wishlists::Import.call(import:)` owns the
whole run — walk, create, stamp status/counts/error, and rescues failures into
a `failed` stamp. Option B: the service returns a result hash and the job maps
it onto columns. Chosen: A, because a job that maps a result is logic in a job,
which `architecture.md` §4 forbids ("the job calls a model or service, it holds
no logic"), and the existing `Prices::Recheck`/`Prices::CheckJob` pair shows
the service writing its own state while the job stays two lines (§5.1 deep
modules).

**The client's price rule.** Option A: keep `return nil if
data["price"].blank?` in `Nojx::Client` and add a `require_price:` keyword the
wish-list path turns off. Option B: delete the check so the client is pure
transport. Chosen: B, because `architecture.md` §3 already documents the client
as holding no domain logic, both callers (`Prices::Recheck`, and historically
`Products::Create`) apply their own price rule, and a caller-specific flag is
the special-purpose shape §5.6 warns against. The one observable change: a
product page whose price is null now records `Scrape failed: the price could
not be read.` instead of `Scrape failed: the product page could not be read.`
— no test asserts that string (`test/services/prices/recheck_test.rb:69`
asserts only `present?`).

**Relative href to source URL.** Option A: teach `Product.normalize_url` to
prefix `https://www.amazon.com.mx` when the input carries no host, so the
existing `normalizes :source_url` declaration canonicalizes the list's
`/dp/<ASIN>?coliid=...` href with no new API. Option B: pull the ASIN out with
a regexp inside the service and build the URL there. Chosen: A, because input
normalization lives at the model (`architecture.md` §5.3) and 001 D5 already
moved this exact rule there at the user's request; a second home for canonical
form is the two-places-to-be-wrong case §5.8 rejects. Side effect, recorded:
pasting a relative `/dp/...` URL into the add form now works instead of
erroring.

**Routes and report surface.** Option A: `resources :imports, only: [:create,
:show]` with a dedicated report page that refreshes itself. Option B: `post
:import, on: :collection` on the products resource, handled in
`ProductsController#import`, 303 back to `GET /products`, with the report as a
`latest_import` prop on that page. Chosen: B, per user decision E6 — the
import's natural home is the page where you add products, and it costs no new
Inertia page, no new registry entry and no client-side JS. Consequence stated
here and in §2.9: the banner flips from running to done only when the user
reloads the page.

**Who creates the items.** Option A: `Wishlists::Import` creates them — payload
in hand, one transaction per item, price optional, duplicate counted as a skip.
Option B: give `Products::Create` a `data:` keyword so the add flow and the
import share one creation path. Option C, the shape 001 D6 just introduced:
create with the `/dp/` segment as a placeholder title and enqueue
`Products::FetchJob` per item. Chosen: A, because B needs two caller-specific
flags (`data:` and `allow_missing_price`) in a module whose contract is
"validate, save, defer the read", and C would enqueue 150 fetch jobs that
re-scrape pages the list already read — contradicting AC1's "first price
observation taken from the list page" and 150× the queue traffic (§5.6:
general-purpose only where it genuinely serves two; here the two callers want
different outcomes from the same input shape).

**URL acceptance.** Option A: `Import` normalizes and validates its own
`source_url` exactly as `Product` does. Option B: a regexp guard in the
controller. Chosen: A, because `architecture.md` §4 keeps controllers thin and
§5.3 puts normalization in the model; the record then stores only what it
validated (001 D5 precedent).

**Selector spec discriminator.** Option A: the spec also reads the list name
(`#profile-list-name`), so an empty list (`list_title` present, `items` `[]`)
is distinguishable from a challenge/interstitial/private page (`list_title`
`null`) — both would otherwise look like "0 items". Option B: trust `items`
alone. Chosen: A, because AC7 and AC8 are opposites that must not collapse
into one observable (verified live: a bogus list id and a product URL both
return `{"list_title": null, "items": [], "next_page": null}`).

Drifts read in Step 0 and guarded here: `000-project-setup.md` §8 D4/D5/D6/D7
(no package, file or collateral edit outside this list; no trailing comma in
a verbatim hash; theme tokens only), D9 (no Vite anything), D10 (assets built
before the test that renders the layout — §5 step 7 runs both builds);
`001-track-products.md` §8 D1 (the `default_bin` seam is used by every test
that scrapes), D2 (`[ :a, :b ]` spacing in migration snippets), D3 (§6's
authorization grep is run against the current tree before the checklist is
written), D4 (`price_cents <= 0` is a failure branch, not an exception), D5
(normalization lives in the model); `002-price-checks.md` §8 D1 (fixture rows
break fixture-global assertions — §3 adds no fixtures), D2 (every verify
command in this doc was run or checked against the pinned versions before
being written), D3 (the fake binary gains the scenarios §4 needs, listed in
§3), D4 (a sleep constant is zeroed in setup/teardown), D5 (pseudo-signatures
and call sites agree on defaults), D6 (§6 greps run against the tree as it
is); `004-manage-tracking.md` §8 D1/D2 (nothing is assumed about another
doc's build — the frontend and registry were read at `1f0f0d5`), D3 (global
counts in `test/integration/products_test.rb` are not disturbed), D4 (fixtures
land after model tests, so tests create inline), D5 (every surface an AC names
is enumerated in §2.8).

### 2.2 Domain changes

```
Import — none. The 2026-12-04 revision removed the import record: no new
model, no new table, no new columns (§7 D4). Wish-list knowledge lives on
the service:

Wishlists::Import.normalize_list_url(raw) -> String | nil
  Returns https://www.amazon.com.mx/hz/wishlist/ls/<LISTID> for a share link —
  https scheme, downcased host, query and fragment dropped, trailing slash
  removed, and a hostless input given www.amazon.com.mx — or nil when raw is
  blank or is not an amazon.com.mx wish list URL (a product page, a list on
  another amazon domain, malformed input). Never raises for input; nil is all
  the caller needs to reject the submission.
```

```
Product (used by 005, unchanged from the original build)
  normalize_url(raw String) -> String   (hostless input supported)
    A path such as "/dp/B0IMPORT1/?coliid=I1" becomes
    "https://www.amazon.com.mx/dp/B0IMPORT1" before the existing rules run
    (downcased host, query and fragment dropped, path reduced to its
    /dp/<id> or /gp/<id> segment), so a list item's relative href validates
    and saves through Products::Create like any pasted URL. Everything else —
    the ArgumentError on nil or blank, the unchanged return of malformed
    input, the canonical output — is unchanged, so `normalizes :source_url`
    at app/models/product.rb and Products::Create keep working exactly as
    they do now.
  every other declaration in app/models/product.rb is unchanged
```

### 2.3 Data and migrations

None. The 2026-12-04 revision removed the one migration this feature
originally added: it was rolled back and deleted, and `db/schema.rb` is back
to its pre-005 state (version `2026_11_27_220430`, no `imports` table). No
change to `products`, `price_observations`, `alerts`, or to
`db/cache_schema.rb`, `db/queue_schema.rb` and `db/cable_schema.rb`.

### 2.4 Services, jobs and side effects

```
app/services/wishlists/import.rb (revised 2026-12-04)
  Wishlists::Import.call(url:) -> nil
    Walks the list at url to completion and returns nil. Raises ArgumentError
    when url is blank (programmer error); Failure when a page cannot be read
    or the first page carries no list name; Errno::ENOENT when
    config/nojx/amazon_mx_wishlist.json is missing (programmer error, and it
    is re-raised rather than swallowed). Nothing else is rescued — there is
    no record to stamp — so a failure propagates and the queue records the
    failed job.
  Wishlists::Import#call (same contract as the class method)
  Wishlists::Import.normalize_list_url(raw) -> String | nil (§2.2)

  Constants: SPEC_PATH = Rails.root.join("config/nojx/amazon_mx_wishlist.json"),
  ORIGIN = "https://www.amazon.com.mx", SLEEP_BETWEEN_PAGES = 5,
  INVALID_URL_MESSAGE = "must be an amazon.com.mx wish list URL",
  Failure = Class.new(StandardError).

  The run, in order:
    1. walk the list starting at url (no record to create or stamp)
    2. every item goes through create_item -> Products::Create.call(url:),
       which normalizes and validates the item URL, saves the /dp/ segment
       as a placeholder title and enqueues Products::FetchJob — one
       independent read per product, exactly like a hand-added one
    3. an unreadable page raises Failure before its items are created; a
       later-page failure leaves the products already created in place
       (their FetchJobs still run)
  Idempotency: products.source_url is unique, so a second run creates
  nothing new — an already-tracked item falls out of Products::Create as an
  unsaved product with errors and no enqueue.

  walk — page loop, exactly this behaviour:
    - url starts at the given list url, first_page as true
    - data = Nojx::Client.call(url: url, spec_path: SPEC_PATH)
    - data nil -> raise Failure, "The wish list could not be read."
    - first_page && data["list_title"].blank? -> raise Failure, "The wish list
      could not be read. Only public amazon.com.mx wish lists can be imported."
      (this is AC7's page-level path; AC8 survives it because a real empty
      list carries a list name)
    - items = Array(data["items"]); each entry goes through create_item
    - next_url = "#{ORIGIN}#{data['next_page']}" when data["next_page"] is
      present, otherwise nil
    - stop when items is empty, next_url is nil, or next_url equals the url
      just fetched (loop guard — not an item cap; §1.5/AC2 are unaffected)
    - otherwise url = next_url, first_page = false,
      sleep SLEEP_BETWEEN_PAGES, loop

  create_item(item) — one list row, one attempt through the add flow:
    - item is not a Hash, or item["url"] blank -> return (silently skipped;
      there is no counter to record it in)
    - Products::Create.call(url: item["url"]) — everything else (hostless
      normalization, product-page validation, the duplicate race, the
      placeholder title, the FetchJob enqueue) is that service's rule, so
      the import and the add form share one creation path
```

```
app/jobs/wishlists/import_job.rb (revised 2026-12-04)
  Wishlists::ImportJob#perform(url) -> void
    Wishlists::Import.call(url: url). One line: the URL is the whole payload,
    so there is no id to find and no terminal state to respect (§7 D4).
    Safe to run twice — the service deduplicates. A Failure propagates so the
    queue records the failed job; the missing selector spec file propagates
    as a programmer error. Not scheduled: config/recurring.yml is untouched;
    this job is enqueued by the controller only.
```

```
app/services/nojx/client.rb (modified — one line removed, comment rewritten)
  Nojx::Client.call(url:, spec_path:, bin: default_bin) -> Hash | nil
    Unchanged except that `return nil if data["price"].blank?` is deleted, and
    the contract comment above it becomes:
      "Contract: runs the nojx CLI against url using the selector spec at
       spec_path and returns the parsed JSON Hash. Returns nil when the CLI
       exits non-zero, stdout is not JSON, or the binary cannot be spawned.
       Raises Errno::ENOENT only when spec_path does not exist (programmer
       error). The hash is returned exactly as scraped: whether a price is
       present is each caller's own rule."
    The bin: keyword, default_bin seam and DEFAULT_BIN are untouched.
```

The new call site in the walk means Wishlists::Import is the third module to
call this client, alongside `Prices::Recheck` and (indirectly through it) the
add flow's `Products::FetchJob`.

### 2.5 Routes

```
config/routes.rb   post :import, on: :collection   (inside resources :products)
  POST /products/import — helper import_products_url / import_products_path
  Adds one action to ProductsController. Success: the URL is normalized by
  Wishlists::Import.normalize_list_url, Wishlists::ImportJob.perform_later(url)
  is enqueued, then redirect_to products_path, status: :see_other. Failure: a
  URL that is not an amazon.com.mx wish list re-renders products/index with the
  inline error, status: :unprocessable_content, enqueueing nothing (AC6).
  Nothing is written either way — there is no import record.
  No authorization, no query string, no member id.
  No other route changes: GET /, GET /up, resources :products (index, show,
  create, update, destroy, member pause/resume) and resources :alerts stay as
  they are.
  Entry states: the 404 and error handling for this route are the application
  defaults already in force (ApplicationController's allow_browser and Rails'
  rescue_from); there is no not-found case — the action takes no id.
```

### 2.6 Authorization and ownership

None — no authorization exists. Dip has no accounts, no sessions and no
sign-in (user decision, 2026-11-24, `architecture.md` §4 and §8). Every
visitor who can reach the app can submit an import. This feature adds no
access gate and therefore changes nothing in §8. The only boundary is the
network.

### 2.7 HTTP boundary

```
ProductsController   POST /products/import   (new action, revised 2026-12-04)
  load: none -> authorize: none ->
  success: Wishlists::Import.normalize_list_url(import_params[:source_url])
  is non-nil, Wishlists::ImportJob.perform_later(url),
  redirect_to products_path, status: :see_other /
  failure (normalize returns nil): render inertia: "products/index", props {
  products: products_props, errors: { import: { source_url: [
  Wishlists::Import::INVALID_URL_MESSAGE ] } } }, status: :unprocessable_content
  Nothing is written or enqueued on the failure path. The errors hash for this
  action is nested under "import" so it cannot be mistaken for the add-product
  form's flat { source_url:, target_text:, base: } hash on the same page.

ProductsController   GET /products   (unchanged by the revision)
  load: Product.ordered.includes(:price_observations, :alerts) -> authorize:
  none -> success: render inertia: "products/index", props { products:
  products_props } / failure: none (an empty list renders the empty state)
  The revision removed the latest_import prop this doc had added here.

ProductsController   POST /products   (unchanged by the revision)
  exactly as built by 001 — the revision removed the latest_import prop this
  doc had added to its failure render.

private helpers:
  import_params -> params.require(:import).permit(:source_url)
  All other helpers (products_props, product_props, observations_props) are
  untouched. The revision removed latest_import_props entirely.
```

### 2.8 Views and components

One file changes: `app/frontend/pages/products/index.jsx`. No new page file,
so `app/frontend/entrypoints/inertia.jsx`'s registry keeps its four entries
(home/index, products/index, products/show, alerts/index) — verified by
`test/frontend/page_registry_test.rb`, which asserts the registry matches both
the page files on disk and the components the controllers render.

```
app/frontend/pages/products/index.jsx (revised 2026-12-04)
  No banner, no latest_import prop — the revision removed both (§7 D4).
  Everything already on the page stays.

  1. The import form — a second <form>, immediately after the add-product
     form inside the same <main>, with an <h2 className="text-xl font-bold
     text-ink">Import a wish list</h2> heading:
       - a second useForm destructured with renamed keys:
         const { data: importData, setData: setImportData, post: postImport,
         processing: importing, reset: resetImport } = useForm({
           import: { source_url: '' } })
       - submit handler calls postImport('/products/import', { preserveScroll:
         true, preserveState: true, onSuccess: () => resetImport() })
       - <label htmlFor="wish-list-url">Public wish list URL</label>
         <input id="wish-list-url" name="import[source_url]" type="text"
         value={importData.import.source_url}
         onChange={(e) => setImportData('import.source_url', e.target.value)}
         placeholder="https://www.amazon.com.mx/hz/wishlist/ls/..."
         aria-invalid and aria-describedby mirroring the existing fields, and
         the same border-ink/20 bg-surface focus:ring-accent classes>
       - inline error read as errorMessages(errors?.import, 'source_url') into
         a const importUrlError, rendered in <p id="wish-list-url-error"
         role="alert" className="text-sm text-danger"> when present — the
         existing errorMessages helper is reused unchanged
       - <button type="submit" disabled={importing}> with
         {importing ? 'Importing…' : 'Import wish list'}, same accent button
         classes as "Add product"
       Every input keeps its label, keyboard reach and visible focus ring, per
       the accessibility floor.

  2. The product rows are untouched. The states an import produces land in the
     existing markup, and §1.4 depends on them:
       - every imported product is pending? (last_checked_at nil, no
         observation — Product#pending? as written by 001 D6), so it renders
         the existing "Reading first price…" row until its own FetchJob or the
         sweep stores a price or a failure;
       - once a check fails, product.pending is false and price_cents is null
         with last_scrape_error set, so the existing "Couldn't read this page
         yet — Dip retries it on every scheduled check." line renders.
     No change to app/frontend/components/site_header.jsx, to the alerts page,
     or to products/show.jsx.
```

### 2.9 Client-side behavior

None. No timer, no polling, no Inertia reload and no submit-on-mount anywhere
in this feature: on success the redirect is the browser's own navigation, and
after it the page simply lists whatever products already exist — imported ones
show up as their independent first reads land. The page already uses `useForm`
(configured with `withAllErrors: true`) and nothing else runs on the client
(`architecture.md` §6). This is a deliberate cost of having no import record
(§7 D4) — there is no state to display beyond the products themselves.

### 2.10 External dependencies

```
nojx CLI (node_modules/.bin/nojx, nojx 0.2.0 from package.json)
  contract:
    Invocation from Ruby: Open3.capture3(bin, url, "--scrape-file", spec_path)
    through Nojx::Client.call — the client passes the url and the spec file
    path, nothing else (no pagination arguments, no scrolling, no clicks: the
    CLI performs exactly one page.goto with waitUntil
    ["networkidle2", "domcontentloaded"], a 15000ms navigation timeout, a
    fixed desktop user agent and a 1280x800 viewport, then evaluates the
    selector spec in the page).
    Output: one JSON object on stdout, exit 0. Exit 1 with "Error:" on stderr
    for invalid JSON, a missing "css" key or an invalid "type". A missing
    single value returns null; a missing list returns [].
    Selector spec shape: { "<key>": { "css":, "type": "value"|"list",
    "value": "text"|"html"|"attr:<name>"|"value", "fields": {...} } }, nested
    child css scoped to each parent element.
    Pricing/time: measured 2.8s per invocation on 2026-12-03 for a fragment
    page, ~4-6s for a full list page — one Chromium launch per invocation.
  failures (revised 2026-12-04 — there is no status to stamp, so every
  failure is the job's):
    - exit non-zero (blocked, bot check, navigation timeout) -> Nojx::Client
      returns nil -> walk raises Failure -> the job fails and the queue
      records it; nothing is created for that page
    - stdout not JSON, or the binary missing/not executable -> nil, same path
    - a valid response whose list_name is null (challenge page, private list,
      id that does not exist) -> first page raises Failure with the
      public-list message, nothing created (AC7)
    - a valid response for an empty list -> the walk ends, nothing created,
      no error (AC8)
    - a page failing after items were already created -> Failure propagates,
      the products already created stay (their FetchJobs still run);
      re-submitting the same URL is safe and finishes the rest (AC3)
    - missing spec file -> Errno::ENOENT, a programmer error that propagates
    owned by: Wishlists::Import (the walk) calling Nojx::Client.call (transport)
```

```
amazon.com.mx public wish list (verified live 2026-12-03 against
https://www.amazon.com.mx/hz/wishlist/ls/399JT57IS6EM)
  contract:
    Page 1: GET https://www.amazon.com.mx/hz/wishlist/ls/<LISTID> — a full
    document that renders the first 10 items server-side into <ul id="g-items">
    plus a hidden <input name="showMoreUrl" value="/hz/wishlist/slv/items?...">.
    Page 2..n: GET https://www.amazon.com.mx{value of that input} — an HTML
    fragment (<html><head></head><body><ul id="g-items">...) with the next 10
    items and the next showMoreUrl. The fragment carries no #profile-list-name.
    Termination: items empty, or no next_page, or the same url repeating.
    Observed: 10 items per page, 15 pages fetched back-to-back with no
    captcha, no rate limit and no challenge page; list longer than 150 items.
    Item markup, per row inside [id^='item_']:
      title  a[id^='itemName_'] text
      url    a[id^='itemName_'] href — a relative path
             "/dp/<ASIN>/?coliid=<item>&colid=<list>&psc=1&ref_=..."
      image  img src — "https://m.media-amazon.com/images/I/<id>._SS135_.jpg"
      price  span[id^='itemPrice_'] .a-offscreen text — "$99.00", MXN
    Two of the ten rows on the sample list had no price element at all (their
    <li> carries data-price="-Infinity"); such a row yields price null — which
    the walk ignores anyway: it reads list_title, items[].url and next_page
    only, and every product's price comes from its own page (AC4).
    List identity: #profile-list-name is present on the first page of a real
    list — including an empty one ("Lista de Deseos Mila", 0 products) — and
    absent on a bogus id, on a product page, and on every fragment page.
  failures:
    - private list, invalid id, non-list URL, challenge page -> list_title null
    - pagination token served forever -> guarded by the equal-url rule in walk
    owned by: Wishlists::Import; the spec file below is its data contract.
```

The exact selector spec, written to `config/nojx/amazon_mx_wishlist.json`
(this is the file that was executed against the live list before this doc was
written; `Nojx::Client` raises `Errno::ENOENT` if it is missing):

```json
{
  "list_title": { "css": "#profile-list-name", "type": "value", "value": "text" },
  "items": {
    "css": "[id^='item_']",
    "type": "list",
    "fields": {
      "title": { "css": "a[id^='itemName_']", "type": "value", "value": "text" },
      "url": { "css": "a[id^='itemName_']", "type": "value", "value": "attr:href" },
      "image": { "css": "img", "type": "value", "value": "attr:src" },
      "price": { "css": "span[id^='itemPrice_'] .a-offscreen", "type": "value", "value": "text" }
    }
  },
  "next_page": { "css": "input[name='showMoreUrl']", "type": "value", "value": "value" }
}
```

### 2.11 Configuration

- **New file:** `config/nojx/amazon_mx_wishlist.json`, contents exactly as in
  §2.10. Missing file = `Errno::ENOENT` on the first page (programmer error).
- **New constants:** `Wishlists::Import::SPEC_PATH`,
  `Wishlists::Import::ORIGIN = "https://www.amazon.com.mx"`,
  `Wishlists::Import::SLEEP_BETWEEN_PAGES = 5` (seconds between page fetches,
  mirroring `Prices::CheckJob::SLEEP_BETWEEN_SCRAPES`; tests zero it in setup
  and restore it in teardown — 002 D4's pattern),
  `Wishlists::Import::Failure`,
  `Wishlists::Import::INVALID_URL_MESSAGE = "must be an amazon.com.mx wish
  list URL"` (the inline form error — the revision removed the model
  validation that used to own this string).
- **No environment variables.** Nothing in this feature reads ENV.
- **No background schedule.** `config/recurring.yml` keeps its two production
  entries (`clear_solid_queue_finished_jobs`, `prices_check`); imports are
  user-triggered, so no job is registered there and no cache is invalidated.
- **No package change.** `package.json` is untouched: `nojx` is already
  installed, Puppeteer is already available in the runtime image, and no new
  npm or gem dependency appears anywhere in this doc (000 D4/§2.11 rule — the
  `bin/ci` diff check for `package.json` and `Gemfile` is in §6).
- **Consequence recorded, not configured:** every imported active product
  joins `Product.checkable`, so the hourly `Prices::CheckJob` sweep grows by
  one 2.8-11s scrape per product (002's 5s pacing plus the fetch). Q7 accepted
  that cost; this is the mechanism.

---

## 3. Test data and fixtures

**`test/fixtures/` gains nothing — "None", and the reason is deliberate.** The
suite runs `fixtures :all` and `test/integration/products_test.rb:15` asserts a
fixture-global invariant (every product except "Cafetera espresso" has exactly
one observation and zero change), and `test/integration/alerts_test.rb` counts
alerts globally — 002 D1 and 004 D3 both broke on exactly that. This feature's
fixtures would be products with zero observations (AC4), which is the one
shape that assertion forbids. Every test below therefore creates its records
inline, which is also 004 D4's recorded lesson (model and service tests create
their own data; fixtures would land one build step later anyway).

**Test support data — `test/support/bin/fake_nojx` gains five scenarios.** The
fake keys off the URL and ignores `--scrape-file`, so each scenario is picked
by a marker in the list id (page 1's id) or in the pagination token (page 2).
They are inserted above the existing `*)` default case, which keeps returning
the product payload untouched:

```sh
  *WISHLIST2*)
    printf '{"list_title": null, "items": [{"title": "Item de la pagina dos", "url": "/dp/B0IMPORT2/?coliid=I2", "image": null, "price": "$50.00"}], "next_page": null}\n'
    ;;
  *WISHLIST1*)
    printf '{"list_title": "Lista de prueba", "items": [{"title": "Item con precio", "url": "/dp/B0IMPORT1/?coliid=I1", "image": "https://m.media-amazon.com/images/I/import1.jpg", "price": "$1,234.56"}, {"title": "Item sin precio", "url": "/dp/B0IMPORT3/?coliid=I3", "image": null, "price": null}], "next_page": "/hz/wishlist/slv/items?paginationToken=WISHLIST2"}\n'
    ;;
  *WISHLISTEMPTY*)
    printf '{"list_title": "Lista vacia", "items": [], "next_page": null}\n'
    ;;
  *WISHLISTBLOCKED*)
    printf '{"list_title": null, "items": [], "next_page": null}\n'
    ;;
  *WISHLISTFAIL*)
    echo "Error: unable to load the wish list" >&2
    exit 1
    ;;
```

Marker URLs (each is a valid list URL after `Import.normalize_list_url`):
`https://www.amazon.com.mx/hz/wishlist/ls/WISHLIST1` (2 pages, 3 items),
`.../WISHLISTEMPTY`, `.../WISHLISTBLOCKED`, `.../WISHLISTFAIL`. Page 2 is
reached only through page 1's `next_page`, whose token contains `WISHLIST2` and
deliberately does not contain `WISHLIST1`, so the shell `case` cannot match the
wrong branch. The four pre-existing scenarios (`B0FAIL`, `B0NOTJSON`,
`B0CAPTCHA`, `B0BADPRICE`) and the production default are untouched.

---

## 4. Tests

Every test the builder writes, in this order. Each acceptance criterion from
§1.4 appears in at least one name. The revision (§7 D4) replaced the
record-based test list wholesale; the names below are the ones in the tree.

```
test/services/wishlists/import_test.rb (rewritten by the revision; setup and
teardown unchanged: Nojx::Client.default_bin = test/support/bin/fake_nojx, and
Wishlists::Import::SLEEP_BETWEEN_PAGES swapped to 0 with
remove_const/const_set around it, exactly as test/jobs/prices/check_job_test.rb
does for its constant)

  test "normalize_list_url canonicalizes a share link to the list URL"   [AC1]
  test "normalize_list_url prefixes amazon.com.mx on a hostless list path"   [AC1]
  test "normalize_list_url returns nil for anything that is not an amazon.com.mx list URL"   [AC6]
  test "creates a tracked product for every list item and enqueues its first read"   [AC2]
      WISHLIST1 -> Product.count +3, PriceObservation.count +0 (the list
      contributes URLs only — that assertion is AC4), 3 Products::FetchJob
      enqueued; the first product has source_url
      https://www.amazon.com.mx/dp/B0IMPORT1, the placeholder title
      "B0IMPORT1" and pending? true.
  test "walks every page of the list"   [AC2]
      https://www.amazon.com.mx/dp/B0IMPORT2 exists (it is only on page 2).
  test "does not duplicate an item whose product is already tracked"   [AC3]
      pre-create Product with source_url https://www.amazon.com.mx/dp/B0IMPORT1
      -> Product.count +2.
  test "an imported product is rechecked like a hand-added one"   [AC5]
      import WISHLIST1, then Products::FetchJob.perform_now(the B0IMPORT1
      product) -> one observation appended, title and image replaced from the
      product page, last_checked_at set, pending? false.
  test "raises without creating anything when the list page carries no list"   [AC7]
      WISHLISTBLOCKED -> assert_raises(Wishlists::Import::Failure), Product
      count unchanged.
  test "raises without creating anything when a page cannot be read"   [AC7]
      WISHLISTFAIL -> assert_raises(Wishlists::Import::Failure), nothing
      created.
  test "stops with what it has when a later page cannot be read"   [AC7]
      page 1 of WISHLIST1 succeeds, then the second fetch is stubbed to fail
      -> assert_raises(Wishlists::Import::Failure); B0IMPORT1 and B0IMPORT3
      kept, B0IMPORT2 absent.
  test "creates nothing for a valid empty list"   [AC8]
      WISHLISTEMPTY -> returns nil, Product count unchanged.
  test "a second run adds nothing"   [AC3]
      call Wishlists::Import.call twice on the same url -> Product.count
      unchanged on the second run.
```

```
test/jobs/wishlists/import_job_test.rb (rewritten; setup/teardown as above)

  test "runs the import for the given url"   [AC2]
      perform_now(WISHLIST1 url) -> Product.count +3.
  test "a second run adds nothing"   [AC3]
      perform_now twice -> Product.count unchanged on the second run.
  test "propagates a failure without creating products"   [AC7]
      WISHLISTBLOCKED -> assert_raises(Wishlists::Import::Failure), Product
      count unchanged.
```

```
test/integration/products_test.rb (two import tests replace the four of the
original build; the file already includes ActiveJob::TestHelper, and no setup
block is needed because nothing in these tests scrapes)

  test "POST /products/import enqueues the wish list job with the normalized URL and redirects"   [AC1]
      assert_enqueued_with(job: Wishlists::ImportJob, args: [ the canonical
      url ]) around a POST of a share link with ?share=1 ->
      assert_response :see_other, assert_redirected_to products_url.
  test "POST /products/import with a URL that is not a list renders an error and enqueues nothing"   [AC6]
      assert_no_enqueued_jobs around the POST of a /dp/ URL ->
      assert_response :unprocessable_content, inertia.component ==
      "products/index", and inertia.props[:errors][:import][:source_url]
      matches /amazon\.com\.mx wish list/.

  (the original build's "GET /products shows the latest import result" and
  "GET /products hides the import banner before any import" were removed with
  the banner — §7 D4)
```

Untouched by the revision: `test/models/product_test.rb` (the hostless
`normalize_url` test), the two added tests in
`test/services/nojx/client_test.rb`, and the five scenarios in
`test/support/bin/fake_nojx` — all still stand as the original build wrote
them.

Every §1.4 criterion is referenced: AC1 (service normalize, integration),
AC2 (service, job), AC3 (service, job), AC4 (service — PriceObservation +0),
AC5 (service), AC6 (service, integration), AC7 (service, job), AC8
(service).

---

## 5. Build order

Each step is one commit-sized unit with its own verify command, taken from
`architecture.md` §2. Run them in order. (The order below is the original
build, executed as written on 2026-12-04; the user-directed revision of the
same day is appended after it as R1–R7 and supersedes the steps it names.)

1. Migration and model: write
   `db/migrate/XXXXXXXXXXXXXX_create_imports.rb` to §2.3 and
   `app/models/import.rb` to §2.2 (declaration block, `normalize_list_url`,
   `latest`, `finished?`) ->
   `bin/rails db:migrate && bin/rails db:test:prepare && bin/rails test test/models/import_test.rb`
2. URL normalization: extend `Product.normalize_url` in
   `app/models/product.rb` to the §2.2 contract, leaving the `normalizes`
   declaration and every other method alone ->
   `bin/rails test test/models/product_test.rb`
3. Client contract and selector spec: delete the price check from
   `app/services/nojx/client.rb` and rewrite its comment per §2.4, write
   `config/nojx/amazon_mx_wishlist.json` to §2.10, add the five scenarios of
   §3 to `test/support/bin/fake_nojx`, add the two §4 tests ->
   `bin/rails test test/services/nojx/client_test.rb`
4. The service: write `app/services/wishlists/import.rb` to §2.4 and
   `test/services/wishlists/import_test.rb` to §4 ->
   `bin/rails test test/services/wishlists/import_test.rb`
5. The job: write `app/jobs/wishlists/import_job.rb` to §2.4 and
   `test/jobs/wishlists/import_job_test.rb` to §4 ->
   `bin/rails test test/jobs/wishlists/import_job_test.rb`
6. HTTP boundary: add the route of §2.5, the `import` action, the
   `latest_import` prop on the three renders and the two private helpers of
   §2.7, plus the four §4 integration tests ->
   `bin/rails test test/integration/products_test.rb`
7. Frontend: extend `app/frontend/pages/products/index.jsx` to §2.8 — banner,
   second form, error wiring — with no other page or registry change ->
   `yarn build && yarn build:css && bin/rails test test/frontend/page_registry_test.rb test/integration/products_test.rb`
8. Full local gate over the whole change -> `bin/ci`
9. Documentation: add the 005 row to the Index table of
   `.opencode/docs/features/README.md`, add `Import`, `Wishlists::Import` and
   `Wishlists::ImportJob` to `architecture.md` §3, extend the `Product` entry
   there with the hostless `normalize_url` rule, extend the `Nojx::Client`
   entry to the §2.4 contract, add a "Wish-list import" row to the §1 status
   table marked `built`, and note in the §1 preamble that 001 D6's deferred
   read is unchanged by this feature -> `bin/ci`

### Revision build order (2026-12-04, user decision §7 D4)

Executed after the original build above, in order, each with its own verify:

R1. Remove the record: roll back and delete the migration, delete
   `app/models/import.rb` and `test/models/import_test.rb` ->
   `bin/rails db:rollback && bin/rails db:test:prepare`
R2. Service: rewrite `app/services/wishlists/import.rb` to the revised §2.4
   (`normalize_list_url`, walk, `create_item` through `Products::Create`)
   and rewrite `test/services/wishlists/import_test.rb` to §4 ->
   `bin/rails test test/services/wishlists/import_test.rb`
R3. Job: rewrite `app/jobs/wishlists/import_job.rb` to `perform(url)` and
   its test to §4 -> `bin/rails test test/jobs/wishlists/import_job_test.rb`
R4. HTTP boundary: rewrite the `import` action and helpers to §2.7, drop
   `latest_import` from every render, replace the four integration tests
   with the two of §4 -> `bin/rails test test/integration/products_test.rb`
R5. Frontend: remove the banner and `latest_import` from
   `app/frontend/pages/products/index.jsx` per §2.8, keeping the form ->
   `yarn build && yarn build:css && bin/rails test test/frontend/page_registry_test.rb test/integration/products_test.rb`
R6. Full local gate over the whole change -> `bin/ci`
R7. Documentation: this doc's §1, §2, §4, §5; the README index intent row;
   `architecture.md` §1 preamble and §3 -> `bin/ci` and the §6 checks

---

## 6. Verification checklist

- [x] Every file in §2 exists at the exact path written there
- [x] Every test in §4 exists with the exact name and passes
- [x] `bin/rubocop` reports no offenses
- [x] `yarn build` exits zero
- [x] Every acceptance criterion in §1.4 is referenced by a passing test or a
      green §5 verify command
- [x] No authorization exists or was added (architecture.md §4/§8):
      `grep -rn "current_user\|Current\.\|session\[:user\|authenticate" app/controllers/ app/models/`
      returns nothing
- [x] The Inertia registry still matches the pages on disk and the rendered
      components: `bin/rails test test/frontend/page_registry_test.rb`
- [x] No hex or rgb literal in JSX (architecture.md §6):
      `grep -rn "#[0-9a-fA-F]\{3,6\}\|rgb(" app/frontend/pages/ app/frontend/components/`
      returns nothing
- [x] No new dependency: `git diff package.json Gemfile` is empty
- [x] No Vite file, tag or config returned (000 D9):
      `grep -rni "vite" app/ config/ package.json AGENTS.md` returns nothing
      new
- [x] No deprecated framework API used
- [x] `architecture.md` updated if any name, table or rule changed

---

## 7. Deviations

Filled by the builder. **What** was done differently from the plan: the section
and line of the plan, what it said, what was built instead. One row per
deviation. Small ones count — they are the cheapest signal for the next
planner. Write "None — executed verbatim" if empty.

| # | Plan section | Plan said | Built instead |
| --- | --- | --- | --- |
| D1 | §4, test "stops with what it has when a later page cannot be read" (line 838) | "3 products from page 1 kept, added_count records them" | 2 products kept (page 1 carries only `B0IMPORT1` and `B0IMPORT3`), `added_count` 2 — §3's WISHLIST1 fake payload puts the third item `B0IMPORT2` on page 2, whose fetch is the one that fails. Smallest fix, approved by the user 2026-12-04 before the service was written. |
| D2 | §2.8, import form label (line 569) | `<label htmlFor="wish-list-url">Public wish list URL</label>` with no classes, while the plan spells `className` out for the h2, wrapper, input, error and button | Built with `className="text-sm font-medium text-ink"`, matching every other label in `products/index.jsx`, so the two forms read alike. No other markup changed. |
| D3 | §4, test "stops with what it has when a later page cannot be read" (line 837) | "stub the second fetch to fail" — mechanism unnamed | The project runs minitest 6.1.0, which ships no `minitest/mock` and no `Object#stub` (`require "minitest/mock"` raises LoadError); the stub is a plain counting singleton-method swap on `Nojx::Client` restored in `ensure`. No gem added — §6 forbids new dependencies. |
| D4 | Whole doc — user-directed revision after the original build (§1.3, §1.4, §1.5 #6, §1.6, §2.1–§2.11, §4, §5) | Record-based design: `Import` model + migration + counts/JSON report + result banner + first price taken from the list page | No record at all: the form enqueues `Wishlists::ImportJob.perform_later(normalized_url)`, `Wishlists::Import` walks the pages and creates each item through `Products::Create` (placeholder title + `Products::FetchJob` per product, read independently), list-page prices ignored, duplicates and invalid rows skipped silently, unreadable lists fail in the queue with no page report. Migration rolled back and deleted, `Import` model and its test deleted, banner and `latest_import` props removed from controller and page. Requested by the user 2026-12-04: "I don't need an import model, just a way to trigger and a scraper based on a URL for my wish list … it was my mistake on my original plan." |

---

## 8. Drifts

Filled by the builder, one entry per deviation in §7. **Why** the plan and
reality diverged, so the next plan does not repeat it. Each drift has a cause:

- `plan-gap` — the plan did not cover a case the code had to handle.
- `stale-context` — the plan described code or schema that had already changed.
- `convention-conflict` — the plan contradicted a rule in `architecture.md` or
  an existing pattern in the nearest similar file.
- `infeasible` — the plan could not pass as written (failing constraint,
  missing dependency, library behavior).
- `user-decision` — the user changed the requirement during the build.

```
D1
  Cause: infeasible
  Evidence: .opencode/docs/features/005-import-wish-list.md line 838 expects "3 products from
    page 1 kept", but line 747's WISHLIST1 fake payload serves page 1 with exactly two items
    (B0IMPORT1, B0IMPORT3); the third item B0IMPORT2 lives on page 2, whose fetch the test
    fails. Exposed while writing test/services/wishlists/import_test.rb in build step 4,
    before any service code existed.
  Why the plan missed it: the §4 expectation counted the whole list (3 items across 2 pages)
    as page 1 when describing the partial-failure path, instead of page 1's own payload.
  Fix applied: the test asserts 2 products kept and added_count 2 with status "failed";
    AC7's behaviour (stop with what was created and record it) is unchanged. The user
    approved this smallest fix before the code was written.
  Follow-up: none
```

```
D2
  Cause: plan-gap
  Evidence: .opencode/docs/features/005-import-wish-list.md line 569 writes the wish-list
    label as bare JSX, but the plan gives every sibling element an explicit className and
    every other label in app/frontend/pages/products/index.jsx carries
    className="text-sm font-medium text-ink". Exposed while writing the import form in
    build step 7.
  Why the plan missed it: the §2.8 form spec listed classes per element and skipped the
    label, leaving its styling to the builder's judgement.
  Fix applied: the label took its siblings' className so the add form and the import form
    render alike; nothing else about the markup changed.
  Follow-up: none
```

```
D3
  Cause: infeasible
  Evidence: `require "minitest/mock"` raised LoadError while writing build step 4's tests —
    the project pins minitest 6.1.0, whose lib/minitest/ ships no mock.rb and therefore no
    Object#stub. Exposed by the first run of test/services/wishlists/import_test.rb.
  Why the plan missed it: §4 said "stub the second fetch" without naming a mechanism, and
    the natural choice (Minitest#stub) stopped existing in minitest 6.
  Fix applied: the test swaps Nojx::Client.call for a counting singleton method and
    restores the captured Method in ensure; no dependency was added, because §6 requires
    `git diff package.json Gemfile` to stay empty.
  Follow-up: none
```

```
D4
  Cause: user-decision
  Evidence: user message 2026-12-04, after this doc had been closed at done with
    every §6 box ticked and bin/ci green: "there is too much code in there … instead
    of creating an Import why not just add the URL then trigger a background job …
    for each product it will be scraping independently and then they will appear on
    the products page as the rest of the products … I don't need an import model,
    just a way to trigger and a scraper based on a URL for my wish list … it was my
    mistake on my original plan." The record-based design had passed every check;
    the correction was executed as revision build order R1–R7 (§5).
  Why the plan missed it: it did not — the requirements changed after delivery.
    The record-based report (old AC6), the list-page first price (Q4/E2) and the
    running banner (E1) were the user's own earlier choices, reversed here in a
    single message.
  Fix applied: migration rolled back and deleted, Import model and its test deleted,
    Wishlists::Import reworked to normalize_list_url + walk + Products::Create per
    item, ImportJob now takes the URL, the controller enqueues instead of saving,
    banner and latest_import removed from controller and page; §1.3, §1.4, §1.5 #6,
    §1.6, §2 and §4 rewritten to match, revision build order R1–R7 appended to §5,
    and every §6 check re-run green (110 runs / 515 assertions, rubocop clean,
    brakeman 0 warnings, bin/ci passed).
  Follow-up: none — architecture.md needed no rule change: the revision removes a
    feature-owned record, and §4's "job calls a model or service, it holds no logic"
    is satisfied by the one-line Wishlists::ImportJob#perform(url). The job takes a
    URL rather than an id because there is no record to id against; this is the
    documented exception, not a new pattern.
```

Set `Status: done` only after §7 and §8 are filled and every §6 box is ticked.
