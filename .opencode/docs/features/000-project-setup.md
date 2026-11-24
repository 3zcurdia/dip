# Feature: 000 — Project setup

<!--
File name: .opencode/docs/features/000-project-setup.md
Written by the init-context skill once the two interviews were complete
(2026-11-24). Executed by implement-feature, which follows it top to bottom.
Every section is mandatory; write "None" rather than leaving one out.
This file is never deleted and never renumbered: 000 is always the scaffold.
-->

**Status:** draft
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
   it exits zero and emits `public/vite/manifest.json`.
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
| Q4 | Vite Ruby or keep the esbuild pipeline? | Vite Ruby — the bundled `inertia_rails` 3.23 installer supports nothing else (§2.1) |
| Q5 | Are there accounts or a sign-in? | None at all — Dip has no users and no authentication (2026-11-24); the sign-in feature was cut |
| Q6 | Which shop do tracked products come from? | amazon.com.mx product pages, scraped with `nojx` (2026-11-24); other shops are later |

---

## 2. Engineering requirements (ERD)

### 2.1 Design considered

**Frontend toolchain — Option A: Vite Ruby** (`vite_rails` +
`vite-plugin-ruby` + `@inertiajs/vite`): the documented path for
`inertia_rails` 3.23 — its installer literally refuses non-Vite setups ("This
generator only supports Ruby on Rails with Vite."). Page resolution is
automatic (`createInertiaApp({ pages: "../pages" })`), React Fast Refresh
works in dev, and `assets:precompile` runs `vite:build` for the Docker build.

**Frontend toolchain — Option B: keep esbuild** (`jsbundling-rails`) and hand
wiring `@inertiajs/react`: no new build tool, matches the repo as it stands
(`architecture.md §5` rule 8, consistency). But every page would need a manual
name→module registry (esbuild has no `import.meta.glob`), there is no HMR, and
the gem's own generator and templates do not apply.

**Chosen:** A. The repo's current pipeline is the untouched Rails skeleton
default, not a project decision; the project's bundled documentation (the
inertia_rails gem) points at Vite, and the manual registry of Option B is a
per-page tax on features 001–004.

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

**Styling — Option A: Tailwind v4 through `@tailwindcss/vite`** (the
generator's `--tailwind` path): one build pipeline, styles hot-reload with the
components. **Option B: keep `cssbundling-rails` + the Tailwind CLI**: a second
watcher in `Procfile.dev` and a second build command forever. **Chosen:** A.

### 2.2 Structure and types

Files created or modified, with their exact contents. Installer-generated files
are listed with their final shape — after running the installers (§5), the
builder reconciles each file to what is written here.

```
.ruby-version
  contents: ruby-4.0.10            (was ruby-4.0.7)

Dockerfile
  line 8 becomes: ARG RUBY_VERSION=4.0.10   (was 4.0.7)
  plus the runtime additions written out in §2.10's Dockerfile block

Gemfile
  remove: gem "jsbundling-rails"
  remove: gem "cssbundling-rails"
  remove the commented `# gem "bcrypt"` line (no auth exists)
  added by the generator and kept: gem "vite_rails"
  kept unchanged (unused by decision Q1): gem "turbo-rails", gem "stimulus-rails"
  then run: bundle install

package.json
  scripts: { "dev": "vite", "build": "vite build" }   (replaces "build" and "build:css")
  dependencies: @inertiajs/react, @inertiajs/vite, @tailwindcss/forms,
    @tailwindcss/vite, nojx, react, react-dom, tailwindcss, vite,
    vite-plugin-ruby
  devDependencies: none (removed: esbuild)
  removed: @hotwired/stimulus, @hotwired/turbo-rails, @tailwindcss/cli
  not installed: @tailwindcss/typography (if the generator adds it, remove it)
  version ranges come from the yarn add commands in §2.11; yarn.lock is the authority

config/initializers/inertia_rails.rb          (new; exact contents)
  InertiaRails.configure do |config|
    config.version = ViteRuby.digest
    config.encrypt_history = true
    config.always_include_errors_hash = true
    config.use_script_element_for_initial_page = true
    config.use_data_inertia_head_attribute = true
    config.server_head = true
    config.convert_fragment_redirects = true
  end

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
        rails_version: Rails.version,
      }
    end
  end

config/routes.rb
  add below the `get "up"` line: root "home#index"

vite.config.ts                                (new; exact contents)
  import { defineConfig } from 'vite'
  import RubyPlugin from 'vite-plugin-ruby'
  import inertia from '@inertiajs/vite'
  import react from '@vitejs/plugin-react'
  import tailwindcss from '@tailwindcss/vite'

  export default defineConfig({
    plugins: [
      tailwindcss(),
      RubyPlugin(),
      inertia(),
      react(),
    ],
  })

config/vite.json                              (new; exact contents)
  {
    "all": {
      "watchAdditionalPaths": []
    },
    "development": {
      "autoBuild": true,
      "publicOutputDir": "vite-dev",
      "port": 3036
    },
    "test": {
      "autoBuild": true,
      "publicOutputDir": "vite-test",
      "port": 3037
    }
  }

app/frontend/entrypoints/inertia.jsx          (new; exact contents)
  import { createInertiaApp } from '@inertiajs/react'

  createInertiaApp({
    pages: "../pages",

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

  @theme {
    --color-ink: #1c1917;
    --color-surface: #fafaf9;
    --color-accent: #0f766e;
    --color-danger: #b91c1c;
  }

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
      <%= vite_react_refresh_tag %>
      <%= vite_stylesheet_tag "application" %>
      <%= vite_client_tag %>
      <%= vite_javascript_tag "inertia.jsx" %>
      <%= inertia_ssr_head %>
      <%= inertia_meta_tags(default_title: content_for(:title) || "Dip") %>
      <%= csrf_meta_tags %>
      <%= csp_meta_tag %>

      <%= yield :head %>

      <link rel="icon" href="/icon.png" type="image/png">
      <link rel="icon" href="/icon.svg" type="image/svg+xml">
      <link rel="apple-touch-icon" href="/icon.png">
    </head>

    <body>
      <%= yield %>
    </body>
  </html>

Procfile.dev                                  (replaced; exact contents)
  web: env RUBY_DEBUG_OPEN=true bin/rails server
  js: bin/vite dev

test/test_helper.rb                           (extended; exact lines added)
  require "inertia_rails/testing"

  InertiaRails::Testing.install!

  class ActionDispatch::IntegrationTest
    include InertiaRails::Testing::Helpers
  end

deleted
  app/javascript/                              (whole directory; superseded by app/frontend/)
  app/assets/stylesheets/application.tailwind.css   (superseded by app/frontend/entrypoints/application.css)

left in place, empty and harmless
  app/assets/builds/.keep   (gitignored build dir from the old cssbundling pipeline;
                             nothing writes to it anymore)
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
  the single layout: Vite tags + Inertia meta/head helpers, with <%= yield %>
  rendering the Inertia root (the engine's inertia.html.erb emits the page
  payload script and the <div id="app"> mount)
  states: n/a
```

Theme tokens (declared in `app/frontend/entrypoints/application.css`):
`--color-ink` (#1c1917), `--color-surface` (#fafaf9), `--color-accent`
(#0f766e), `--color-danger` (#b91c1c). Light theme only.

### 2.8 Client-side behavior

None beyond the Inertia bootstrap itself: `app/frontend/entrypoints/inertia.jsx`
mounts the React app and resolves page components from `app/frontend/pages/`
via the `@inertiajs/vite` plugin. No Stimulus controllers and no Turbo — by
decision Q1 nothing imports them.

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
- `VITE_RUBY_*` — none set; vite_ruby defaults apply (`sourceCodeDir`
  `app/frontend`, `entrypointsDir` `entrypoints`, `publicOutputDir` `vite`,
  dev port 3036, test port 3037 via `config/vite.json`).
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
  (the runtime needs node_modules for nojx; vite has already emitted
   public/vite by then)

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
bundle add vite_rails          vite_rails           why: the only supported adapter path — inertia_rails 3.23's installer refuses non-Vite setups; provides the vite_* tag helpers and runs vite:build inside assets:precompile. Needed by: 000–004
yarn add react react-dom       react, react-dom     why: the rendering layer for every Inertia page. Needed by: 000–004
yarn add @inertiajs/react      @inertiajs/react     why: Inertia client adapter (createInertiaApp, useForm, Link). Needed by: 000–004
yarn add @inertiajs/vite       @inertiajs/vite      why: resolves pages automatically (pages: "../pages") instead of a hand-maintained registry, plus head/SSR plumbing. Needed by: 000–004
yarn add @vitejs/plugin-react  @vitejs/plugin-react why: JSX compilation and React Fast Refresh in the Vite pipeline. Needed by: 000–004
yarn add vite vite-plugin-ruby vite, vite-plugin-ruby   why: the build tool, and the plugin that maps app/frontend/entrypoints to the Rails tag helpers. Needed by: 000–004
yarn add tailwindcss @tailwindcss/vite   tailwindcss, @tailwindcss/vite   why: Tailwind v4 through the Vite plugin — one pipeline, styles hot-reload (§2.1). Needed by: 000–004
yarn add @tailwindcss/forms    @tailwindcss/forms   why: form control styles for the add-product form (001-track-products) and the target-price form (003-target-alerts). Needed by: 001, 003
yarn add nojx                  nojx                 why: the scraping CLI for amazon.com.mx product pages, versioned in yarn.lock and invoked as node_modules/.bin/nojx; a global npm install is unpinned and outside the lockfile. Needed by: 001–004
```

Removed here, with the reason: `jsbundling-rails` and `cssbundling-rails`
(gems; build pipeline replaced by Vite), `esbuild`, `@tailwindcss/cli` (npm;
same), `@hotwired/stimulus` and `@hotwired/turbo-rails` (npm; the frontend is
Inertia and decision Q1 keeps only the gems). `@tailwindcss/typography` is
deliberately not installed (no prose surfaces in release one).

### 2.12 Tooling and assets

- **Lint:** `bin/rubocop` (rubocop-rails-omakase, zero local overrides). No JS
  linter and no typechecker (§2.1, JSX decision).
- **Fonts:** the Tailwind default system font stack; no webfont.
- **Icons and images:** `public/icon.png` and `public/icon.svg` from the Rails
  skeleton, unchanged; no icon library.
- **Generated types:** none (no TypeScript).
- **Regeneration commands:** `yarn build` regenerates `public/vite/`;
  `bin/vite` is the committed binstub created by `bundle binstub vite_ruby`
  (the installer does this); `config/vite.json` and `vite.config.ts` are
  hand-maintained after creation.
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
2. Gemfile: remove `jsbundling-rails`, `cssbundling-rails` and the commented
   bcrypt line (no auth exists), run `bundle install`
   -> `bundle install` exits 0
3. npm cleanup: `yarn remove esbuild @hotwired/stimulus @hotwired/turbo-rails
   @tailwindcss/cli`
   -> `yarn install --immutable` exits 0
4. Inertia + Vite install:
   `bin/rails generate inertia:install --framework=react --vite --tailwind
   --typescript=false --package-manager=yarn --skip-example-page
   --no-interactive`
   -> `ls config/initializers/inertia_rails.rb app/controllers/inertia_controller.rb
   app/frontend/entrypoints/inertia.jsx vite.config.ts config/vite.json bin/vite`
   lists all six paths
5. Reconcile to §2.2: rewrite `app/views/layouts/application.html.erb`,
   `vite.config.ts`, `app/frontend/entrypoints/inertia.jsx` and
   `app/frontend/entrypoints/application.css` to the exact contents written
   there; write `config/vite.json` to the exact contents; delete
   `app/javascript/` and `app/assets/stylesheets/application.tailwind.css`;
   `yarn remove @tailwindcss/typography`; `yarn add nojx`; set `package.json`
   scripts to `{ "dev": "vite", "build": "vite build" }`; rewrite `Procfile.dev`
   -> `yarn build` exits 0 and `public/vite/manifest.json` exists   [AC3]
   -> `grep -c -- "--color-accent" public/vite/assets/*.css` is at least 1   [AC4]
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
    -> `grep -rn "app/javascript\|cssbundling\|jsbundling" AGENTS.md
    .opencode/docs/architecture.md` returns nothing stale

---

## 6. Verification checklist

The builder ticks these before reporting done.

- [ ] `bundle install && yarn install` exit zero and both lockfiles changed
- [ ] Every file in §2.2 exists at the exact path written there with the exact
      contents written there
- [ ] Both tests in §4 exist with the exact names and pass
- [ ] `bin/rubocop` reports no offenses
- [ ] `yarn build` exits zero and emits `public/vite/manifest.json`   [AC3]
- [ ] The built CSS contains `--color-accent`   [AC4]
- [ ] The nojx smoke command prints a JSON object on stdout   [AC5]
- [ ] All four Ruby pins name 4.0.10   [AC7]
- [ ] `bin/ci` exits zero   [AC1, AC6]
- [ ] No Turbo/Stimulus JS is bundled: `app/javascript/` is absent and
      `grep -rn "@hotwired" app/frontend/` returns nothing   [Q1]
- [ ] No deprecated framework API used
- [ ] `AGENTS.md` and `architecture.md` updated where names, commands or rules
      changed

---

## 7. Deviations

Filled by the builder. **What** was done differently from this spec: the
section and line, what it said, what was built instead. One row per deviation.
Small ones count — they are the cheapest signal for the next planner. Write
"None — executed verbatim" if empty.

| # | Plan section | Plan said | Built instead |
| --- | --- | --- | --- |
| D1 | | | |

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
  Cause: {{one of the five}}
  Evidence: {{file, line, and the failure or conflict that exposed it}}
  Why the spec missed it: {{the specific assumption that was wrong}}
  Fix applied: {{what was changed}}
  Follow-up: {{none | update architecture.md §N | re-plan as NNN}}
```

Set `Status: done` only after §7 and §8 are filled and every §6 box is ticked.
