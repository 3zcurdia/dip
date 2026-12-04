# Dip — Architecture

Shared context for every agent working on this project. It describes the system
as it exists today, the target domain it is growing toward, and the rules every
plan and every change must follow. When this file and the code disagree, the
code wins and this file is fixed in the same change.

Written by `init-context` on 2026-11-24 at commit `6cd739e`. Revised the same
day: no accounts and no sign-in at all, and tracked products are amazon.com.mx
product pages. Revised 2026-12-04: the add flow's first page read moved out of
the POST into `Products::FetchJob` (001 D6), so `Products::Create` no longer
scrapes and `Prices::Recheck` now refreshes title and image. Revised
2026-12-04: wish-list import added by 005 (`Wishlists::Import`,
`Wishlists::ImportJob` — no import record) — every imported product rides 001
D6's deferred first read unchanged.

---

## 1. Product

Dip is a self-hosted price tracker with no accounts. It watches product pages
on **amazon.com.mx** on a recurring schedule, keeps a timestamped price history
per product, and raises an in-app alert when a price reaches the user's target,
so the user buys at the right moment instead of re-checking pages by hand. It
differs from a spreadsheet or open browser tabs in that it re-scrapes the pages
itself (via the `nojx` CLI) and remembers every price. There is no
authentication of any kind (user decision, 2026-11-24): anyone who can reach
the deployed app can use it in full.

Current state (what is built):

| Area | Status |
| --- | --- |
| Project skeleton: Rails 8.1 + SQLite + Solid Queue/Cache/Cable + Kamal deploy + CI | built |
| Frontend scaffold: Inertia + React (esbuild) + Tailwind (CLI) | built |
| Product tracking (add an amazon.com.mx URL, list with current price) | built |
| Price history and scheduled checks | built |
| Target-price alerts (in-app) | building (003 in progress) |
| Tracking management (edit, pause, remove) | built |
| Wish-list import (paste a public wish list URL) | built |

Keep this table honest. A row flips to `built` in the same change that builds
it, never before. This product does not charge money, so the table carries no
`Payments` row and no `Analytics events` row (see §1.1).

### 1.1 Monetization

- **Model and price:** None — Dip is a personal tool with no accounts (product
  interview, 2026-11-24): no pricing model of any kind.
- **Conversion event:** None — there is no paying conversion.
- **Payment provider:** None — no provider, and no feature doc adds one.
- **Free boundary:** Not applicable — the entire tool is free to whoever can
  reach it.

If monetization ever becomes a goal, this block is rewritten before any payments
feature is planned, and the status table gains `Payments` and `Analytics events`
rows in the same change.

### 1.2 Open questions

| # | Question | Resolved by |
| --- | --- | --- |
| 1 | ~~Ruby pin drift~~ — resolved by 000 (2026-11-24): `Gemfile`, `mise.toml`, `.ruby-version` and the `Dockerfile` `ARG RUBY_VERSION` all name 4.0.10 | `000-project-setup.md` §5 step 1 (done) |
| 2 | ~~`nojx` in production~~ — resolved by 000 (2026-11-24): `docker build -t dip .` passes; the runtime image ships node v26 and `/opt/puppeteer-cache` (chrome + chrome-headless-shell) owned by `rails:rails` | `000-project-setup.md` §2.10 and §5 step 9 (done) |
| 3 | ~~Price-check cadence~~ — resolved by 002 (2026-11-26): hourly at minute 7 with a 5-second sleep between scrapes (pacing), one single sweep over `Product.checkable` rather than per-product fan-out | `002-price-checks.md` §2.1 (E2, E3) |
| 4 | Alert semantics: one alert per target hit or per drop, and how an alert re-arms | `003-target-alerts.md`, at plan time |
| 5 | ~~Remove semantics~~ — resolved by 004 (2026-12-02): hard delete — the product row plus its price observations plus its alerts go away via `dependent: :destroy`, and the freed `source_url` becomes reusable; no archive | `004-manage-tracking.md` §1.6 Q1-Q2 and §2.2 (done) |
| 6 | `turbo-rails` and `stimulus-rails` stay in the Gemfile unused (interview decision 2026-11-24) — keep or remove in a later cleanup | not a feature; decide with the user |

## 2. Stack

- **Ruby 4.0.10**, pinned in `Gemfile`, `mise.toml`, `.ruby-version` and
  `Dockerfile`'s `ARG RUBY_VERSION` — all four agree as of 000 (see §1.2 #1).
  Change the pins together or not at all.
- **Rails ~> 8.1** (8.1.4.1 installed), `config.load_defaults 8.1`.
- **SQLite** (`sqlite3` gem). Development and test use one database each
  (`storage/development.sqlite3`, `storage/test.sqlite3`); production is
  multi-DB (`storage/production{,_cache,_queue,_cable}.sqlite3`) with per-DB
  migration paths (`db/cache_migrate`, `db/queue_migrate`, `db/cable_migrate`).
  The schema source of truth is `db/schema.rb` — app tables so far:
  `products` and `price_observations` (added by 001).
- **UI: Inertia + React.** Since 000 (2026-11-24) the pipeline is the
  skeleton's own: `jsbundling-rails` + esbuild bundles
  `app/frontend/entrypoints/inertia.jsx` (with a manual page registry) into
  `app/assets/builds/application.js`, `cssbundling-rails` +
  `@tailwindcss/cli` compiles `app/frontend/entrypoints/application.css`
  into `application.css`, and `inertia_rails` 3.23.0 is wired up
  (initializer, `InertiaController`, `HomeController`, test hookup).
  `turbo-rails` and `stimulus-rails` stay in the Gemfile, unused — no
  Turbo/Stimulus code is written (interview decision 2026-11-24).
- **Background work:** Solid Queue, running inside Puma in production
  (`SOLID_QUEUE_IN_PUMA: true`). Recurring schedules live in
  `config/recurring.yml`.
- **Caching, queue, cable:** Solid Cache/Queue/Cable, each with its own schema
  file (`db/cache_schema.rb`, `db/queue_schema.rb`, `db/cable_schema.rb`) —
  never edit those by hand, and remember one migration does not migrate all of
  them.
- **Auth:** none — Dip has no accounts, no sessions and no sign-in (user
  decision, 2026-11-24). The only boundary is the network: it is self-hosted
  behind Thruster and must not be exposed to the public internet as-is.
- **Scraping:** the `nojx` npm CLI (Puppeteer-based), invoked as a subprocess.
  Release one scrapes amazon.com.mx product pages only.
- **Testing:** Minitest via `bin/rails test`, parallelized, `fixtures :all`;
  system tests are disabled (`config.generators.system_tests = nil`). Inertia
  responses are asserted with `InertiaRails::Testing`.
- **Lint:** `rubocop-rails-omakase` via `bin/rubocop`, zero local overrides.
  No JS linter and no typechecker as of 2026-11-24 (JSX, no TypeScript).
- **File storage:** Active Storage is available (`image_processing`, libvips)
  but unused.
- **Deploy:** Kamal (`bin/kamal`) to 192.168.0.1, local registry
  `localhost:5555`, Thruster in front, SQLite + Active Storage on the
  `dip_storage` volume; secrets via `.kamal/secrets` + `RAILS_MASTER_KEY`.
- **Unused gems:** `jbuilder` is in the Gemfile but nothing renders JSON with
  it; `turbo-rails` and `stimulus-rails` are present but unused (see above).

Commands the build agent runs (always through the project's own entry points):

```
install         bundle install && yarn install
console         bin/rails console
server          bin/dev                    (foreman: bin/rails server + both watchers)
build           yarn build                 (esbuild → app/assets/builds/application.js)
build css       yarn build:css             (Tailwind CLI → app/assets/builds/application.css)
test            bin/rails test
test one file   bin/rails test test/integration/root_test.rb
migrate         bin/rails db:migrate
reset test db   bin/rails db:test:prepare
lint            bin/rubocop
security        bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error
full pipeline   bin/ci                     (setup, rubocop, bundler-audit, yarn audit, brakeman, tests, seed replant)
nojx smoke      node_modules/.bin/nojx https://example.com --scrape '{"title":{"css":"h1","type":"value","value":"text"}}'
```

This list is authoritative from feature 000 onward. A feature doc's verify step
and `implement-feature`'s final verification both come from here, so every line
must be copy-pasteable on a clean checkout of this machine.

**Since 000** (2026-11-24): `yarn build` runs esbuild →
`app/assets/builds/application.js`, `yarn build:css` runs the Tailwind CLI →
`application.css`, `bin/dev` runs the rails server + both watchers, and
`nojx` is installed from `package.json` (invoked as
`node_modules/.bin/nojx`). `bin/setup` builds both assets because the root
test renders the layout (`javascript_include_tag` resolves exactly).

## 3. Domain map

One subsection per bounded area, one line per concept, each naming the file
that owns it. A reader who has never opened the repo should be able to predict
where a thing lives.

### Core (exists today)

- `ApplicationRecord` — abstract Active Record base; every model inherits it.
  `app/models/application_record.rb`.
- `ApplicationJob` — abstract Active Job base; every job inherits it.
  `app/jobs/application_job.rb`.
- `ApplicationController` — `allow_browser versions: :modern`; all controllers
  inherit it. `app/controllers/application_controller.rb`.
- `InertiaController` — base for every Inertia page controller; shared props go
  through `inertia_share` here. Lives at `app/controllers/inertia_controller.rb`
  (created by 000).
- `Dip::Application` — Rails application config, `config/application.rb`.
- `Product` — one tracked product = one amazon.com.mx product URL; owns its
  title, image URL and source URL (normalized by Rails `normalizes`, which
  also gives a hostless `/dp/...` path — as pasted from a wish list — the
  `www.amazon.com.mx` host, 005), its
  ordered price observations, its tracking status (`active`/`paused`, with
  the idempotent `pause!`/`resume!` transitions and the `checkable` scope the
  sweep iterates), its target price (added by 003), its last-check state
  (`last_checked_at`, `last_scrape_failed_at`, `last_scrape_error`, added by
  002) and `pending?` — no check recorded and no observation yet, the window
  between add and the first background read (001 D6). Hard delete cascades to
  observations and alerts.
  `app/models/product.rb` (built by 001, extended by 002, 003, and 004).
- `PriceObservation` — one timestamped price reading of a product (integer
  minor units + currency). A product's price history is its ordered
  observations. `app/models/price_observation.rb` (built by 001).
- `Nojx::Client` — thin wrapper over the `nojx` CLI: given a URL and a
  selector spec, returns the parsed JSON Hash exactly as scraped — or nil
  when the CLI exits non-zero, stdout is not JSON or the binary cannot be
  spawned; whether a price is present is each caller's own rule (005); holds
  no domain logic. `app/services/nojx/client.rb` (built by 001, price rule
  moved to the callers by 005).
- `Products::Create` — add-flow orchestration: assigns the URL for `Product`
  to normalize and validate, gives it the `/dp/` segment as a placeholder
  title, saves it and enqueues `Products::FetchJob`; it never scrapes, so
  the POST does not wait on amazon.com.mx.
  `app/services/products/create.rb` (built by 001, deferred read by 001 D6).
- `Products::FetchJob` — the first read of a just-added product: takes a
  product id, `find_by`s then `return unless`, and calls
  `Prices::Recheck` — no logic of its own. Enqueued by `Products::Create`,
  never scheduled.
  `app/jobs/products/fetch_job.rb` (built by 001 D6, 2026-12-04).
- `Prices::ParsePrice` — the shared price-text rule: scraped price text →
  integer cents, or nil when unparseable; used by the re-check that both the
  sweep and the first read go through. `app/services/prices/parse_price.rb`
  (built by 002).
- `Prices::Recheck` — one check of one product: scrape once, refresh the
  product's title and image from the page (which also replaces the add-flow
  placeholder), then append one `PriceObservation` on success or record the
  failure on the `Product`. `app/services/prices/recheck.rb` (built by 002,
  title/image refresh by 001 D6).
- `Prices::CheckJob` — the scheduled sweep over `Product.checkable`: one
  recheck per active product, paced between scrapes, recording per-product
  failures without ever aborting the sweep. `app/jobs/prices/check_job.rb`
  (built by 002; raises alerts with 003).
- `Wishlists::Import` — wish-list import: `normalize_list_url` decides what
  a public amazon.com.mx list URL is (nil otherwise), and `call(url:)` walks
  every page of the list through `Nojx::Client` and creates each item via
  `Products::Create`, so every imported product is read independently like a
  hand-added one. The list page contributes item URLs only; there is no
  import record, no count and no report. `app/services/wishlists/import.rb`
  (built by 005, simplified by user decision 2026-12-04).
- `Wishlists::ImportJob` — runs `Wishlists::Import.call(url:)` for a wish
  list URL; the URL is the whole payload, so there is no id to find. Safe to
  run twice; enqueued by the products controller, never scheduled.
  `app/jobs/wishlists/import_job.rb` (built by 005).

### Target domain (to be built, name things this way)

- `Alert` — an in-app target-price notice for a product, with read/unread
  state. `app/models/alert.rb`.
- Later: shops beyond amazon.com.mx (amazon.com and others), currency
  conversion, chart components, notification channels beyond in-app.

Plans that touch this area build toward these names. A plan that needs to
diverge says so explicitly in its design-considered section and updates this
file.

## 4. Where code lives

| Kind of code | Location | Rule |
| --- | --- | --- |
| Domain behavior | `app/models/` | First choice. Rich models, concerns for shared traits. |
| Multi-source orchestration | `app/services/<Noun>/<Verb>.rb` | `Klass.call(**kwargs)` wrapping `new(...).call`. Only when a use case spans several models *and* an external source. |
| CLI and provider clients | `app/services/<provider>/` | Thin wrappers around an HTTP or CLI boundary (e.g. `app/services/nojx/`). No domain logic. |
| HTTP boundary | `app/controllers/` | One resource per controller. Every action renders Inertia (`render inertia: ...`). Strong parameters, never the raw hash. |
| Access rules | — | None: Dip has no accounts and no authorization of any kind (user decision, 2026-11-24). A future access gate is a product decision that arrives in a feature doc and updates `§8`; one is never added silently. |
| Background work | `app/jobs/<Namespace>/<Name>Job.rb` | `perform(id)`; `find_by` then `return unless`; the job calls a model or service, it holds no logic. |
| Inertia pages | `app/frontend/pages/<controller>/<action>.jsx` | Component name = `controller_path/action_name` (e.g. `home/index`). Default export is the page. |
| React components | `app/frontend/components/` | Shared UI primitives. Page-local JSX stays in the page file until it repeats. |
| Frontend entrypoints | `app/frontend/entrypoints/` | Exactly two files: `inertia.jsx` (Inertia app) and `application.css` (Tailwind + theme tokens). |
| Views | `app/views/layouts/application.html.erb` | The only ERB layout; renders the Inertia root. No per-action ERB templates. |
| Tests | `test/`, mirroring `app/` | Minitest: `test/models/`, `test/services/`, `test/jobs/`, `test/integration/` for pages. |
| Docs | `.opencode/docs/` | `architecture.md` and `features/`, updated in the same change as the code they describe. |

**The one layer rule:** models and services own decisions; controllers and jobs
stay thin and absorb nothing. The recorded exception: an orchestration service
that spans several models *and* an external source — the scrape-and-record flow
— lives in `app/services/` and is allowed to coordinate.

## 5. Design rules

These come from the Ruby on Rails stack profile used at init time, verified
against this repo's own files. They override general style advice.

1. **Deep modules.** Prefer one class or method with a small interface that does
   a lot, over many small ones that each do a little. A public method that only
   delegates to another object is a red flag.
2. **Long methods that do one coherent thing are fine.** Do not extract a
   private method called once just to give a paragraph a name. Extract when the
   piece is independently reusable or independently testable.
3. **Information hiding.** A model owns its invariants; callers should not need
   to know its columns to use it. Input normalization lives at the model.
4. **Define errors out of existence.** Prefer idempotent entry points and
   `find_or_create_by` over raise-and-rescue. Return `nil` or an empty relation
   for "nothing to do". Raise only for programmer errors and unrecoverable
   external failures.
5. **Pull complexity downward.** If either the caller or the callee must be
   complicated, make the callee complicated.
6. **General-purpose over special-purpose.** When adding a method for one
   caller, ask whether a slightly more general signature serves two. Avoid
   methods named after their caller.
7. **Comments state contracts** — what it returns, when it returns nothing —
   never a restatement of the code.
8. **Consistency beats local elegance.** Match the naming and layout already in
   the codebase.
9. **Design it twice** for any new model or public interface.

### Rails specifics that follow from the rules

- Uniqueness is both a database index and a validation.
- Foreign keys always; `dependent:` chosen deliberately.
- Enums use string values, not integers.
- Money is integer minor units plus a currency. Never floats.
- Times are stored UTC; a day boundary is stated explicitly in the feature doc
  that needs one (prices come from amazon.com.mx, MXN).
- Scopes return relations; single-value class methods are named as questions or
  nouns, never `get_` or `fetch_`.
- Redirects after a mutation use `status: :see_other`; failed form renders use
  `status: :unprocessable_content`.
- **Verbatim snippets must lint.** Ruby written into a feature doc as exact
  contents must pass `bin/rubocop` as written: `rubocop-rails-omakase` runs
  with zero local overrides (§2), so no trailing commas in literals and no
  hand-rolled layout.
- Jobs are idempotent and accept ids, never records.
- A job that must run on a schedule is registered in `config/recurring.yml` and
  runs through Solid Queue; the job itself still accepts an id and re-checks
  state on every run.
- There is no user scoping (no accounts). Do not add per-record ownership or
  user columns unless a feature doc introduces accounts.

## 6. Interface conventions

- **Inertia + React for every screen.** Server-rendered ERB is limited to the
  application layout and the Inertia page payload. The narrow case that earns
  an exception: none planned — Dip has no public marketing or document pages.
  Turbo/Stimulus is not used (the gems sit in the Gemfile unused).
- **Component library:** none installed as of 2026-11-24 (no shadcn, no Radix,
  no Headless UI). Shared primitives go to `app/frontend/components/` the
  second time a piece of markup repeats; Tailwind utility classes come before
  any hand-written CSS. If a component library is ever adopted, this line
  changes first.
- **Color and theme:** tokens are declared in
  `app/frontend/entrypoints/application.css` inside a Tailwind v4 `@theme`
  block: `--color-ink`, `--color-surface`, `--color-accent`, `--color-danger`.
  Light theme only; there is no theme switcher. The banned shortcut: hex or rgb
  literals in JSX — use the token classes (`text-ink`, `bg-surface`,
  `bg-accent`, `text-danger`).
- **State handling:** forms use Inertia's `useForm` (configured with
  `withAllErrors: true`) and render inline field errors from the errors hash;
  lists render an explicit empty state whenever their prop is `[]`; a
  submitting control disables itself while the visit is in flight; unread
  alerts surface as a badge count.
- **Accessibility floor:** every input has a `<label>`, every control is
  keyboard reachable with a visible focus ring, product images carry `alt` set
  to the product title, and text meets WCAG AA contrast against its background.

## 7. Testing contract

- **Runner:** Minitest via `bin/rails test`, parallelized with `fixtures :all`.
  Tests live in `test/` mirroring `app/`, named `*_test.rb`; each test name
  reads `test <observable behavior>`.
- **Inertia assertions:** responses are asserted through
  `InertiaRails::Testing` (shipped with `inertia_rails` 3.23.0,
  `lib/inertia_rails/testing.rb`): its `inertia` helper exposes `component`,
  `props` and `flash`. Wired up in `test/test_helper.rb` since 000.
- **Every new surface is tested for:** the happy path, the failure path, and —
  for jobs — a second run being idempotent.
- **External systems:** the `nojx` CLI is the only one. The stubbing pattern
  (introduced by 001, 2026-11-25): `Nojx::Client.call` takes an injectable
  `bin:` keyword whose default is `Nojx::Client.default_bin`; tests point it
  at the fake executable `test/support/bin/fake_nojx` (prints canned JSON or
  exits 1, keyed off the URL) — client tests pass `bin:` directly, while
  `test/services/prices/recheck_test.rb`, `test/jobs/prices/check_job_test.rb`
  and `test/jobs/products/fetch_job_test.rb` set `Nojx::Client.default_bin`
  in setup and reset it in teardown. Since 001 D6 (2026-12-04) the create and
  integration tests never scrape — the first read runs in a job — so they do
  not touch the seam at all. Production keeps `node_modules/.bin/nojx`.
- **Done means:** `bin/ci` exits zero (setup, rubocop, bundler-audit,
  `yarn audit`, brakeman, `bin/rails test`, seed replant) and every acceptance
  criterion in the feature doc is referenced by a passing test.

## 8. Security and data

- **Never logged, never returned to a client:** raw scraped page HTML beyond
  the fields stored on a product or observation, and anything held in
  `config/credentials.yml.enc`.
  `config/initializers/filter_parameter_logging.rb` stays in force.
- **Access control:** there is none — Dip has no accounts, no sessions and no
  sign-in (user decision, 2026-11-24). Every visitor can read and change
  everything. The only boundary is the network: Dip is self-hosted behind
  Thruster and must never be exposed to the public internet without an access
  gate — which would be a product decision arriving in a feature doc, never a
  silent addition.
- **Secrets:** Rails secrets in `config/credentials.yml.enc` with
  `config/master.key` (gitignored, excluded in `.dockerignore`); local
  non-secret config in `.env` (gitignored, loaded by `mise.toml`); deploy
  credentials in `.kamal/secrets`. Nothing secret is ever committed or copied
  into an image.
- **CSRF:** Rails' `protect_from_forgery` with the token from `csrf_meta_tags`;
  Inertia sends it on every visit.
- **Rate limiting:** none. Dip is self-hosted behind Thruster with no
  unauthenticated surface to protect. Revisit only if that changes.
