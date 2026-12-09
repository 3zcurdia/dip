# AGENTS.md

Rails 8.1 app "dip": SQLite, classic server-rendered ERB views on Hotwire (importmap + Turbo + Stimulus, no JS build step), Tailwind v4 via the CSS CLI, Solid Queue/Cache/Cable, deployed with Kamal. It tracks amazon.com.mx product prices: `Product` has `PriceObservation`s and `Alert`s, `GET /` is the products list (`products#index`) and `/up` is the health check.

## Toolchain quirks

- Ruby is pinned to **4.0.10** in `Gemfile`, `mise.toml`, `.ruby-version` and the `Dockerfile` `ARG RUBY_VERSION` — all four agree; change them together or not at all.
- `mise.toml` loads env vars from `.env` (`_.file = ".env"`); `.env` is gitignored and not required to run tests.
- Views are plain ERB in `app/views/<controller>/<action>.html.erb`, with partials for repeated markup (`products/_product`, `_price`, `_thumbnail`, `_form`; `imports/_form`; `layouts/_site_header`, `_flash`). Pages: products list (`/`, `/products`), `products/new`, `products/:id`, `products/:id/edit`, `import/new` (`ImportsController`, singular `resource :import`) and `alerts`. Display formatting (money, change, timestamps) lives in `ApplicationHelper`.
- Timestamps render in the **viewer's local time**: `ApplicationHelper#local_time_tag` emits a `<time datetime="…Z">` holding the UTC instant and the UTC string as the no-JS fallback, and the Stimulus controller `app/javascript/controllers/local_time_controller.js` (`data-controller="local-time"`, values `utc`/`format`/`prefix`) rewrites it with the browser/OS timezone on connect. The chart does the same via `data-local-time-*` on each x-axis `<text>` and point `<title>` (`PriceChartHelper` ships `utc`/`format`/`prefix` alongside the UTC fallback `label`/`title`); the SVG `aria-label` summary stays server-rendered UTC.
- Pagination is pagy with the gem defaults: `ApplicationController` includes `Pagy::Method`, and `ProductsController` paginates the products list and the price-history rows (`@pagy, @collection = pagy(:offset, …)`, 20 per page, `?page=` param) while the show page's chart still draws the full `@observations` list; views render `<%== @pagy.series_nav %>`. The default nav stylesheet is vendored at `app/assets/stylesheets/pagy.css` and imported by `application.tailwind.css` — refresh it after a pagy upgrade with `bin/rails runner 'Pagy.sync(:stylesheet, "app/assets/stylesheets", "pagy.css")'`.
- JavaScript goes through **importmap**: `config/importmap.rb` + `app/javascript/application.js` (Turbo + Stimulus controllers in `app/javascript/controllers/`). There is no JS build; pin packages with `bin/importmap pin <pkg>`. Don't leave an `application.js` in `app/assets/builds` — Propshaft would serve it instead of the importmap entrypoint.
- Built CSS is **not** checked in (`app/assets/builds` is gitignored). The source is `app/assets/stylesheets/application.tailwind.css` (theme tokens `ink`/`surface`/`accent`/`danger` + component classes `btn`, `card`, `input`, `badge`, …) and builds with `yarn build:css`. `bin/setup` runs it and `bin/dev` (foreman via `Procfile.dev`: rails server + Tailwind watcher) keeps it fresh — a bare `bin/rails server` on a checkout that never built raises `Propshaft::MissingAssetError`.
- Node stays in the app image for one reason only: the Tailwind CLI. The scraper is an HTTP service (`nojx/server.js`) reached at `NOJX_URL` (default `http://localhost:3001`): in development `bin/dev` runs it with the published `nojx` npm package installed under `nojx/node_modules`; in production it runs as its own container (`FROM ghcr.io/3zcurdia/nojx:latest`).
- The nojx service (`nojx/server.js` on top of `ghcr.io/3zcurdia/nojx:latest`) exposes `POST /scrape` with `{"url","selectors"}` and `GET /health`; Chrome/Chromium is the default engine. `NOJX_FAST=1` (with a `:lightpanda` base image) is the experimental Lightpanda toggle — it does **not** get past Amazon's bot wall, so Chrome stays the default. The upstream and `dip-nojx` images are published for `linux/amd64` and `linux/arm64`; rebuild the wrapper for the host with `docker build -t dip-nojx ./nojx`.
- Linting is `rubocop-rails-omakase` with zero local overrides — use `bin/rubocop`, don't fight the style.

## Commands

- Setup: `bin/setup` (bundle + yarn + `db:prepare`; `--skip-server` in scripts/CI)
- Dev: `bin/dev` (port 3000 default; `Procfile.dev` runs rails server, the Tailwind watcher and the nojx service on port 3001). First run installs the `nojx` npm package into `nojx/node_modules`; `docker compose up nojx` is the container equivalent.
- Tests: `bin/rails test` (minitest, parallelized, `fixtures :all`); single file: `bin/rails test test/models/foo_test.rb`. System tests are disabled (`config.generators.system_tests = nil`). Pages are asserted on their HTML with `assert_select`.
- nojx smoke: `curl -s -X POST localhost:3001/scrape -H 'Content-Type: application/json' -d '{"url":"https://example.com","selectors":{"title":{"css":"title","type":"value","value":"text"}}}'` — `bin/dev` already runs the service in development; the container equivalents are `docker compose up nojx` (port 3001) and `docker run -p 3101:3000 dip-nojx`. Prints one JSON object, or `{"error": …}` with a 4xx/5xx when the scrape fails.
- Brakeman: the two `link_to … store_url` hrefs are recorded in `config/brakeman.ignore` (the URL is https-only by `Product#store_url`). Don't add entries there without a note on why the warning is safe.
- Full local gate: `bin/ci` — order matters and is stricter than GitHub CI: setup → rubocop → `bin/bundler-audit` → `yarn audit` → `bin/brakeman --exit-on-warn --exit-on-error` → `bin/rails test` → `env RAILS_ENV=test bin/rails db:seed:replant`. Run it before claiming done.
- GitHub CI (`.github/workflows/ci.yml`) runs brakeman, bundler-audit, rubocop, then sets up Node (`.node-version`), runs `yarn install --check-files` + `yarn build:css` (the tests render the layout, so the built CSS must exist) and `bin/rails db:test:prepare test`. Test job installs `libvips` and `node-gyp` (needed by `image_processing`); the tests stub the scraper with `test/support/fake_nojx_transport.rb`, so CI needs neither Node's Puppeteer nor a nojx service.
- Container images: `ghcr.io/3zcurdia/dip` is built/pushed **only manually** via the "Build image" workflow (`.github/workflows/build-image.yml`, `workflow_dispatch` — click "Run workflow" in the Actions tab); it runs the CI checks first and never runs on push.

## Database

- Dev/test: single SQLite DB in `storage/`. The app has its own migrations and `db/schema.rb`; `db/{cache,queue,cable}_schema.rb` belong to the solid_* gems — don't edit them by hand.
- Production is multi-DB: primary + cache/queue/cable SQLite files (`config/database.yml`), with per-DB migration paths (`db/cache_migrate`, etc.) that don't exist yet.

## Deploy

- Kamal: `bin/kamal` (aliases: `console`, `shell`, `logs`, `dbc`). Server 192.168.0.1, local registry `localhost:5555`, thruster in front, SQLite + Active Storage on the `dip_storage` volume. Secrets via `.kamal/secrets` + `RAILS_MASTER_KEY` (`config/master.key` exists locally but is gitignored).
- The `nojx` accessory runs on the same Kamal network at `http://dip-nojx:3000` (`NOJX_URL`). Kamal does not build accessory images: run `docker buildx build --platform linux/amd64 --push -t localhost:5555/dip-nojx ./nojx` before `bin/kamal deploy` whenever `nojx/` changes. Use `linux/arm64` instead when deploying to an arm64 server.
- `docker-compose.yml` runs the same pair locally (`web` + `nojx`); it also publishes the service on `127.0.0.1:3001` so a `bin/dev` Rails app can use `NOJX_URL=http://localhost:3001`.
- Production runs Solid Queue inside Puma (`SOLID_QUEUE_IN_PUMA: true`); job split to a separate host is commented out in `config/deploy.yml`.
