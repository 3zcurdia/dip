# Feature: 000 — Project setup

<!--
File name: .opencode/docs/features/000-project-setup.md
Written by the init-context skill once the two interviews were complete
(2026-11-24). Executed by implement-feature, which follows it top to bottom.
Every section is mandatory; write "None" rather than leaving one out.
This file is never deleted and never renumbered: 000 is always the scaffold.
-->

**Status:** done
**Author:** init-context skill, approved by luis.ezcurdia
**Date:** 2026-11-24
**Architecture version:** commit `6cd739e` of `.opencode/docs/architecture.md`

---

## 1. Product requirements (PRD)

### 1.1 Problem

Dip must solve the user's price-tracking problem, and today it cannot: it is a
bare Rails skeleton with no frontend that can render a screen (`inertia_rails`
is in the Gemfile but unwired, and there is no React), no way to run the `nojx`
scraper, no recurring schedule, and a Ruby version drift (`Gemfile`/`mise.toml`
pin 4.0.10, `.ruby-version`/`Dockerfile` say 4.0.7) that breaks production
builds. Feature zero makes the empty project prove each piece works — a page
renders through Inertia + React, the scraper CLI answers a smoke call, one
verify command goes green — so features 001–004 land on a foundation instead
of re-deciding it.

### 1.2 Users and roles

- **User** — anyone who can reach Dip; on day one can boot it and load a real
  screen proving the frontend works. No tracked data exists yet to act on.
- **Unauthenticated visitor** — everyone: Dip has no sign-in and no accounts
  (user decision, 2026-11-24).
- **Outsider** — no boundary beyond the network; the root page is the only
  page and shows no private data (there is none).
- **Ordinary member / owner** — not applicable: there are no accounts.

### 1.3 User stories

- As a user, I want the app to render a real screen through Inertia + React
  so that every later feature has a working frontend to land on.
- As a user, I want the `nojx` scraping CLI proven callable so that the
  price features can rely on it.
- As a user, I want one green verify pipeline so that any later change can
  be checked with a single command.

### 1.4 Acceptance criteria

1. Given a clean checkout, when `bundle install && yarn install` run, then both
   exit zero and the app boots (`bin/rails runner "puts Rails.version"` prints
   the version).
2. Given the app is booted, when `GET /` is requested, then the response is 200
   and the Inertia payload names component `home/index` with prop
   `app_name == "Dip"`.
3. Given the frontend source in `app/frontend/`, when `yarn build` runs, then
   it exits zero and emits `app/assets/builds/application.js` (amended from
   `public/vite/.vite/manifest.json` — see §7 D3, D9).
4. Given the theme tokens in `app/frontend/entrypoints/application.css`, when
   `yarn build` runs, then the built CSS contains `--color-accent`.
5. Given `nojx` is installed from `package.json`, when the smoke scrape of
   `https://example.com` runs with a title selector, then it exits zero and
   prints a JSON object on stdout.
6. Given the full pipeline, when `bin/ci` runs, then it exits zero (setup,
   rubocop, bundler-audit, yarn audit, brakeman, tests, seed replant).
7. Given `.ruby-version`, `Gemfile`, `mise.toml` and the `Dockerfile`
   `ARG RUBY_VERSION`, when compared, then all four name the same Ruby version
   (4.0.10).

### 1.5 Out of scope

The scaffold must not build any of these — they are features 001–004:

- `001-track-products` — no products, no scraping wrapper, no add form.
- `002-price-checks` — no observations, no jobs, no `config/recurring.yml`
  entries.
- `003-target-alerts` — no target prices, no alerts, no badge.
- `004-manage-tracking` — no edit/pause/remove behavior.

Also out of scope: app models of any kind, migrations, seed data beyond what
`db/seeds.rb` already has, and any change to `config/recurring.yml`. Dip has
no accounts anywhere in the roadmap (user decision, 2026-11-24) — if one ever
appears, it arrives as its own feature doc.

### 1.6 Open questions resolved

| # | Question | Answer |
| --- | --- | --- |
| Q1 | Is the frontend Inertia + React or Turbo/Stimulus? | Inertia + React is the frontend; Turbo/Stimulus gems stay in the Gemfile unused (2026-11-24) |
| Q2 | What is "nojx cli for scraping"? | `https://github.com/3zcurdia/nojx` — a Puppeteer-based web scraper published as the npm package `nojx` |
| Q3 | Which stack profile governs commands and code locations? | `stack-rails.md`, verified against this repo's own files (Rails 8.1 skeleton) |
| Q4 | Vite Ruby or keep the esbuild pipeline? | **Overturned 2026-11-24 (user decision): keep the esbuild pipeline** — `jsbundling-rails` + `cssbundling-rails`, stack is Rails + `inertia_rails` + React with no Vite anywhere; the Vite plan and its build are recorded in §7 D1–D9 |
| Q5 | Are there accounts or a sign-in? | None at all — Dip has no users and no authentication (2026-11-24); the sign-in feature was cut |
| Q6 | Which shop do tracked products come from? | amazon.com.mx product pages, scraped with `nojx` (2026-11-24); other shops are later |

---

## 2. Engineering requirements (ERD)

### 2.1 Design considered

**Frontend toolchain — esbuild via `jsbundling-rails` (chosen, user decision
2026-11-24).** Option A (Vite Ruby: `vite_rails` + `vite-plugin-ruby` +
`@inertiajs/vite`) was planned first and is what §7 D1–D8 executed; it was
overturned before close-out — the stack is Rails + `inertia_rails` + React
only, on the skeleton's own pipeline. esbuild bundles
`app/frontend/entrypoints/inertia.jsx` into `app/assets/builds/application.js`
(`--format=esm`), and every Inertia page is listed in a manual registry inside
that entrypoint (esbuild has no `import.meta.glob`) — the per-page tax the
original Option B named, cheap at this roadmap's size. No HMR and no React
Fast Refresh: accepted cost (D9).

**Styling — Tailwind v4 via `cssbundling-rails` + `@tailwindcss/cli`
(chosen, user decision 2026-11-24).** The CLI reads
`app/frontend/entrypoints/application.css` into
`app/assets/builds/application.css`; `Procfile.dev` watches both builds.
Theme tokens stay in that file's `@theme static` block (§2.2).

**Language — JSX, not TypeScript:** the generator's `--typescript` path adds
three tsconfig files, type packages and a `yarn check` step. The props surface
of a five-feature roadmap is small, and switching later is mechanical (the
generator ships both variants). **Chosen:** JSX, no typechecker in the verify
list.

**Auth dependency — none:** the product has no accounts (user decision,
2026-11-24), so no auth gem, no sessions and no login UI are installed. Any
such dependency would be scope creep against this spec.

**Scraper invocation — Option A: `nojx` as a `package.json` dependency**,
invoked as `node_modules/.bin/nojx`: versioned in `yarn.lock`, reproducible in
Docker, identical on every machine. **Option B: `npm install -g nojx`**: the
README's install line, but unpinned and outside the lockfile. **Chosen:** A.

**Styling — Option B: Tailwind v4 through `cssbundling-rails` + the Tailwind
CLI (chosen, user decision 2026-11-24):** the skeleton's own pipeline — a
second watcher in `Procfile.dev` and a second build command, accepted. Option
A (`@tailwindcss/vite`) died with the Vite reversal (D9).

### 2.2 Structure and types

Files created or modified, with their exact contents. The Vite-era variant of
this list (installer outputs, `vite.config.ts`, `config/vite.json`) was built
first and unwound by the user decision recorded in D9; what follows is the
stack as it stands: Rails + `inertia_rails` + React on the skeleton's
jsbundling/cssbundling pipeline.

```
.ruby-version
  contents: ruby-4.0.10            (was ruby-4.0.7)

Dockerfile
  line 11: ARG RUBY_VERSION=4.0.10   (was 4.0.7)
  plus the runtime additions written out in §2.10's Dockerfile block

Gemfile
  remove the commented `# gem "bcrypt"` line (no auth exists)
  removed by the reversal: gem "vite_rails" (D9)
  kept (pipeline of record): gem "jsbundling-rails", gem "cssbundling-rails"
  kept unchanged (unused by decision Q1): gem "turbo-rails", gem "stimulus-rails"
  then run: bundle install

package.json
  scripts:
    "build": "esbuild app/frontend/entrypoints/inertia.jsx --bundle --sourcemap --format=esm --outfile=app/assets/builds/application.js --public-path=/assets"
    "build:css": "npx @tailwindcss/cli -i ./app/frontend/entrypoints/application.css -o ./app/assets/builds/application.css --minify"
  dependencies: @inertiajs/react, @tailwindcss/cli, @tailwindcss/forms,
    nojx, react, react-dom, tailwindcss
  devDependencies: esbuild
  removed by the reversal: vite, vite-plugin-ruby, @vitejs/plugin-react,
    @inertiajs/vite, @tailwindcss/vite, "type": "module" (D9)
  removed earlier: @hotwired/stimulus, @hotwired/turbo-rails, @tailwindcss/typography
  version ranges come from the yarn add commands in §2.11; yarn.lock is the authority

config/initializers/inertia_rails.rb          (new; exact contents)
  InertiaRails.configure do |config|
    config.encrypt_history = true
    config.always_include_errors_hash = true
    config.use_script_element_for_initial_page = true
    config.use_data_inertia_head_attribute = true
    config.server_head = true
    config.convert_fragment_redirects = true
  end
  (no `config.version` line: it was `ViteRuby.digest` under the Vite plan and
   there is no ViteRuby now — inertia runs without a version header, D9)

app/controllers/inertia_controller.rb         (new; exact contents)
  class InertiaController < ApplicationController
    # Share data with all Inertia responses
    # see https://inertia-rails.dev/guide/shared-data
    #   inertia_share user: -> { Current.user&.as_json(only: [:id, :name, :email]) }
  end

app/controllers/home_controller.rb            (new; exact contents)
  class HomeController < InertiaController
    def index
      render inertia: {
        app_name: "Dip",
        rails_version: Rails.version
      }
    end
  end

config/routes.rb
  add below the `get "up"` line: root "home#index"

app/frontend/entrypoints/inertia.jsx          (new; exact contents)
  import { createInertiaApp } from '@inertiajs/react'
  import Home from '../pages/home/index.jsx'

  // Manual page registry: esbuild has no import.meta.glob, so every Inertia page
  // is listed here by its controller/action name (architecture.md §4).
  const pages = {
    'home/index': Home,
  }

  createInertiaApp({
    resolve: (name) => pages[name],

    serverHead: true,

    title: (title) => title || "Dip",

    strictMode: true,

    defaults: {
      form: {
        forceIndicesArrayFormatInFormData: false,
        withAllErrors: true,
      },
      visitOptions: () => {
        return { queryStringArrayFormat: "brackets" }
      },
    },
  }).catch((error) => {
    // This ensures this entrypoint is only loaded on Inertia pages
    // by checking for the presence of the root element (#app by default).
    if (document.getElementById("app")) {
      throw error
    } else {
      console.error(
        "Missing root element.\n\n" +
        "If you see this error, it probably means you loaded Inertia.js on non-Inertia pages.",
      )
    }
  })

app/frontend/entrypoints/application.css      (new; exact contents)
  @import "tailwindcss";
  @plugin "@tailwindcss/forms";

  @theme static {
    --color-ink: #1c1917;
    --color-surface: #fafaf9;
    --color-accent: #0f766e;
    --color-danger: #b91c1c;
  }
  (`static` so the tokens are always emitted — D6)

app/frontend/pages/home/index.jsx             (new; exact contents)
  export default function Home({ app_name, rails_version }) {
    return (
      <main className="mx-auto flex min-h-screen max-w-2xl flex-col justify-center gap-4 p-8">
        <h1 className="text-3xl font-bold text-ink">{app_name} — price tracker</h1>
        <p className="text-ink/70">
          Project setup is complete. Product tracking, price checks and
          alerts arrive in features 001–004.
        </p>
        <p className="text-sm text-ink/50">Rails {rails_version}</p>
      </main>
    )
  }

app/views/layouts/application.html.erb        (replaced; exact contents)
  <!DOCTYPE html>
  <html>
    <head>
      <meta name="viewport" content="width=device-width,initial-scale=1">
      <meta name="apple-mobile-web-app-capable" content="yes">
      <meta name="application-name" content="Dip">
      <meta name="mobile-web-app-capable" content="yes">
      <%= inertia_meta_tags(default_title: content_for(:title) || "Dip") %>
      <%= csrf_meta_tags %>
      <%= csp_meta_tag %>

      <%= yield :head %>

      <link rel="icon" href="/icon.png" type="image/png">
      <link rel="icon" href="/icon.svg" type="image/svg+xml">
      <link rel="apple-touch-icon" href="/icon.png">

      <%= stylesheet_link_tag :app %>
      <%= javascript_include_tag "application", type: "module" %>
    </head>

    <body>
      <%= yield %>
    </body>
  </html>

Procfile.dev                                  (replaced; exact contents)
  web: env RUBY_DEBUG_OPEN=true bin/rails server
  js: yarn build --watch
  css: yarn build:css --watch

bin/setup                                     (extended; exact lines added after `yarn install --check-files`)
  puts "== Building frontend assets =="
  system! "yarn build"
  system! "yarn build:css"
  (the layout's `javascript_include_tag` resolves exactly, so tests and any
   fresh checkout need `app/assets/builds/application.js` to exist — D10)

.github/workflows/ci.yml                      (extended; test job gains, before "Run tests")
  - name: Set up Node
    uses: actions/setup-node@v4
    with:
      node-version-file: .node-version
  - name: Install JS dependencies and build assets
    env: { PUPPETEER_SKIP_DOWNLOAD: "true" }
    run: |
      yarn install --check-files
      yarn build
      yarn build:css

test/test_helper.rb                           (extended; exact lines added)
  require "inertia_rails/testing"

  InertiaRails::Testing.install!

  class ActionDispatch::IntegrationTest
    include InertiaRails::Testing::Helpers
  end

deleted
  app/javascript/                              (whole directory; superseded by app/frontend/)
  app/assets/stylesheets/application.tailwind.css   (superseded by app/frontend/entrypoints/application.css)
  vite.config.ts, config/vite.json, bin/vite   (created under the Vite plan, removed by the D9 reversal)

build output (gitignored, written by both builds)
  app/assets/builds/.keep                       (kept; `yarn build` writes application.js,
                                                 `yarn build:css` writes application.css here)
```

### 2.3 Data and schema

None — 000 creates no migrations and no app tables. The first tables are
`users` (001) and `products` (002). `db/schema.rb` stays absent until the
first migration lands.

### 2.4 Modules and entry points

None — 000 creates no service and no job. `Nojx::Client`
(`app/services/nojx/client.rb`) is built by `001-track-products`; 000 only
proves the binary runs (AC5). `Prices::CheckJob` is built by
`002-price-checks`.

### 2.5 Routes and entry points

```
config/routes.rb   GET /
  renders HomeController#index as Inertia component home/index with props
  { app_name: "Dip", rails_version: "8.1.4.1" }; no authorization (the
  scaffold has no private data); success: 200 with the Inertia payload;
  failure: none

config/routes.rb   GET /up    (unchanged from the skeleton)
  Rails health check, 200 when the app boots
```

### 2.6 Authorization and ownership

None — Dip has no accounts and no authorization of any kind (user decision,
2026-11-24), and the scaffold exposes nothing private (no data at all). The
only boundary is the network. If an access gate is ever wanted, it arrives as
its own feature doc and updates `architecture.md §8`; 000 must not pre-empt
it.

### 2.7 Interface

```
app/frontend/pages/home/index.jsx
  Home({ app_name, rails_version }) -> <main> with the app title, a
  one-line scaffold status and the Rails version
  states: success only — there is no data to be empty and no error surface
  in the scaffold

app/views/layouts/application.html.erb
  the single layout: propshaft tags (`stylesheet_link_tag :app`,
  `javascript_include_tag "application", type: "module"`) + Inertia
  meta/head helpers, with <%= yield %> rendering the Inertia root (the
  engine's inertia.html.erb emits the page payload script and the
  <div id="app"> mount)
  states: n/a
```

Theme tokens (declared in `app/frontend/entrypoints/application.css`):
`--color-ink` (#1c1917), `--color-surface` (#fafaf9), `--color-accent`
(#0f766e), `--color-danger` (#b91c1c). Light theme only.

### 2.8 Client-side behavior

None beyond the Inertia bootstrap itself: `app/frontend/entrypoints/inertia.jsx`
mounts the React app and resolves page components through the manual `pages`
registry it declares (esbuild has no `import.meta.glob`), one entry per
`app/frontend/pages/<controller>/<action>.jsx`. No Stimulus controllers and
no Turbo — by decision Q1 nothing imports them.

### 2.9 External dependencies

```
nojx (npm package "nojx", https://github.com/3zcurdia/nojx, Puppeteer-based)
  contract: `nojx <url>` prints rendered HTML to stdout;
            `nojx <url> --scrape '<jsonString>'` and `nojx <url> --scrape-file
            <path>` print one JSON object to stdout (HTML suppressed), where the
            selector spec is { "<key>": { "css": "...", "type": "value" | "list",
            "value": "text" | "html" | "attr:<name>" | "value", "attr": "...",
            "fields": {...} } }; missing single values come back null, missing
            lists come back [];
  failures: invalid JSON, a missing "css" key or an invalid "type" exits 1 with
            "Error:" on stderr (documented). Page-level failures (unreachable
            URL, timeout, markup that no longer matches) exit non-zero with a
            message on stderr — the exact code is not documented in the README;
            the builder confirms it with one smoke call against an unreachable
            URL and records the result in §7/§8 if the behavior surprises.
  owned by: app/services/nojx/client.rb (built in 001-track-products; 000 only
           runs the binary)
  runtime: Puppeteer needs a browser. `yarn install` downloads it into
           PUPPETEER_CACHE_DIR; in Docker that is /opt/puppeteer-cache (§2.10).
```

### 2.10 Configuration

- `PUPPETEER_CACHE_DIR=/opt/puppeteer-cache` — set as an `ENV` in the
  Dockerfile `base` stage (shared by build and runtime). Absent: Puppeteer
  downloads its browser into the installing user's home, and the non-root
  `rails` user in the runtime image cannot find it — scraping breaks at
  runtime while development works.
- `RAILS_MASTER_KEY` — existing Kamal secret; unchanged.
- `.env` (loaded by `mise.toml`) — optional local, non-secret config; not
  required for tests. Unchanged.
- `config/recurring.yml` — untouched by 000 (003 registers the first job).

Dockerfile changes (runtime needs Node + the Puppeteer cache for `nojx`; the
build stage already has Node):

```
base stage
  add below the existing ENV block:
    ENV PUPPETEER_CACHE_DIR=/opt/puppeteer-cache

build stage
  (unchanged; `yarn install --immutable` now downloads the Puppeteer browser
   into /opt/puppeteer-cache)
  delete the line: RUN rm -rf node_modules
  (the runtime needs node_modules for nojx; `assets:precompile` has already
   run `yarn build` + `yarn build:css` into app/assets/builds by then)

final stage, after `USER 1000:1000` is set, before the existing COPY lines:
  COPY --chown=rails:rails --from=build /usr/local/node /usr/local/node
  ENV PATH=/usr/local/node/bin:$PATH
  COPY --chown=rails:rails --from=build /opt/puppeteer-cache /opt/puppeteer-cache
```

### 2.11 Dependencies

Every package the roadmap needs, with its install command and the reason this
one over the alternative. Versions are resolved by the install commands and
pinned in `Gemfile.lock` / `yarn.lock` — no version is invented here. A
package a later feature adds is a drift against this spec.

```
bundle add jsbundling-rails cssbundling-rails   jsbundling-rails, cssbundling-rails   why: the skeleton's own pipeline, restored by the D9 reversal — esbuild bundles the Inertia entrypoint and the Tailwind CLI compiles the theme; both hook assets:precompile so Docker keeps working. Needed by: 000–004
yarn add react react-dom       react, react-dom     why: the rendering layer for every Inertia page. Needed by: 000–004
yarn add @inertiajs/react      @inertiajs/react     why: Inertia client adapter (createInertiaApp, useForm, Link). Needed by: 000–004
yarn add -D esbuild            esbuild              why: bundles app/frontend/entrypoints/inertia.jsx into app/assets/builds/application.js (--format=esm). Needed by: 000–004
yarn add tailwindcss @tailwindcss/cli   tailwindcss, @tailwindcss/cli   why: Tailwind v4 through the CLI — the skeleton's pipeline (§2.1); reads application.css (@theme static) into app/assets/builds. Needed by: 000–004
yarn add @tailwindcss/forms    @tailwindcss/forms   why: form control styles for the add-product form (001-track-products) and the target-price form (003-target-alerts). Needed by: 001, 003
yarn add nojx                  nojx                 why: the scraping CLI for amazon.com.mx product pages, versioned in yarn.lock and invoked as node_modules/.bin/nojx; a global npm install is unpinned and outside the lockfile. Needed by: 001–004
```

Removed here, with the reason: `vite_rails` (gem) together with `vite`,
`vite-plugin-ruby`, `@vitejs/plugin-react`, `@inertiajs/vite` and
`@tailwindcss/vite` (npm) — the Vite toolchain, undone by the user decision in
D9; `@hotwired/stimulus` and `@hotwired/turbo-rails` (npm; the frontend is
Inertia and decision Q1 keeps only the gems). `@tailwindcss/typography` is
deliberately not installed (no prose surfaces in release one). The
`jsbundling-rails` / `cssbundling-rails` / `esbuild` / `@tailwindcss/cli`
set is the restored skeleton pipeline (D9).

### 2.12 Tooling and assets

- **Lint:** `bin/rubocop` (rubocop-rails-omakase, zero local overrides). No JS
  linter and no typechecker (§2.1, JSX decision).
- **Fonts:** the Tailwind default system font stack; no webfont.
- **Icons and images:** `public/icon.png` and `public/icon.svg` from the Rails
  skeleton, unchanged; no icon library.
- **Generated types:** none (no TypeScript).
- **Regeneration commands:** `yarn build` rebuilds
  `app/assets/builds/application.js` (esbuild) and `yarn build:css` rebuilds
  `app/assets/builds/application.css` (Tailwind CLI). Both run from
  `bin/setup`, from the `bin/dev` watchers (`Procfile.dev`) and inside
  `bin/rails assets:precompile` for Docker.
- **Docs and agent instructions:** the build updates `AGENTS.md` where this
  spec changes what it claims (the asset pipeline, `app/frontend/`, the nojx
  smoke command) and updates `.opencode/docs/architecture.md` §1 status table.

---

## 3. Test data and fixtures

None — 000 has no data layer (no migrations, no models). The first fixtures
arrive in 002 (`test/fixtures/products.yml`).

---

## 4. Tests

The runner is Minitest (`bin/rails test`). The builder creates exactly these
tests, in this order:

```
test/integration/root_test.rb
  test "GET / renders the Home Inertia component"   [AC2]
  test "GET / passes the app_name prop"   [AC2]
```

AC1, AC3, AC4, AC5, AC6 and AC7 are command-observable and proven by the §5
verify commands (and the §6 checklist), not by unit tests — there is no code
yet to unit-test.

---

## 5. Build order

Numbered, commit-sized, in dependency order. The builder executes one step at a
time and runs that step's verify command before moving on.

1. Align the Ruby pin: write `ruby-4.0.10` into `.ruby-version` and change
   `ARG RUBY_VERSION=4.0.7` to `ARG RUBY_VERSION=4.0.10` in `Dockerfile`
   -> `grep -n "4.0.10" .ruby-version Gemfile mise.toml Dockerfile` shows one
   hit per file and `ruby -v` prints 4.0.10   [AC7]
2. Gemfile: remove the commented bcrypt line (no auth exists), keep
   `jsbundling-rails`/`cssbundling-rails` (the pipeline of record — D9), run
   `bundle install`
   -> `bundle install` exits 0
3. npm cleanup: `yarn remove @hotwired/stimulus @hotwired/turbo-rails`
   -> `yarn install --immutable` exits 0
4. Inertia wiring (hand-written, no generator): create
   `config/initializers/inertia_rails.rb` and
   `app/controllers/inertia_controller.rb` with the exact §2.2 contents
   (these two files were first produced by the Vite-era `inertia:install`
   generator — D1 — and the D9 reversal keeps them, minus the
   `ViteRuby.digest` line)
   -> `ls config/initializers/inertia_rails.rb app/controllers/inertia_controller.rb`
   lists both paths
5. Frontend pipeline to §2.2: write `package.json` (scripts + dependency
   sets), `app/frontend/entrypoints/inertia.jsx` (manual page registry) and
   `app/frontend/entrypoints/application.css` (`@theme static`); rewrite
   `app/views/layouts/application.html.erb` and `Procfile.dev`; delete
   `app/javascript/`, `app/assets/stylesheets/application.tailwind.css` and
   (if present from the Vite plan) `vite.config.ts`, `config/vite.json`,
   `bin/vite`; `yarn remove vite vite-plugin-ruby @vitejs/plugin-react
   @inertiajs/vite @tailwindcss/vite`; `yarn add nojx`; add the asset-build
   lines to `bin/setup` and `.github/workflows/ci.yml` (§2.2, D10)
   -> `yarn build && yarn build:css` exit 0 and
   `app/assets/builds/application.js` + `app/assets/builds/application.css`
   exist   [AC3]
   -> `grep -c -- "--color-accent" app/assets/builds/application.css` is at
   least 1   [AC4]
6. Home page and route: write `app/controllers/home_controller.rb` and
   `app/frontend/pages/home/index.jsx` to the exact contents in §2.2; add
   `root "home#index"` to `config/routes.rb`
   -> `bin/rails routes | grep "root"` and `bin/rails zeitwerk:check` both
   exit 0
7. Inertia test hookup: add the §2.2 lines to `test/test_helper.rb`; create
   `test/integration/root_test.rb` with the two §4 tests
   -> `bin/rails test test/integration/root_test.rb` green   [AC2]
8. nojx smoke:
   `node_modules/.bin/nojx https://example.com --scrape
   '{"title":{"css":"h1","type":"value","value":"text"}}'`
   -> prints a JSON object on stdout and exits 0   [AC5]
9. Dockerfile runtime additions, exactly as written in §2.10 (delete
   `RUN rm -rf node_modules`, add the two COPY lines, the PATH env and the
   `PUPPETEER_CACHE_DIR` env)
   -> `docker build -t dip .` exits 0 (if Docker is unavailable on this
   machine, skip and record the skip in §7)
10. Full pipeline: `bin/ci`
    -> all green   [AC1, AC6]
11. Reconcile the docs: update `AGENTS.md` (asset pipeline, `app/frontend/`,
    nojx smoke command) and `.opencode/docs/architecture.md` §1 status table
    (rows "Frontend scaffold" -> `built`) and any section whose names, tables
    or rules changed
    -> `grep -rni "vite" AGENTS.md .opencode/docs/architecture.md` returns
    nothing stale (cssbundling/jsbundling are back by design, so the original
    app/javascript grep no longer applies)

---

## 6. Verification checklist

The builder ticks these before reporting done.

- [x] `bundle install && yarn install` exit zero and both lockfiles changed
      (`Gemfile.lock`, `yarn.lock` modified; both commands exit 0)
- [x] Every file in §2.2 exists at the exact path written there with the exact
      contents written there — §2.2 was revised in the D9 reversal to the
      built truth, so it now matches verbatim; the pre-revision deviations
      D1–D8 are preserved in §7 as history
- [x] Both tests in §4 exist with the exact names and pass (2 runs, 4
      assertions, 0 failures)
- [x] `bin/rubocop` reports no offenses (27 files inspected, no offenses)
- [x] `yarn build` exits zero and emits `app/assets/builds/application.js`
      (with `application.js.map`)   [AC3]
- [x] The built CSS contains `--color-accent` (`yarn build:css` →
      `app/assets/builds/application.css`)   [AC4]
- [x] The nojx smoke command prints a JSON object on stdout   [AC5]
- [x] All four Ruby pins name 4.0.10   [AC7]
- [x] `bin/ci` exits zero   [AC1, AC6] (re-run after the D9 reversal: setup
      with asset builds, rubocop, bundler-audit, yarn audit, brakeman, tests,
      seeds — all passed)
- [x] No Turbo/Stimulus JS is bundled: `app/javascript/` is absent and
      `grep -rn "@hotwired" app/frontend/` returns nothing   [Q1]
- [x] No deprecated framework API used — the layout carries no `vite_*` tags,
      no `data-turbo-track`, no `javascript_importmap`; package.json is free
      of `vite*`/`@hotwired` (the single grep hit is a commented CSP hint in
      `content_security_policy.rb`)
- [x] `AGENTS.md` and `architecture.md` updated where names, commands or rules
      changed (step 11; `grep -rni "vite" AGENTS.md .opencode/docs/
      architecture.md` returns nothing)

---

## 7. Deviations

Filled by the builder. **What** was done differently from this spec: the
section and line, what it said, what was built instead. One row per deviation.
Small ones count — they are the cheapest signal for the next planner. Write
"None — executed verbatim" if empty.

| # | Plan section | Plan said | Built instead |
| --- | --- | --- | --- |
| D1 | §5 step 4 verify (line 550), §2.2 paths | `ls` lists `app/frontend/entrypoints/inertia.jsx` and `vite.config.ts` immediately after the installer runs | Installer created `app/javascript/entrypoints/inertia.jsx` and `vite.config.mts` (it detects the skeleton's existing `app/javascript/` as `sourceCodeDir`); step 4's gate accepted those six actual outputs, and step 5's specified reconciliation moves them to the §2.2 paths and removes the installer's ones. §2.2 end state unchanged. |
| D2 | §2.2 `vite.config.ts` + package.json (line 205) | `vite.config.ts` with the exact §2.2 contents builds via `yarn build`; package.json carries no `type` field | Added `"type": "module"` to package.json (user-approved). Without it Vite loads the `.ts` config as CJS and `yarn build` dies on ESM-only `@inertiajs/vite`. Config path and contents unchanged. |
| D3 | §1.4 AC3 (line 60), §5 step 5 (line 560), §6 (line 599) | `yarn build` emits `public/vite/manifest.json` | Manifest is emitted — and read by vite_ruby — at `public/vite/.vite/manifest.json`; the three doc strings amended to that path (user-approved). vite_ruby 3.11.1 `config.rb:27` hardcodes `.vite/manifest.json`, so the root path cannot be used without breaking the tag helpers. |
| D4 | §2.2 package.json dependencies (line 166) | Dependency list: `@inertiajs/react, @inertiajs/vite, @tailwindcss/forms, @tailwindcss/vite, nojx, react, react-dom, tailwindcss, vite, vite-plugin-ruby` | `@vitejs/plugin-react` also installed — §2.11 (line 476) commands `yarn add @vitejs/plugin-react` and §2.2's own `vite.config.ts` imports it; §2.11 governs packages per §2.2's "version ranges come from the yarn add commands in §2.11". |
| D5 | §2.2 installer outputs | §2.2 enumerates the files the installer creates | Installer also made four collateral edits: appended Vite ignore rules to `.gitignore` (kept), overwrote `bin/dev` with the overmind/hivemind variant (kept — still `foreman -f Procfile.dev`), added commented CSP hints to `content_security_policy.rb` (kept), added a `127.0.0.1`→`localhost` redirect route (removed — §2.5 allows only `GET /` and `GET /up`). |
| D6 | §2.2 `application.css` (line 276), AC4 (line 62) | `@theme { ... }` exact contents; built CSS contains `--color-accent` | `@theme static { ... }` (user-approved) — Tailwind v4.3 emits a theme variable only once something references it, and step 5's AC4 grep runs before any page exists; `static` always emits all four tokens. Contents otherwise verbatim. |
| D7 | §2.2 `home_controller.rb` exact contents (line 199) | `rails_version: Rails.version,` — trailing comma after the last hash item | Built without the trailing comma (user-approved): `bin/rubocop` flags it `Style/TrailingCommaInHashLiteral`, and architecture §2 + AGENTS.md lock `rubocop-rails-omakase` at zero local overrides, so lint wins over verbatim contents. |
| D8 | D5's kept installer CSP comments | Keep `content_security_policy.rb` installer lines exactly as written | Re-indented the installer's comment lines (6 × `Layout/CommentIndentation` offenses surfaced by `bin/ci`); comments only, no behavior change. |
| D9 | Q4, §2.1, §2.2, §2.10, §2.11, §2.12, §5 steps 2–5 and 11 | The Vite Ruby toolchain (Q4 answered "Vite Ruby"): `vite_rails`, `vite.config.ts`, `config/vite.json`, `bin/vite`, `@inertiajs/vite`, `@vitejs/plugin-react`, `@tailwindcss/vite`, `vite_*` layout tags, `Procfile.dev` `js: bin/vite dev`, `"type": "module"`, `config.version = ViteRuby.digest` | **Overturned by user decision (2026-11-24): "rails + inertia_rails and react".** Restored `jsbundling-rails`/`cssbundling-rails` + esbuild + `@tailwindcss/cli`, a manual page registry in `inertia.jsx`, propshaft tags in the layout, `yarn build --watch`/`yarn build:css --watch` watchers, and no `config.version` line; all Vite files/packages deleted, `.gitignore`'s Vite block removed, and the installer's Vite comment hints in `content_security_policy.rb` dropped (file back to skeleton state). §2/§5/§6 of this doc revised to match. Rows D1–D8 above describe the Vite-era build against the pre-revision spec — their line numbers refer to that version. |
| D10 | §2.2 / §5 (no coverage) | The plan never mentions building assets before tests (vite_ruby's `test.autoBuild` built them on demand) | `bin/setup` gained `yarn build` + `yarn build:css`, and `.github/workflows/ci.yml`'s test job gained setup-node + `yarn install` + both builds — `javascript_include_tag "application"` resolves exactly, so a clean checkout without `app/assets/builds/application.js` raises `Propshaft::MissingAssetError` in the root test. |

---

## 8. Drifts

Filled by the builder, one entry per deviation in §7. **Why** the spec and
reality diverged, so the next plan does not repeat it. Each drift has a cause:

- `plan-gap` — the spec did not cover a case the code had to handle.
- `stale-context` — the spec described code or schema that had already changed.
- `convention-conflict` — the spec contradicted a rule in `architecture.md` or
  a pattern in the nearest similar file.
- `infeasible` — the spec could not pass as written (failing constraint,
  missing dependency, library behavior).
- `user-decision` — the user changed the requirement during the build.

```
D1
  Cause: plan-gap
  Evidence: step 4 verify `ls ... app/frontend/entrypoints/inertia.jsx vite.config.ts ...`
  exited 1 — the installer created `app/javascript/entrypoints/inertia.jsx`
  and `vite.config.mts`, and wrote `config/vite.json` with
  `"sourceCodeDir": "app/javascript"` (inertia:install run of 2026-11-24).
  Why the spec missed it: the spec assumed vite's installer would use the
  vite_ruby default `sourceCodeDir` (`app/frontend`) and a `vite.config.ts`
  template, not accounting for the skeleton's pre-existing `app/javascript/`
  directory (which the installer detects and adopts) or the `.mts` template
  name in current vite_ruby.
  Fix applied: step 4's gate verified the installer's actual six outputs;
  step 5's already-specified reconciliation writes `vite.config.ts` and
  `app/frontend/entrypoints/*` to the §2.2 contents, deletes `app/javascript/`
  and `vite.config.mts`, and rewrites `config/vite.json` to the §2.2 contents.
  Follow-up: none — the §2.2 end state is reached exactly as written.
```

```
D2
  Cause: infeasible
  Evidence: step 5 `yarn build` exited 1 — "Failed to resolve
  '@inertiajs/vite'. This package is ESM only but it was tried to load by
  `require`" while loading `vite.config.ts` (2026-11-24).
  Why the spec missed it: it assumed a `.ts` Vite config loads regardless of
  module format; Vite keys CJS-vs-ESM config loading off package.json's
  `type` field, which the spec's package.json shape omits (the installer's
  own `.mts` config sidesteps this, which is why it generated one).
  Fix applied: added `"type": "module"` to package.json (user-approved);
  `vite.config.ts` path and contents unchanged from §2.2.
  Follow-up: none — no `architecture.md` section states the module mode.
```

```
D3
  Cause: infeasible
  Evidence: `yarn build` emitted `public/vite/.vite/manifest.json`, not
  `public/vite/manifest.json`; vite_ruby-3.11.1 `lib/vite_ruby/config.rb:27`
  reads `build_output_dir.join(".vite/manifest.json")` (2026-11-24).
  Why the spec missed it: AC3 assumed Vite's pre-v5 manifest location (outDir
  root) and never checked where vite_ruby 3.11.1 reads the manifest from.
  Fix applied: amended AC3, §5 step 5's verify and the §6 box to
  `public/vite/.vite/manifest.json` (user-approved); forcing the root path
  would break `vite_*_tag` lookups, so the doc conformed to the toolchain.
  Follow-up: none — `architecture.md` §2 only says `yarn build` →
  `public/vite`, which remains true.
```

```
D4
  Cause: plan-gap
  Evidence: §2.2's package.json block (line 166) omits
  `@vitejs/plugin-react`, while §2.11 (line 476) runs
  `yarn add @vitejs/plugin-react` and §2.2's `vite.config.ts` (line 209)
  imports it (2026-11-24).
  Why the spec missed it: the §2.2 dependency enumeration was written
  separately from §2.11's install list and dropped one package.
  Fix applied: kept `@vitejs/plugin-react` installed per §2.11 — package.json
  dependencies = §2.2's list + `@vitejs/plugin-react`.
  Follow-up: none — §2.11 already governs packages by the spec's own rule.
```

```
D5
  Cause: plan-gap
  Evidence: `git status` after `inertia:install` showed modified `.gitignore`,
  `bin/dev`, `config/initializers/content_security_policy.rb` and a
  `127.0.0.1` redirect in `config/routes.rb` — none of them listed in §2.2
  (2026-11-24).
  Why the spec missed it: §2.2 enumerated the installer's intended outputs but
  not its collateral edits to existing files.
  Fix applied: removed the undocumented redirect route (§2.5 allows only
  `GET /` and `GET /up`); kept the `.gitignore` Vite rules, the new `bin/dev`
  and the commented CSP hints — no behavior and no conflict with the spec.
  Follow-up: none.
```

```
D6
  Cause: infeasible
  Evidence: step 5 `grep -c -- "--color-accent" public/vite/assets/*.css`
  returned 0 with plain `@theme` — the built CSS carried only default font
  vars, no `--color-*` at all; switching to `@theme static` emitted all four
  tokens (2026-11-24).
  Why the spec missed it: AC4 assumed a `@theme` block is always emitted
  verbatim; Tailwind v4.3 prunes theme variables nothing references yet, and
  the spec's own build order greps before any page exists to reference them.
  Fix applied: `@theme` → `@theme static` in
  `app/frontend/entrypoints/application.css` (user-approved); contents
  otherwise verbatim from §2.2.
  Follow-up: none — `architecture.md` §6 says the tokens are "declared in
  application.css inside a Tailwind v4 `@theme` block", which remains true;
  `@theme static` is that block's always-emit variant.
```

```
D7
  Cause: convention-conflict
  Evidence: `bin/ci` failed at "Style: Ruby" —
  `app/controllers/home_controller.rb:5:35 Style/TrailingCommaInHashLiteral:
  Avoid comma after the last item of a hash`, against §2.2's exact contents
  (2026-11-24).
  Why the spec missed it: the plan wrote Ruby verbatim without running it past
  the lint rule architecture §2 and AGENTS.md both state (omakase, zero local
  overrides), so the exact-contents requirement and the lint gate could never
  both pass.
  Fix applied: dropped the trailing comma (user-approved); no rubocop
  exclusion added.
  Follow-up: fixed `architecture.md` §5 (Rails specifics) in this run — added
  the rule that verbatim snippets in feature docs must pass `bin/rubocop` as
  written, so the next planner checks style before writing exact contents.
```

```
D8
  Cause: plan-gap
  Evidence: `bin/ci` rubocop step reported 6 ×
  `Layout/CommentIndentation` at `config/initializers/content_security_policy.rb:
  13-21` — the installer's comment lines kept under D5 (2026-11-24).
  Why the spec missed it: D5 weighed those collateral edits for behavior and
  spec conflict, not for whether they pass the project's lint.
  Fix applied: `bin/rubocop -a` re-indented the comments (user-approved with
  D7); no behavior change.
  Follow-up: none.
```

```
D9
  Cause: user-decision
  Evidence: the user overturned Q4 mid-build — "remove it even from plan just
  rails + inertia_rails and react" (2026-11-24, after D1–D8 had already been
  built and closed green); Gemfile/package.json diffs and the deletion of
  `vite.config.ts`, `config/vite.json`, `bin/vite` record the unwind.
  Why the spec missed it: the requirement changed during the build, not the
  spec's own logic — Q4's Vite answer (inertia_rails installer constraint)
  was reversed by the owner.
  Fix applied: restored the skeleton pipeline (`jsbundling-rails` +
  `cssbundling-rails` + esbuild + `@tailwindcss/cli`), rewrote the entrypoint
  (manual `pages` registry), layout (propshaft tags), `Procfile.dev`
  (watchers) and the initializer (no `ViteRuby.digest`), deleted every
  Vite file/package (including `.gitignore`'s Vite block and the installer's
  `content_security_policy.rb` hints — back to skeleton state), and revised
  this doc's Q4, §2.1, §2.2, §2.10, §2.11, §2.12, §5 and §6 to the new
  stack; both builds, tests, `docker build` and the docs re-verified green
  afterwards.
  Follow-up: none — `architecture.md` §1/§2 and `AGENTS.md` were revised to
  the esbuild pipeline in the same run (step 11 re-run).
```

```
D10
  Cause: plan-gap
  Evidence: propshaft's `javascript_include_tag` resolves exact logical paths
  (`Propshaft::Resolver::Dynamic` → `LoadPath#find` is an exact-key lookup),
  so the root test raises `Propshaft::MissingAssetError` on a checkout where
  `app/assets/builds/application.js` was never built; neither `bin/setup` nor
  the GitHub test job built assets (2026-11-24).
  Why the spec missed it: under the Vite plan, vite_ruby's `test.autoBuild`
  built into `public/vite-test` on demand — the plan never needed an explicit
  build step, and the reversal removed that safety net without adding one.
  Fix applied: `bin/setup` now runs `yarn build` + `yarn build:css` after
  `yarn install`, and `.github/workflows/ci.yml`'s test job gained
  setup-node (`.node-version`) + `yarn install --check-files` + both builds
  (with `PUPPETEER_SKIP_DOWNLOAD`), all written into §2.2.
  Follow-up: none.
```

Set `Status: done` only after §7 and §8 are filled and every §6 box is ticked.
