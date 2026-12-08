# Build: 005 — Import wish list

<!--
File name: .opencode/docs/builds/005-import-wish-list.md, same NNN and name
as the product doc.
-->

**Product doc:** `.opencode/docs/features/005-import-wish-list.md`
**Planned:** 2026-12-08 at commit `ecc75a2`
**Steps:** 7

> **Read this before anything else.** Feature 005 is `done`. This doc records
> its built surface in the cumulative checkout at `HEAD`; it is the reference
> `implement-feature` checks the feature against. The product doc's revision of
> 2026-12-04 (D4) removed the import model and its migration: there is no
> `imports` table and no import record, only the URL the job carries. The
> ERB frontend (commit `e66b56a`) replaced the JSX page the plan names. Where
> the product doc and this doc disagree, this doc governs.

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

Let the user paste a public amazon.com.mx wish list URL and turn every
unpurchased item, from every page, into a tracked product that is read
independently exactly like a hand-added one. The user is whoever can reach
Dip: there are no accounts.

### 2.2 Read before step 1

- `app/services/products/create.rb` — the single creation path every imported
  item goes through.
- `app/services/nojx/client.rb` — the scraper wrapper; it returns the parsed
  Hash and decides nothing about prices.
- `app/models/product.rb` — `normalize_url`, the source of the hostless-path
  rule this feature uses for list rows.
- `app/jobs/products/fetch_job.rb` — the per-product first read.
- `app/controllers/products_controller.rb` — the list the import redirects to.
- `app/views/products/index.html.erb` — where the import link goes.
- `test/support/bin/fake_nojx` — the canned scrapes, keyed by URL.
- `.opencode/docs/builds/001-track-products.md` §2.3 and §2.4.

### 2.3 Commands

| Purpose | Command | Pass |
| --- | --- | --- |
| Run one test file | `bin/rails test test/services/wishlists/import_test.rb` | exit 0, all tests pass |
| Run all tests | `bin/rails test` | exit 0, `0 failures, 0 errors` |
| Lint | `bin/rubocop` | exit 0 |
| Full pipeline | `bin/ci` | exit 0 |
| nojx list smoke | `node_modules/.bin/nojx <list-url> --scrape-file config/nojx/amazon_mx_wishlist.json` | exit 0, one JSON object with `items` |

### 2.4 Conventions

1. **The list page contributes URLs only.** Tell: `Wishlists::Import` never
   reads `item["price"]`.
2. **Every item goes through `Products::Create`.** Tell: the import calls no
   other creation path.
3. **Duplicates are skipped silently.** Tell: an already-tracked URL returns
   an unpersisted product and enqueues nothing.
4. **The URL is the whole job payload.** Tell: `Wishlists::ImportJob#perform`
   takes `url`, not an id, and there is no import table.
5. **Pages are paced.** Tell: `SLEEP_BETWEEN_PAGES = 5` between list pages.
6. **A page that cannot be read fails the job.** Tell:
   `raise Failure, "The wish list could not be read."`; items already created
   stay.
7. **A hostless product path gains the host.** Tell:
   `Product.normalize_url("/dp/B0...")` returns
   `https://www.amazon.com.mx/dp/B0...`.
8. **No accounts.** Tell: no user column and no ownership check.

## 3. Preconditions

| Check | Command | Expect |
| --- | --- | --- |
| Clean working tree | `git status --short` | empty output |
| 004 is built | `grep -n "patch :pause" config/routes.rb` | one line prints |
| Imports route absent | `grep -n "imports" config/routes.rb` | prints no lines |
| nojx present | `test -x node_modules/.bin/nojx` | exit 0 |

## 4. Steps

### Step 1 — List selector spec and fake list pages

**Covers:** AC2, AC7
**Files:**
- create `config/nojx/amazon_mx_wishlist.json`
- edit `test/support/bin/fake_nojx` — add the list scenarios
- edit `app/services/nojx/client.rb` — confirm it returns the Hash and makes
  no price decision

**Do:**
1. Create `config/nojx/amazon_mx_wishlist.json`:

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

2. Add to `test/support/bin/fake_nojx` the `*WISHLIST1*` payload
   (`list_title: "Lista de prueba"`, two items `B0IMPORT1` with a price and
   `B0IMPORT3` without, `next_page:
   "/hz/wishlist/slv/items?paginationToken=WISHLIST2"`), the `*WISHLIST2*`
   payload (`list_title: null`, one item `B0IMPORT2` starting `/dp/`,
   `next_page: null`), `*WISHLISTEMPTY*` (`list_title: "Lista vacia"`,
   `items: []`), `*WISHLISTBLOCKED*` (`list_title: null`, `items: []`) and
   `*WISHLISTFAIL*` (stderr error, exit 1). The `WISHLIST1` and `WISHLIST2`
   branches print JSON and exit 0.
3. Confirm `Nojx::Client.call` returns the Hash unchanged and does not
   inspect `price`; if it rejects a missing price, remove that branch. The
   price rule lives in `Prices::ParsePrice` and each caller.

**Validate:** `node_modules/.bin/nojx https://www.amazon.com.mx/hz/wishlist/ls/TEST --scrape-file config/nojx/amazon_mx_wishlist.json`

**Expect:** exit 0 and one JSON object containing `list_title`, `items` and
`next_page`.

**If it fails:** `nojx` reports the spec is invalid JSON; validate it with
`ruby -rjson -e 'JSON.parse(File.read("config/nojx/amazon_mx_wishlist.json"))'`.

### Step 2 — Hostless product paths

**Covers:** AC2
**Files:**
- edit `app/models/product.rb` — the `/` prefix in `normalize_url`
- edit `test/models/product_test.rb` — one new test

**Do:**
1. In `Product.normalize_url`, after `candidate = raw.strip`, add:

```ruby
    candidate = "https://www.amazon.com.mx#{candidate}" if candidate.start_with?("/")
```

2. Add the test `"normalize_url canonicalizes a hostless dp path"` asserting
   `Product.normalize_url("/dp/B0IMPORT1/?coliid=I1")` equals
   `"https://www.amazon.com.mx/dp/B0IMPORT1"`.

**Validate:** `bin/rails test test/models/product_test.rb`

**Expect:** `22 runs, 0 failures, 0 errors`.

**If it fails:** the result keeps `?coliid=I1` means the canonical path regex
did not drop the query; the returned string is built from the captured
segment, not from `path`.

### Step 3 — The import service

**Covers:** AC2, AC3, AC4, AC7, AC8
**Files:**
- create `app/services/wishlists/import.rb`
- create `test/services/wishlists/import_test.rb`

**Do:**
1. Create `Wishlists::Import` exactly as at `HEAD`:
   `SPEC_PATH = Rails.root.join("config/nojx/amazon_mx_wishlist.json")`,
   `ORIGIN = "https://www.amazon.com.mx"`, `SLEEP_BETWEEN_PAGES = 5`,
   `Failure = Class.new(StandardError)`,
   `INVALID_URL_MESSAGE = "must be an amazon.com.mx wish list URL"`,
   `self.normalize_list_url(raw)` (nil for blank; hostless paths get the
   host; non-amazon hosts nil; path must match `/hz/wishlist/ls/<id>`;
   trailing slash dropped; `https` canonical form), `self.call(url:)`,
   `initialize` raising `ArgumentError` for blank, and `call` walking pages:
   raise `Failure, "The wish list could not be read."` on nil data; on the
   first page raise `Failure, "The wish list could not be read. Only public
   amazon.com.mx wish lists can be imported."` when `list_title` is blank;
   create each item through `Products::Create.call(url: item["url"])`; stop
   when `items` is empty, `next_page` is nil or the next URL repeats; sleep
   `SLEEP_BETWEEN_PAGES` between pages.
2. Create `test/services/wishlists/import_test.rb` with these tests:
   `"normalize_list_url canonicalizes a share link to the list URL"`,
   `"normalize_list_url prefixes amazon.com.mx on a hostless list path"`,
   `"normalize_list_url returns nil for anything that is not an
   amazon.com.mx list URL"`,
   `"creates a tracked product for every list item and enqueues its first
   read"`, `"walks every page of the list"`,
   `"does not duplicate an item whose product is already tracked"`,
   `"an imported product is rechecked like a hand-added one"`,
   `"raises without creating anything when the list page carries no list"`,
   `"raises without creating anything when a page cannot be read"`,
   `"stops with what it has when a later page cannot be read"` (page 1
   carries `B0IMPORT1` and `B0IMPORT3`, so 2 products are kept),
   `"creates nothing for a valid empty list"`, `"a second run adds nothing"`.
   `setup` sets `Nojx::Client.default_bin` to the fake and
   `Wishlists::Import::SLEEP_BETWEEN_PAGES` to `0`; `teardown` restores both.

**Validate:** `bin/rails test test/services/wishlists/import_test.rb`

**Expect:** `12 runs, 0 failures, 0 errors`.

**If it fails:** the later-page test reports 3 kept products, the fake
`WISHLIST1` payload puts the third item on page 2; keep two items on page 1.

### Step 4 — The import job

**Covers:** AC1, AC2
**Files:**
- create `app/jobs/wishlists/import_job.rb`
- create `test/jobs/wishlists/import_job_test.rb`

**Do:**
1. Create `Wishlists::ImportJob` exactly as at `HEAD`:

```ruby
class Wishlists::ImportJob < ApplicationJob
  def perform(url)
    Wishlists::Import.call(url: url)
  end
end
```

2. Create `test/jobs/wishlists/import_job_test.rb` with the tests
   `"runs the import for the given url"`, `"a second run adds nothing"` and
   `"propagates a failure without creating products"` (the last asserts
   `assert_raises(Wishlists::Import::Failure)` for a `WISHLISTBLOCKED` URL and
   no `Product` difference).

**Validate:** `bin/rails test test/jobs/wishlists/import_job_test.rb`

**Expect:** `3 runs, 0 failures, 0 errors`.

**If it fails:** `uninitialized constant Wishlists::Import` means step 3's
file is named `wishlists/import.rb` and defines `class Wishlists::Import`.

### Step 5 — Import form and route

**Covers:** AC1, AC6
**Files:**
- create `app/controllers/imports_controller.rb`
- edit `config/routes.rb` — `resource :imports, only: [ :new, :create ]`
- create `app/views/imports/new.html.erb`
- create `app/views/imports/_form.html.erb`
- create `test/integration/imports_test.rb`

**Do:**
1. Create `ImportsController#new` (empty) and `#create` as at `HEAD`:
   `@source_url = import_params[:source_url]`;
   `url = Wishlists::Import.normalize_list_url(@source_url)`; if `url`,
   `Wishlists::ImportJob.perform_later(url)` and redirect to `products_path`
   with `notice: "Importing the wish list. Products appear as they are
   read."` and `:see_other`; otherwise set
   `@error = Wishlists::Import::INVALID_URL_MESSAGE` and
   `render :new, status: :unprocessable_content`.
2. Add `resource :imports, only: [ :new, :create ]` to the routes.
3. Create `imports/new.html.erb` with `content_for :title, "Import a wish
   list"`, a back link, `h1 Import a wish list`, the explanatory paragraph and
   `render "imports/form", source_url: @source_url, error: @error`.
4. Create `imports/_form.html.erb` with
   `form_with url: imports_path, scope: :import, id: "import_wish_list"`, a
   label `Public wish list URL` for `wish-list-url`, a text field
   `:source_url` with `aria-invalid` on error, a `products/field_error` with
   id `wish-list-url-error`, a submit `Import wish list` with
   `data-turbo-submits-with "Importing…"` and a cancel link to
   `products_path`.
5. Create `test/integration/imports_test.rb` with the tests
   `"GET /import/new renders the wish list form nested under import"`,
   `"POST /import enqueues the wish list job with the normalized URL and
   redirects"`, `"POST /import with a URL that is not a list re-renders the
   form and enqueues nothing"`, `"POST /import without the import key answers
   400"`.

**Validate:** `bin/rails routes | grep import && bin/rails test test/integration/imports_test.rb`

**Expect:** the route line `imports POST /imports(.:format)` and
`new_imports GET /import/new(.:format)`; the run reads `4 runs, 0 failures, 0
errors`.

**If it fails:** `undefined method new_imports_path` means the route is
`resource :imports` (singular), which generates `new_imports_path`; a plural
`resources` would generate `new_import_path`.

### Step 6 — Import link on the products page

**Covers:** AC1
**Files:**
- edit `app/views/products/index.html.erb`
- edit `test/integration/products_test.rb` — the link test

**Do:**
1. In `products/index.html.erb`, next to `Add product`, add
   `link_to "Import wish list", new_imports_path, class: "btn btn-secondary"`.
2. Update the test `"GET /products links to the add and import pages"` to
   assert both `new_product_path` and `new_imports_path`.

**Validate:** `bin/rails test test/integration/products_test.rb`

**Expect:** all tests pass, `0 failures, 0 errors`.

**If it fails:** the link renders `href="#"` means `new_imports_path` is
undefined; step 5's route did not load.

### Step 7 — Gate and architecture

**Covers:** docs
**Files:**
- edit `.opencode/docs/architecture.md` — confirm §1 and §3

**Do:**
1. Confirm the §1 row `Wish-list import (paste a public wish list URL)` reads
   `built`.
2. Confirm §3 lists `Wishlists::Import` (with `normalize_list_url` and
   `call`) and `Wishlists::ImportJob` (URL payload, no record) with the paths
   from steps 3 and 4.

**Validate:** `grep -n "Wish-list import (paste a public wish list URL)" .opencode/docs/architecture.md`

**Expect:** one line prints and ends with `| built |`.

**If it fails:** write the row exactly as quoted with `built`.

## 5. Final validation

| # | Command | Expect |
| --- | --- | --- |
| 1 | `bin/rubocop` | exit 0 |
| 2 | `bin/rails test` | exit 0, `0 failures, 0 errors` |
| 3 | `bin/ci` | exit 0 |
| 4 | `grep -rn "Import" db/schema.rb` | prints no lines (no import record) |
| 5 | `grep -rn "item\[.price.\]" app/services/wishlists` | prints no lines |

Acceptance criteria.

| AC | Proven by | Command | Expect |
| --- | --- | --- | --- |
| AC1 | POST /import enqueues the job and redirects immediately | `bin/rails test test/integration/imports_test.rb` | all pass |
| AC2 | every item, every page, created through Products::Create | `bin/rails test test/services/wishlists/import_test.rb` | all pass |
| AC3 | already-tracked item skipped; rerun safe | `bin/rails test test/services/wishlists/import_test.rb` | all pass |
| AC4 | items with or without a list price created alike | `bin/rails test test/services/wishlists/import_test.rb` | all pass |
| AC5 | imported product rechecked like a hand-added one | `bin/rails test test/services/wishlists/import_test.rb` | all pass |
| AC6 | non-list URL enqueues nothing and shows an inline error | `bin/rails test test/integration/imports_test.rb` | all pass |
| AC7 | unreadable page fails the job, kept items stay | `bin/rails test test/services/wishlists/import_test.rb test/jobs/wishlists/import_job_test.rb` | all pass |
| AC8 | valid empty list creates nothing and raises nothing | `bin/rails test test/services/wishlists/import_test.rb` | all pass |
