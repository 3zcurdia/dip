# AGENTS.md

Rails 8.1 app "dip": SQLite, Inertia + React on esbuild + Tailwind v4 via the CSS CLI (the `turbo-rails`/`stimulus-rails` gems sit unused), Solid Queue/Cache/Cable, deployed with Kamal. It tracks amazon.com.mx product prices: `Product` has `PriceObservation`s and `Alert`s, `GET /` renders the Inertia home component (`home/index`) and `/up` is the health check.

## Toolchain quirks

- Ruby is pinned to **4.0.10** in `Gemfile`, `mise.toml`, `.ruby-version` and the `Dockerfile` `ARG RUBY_VERSION` — all four agree; change them together or not at all.
- `mise.toml` loads env vars from `.env` (`_.file = ".env"`); `.env` is gitignored and not required to run tests.
- Frontend assets are **not** checked in (`app/assets/builds` is gitignored). Sources live in `app/frontend/` (entrypoints + pages) and build with `yarn build` (esbuild → `app/assets/builds/application.js`) and `yarn build:css` (Tailwind CLI → `application.css`). `bin/setup` runs both, and `bin/dev` (foreman via `Procfile.dev`: rails server + both watchers) keeps them fresh — a bare `bin/rails server` on a checkout that never built raises `Propshaft::MissingAssetError`.
- **esbuild must keep `--jsx=automatic`.** The pages never `import React`, so the classic transform compiles JSX to `React.createElement` and every page renders blank with `ReferenceError: React is not defined`.
- **The Inertia page registry is manual.** `app/frontend/entrypoints/inertia.jsx` maps component names (`alerts/index`) to page files, because esbuild has no `import.meta.glob`. A page that is not registered there is delivered correctly by the server but renders blank in the browser, so `test/frontend/page_registry_test.rb` keeps the registry in sync with the controllers.
- Linting is `rubocop-rails-omakase` with zero local overrides — use `bin/rubocop`, don't fight the style.

## Commands

- Setup: `bin/setup` (bundle + yarn + `db:prepare`; `--skip-server` in scripts/CI)
- Dev: `bin/dev` (port 3000 default)
- Tests: `bin/rails test` (minitest, parallelized, `fixtures :all`); single file: `bin/rails test test/models/foo_test.rb`. System tests are disabled (`config.generators.system_tests = nil`). Inertia responses are asserted with the `inertia` helper (wired in `test/test_helper.rb`).
- Browser smoke: `bin/browser_smoke` — boots the app in the test env and drives a real browser over `/`, `/products`, `/alerts` and a product page, failing if any of them renders blank. It also fills the add-product form on `/products` and asserts the payload the browser sends is nested under `product` (a flat one answers 400, `ActionController::ParameterMissing`). The Rails suite only sees the server half of Inertia (a broken bundle still answers 200 with a correct payload, and the Rails tests post the payload themselves), so this is the only check that catches a bundle that cannot render or a form whose payload shape the controller does not expect. Needs a Chrome binary (`npx puppeteer browsers install chrome`).
- nojx smoke: `node_modules/.bin/nojx https://example.com --scrape '{"title":{"css":"h1","type":"value","value":"text"}}'` — the Puppeteer-based scraper CLI; prints one JSON object on stdout, exits non-zero with `Error:` on stderr when the page fails.
- Full local gate: `bin/ci` — order matters and is stricter than GitHub CI: setup → rubocop → `bin/bundler-audit` → `yarn audit` → `bin/brakeman --exit-on-warn --exit-on-error` → `bin/rails test` → `bin/browser_smoke` → `env RAILS_ENV=test bin/rails db:seed:replant`. Run it before claiming done.
- GitHub CI (`.github/workflows/ci.yml`) runs brakeman, bundler-audit, rubocop, then sets up Node (`.node-version`), runs `yarn install --check-files` + `yarn build` + `yarn build:css` (the test renders the layout, so built assets must exist) and `bin/rails db:test:prepare test`, then installs Chrome and runs `bin/browser_smoke`. Test job installs `libvips` and `node-gyp` (needed by `image_processing`); `PUPPETEER_SKIP_DOWNLOAD` skips Chrome for `nojx` on CI, so the smoke step installs its own.

## Database

- Dev/test: single SQLite DB in `storage/`. The app has its own migrations and `db/schema.rb`; `db/{cache,queue,cable}_schema.rb` belong to the solid_* gems — don't edit them by hand.
- Production is multi-DB: primary + cache/queue/cable SQLite files (`config/database.yml`), with per-DB migration paths (`db/cache_migrate`, etc.) that don't exist yet.

## Deploy

- Kamal: `bin/kamal` (aliases: `console`, `shell`, `logs`, `dbc`). Server 192.168.0.1, local registry `localhost:5555`, thruster in front, SQLite + Active Storage on the `dip_storage` volume. Secrets via `.kamal/secrets` + `RAILS_MASTER_KEY` (`config/master.key` exists locally but is gitignored).
- Production runs Solid Queue inside Puma (`SOLID_QUEUE_IN_PUMA: true`); job split to a separate host is commented out in `config/deploy.yml`.
