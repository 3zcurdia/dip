# AGENTS.md

Rails 8.1 app "dip": SQLite, Turbo/Stimulus, Tailwind v4 + esbuild, Solid Queue/Cache/Cable, deployed with Kamal. Currently a near-empty skeleton (no app models or routes yet beyond `/up`).

## Toolchain quirks

- Ruby is pinned to **4.0.10** in `Gemfile` and `mise.toml`. `.ruby-version` still says 4.0.7 — trust the Gemfile/mise, and don't "fix" one without the other.
- `mise.toml` loads env vars from `.env` (`_.file = ".env"`); `.env` is gitignored and not required to run tests.
- Assets are **not** checked in (`app/assets/builds` is gitignored). They must be built: `yarn build` (esbuild) and `yarn build:css` (Tailwind 4 CLI). In dev, run `bin/dev` (foreman via `Procfile.dev`: rails server + both watchers). A bare `bin/rails server` serves stale or missing JS/CSS.
- Linting is `rubocop-rails-omakase` with zero local overrides — use `bin/rubocop`, don't fight the style.

## Commands

- Setup: `bin/setup` (bundle + yarn + `db:prepare`; `--skip-server` in scripts/CI)
- Dev: `bin/dev` (port 3000 default)
- Tests: `bin/rails test` (minitest, parallelized, `fixtures :all`); single file: `bin/rails test test/models/foo_test.rb`. System tests are disabled (`config.generators.system_tests = nil`).
- Full local gate: `bin/ci` — order matters and is stricter than GitHub CI: setup → rubocop → `bin/bundler-audit` → `yarn audit` → `bin/brakeman --exit-on-warn --exit-on-error` → `bin/rails test` → `env RAILS_ENV=test bin/rails db:seed:replant`. Run it before claiming done.
- GitHub CI (`.github/workflows/ci.yml`) runs brakeman, bundler-audit, rubocop, then `bin/rails db:test:prepare test`. Test job installs `libvips` and `node-gyp` (needed by `image_processing`).

## Database

- Dev/test: single SQLite DB in `storage/`. No app migrations or `db/schema.rb` yet; `db/{cache,queue,cable}_schema.rb` belong to the solid_* gems — don't edit them by hand.
- Production is multi-DB: primary + cache/queue/cable SQLite files (`config/database.yml`), with per-DB migration paths (`db/cache_migrate`, etc.) that don't exist yet.

## Deploy

- Kamal: `bin/kamal` (aliases: `console`, `shell`, `logs`, `dbc`). Server 192.168.0.1, local registry `localhost:5555`, thruster in front, SQLite + Active Storage on the `dip_storage` volume. Secrets via `.kamal/secrets` + `RAILS_MASTER_KEY` (`config/master.key` exists locally but is gitignored).
- Production runs Solid Queue inside Puma (`SOLID_QUEUE_IN_PUMA: true`); job split to a separate host is commented out in `config/deploy.yml`.
