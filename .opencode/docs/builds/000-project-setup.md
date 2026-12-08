# Build: 000 — Project setup

<!--
File name: .opencode/docs/builds/000-project-setup.md, same NNN and name as the
product doc. Written by plan-feature after both interviews. Executed by
implement-feature, top to bottom, with no design decisions of its own.
-->

**Product doc:** `.opencode/docs/features/000-project-setup.md`
**Planned:** 2026-12-08 at commit `ecc75a2`
**Steps:** 13

> **Read this before anything else.** Feature zero is `done`: the scaffold this
> doc builds already exists at `HEAD`. This doc is therefore two things at
> once — the recorded reproduction recipe for the scaffold, and the definition
> of what the scaffold owns. Execute it only against the Rails 8.1 skeleton
> this repository started from (commit `0cbc746`, produced by
> `rails new dip --css=tailwind --javascript=esbuild --database=sqlite3`).
> Never execute it against the current checkout: steps 1–13 are already
> satisfied there, and 001–005 have added models, routes and tests this doc
> deliberately does not create. The
> product doc's §2 and §5 describe the Inertia + esbuild frontend that was
> replaced on 2026-12-04 (commit `e66b56a`) by classic ERB views on Hotwire.
> Where the product doc and this doc disagree, this doc governs: it describes
> the scaffold that exists.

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

Deliver a Rails application that boots, renders one real page, compiles its
Tailwind stylesheet, calls the `nojx` scraper CLI, and proves all of it with a
single `bin/ci` run, so that every later price-tracking feature lands on a
foundation instead of re-deciding one. The user is whoever runs Dip on their
own machine or server: there are no accounts and no sign-in.

### 2.2 Read before step 1

Read these files from the Rails 8.1 skeleton (commit `0cbc746`) before step 1.
Each one is either kept as is or replaced by a step that writes its full
contents.

- `config/application.rb` — `config.load_defaults 8.1`,
  `config.autoload_lib(ignore: %w[assets tasks])`,
  `config.generators.system_tests = nil`. Keep it as is.
- `config/database.yml` — SQLite in `storage/`, one development and one test
  database, production split into primary/cache/queue/cable. Keep it as is.
- `config/ci.rb` — the `CI.run do` block with one `step` line per check. Step
  10 writes its full contents.
- `bin/setup` — the skeleton's idempotent setup script. Step 9 writes its full
  contents.
- `bin/dev` — the skeleton's overmind/hivemind/foreman launcher. Step 9 writes
  its full contents.
- `Dockerfile` — the skeleton's Ruby image with a `build` stage and a final
  stage. Step 11 adds Node and the Puppeteer browser cache to it.
- `test/test_helper.rb` — `parallelize(workers: :number_of_processors)` and
  `fixtures :all`. Keep it as is.
- `config/routes.rb` — the skeleton's `GET /up` health route. Step 7 writes
  its full contents and adds the root route.
- `app/views/layouts/application.html.erb` — the skeleton's layout. Step 7
  writes its full contents.
- `.gitignore` — already ignores `app/assets/builds/*` (keeping `.keep`) and
  `node_modules`. Step 4 relies on this: the built CSS is never committed.
- `.opencode/docs/architecture.md` §2 — the authoritative command list this
  doc's §2.3 copies. §4–§8 carry the design, interface, testing and security
  rules this build must not break.

There is no nearest existing implementation of the same shape: this is the
first feature, and the skeleton is the starting point.

### 2.3 Commands

| Purpose | Command | Pass |
| --- | --- | --- |
| Install | `bundle install && yarn install` | exit 0 |
| Console | `bin/rails console` | prompt opens |
| Server | `bin/dev` | listens on port 3000 |
| Build CSS | `yarn build:css` | exit 0, writes `app/assets/builds/application.css` |
| Pin a JS package | `bin/importmap pin <package>` | exit 0, adds a line to `config/importmap.rb` |
| Run one test file | `bin/rails test test/integration/root_test.rb` | exit 0, all tests in the file pass |
| Run all tests | `bin/rails test` | exit 0, summary reads `0 failures, 0 errors` |
| Migrate | `bin/rails db:migrate` | exit 0 |
| Reset test database | `bin/rails db:test:prepare` | exit 0 |
| Lint | `bin/rubocop` | exit 0, `no offenses detected` |
| Security scan | `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error` | exit 0 |
| Full pipeline | `bin/ci` | exit 0, every step passed |
| nojx smoke | `node_modules/.bin/nojx https://example.com --scrape '{"title":{"css":"h1","type":"value","value":"text"}}'` | exit 0, one JSON object on stdout |

### 2.4 Conventions

1. **The Ruby version lives in four places and all four agree.** `Gemfile`,
   `mise.toml`, `.ruby-version` and the `Dockerfile` `ARG RUBY_VERSION` must
   all read `4.0.10`. Tell: `grep -n "4.0.10" .ruby-version Gemfile mise.toml
   Dockerfile` prints four lines.
2. **Built CSS is not checked in.** `app/assets/builds/*` is gitignored except
   `.keep`. Tell: `git status --short` never lists
   `app/assets/builds/application.css` after a build.
3. **JavaScript is served by importmap, with no build step.**
   `config/importmap.rb` + `app/javascript/application.js` are the entrypoint.
   Tell: `app/assets/builds/application.js` does not exist.
4. **Tailwind tokens are the only colors.** Templates use `text-ink`,
   `bg-surface`, `bg-accent`, `text-danger`; hex literals never appear in a
   template. Tell: `grep -rn "#[0-9a-f]\{6\}" app/views` prints no lines.
5. **Pages are plain ERB on Hotwire.** Turbo Drive handles navigation; no
   client-side rendering and no React. Tell: `package.json` has no `react`,
   `react-dom` or `@inertiajs/*` entry.
6. **Tests are Minitest and pages are asserted on their HTML.** `bin/rails
   test`, `fixtures :all`, `assert_select`. Tell: the root test in step 6 uses
   `assert_select`, not a component assertion.
7. **Lint is `rubocop-rails-omakase` with zero overrides.** Tell: no
   `.rubocop.yml` change is needed and `bin/rubocop` reports no offenses.
8. **No accounts, no authorization.** This build adds no users, sessions or
   access checks. Tell: `grep -rn "authenticate\|Current\." app/` prints no
   lines.

## 3. Preconditions

Check these before step 1. If one fails, stop and report. Do not fix it.

| Check | Command | Expect |
| --- | --- | --- |
| Clean working tree | `git status --short` | empty output |
| Rails skeleton present | `test -f Gemfile && test -f config/application.rb && test -f bin/rails` | exit 0 |
| Ruby on the path | `ruby -v` | prints `ruby 4.0.10` |
| Node on the path | `node -v` | prints `v26.10.0` |
| Yarn on the path | `yarn -v` | prints `1.22.22` |
| Base is green | `bin/rails test` | exit 0, summary reads `0 failures, 0 errors` |
| Database reachable | `bin/rails db:prepare` | exit 0 |

## 4. Steps

### Step 1 — Align the Ruby pin

**Covers:** AC7
**Files:**
- edit `.ruby-version`
- edit `mise.toml`
- edit `Dockerfile` — the `ARG RUBY_VERSION` line
- edit `Gemfile` — the `ruby` line, only if it does not read `4.0.10`

**Do:**
1. Write `.ruby-version` with this exact single line and a trailing newline:

```
ruby-4.0.10
```

2. Write `mise.toml` with these exact contents:

```toml
[tools]
ruby = "4.0.10"

[env]
_.file = ".env"
```

3. In `Dockerfile`, change the line `ARG RUBY_VERSION=4.0.7` to
   `ARG RUBY_VERSION=4.0.10`. If the line already reads `4.0.10`, leave it.
4. In `Gemfile`, confirm the line `ruby "4.0.10"` exists. If it reads any other
   version, replace it with `ruby "4.0.10"`.

**Validate:** `grep -n "4.0.10" .ruby-version Gemfile mise.toml Dockerfile`

**Expect:** exactly four lines, one per file, each containing `4.0.10`:
`.ruby-version:1:ruby-4.0.10`, `Gemfile:3:ruby "4.0.10"`,
`mise.toml:2:ruby = "4.0.10"`, `Dockerfile:` followed by
`ARG RUBY_VERSION=4.0.10`.

**If it fails:** a file is missing or was saved without the change. Re-open it
and compare against the text above; do not change any other line.

### Step 2 — Gemfile: the scaffold's gem set

**Covers:** AC1
**Files:**
- edit `Gemfile`

**Do:**
1. Replace the whole `Gemfile` with these exact contents:

```ruby
source "https://rubygems.org"

ruby "4.0.10"

gem "rails", "~> 8.1.4", ">= 8.1.4.1"
gem "propshaft"
gem "sqlite3", ">= 2.1"
gem "puma", ">= 5.0"

gem "importmap-rails"
gem "cssbundling-rails"
gem "turbo-rails"
gem "stimulus-rails"
gem "jbuilder"

gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

gem "bootsnap", require: false
gem "kamal", require: false
gem "thruster", require: false

# gem "image_processing", "~> 2.2"

group :development, :test do
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"
  gem "bundler-audit", require: false
  gem "brakeman", require: false
  gem "rubocop-rails-omakase", require: false
end

group :development do
  gem "web-console"
end
```

2. Run `bundle install`.
3. Confirm the app boots: `bin/rails runner "puts Rails.version"`.

**Validate:** `bundle install && bundle check && bin/rails runner "puts Rails.version"`

**Expect:** `bundle install` exits 0, `bundle check` prints
`The Gemfile's dependencies are satisfied`, and the runner prints `8.1.4.1`.

**If it fails:** read the resolver line that names the conflict. A gem outside
this list was left in the file; remove it. Do not add `jsbundling-rails`,
`inertia_rails`, `vite_rails`, `pagy`, `solid_errors` or `image_processing`:
000 does not use them.

### Step 3 — package.json and node modules

**Covers:** AC3, AC5
**Files:**
- edit `package.json`
- delete `app/assets/builds/application.js`
- delete `app/assets/builds/application.js.map`

**Do:**
1. Replace the whole `package.json` with these exact contents:

```json
{
  "name": "app",
  "private": true,
  "scripts": {
    "build:css": "npx @tailwindcss/cli -i ./app/assets/stylesheets/application.tailwind.css -o ./app/assets/builds/application.css --minify"
  },
  "dependencies": {
    "@tailwindcss/cli": "^4.3.5",
    "@tailwindcss/forms": "^0.5.11",
    "nojx": "^0.2.1",
    "tailwindcss": "^4.3.5"
  }
}
```

2. Run `yarn install`.
3. Delete any esbuild output left by the skeleton:
   `rm -f app/assets/builds/application.js app/assets/builds/application.js.map`.

**Validate:** `yarn install && test -x node_modules/.bin/nojx`

**Expect:** `yarn install` exits 0 and `test -x` exits 0 with no output.

**If it fails:** `node -v` must print `v26.10.0`; re-run `yarn install` and
read the first error line. A lockfile conflict means the previous
`package.json` still lists `esbuild`, `react`, `react-dom`, `@inertiajs/*` or
`@hotwired/*`; rewrite the file from the block above.

### Step 4 — Tailwind source and the CSS build

**Covers:** AC4
**Files:**
- edit `app/assets/stylesheets/application.tailwind.css`

**Do:**
1. Replace the whole `app/assets/stylesheets/application.tailwind.css` with
   these exact contents:

```css
@import "tailwindcss";
@plugin "@tailwindcss/forms";

@source "../../views";
@source "../../helpers";

@theme static {
  --color-ink: #1c1917;
  --color-surface: #fafaf9;
  --color-accent: #0f766e;
  --color-danger: #b91c1c;
}
```

2. Run `yarn build:css`.

**Validate:** `yarn build:css && grep -c -- "--color-accent" app/assets/builds/application.css`

**Expect:** `yarn build:css` exits 0 and `grep -c` prints a number of `1` or
more.

**If it fails:** a zero from `grep -c` means `@theme static` was written as
`@theme`: Tailwind v4.3 emits a variable only when something references it, so
the tokens must stay `static`. Fix the block and rebuild.

### Step 5 — importmap, JS entrypoint, Stimulus bootstrap

**Covers:** AC3
**Files:**
- edit `config/importmap.rb`
- edit `app/javascript/application.js`
- edit `app/javascript/controllers/application.js`
- edit `app/javascript/controllers/index.js`

**Do:**
1. Replace `config/importmap.rb` with these exact contents:

```ruby
# Pin npm packages by running ./bin/importmap

pin "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"
```

2. Replace `app/javascript/application.js` with these exact contents:

```js
// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"
```

3. Replace `app/javascript/controllers/application.js` with these exact
   contents:

```js
import { Application } from "@hotwired/stimulus"

const application = Application.start()

// Configure Stimulus development experience
application.debug = false
window.Stimulus   = application

export { application }
```

4. Replace `app/javascript/controllers/index.js` with these exact contents:

```js
// Import and register all your controllers from the importmap via controllers/**/*_controller
import { application } from "controllers/application"
import { eagerLoadControllersFrom } from "@hotwired/stimulus-loading"
eagerLoadControllersFrom("controllers", application)
```

**Validate:** `bin/importmap json && test ! -f app/assets/builds/application.js`

**Expect:** `bin/importmap json` prints a JSON object whose `imports` include
`"application"`, `"@hotwired/turbo-rails"` and `"@hotwired/stimulus"`; `test
! -f` exits 0 with no output, proving no bundled JS artifact exists.

**If it fails:** `bin/importmap` missing means `importmap-rails` is not in the
`Gemfile` (step 2). A missing `@hotwired/stimulus-loading` pin means step 1 of
this step was not saved whole.

### Step 6 — Root integration test, red

**Covers:** AC2
**Files:**
- create `test/integration/root_test.rb`

**Do:**
1. Create `test/integration/root_test.rb` with these exact contents:

```ruby
require "test_helper"

class RootTest < ActionDispatch::IntegrationTest
  test "GET / renders the home page" do
    get root_url

    assert_response :success
    assert_select "h1", "Dip"
  end
end
```

**Red check:** `bin/rails test test/integration/root_test.rb` must fail with
`NoMethodError` for `root_url` (or `ActionController::RoutingError`), because
step 7 has not added the root route yet.

**Validate:** `bin/rails test test/integration/root_test.rb`

**Expect:** exit 1, `1 runs`, and the error message names `root_url`.

**If it fails:** a passing test here means a root route already existed; stop
and report the route you found in `config/routes.rb`.

### Step 7 — Home page, root route and layout, green

**Covers:** AC2
**Files:**
- edit `config/routes.rb`
- create `app/controllers/home_controller.rb`
- create `app/views/home/index.html.erb`
- edit `app/views/layouts/application.html.erb`

**Do:**
1. Replace `config/routes.rb` with these exact contents:

```ruby
Rails.application.routes.draw do
  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  root "home#index"
end
```

2. Create `app/controllers/home_controller.rb` with these exact contents:

```ruby
class HomeController < ApplicationController
  def index
  end
end
```

3. Create `app/views/home/index.html.erb` with these exact contents:

```erb
<% content_for :title, "Dip" %>

<h1 class="text-2xl font-bold">Dip</h1>
<p class="text-ink/70">Price tracking for amazon.com.mx.</p>
```

4. Replace `app/views/layouts/application.html.erb` with these exact contents:

```erb
<!DOCTYPE html>
<html lang="en">
  <head>
    <title><%= content_for?(:title) ? "#{yield(:title)} · Dip" : "Dip" %></title>
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <meta name="apple-mobile-web-app-capable" content="yes">
    <meta name="application-name" content="Dip">
    <meta name="mobile-web-app-capable" content="yes">
    <%= csrf_meta_tags %>
    <%= csp_meta_tag %>

    <%= yield :head %>

    <link rel="icon" href="/icon.png" type="image/png">
    <link rel="icon" href="/icon.svg" type="image/svg+xml">
    <link rel="apple-touch-icon" href="/icon.png">

    <%= stylesheet_link_tag "application", "data-turbo-track": "reload" %>
    <%= javascript_importmap_tags %>
  </head>

  <body class="min-h-screen bg-surface text-ink">
    <main id="main" class="mx-auto flex w-full max-w-2xl flex-1 flex-col gap-6 p-8">
      <%= yield %>
    </main>
  </body>
</html>
```

**Validate:** `bin/rails zeitwerk:check && bin/rails test test/integration/root_test.rb`

**Expect:** `zeitwerk:check` prints `All is good!`; the test run reads
`1 runs, 2 assertions, 0 failures, 0 errors, 0 skips` and exits 0.

**If it fails:** `Propshaft::MissingAssetError` for `application.css` means the
CSS was never built; run `yarn build:css` and repeat. An `assert_select`
failure means the `<h1>` text is not exactly `Dip`.

### Step 8 — nojx smoke call

**Covers:** AC5
**Files:**
- none

**Do:**
1. Run the smoke command exactly as written in §2.3 against
   `https://example.com`.

**Validate:** `node_modules/.bin/nojx https://example.com --scrape '{"title":{"css":"h1","type":"value","value":"text"}}'`

**Expect:** exit 0 and exactly one JSON object on stdout whose `title` value is
`Example Domain`.

**If it fails:** `command not found` means step 3 did not install `nojx`; run
`yarn install`. A Puppeteer launch error means the Chrome cache is missing;
re-run `yarn install` without `PUPPETEER_SKIP_DOWNLOAD` set.

### Step 9 — Development entry points

**Covers:** AC1
**Files:**
- edit `bin/setup`
- edit `Procfile.dev`
- edit `bin/dev`

**Do:**
1. Replace `bin/setup` with these exact contents:

```ruby
#!/usr/bin/env ruby
require "fileutils"

APP_ROOT = File.expand_path("..", __dir__)

def system!(*args)
  system(*args, exception: true)
end

FileUtils.chdir APP_ROOT do
  puts "== Installing dependencies =="
  system("bundle check") || system!("bundle install")

  # Install JavaScript dependencies
  system("yarn install --check-files")

  # JavaScript is served by importmap (no build step); only Tailwind builds.
  puts "== Building CSS =="
  system! "yarn build:css"

  puts "\n== Preparing database =="
  system! "bin/rails db:prepare"
  system! "bin/rails db:reset" if ARGV.include?("--reset")

  puts "\n== Removing old logs and tempfiles =="
  system! "bin/rails log:clear tmp:clear"

  unless ARGV.include?("--skip-server")
    puts "\n== Starting development server =="
    STDOUT.flush
    exec "bin/dev"
  end
end
```

2. Replace `Procfile.dev` with these exact contents:

```
web: env RUBY_DEBUG_OPEN=true bin/rails server
css: yarn build:css --watch
```

3. Replace `bin/dev` with these exact contents:

```sh
#!/usr/bin/env sh

export PORT="${PORT:-3000}"

if command -v overmind 1> /dev/null 2>&1
then
  overmind start -f Procfile.dev "$@"
  exit $?
fi

if command -v hivemind 1> /dev/null 2>&1
then
  echo "Hivemind is installed. Running the application with Hivemind..."
  exec hivemind Procfile.dev "$@"
  exit $?
fi

if gem list --no-installed --exact --silent foreman; then
  echo "Installing foreman..."
  gem install foreman
fi

foreman start -f Procfile.dev "$@"
```

**Validate:** `bin/setup --skip-server`

**Expect:** exit 0 and the output contains `== Building CSS ==` followed by
`== Preparing database ==`.

**If it fails:** a missing `foreman` binary belongs to `bin/dev`, which this
validation does not run. A failure inside `yarn build:css` means step 4's
stylesheet is wrong; fix it there.

### Step 10 — CI pipeline

**Covers:** AC6
**Files:**
- edit `config/ci.rb`
- edit `.github/workflows/ci.yml` — the `test` job

**Do:**
1. Replace `config/ci.rb` with these exact contents:

```ruby
# Run using bin/ci

CI.run do
  step "Setup", "bin/setup --skip-server"

  step "Style: Ruby", "bin/rubocop"

  step "Security: Gem audit", "bin/bundler-audit"
  step "Security: Yarn vulnerability audit", "yarn audit"
  step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
  step "Tests: Rails", "bin/rails test"
  step "Tests: Seeds", "env RAILS_ENV=test bin/rails db:seed:replant"
end
```

2. In `.github/workflows/ci.yml`, in the `test` job, add these two steps
   exactly, between `Set up Ruby` and `Run tests`:

```yaml
      - name: Set up Node
        uses: actions/setup-node@v7
        with:
          node-version-file: .node-version

      - name: Install JS dependencies and build CSS
        env:
          PUPPETEER_SKIP_DOWNLOAD: "true"
        run: |
          yarn install --check-files
          yarn build:css
```

3. Confirm the `test` job's last step runs
   `bin/rails db:test:prepare test` with `RAILS_ENV: test`.

**Validate:** `ruby -c config/ci.rb && grep -n "yarn build:css" .github/workflows/ci.yml`

**Expect:** `Syntax OK`, then one line in `.github/workflows/ci.yml`
containing `yarn build:css` (inside the `Install JS dependencies and build
CSS` step).

**If it fails:** `Syntax OK` missing means a parenthesis or quote was lost when
rewriting `config/ci.rb`. A missing grep line means the two YAML steps were
inserted into the wrong job.

### Step 11 — Docker runtime for nojx

**Covers:** setup
**Files:**
- edit `Dockerfile`

**Do:**
1. In the `base` stage, after the existing `ENV RAILS_ENV=...` block, add:

```dockerfile
ENV PUPPETEER_CACHE_DIR=/opt/puppeteer-cache
```

2. In the `build` stage, after the `apt-get install` line, add Node:

```dockerfile
ARG NODE_VERSION=26.10.0
ARG YARN_VERSION=1.22.22
ENV PATH=/usr/local/node/bin:$PATH
RUN curl -sL https://github.com/nodenv/node-build/archive/master.tar.gz | tar xz -C /tmp/ && \
    /tmp/node-build-master/bin/node-build "${NODE_VERSION}" /usr/local/node && \
    npm install -g yarn@$YARN_VERSION && \
    rm -rf /tmp/node-build-master
```

3. In the `build` stage, after the gems are installed, add the Node modules and
   the browser shell:

```dockerfile
COPY package.json yarn.lock ./
RUN PUPPETEER_SKIP_DOWNLOAD=true yarn install --immutable && \
    SHELL_REVISION=$(node -e "import('puppeteer-core/internal/revisions.js').then(m=>console.log(m.PUPPETEER_REVISIONS['chrome-headless-shell']))") && \
    npx --yes @puppeteer/browsers install "chrome-headless-shell@${SHELL_REVISION}" --path /opt/puppeteer-cache
```

4. Delete the line `RUN rm -rf node_modules` if the skeleton has it: the
   runtime needs `node_modules` for `nojx`.
5. In the final stage, after `USER 1000:1000`, add:

```dockerfile
COPY --chown=rails:rails --from=build /usr/local/node /usr/local/node
ENV PATH=/usr/local/node/bin:$PATH
COPY --chown=rails:rails --from=build /opt/puppeteer-cache /opt/puppeteer-cache
```

**Validate:** `grep -n "PUPPETEER_CACHE_DIR\|chrome-headless-shell\|/usr/local/node" Dockerfile`

**Expect:** five or more lines, including the `ENV PUPPETEER_CACHE_DIR`, the
`chrome-headless-shell` install, and both `/usr/local/node` lines.

**If it fails:** a missing line means one of the three additions went into the
wrong stage. The Node runtime copy belongs to the final stage; the browser
install belongs to the build stage.

### Step 12 — Confirm architecture.md

**Covers:** docs
**Files:**
- edit `.opencode/docs/architecture.md`

**Do:**
1. Open `.opencode/docs/architecture.md` §1. Confirm the current-state table
   contains these rows, each reading `built`:

| Area | Status |
| --- | --- |
| Project skeleton: Rails 8.1 + SQLite + Solid Queue/Cache/Cable + Kamal deploy + CI | built |
| Frontend: ERB views + Hotwire (importmap, Turbo, Stimulus) + Tailwind (CLI) | built |

2. If a row is missing or reads `not started`, write it exactly as above.
3. Confirm §2's command block contains the line
   `build css       yarn build:css             (Tailwind CLI → app/assets/builds/application.css)`
   and the line
   `nojx smoke      node_modules/.bin/nojx https://example.com --scrape '{"title":{"css":"h1","type":"value","value":"text"}}'`.
   If a line is missing, add it exactly as written.

**Validate:** `grep -n "Frontend: ERB views" .opencode/docs/architecture.md`

**Expect:** one line prints and it ends with `| built |`.

**If it fails:** stop and report; the architecture file did not come from this
project's `init-context` run.

### Step 13 — Full pipeline

**Covers:** AC1, AC6
**Files:**
- none

**Do:**
1. Run `bin/ci` from the project root.
2. Read every step's summary line.

**Validate:** `bin/ci`

**Expect:** exit 0 and every step passed: `Setup`, `Style: Ruby`,
`Security: Gem audit`, `Security: Yarn vulnerability audit`,
`Security: Brakeman code analysis`, `Tests: Rails`, `Tests: Seeds`.

**If it fails:** fix the failing step in the step of this doc that produced
it, then run `bin/ci` again. Do not edit `config/ci.rb` to skip a step.

## 5. Final validation

Run every check in order after the last step. All must pass. Paste the
summary line of each.

| # | Command | Expect |
| --- | --- | --- |
| 1 | `bin/rubocop` | exit 0, `no offenses detected` |
| 2 | `yarn build:css` | exit 0, `app/assets/builds/application.css` rewritten |
| 3 | `bin/rails test` | exit 0, `1 runs, 2 assertions, 0 failures, 0 errors` |
| 4 | `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error` | exit 0 |
| 5 | `bin/ci` | exit 0, every step passed |
| 6 | `grep -rn "class Product" app/models/` | prints no lines (scaffold stopped at 000) |
| 7 | `grep -rn "class Alert" app/models/` | prints no lines (scaffold stopped at 000) |

Checks 6 and 7 hold on the tree this doc produces. On the current checkout
they print lines, because 001–005 are already built; that is expected and is
not a failure of this doc.

Acceptance criteria. Each one must be proven by a check that passed. Same
mapping as the product doc §3, with the exact commands.

| AC | Proven by | Command | Expect |
| --- | --- | --- | --- |
| AC1 | bundle install, app boots, setup is idempotent | `bundle check && bin/rails runner "puts Rails.version" && bin/setup --skip-server` | `The Gemfile's dependencies are satisfied`, `8.1.4.1`, exit 0 |
| AC2 | `RootTest#test_GET_/ renders_the_home_page` | `bin/rails test test/integration/root_test.rb` | `1 runs, 2 assertions, 0 failures, 0 errors` |
| AC3 | importmap entrypoint resolves, no bundled JS artifact | `bin/importmap json && test ! -f app/assets/builds/application.js` | JSON includes `"application"`, exit 0 |
| AC4 | built CSS carries the theme tokens | `grep -c -- "--color-accent" app/assets/builds/application.css` | prints `1` or more |
| AC5 | nojx smoke call | `node_modules/.bin/nojx https://example.com --scrape '{"title":{"css":"h1","type":"value","value":"text"}}'` | exit 0, one JSON object whose `title` is `Example Domain` |
| AC6 | full pipeline is green | `bin/ci` | exit 0, every step passed |
| AC7 | the four Ruby pins agree | `grep -n "4.0.10" .ruby-version Gemfile mise.toml Dockerfile` | four lines, one per file |

The product doc's AC3 names `yarn build` and `app/assets/builds/application.js`
because it was written for the esbuild frontend. The ERB frontend replaced that
build on 2026-12-04 (product doc D9 and D10 record the earlier toolchain
changes). This doc proves the equivalent observable result: the importmap
entrypoint resolves and no JS artifact is produced.
