# Build: 008 — MCP shopping agent access

**Product doc:** `.opencode/docs/features/008-mcp-shopping-agent.md`
**Planned:** 2026-12-15 at commit a173eb7
**Steps:** 5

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

Give the operator's external shopping agent an MCP endpoint at `POST /mcp`
so it can list tracked items, show one item, read alerts, and trigger a
fresh recheck whose validation state (`eligible`) gates any purchase the
agent makes outside Dip. Hand-rolled in the Machina pattern, no gem, no
auth, no schema change, no web UI change.

### 2.2 Read before step 1

- `app/controllers/alerts_controller.rb` — the nearest thin controller:
  contract-comment style, one action, all logic delegated. Note line 7:
  the web alerts page marks alerts read on view; MCP must never do that.
- `app/controllers/application_controller.rb` — read to confirm what
  `McpController` must NOT inherit: `allow_browser`, pagy, and the layout
  helpers belong to browser pages, not to an API controller.
- `app/models/product.rb` — methods the payload and recheck rely on:
  `store_url` (line 79), `current_observation` (87), `current_price_cents`
  (93), `price_change_cents` (99), `pending?` (111), `target_hit_by?`
  (193), `has_unread_alert?` (201). Contract-comment style to copy.
- `app/models/alert.rb` — `unread` and `ordered` scopes;
  `Alert.mark_viewed!` is web-only and is never called by this build.
- `app/models/price_observation.rb` — `chronological` scope and
  `record_reading` (the 006 run rule a repeated recheck rides on).
- `app/services/prices/recheck.rb` — the exact contract the recheck tool
  consumes: returns the observation on success, nil on scrape/parse
  failure; creates at most one unread alert; broadcasts after every check.
  Lines 43–54 are the failure branches the tool reports as `check_failed`.
- `app/services/nojx/client.rb` — failure contract (nil on unreachable,
  non-2xx, non-JSON) and timeouts (open 5s at line 7, read 60s at line 8).
- `config/routes.rb` — insertion point after `resources :alerts` (line 15);
  note the `mount SolidErrors::Engine` precedent at lines 17–19 (this
  feature routes a controller instead of mounting anything).
- `test/services/prices/recheck_test.rb` — transport swap pattern (setup
  sets `Nojx::Client.transport`, teardown resets it to nil), `with_fake_price`
  usage, and target-alert assertions to mirror.
- `test/test_helper.rb` — `fixtures :all` runs in every test (line 11):
  whole-table assertions must filter to the test's own records, the 007 D2
  lesson recorded in `007-sort-products.md` §8.
- `test/integration/alerts_test.rb` — integration style and the
  `Alert.delete_all` empty-state pattern (line 51) the empty-list tests copy.
- `.opencode/docs/features/008-mcp-shopping-agent.md` §2.7 — the HTTP
  contract (methods, error table, statuses) this build implements.

### 2.3 Commands

Copied from `architecture.md` §2, the lines this build uses:

| Purpose | Command | Pass |
| --- | --- | --- |
| Run one test file | `bin/rails test test/models/mcp/tools_test.rb` | exit 0, all tests in the file pass |
| Run one test file | `bin/rails test test/integration/mcp_test.rb` | exit 0, all tests in the file pass |
| Run all tests | `bin/rails test` | exit 0, "0 failures, 0 errors" |
| Lint | `bin/rubocop` | exit 0, no offenses |
| Build CSS | `yarn build:css` | exit 0 |
| Full pipeline | `bin/ci` | exit 0 |
| Runner one-liner | `bin/rails runner "<ruby>"` | exit 0, prints the stated output |

No migration command is used: this build adds no schema (§2.4 rule 9).

### 2.4 Conventions

1. **Controllers and tools stay thin; models and services own decisions.**
   `McpController` parses and renders only. Dispatch validates arguments
   only. Eligibility is `Product#target_hit_by?`; scraping, recording, and
   alert-raising stay inside `Prices::Recheck`. Tell: no price comparison,
   scrape, or alert logic exists under `app/models/mcp/` beyond calling
   those methods.
2. **Verbatim snippets must lint.** `rubocop-rails-omakase`, zero overrides.
   Array literals use spaces inside the brackets (`[ :a, :b ]`); `%w[...]`
   literals use no spaces; no trailing comma after the last item of a hash
   or array literal; no line reaches 120 characters. Write every code block
   below exactly as given.
3. **Money is integer minor units plus a currency. Never floats.** Every
   price in every payload is a `*_cents` integer or null beside a currency
   string. Times render with `utc.iso8601` or null.
4. **Fixture globals.** `fixtures :all` loads 10 products and 3 alerts into
   every test. List assertions filter to the test's own record ids or assert
   a property of every returned row; the two empty-list tests clear the
   table inside the test first (rolled back afterwards).
5. **External systems are stubbed through the existing seam.** Recheck
   tests set `Nojx::Client.transport = FakeNojxTransport.new` in setup and
   `Nojx::Client.transport = nil` in teardown. No test reaches a real nojx
   service or the network.
6. **No accounts, no tokens, no user scoping.** Tools query `Product` and
   `Alert` directly. Do not add an Authorization check, a session read, a
   `current_user`, or a user column anywhere in this build.
7. **Explicit payload fields only.** Payloads name the fields in §4 step
   code one by one. Never call `as_json`, `to_json` on a record, or
   `attributes` in MCP code, and never return raw scraped page content —
   the payload whitelist is the whole surface.
8. **The web mark-read path stays web-only.** Nothing under
   `app/models/mcp/` or `app/controllers/mcp_controller.rb` calls
   `Alert.mark_viewed!` or assigns `read_at`. Check: §5 row 4's grep prints
   nothing.
9. **No schema, gem, env, or schedule change.** `Gemfile`, `Gemfile.lock`,
   `db/migrate`, `config/recurring.yml`, and `.env` are untouched by every
   step. Check: §5 row 5's `git diff --stat` prints nothing for those paths.
10. **Repeated recheck is safe by construction.** Each call runs
    `Prices::Recheck` once; a repeated price collapses into the existing
    run (006) and a standing unread alert blocks a duplicate alert. Do not
    add locking, dedup tables, or a job.

## 3. Preconditions

Check these before step 1. If one fails, stop and report. Do not fix it.

| Check | Command | Expect |
| --- | --- | --- |
| Working tree | `git status --short` | empty, or exactly the two 008 doc paths (`.opencode/docs/features/008-mcp-shopping-agent.md`, `.opencode/docs/builds/008-mcp-shopping-agent.md`) |
| Base is green | `bin/rails test` | exit 0, "0 failures, 0 errors" |
| No MCP code yet | `ls app/controllers/mcp_controller.rb app/models/mcp` | exits non-zero, "No such file or directory" for both paths |
| Recheck contract present | `grep -n "def call" app/services/prices/recheck.rb` | prints line 41 (`def call`) |

## 4. Steps

### Step 1 — Tool definitions, error type, product payload

**Covers:** setup (definitions feed AC1, AC2, AC8)
**Files:**
- create `app/models/mcp/tool_definitions.rb`
- create `app/models/mcp/tool_error.rb`
- create `app/models/mcp/product_payload.rb`

**Do:**
1. Create `app/models/mcp/tool_definitions.rb` with exactly this content:

```ruby
module Mcp
  module ToolDefinitions
    SERVER_INFO = { name: "dip", title: "Dip", version: "1.0.0" }.freeze

    INSTRUCTIONS = "Dip tracks amazon.com.mx prices. Use list_products, " \
      "show_product, and list_alerts to find candidates. Before buying, " \
      "call recheck_product and buy only when eligible is true. Prices are " \
      "integer minor units (cents) with a currency; times are ISO 8601 UTC."

    DEFINITIONS = [
      {
        name: "list_products",
        title: "List products",
        description: "List tracked products with current price, target price, and status.",
        inputSchema: {
          type: "object",
          properties: {
            status: { type: "string", enum: %w[active paused] }
          },
          additionalProperties: false
        },
        annotations: { readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false }
      },
      {
        name: "show_product",
        title: "Show product",
        description: "Show one tracked product with its store URL, last check, and recent prices.",
        inputSchema: {
          type: "object",
          properties: {
            product_id: { type: "integer", minimum: 1 }
          },
          required: [ :product_id ],
          additionalProperties: false
        },
        annotations: { readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false }
      },
      {
        name: "list_alerts",
        title: "List alerts",
        description: "List target-price alerts, newest first. Reading alerts never marks them read.",
        inputSchema: {
          type: "object",
          properties: {
            unread_only: { type: "boolean" },
            limit: { type: "integer", minimum: 1, maximum: 50 }
          },
          additionalProperties: false
        },
        annotations: { readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false }
      },
      {
        name: "recheck_product",
        title: "Recheck product before buying",
        description: "Scrape one product now and report whether its fresh price meets its target.",
        inputSchema: {
          type: "object",
          properties: {
            product_id: { type: "integer", minimum: 1 }
          },
          required: [ :product_id ],
          additionalProperties: false
        },
        annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: true }
      }
    ].freeze
  end
end
```

2. Create `app/models/mcp/tool_error.rb` with exactly this content:

```ruby
module Mcp
  # Raised for caller mistakes a tool can report as a tool error (isError):
  # unknown tool or product, invalid arguments. The controller rescues it
  # per call; it never escapes as a 500.
  class ToolError < StandardError
  end
end
```

3. Create `app/models/mcp/product_payload.rb` with exactly this content:

```ruby
module Mcp
  # The one place product fields are named for MCP responses. Every value
  # is plain JSON data: integer cents plus a currency string, ISO-8601 UTC
  # strings or nil. Readers (list, show, recheck) share these fields.
  module ProductPayload
    # Contract: the shared product fields for list/show/recheck payloads.
    # Raises nothing.
    def self.product_fields(product)
      {
        id: product.id,
        title: product.title,
        store_url: product.store_url,
        image_url: product.image_url,
        status: product.status,
        current_price_cents: product.current_price_cents,
        current_currency: product.current_observation&.currency,
        target_price_cents: product.target_price_cents,
        target_currency: product.target_currency,
        price_change_cents: product.price_change_cents,
        target_hit_current: product.target_hit_by?(product.current_price_cents),
        pending: product.pending?,
        unread_alerts_count: product.alerts.unread.count,
        last_checked_at: iso8601(product.last_checked_at),
        last_scrape_failed_at: iso8601(product.last_scrape_failed_at),
        last_scrape_error: product.last_scrape_error
      }
    end

    # Contract: one stored reading as { price_cents:, currency:,
    # observed_at: } with observed_at in ISO-8601 UTC. Raises nothing.
    def self.observation_fields(observation)
      {
        price_cents: observation.price_cents,
        currency: observation.currency,
        observed_at: iso8601(observation.observed_at)
      }
    end

    # Contract: the UTC ISO-8601 string for a time, or nil when time is nil.
    # Raises nothing.
    def self.iso8601(time)
      time&.utc&.iso8601
    end
  end
end
```

**Validate:** `bin/rails runner "puts Mcp::ToolDefinitions::DEFINITIONS.map { |d| d[:name] }.join(",")"`

**Expect:** exit 0; output prints exactly `list_products,show_product,list_alerts,recheck_product`.

**If it fails:** a `NameError` for `Mcp::ToolDefinitions` means a file path or
module nesting differs from Do items 1–3 — check the three paths and that
each file opens `module Mcp`. A wrong order means `DEFINITIONS` was edited;
restore the order in Do item 1.

### Step 2 — Tool modules (products, alerts, rechecks)

**Covers:** AC2, AC3, AC4, AC5, AC6 (tool layer)
**Files:**
- create `app/models/mcp/tools/products.rb`
- create `app/models/mcp/tools/alerts.rb`
- create `app/models/mcp/tools/rechecks.rb`

**Do:**
1. Create `app/models/mcp/tools/products.rb` with exactly this content:

```ruby
module Mcp
  module Tools
    module Products
      # Contract: { products: [...] } with every product, id ascending,
      # narrowed to one status when status is given ("active"/"paused" —
      # dispatch has already validated the value). Raises nothing.
      def self.list_products(status: nil)
        scope = Product.order(id: :asc)
        scope = scope.where(status: status) if status

        { products: scope.map { |product| Mcp::ProductPayload.product_fields(product) } }
      end

      # Contract: the product fields plus recent_observations (the last 20
      # readings, oldest first) for product_id. Raises Mcp::ToolError when
      # no product has that id.
      def self.show_product(product_id:)
        product = Mcp::Tools.find_product!(product_id)
        fields = Mcp::ProductPayload.product_fields(product)
        recent = product.price_observations.chronological.last(20)
        fields[:recent_observations] = recent.map { |o| Mcp::ProductPayload.observation_fields(o) }
        fields
      end
    end
  end
end
```

2. Create `app/models/mcp/tools/alerts.rb` with exactly this content:

```ruby
module Mcp
  module Tools
    module Alerts
      # Contract: { alerts: [...] } newest first, at most limit entries
      # (dispatch has already validated 1..50), unread only when
      # unread_only is true. Reading never assigns read_at.
      def self.list_alerts(unread_only: false, limit: 50)
        scope = Alert.ordered.includes(:product)
        scope = scope.unread if unread_only

        {
          alerts: scope.limit(limit).map do |alert|
            {
              id: alert.id,
              product_id: alert.product_id,
              product_title: alert.product.title,
              price_cents: alert.price_cents,
              currency: alert.currency,
              target_cents: alert.target_cents,
              unread: alert.read_at.nil?,
              read_at: Mcp::ProductPayload.iso8601(alert.read_at),
              created_at: Mcp::ProductPayload.iso8601(alert.created_at)
            }
          end
        }
      end
    end
  end
end
```

3. Create `app/models/mcp/tools/rechecks.rb` with exactly this content:

```ruby
module Mcp
  module Tools
    module Rechecks
      # Contract: the validation-state Hash for one product: fresh price
      # fields appear only when this call's scrape succeeded; eligible is
      # true only when reason is "target_met". A paused product is not
      # scraped. Raises Mcp::ToolError when the id is unknown.
      def self.recheck_product(product_id:)
        product = Mcp::Tools.find_product!(product_id)
        return validation(product: product, reason: "paused") if product.status == "paused"

        observation = Prices::Recheck.call(product: product)
        return validation(product: product, reason: "check_failed") if observation.nil?

        validation(product: product, reason: eligibility_reason(product, observation), observation: observation)
      end

      # Contract: the reason string for a successful scrape — "no_target"
      # when the product has no target, "target_met" when the fresh price
      # is at or below target, else "above_target". Raises nothing.
      def self.eligibility_reason(product, observation)
        return "no_target" if product.target_price_cents.nil?

        product.target_hit_by?(observation.price_cents) ? "target_met" : "above_target"
      end

      # Contract: the validation Hash with null fresh fields while
      # observation is nil. checked_at and last_scrape_error read the
      # product as this call left it. Raises nothing.
      def self.validation(product:, reason:, observation: nil)
        {
          product_id: product.id,
          check_succeeded: !observation.nil?,
          eligible: reason == "target_met",
          reason: reason,
          fresh_price_cents: observation&.price_cents,
          fresh_currency: observation&.currency,
          fresh_observed_at: observation ? Mcp::ProductPayload.iso8601(observation.observed_at) : nil,
          target_price_cents: product.target_price_cents,
          target_currency: product.target_currency,
          checked_at: Mcp::ProductPayload.iso8601(product.last_checked_at),
          last_scrape_error: product.last_scrape_error,
          store_url: product.store_url
        }
      end
    end
  end
end
```

**Validate:** `bin/rails runner "p Mcp::Tools::Alerts.list_alerts.keys"`

**Expect:** exit 0; output prints exactly `[:alerts]`.

**If it fails:** a `NameError` naming `Mcp::Tools::Alerts` means a path or
nesting differs — check the three paths and the triple nesting. A
`NameError` naming `Mcp::Tools` from `products.rb` or `rechecks.rb` is
expected at this step only when a constant is referenced at load time; the
validate command touches `Alerts` only, so that failure means a file was
edited beyond the given content — restore it.

### Step 3 — Dispatch, with its tests written first

**Covers:** AC2, AC3, AC4, AC5, AC6, AC8 (dispatch layer)
**Files:**
- create `test/models/mcp/tools_test.rb`
- create `app/models/mcp/tools.rb`

**Do:**
1. Create `test/models/mcp/tools_test.rb` with exactly this content:

```ruby
require "test_helper"

class Mcp::ToolsTest < ActiveSupport::TestCase
  setup do
    @transport = FakeNojxTransport.new
    Nojx::Client.transport = @transport
  end

  teardown do
    Nojx::Client.transport = nil
  end

  test "list_products returns own products with price and target fields" do
    product = tracked_product("B0MCP001", cents: 150_000, target_cents: 100_000)

    found = call_tool("list_products")[:products].find { |p| p[:id] == product.id }

    assert_not_nil found
    assert_equal "B0MCP001", found[:title]
    assert_equal "https://www.amazon.com.mx/dp/B0MCP001", found[:store_url]
    assert_equal "active", found[:status]
    assert_equal 150_000, found[:current_price_cents]
    assert_equal "MXN", found[:current_currency]
    assert_equal 100_000, found[:target_price_cents]
    assert_equal false, found[:target_hit_current]
    assert_equal 0, found[:unread_alerts_count]
  end

  test "list_products with a status filter returns only that status" do
    active = tracked_product("B0MCP002", cents: 150_000)
    paused = tracked_product("B0MCP003", cents: 150_000, status: "paused")

    products = call_tool("list_products", { status: "paused" })[:products]

    assert products.all? { |p| p[:status] == "paused" }
    assert_includes products.map { |p| p[:id] }, paused.id
    assert_not_includes products.map { |p| p[:id] }, active.id
  end

  test "list_products returns an empty list when no products exist" do
    Product.destroy_all

    assert_equal({ products: [] }, call_tool("list_products"))
  end

  test "show_product returns recent observations oldest first capped at 20" do
    product = tracked_product("B0MCP004")
    25.times do |i|
      product.price_observations.create!(
        price_cents: 100_000 + i, currency: "MXN", observed_at: Time.utc(2026, 12, 1, 10) + i.hours
      )
    end

    fields = call_tool("show_product", { product_id: product.id })
    recent = fields[:recent_observations]

    assert_equal product.id, fields[:id]
    assert_equal 20, recent.size
    assert_equal 100_005, recent.first[:price_cents]
    assert_equal 100_024, recent.last[:price_cents]
    assert_equal "2026-12-01T15:00:00Z", recent.first[:observed_at]
  end

  test "show_product with an unknown id is a tool error" do
    error = assert_raises(Mcp::ToolError) { call_tool("show_product", { product_id: 999_999_999 }) }

    assert_match(/Product not found: 999999999/, error.message)
  end

  test "recheck_product with an unknown id is a tool error" do
    error = assert_raises(Mcp::ToolError) { call_tool("recheck_product", { product_id: 999_999_999 }) }

    assert_match(/Product not found: 999999999/, error.message)
  end

  test "dispatch rejects a missing required argument" do
    error = assert_raises(Mcp::ToolError) { call_tool("show_product") }

    assert_match(/Missing required argument: product_id/, error.message)
  end

  test "dispatch rejects an argument of the wrong type" do
    error = assert_raises(Mcp::ToolError) { call_tool("show_product", { product_id: "1" }) }

    assert_match(/Invalid argument: product_id must be an integer/, error.message)
  end

  test "dispatch rejects an unknown argument" do
    error = assert_raises(Mcp::ToolError) { call_tool("list_products", { bogus: 1 }) }

    assert_match(/Unknown argument: bogus/, error.message)
  end

  test "dispatch rejects a status outside the enum" do
    error = assert_raises(Mcp::ToolError) { call_tool("list_products", { status: "bogus" }) }

    assert_match(/Invalid argument: status must be one of active, paused/, error.message)
  end

  test "list_alerts with unread_only returns only unread alerts and marks nothing read" do
    product = tracked_product("B0MCP005", target_cents: 200_000)
    unread = product.alerts.create!(price_cents: 150_000, currency: "MXN", target_cents: 200_000)
    product.alerts.create!(price_cents: 140_000, currency: "MXN", target_cents: 200_000, read_at: Time.current.utc)

    alerts = call_tool("list_alerts", { unread_only: true })[:alerts].select { |a| a[:product_id] == product.id }

    assert_equal [ unread.id ], alerts.map { |a| a[:id] }
    assert_equal true, alerts.first[:unread]
    assert_equal 200_000, alerts.first[:target_cents]
    assert_nil unread.reload.read_at
  end

  test "list_alerts returns an empty list when no alerts exist" do
    Alert.delete_all

    assert_equal({ alerts: [] }, call_tool("list_alerts"))
  end

  test "dispatch rejects a limit above the maximum" do
    error = assert_raises(Mcp::ToolError) { call_tool("list_alerts", { limit: 51 }) }

    assert_match(/Invalid argument: limit is too large/, error.message)
  end

  test "dispatch rejects an unknown tool" do
    error = assert_raises(Mcp::ToolError) { call_tool("nope") }

    assert_match(/Unknown tool: nope/, error.message)
  end

  test "recheck_product on a paused product does not scrape" do
    product = tracked_product("B0MCP006", cents: 150_000, target_cents: 200_000, status: "paused")

    result = call_tool("recheck_product", { product_id: product.id })

    assert_empty @transport.requests
    assert_equal false, result[:check_succeeded]
    assert_equal false, result[:eligible]
    assert_equal "paused", result[:reason]
    assert_nil result[:fresh_price_cents]
    assert_nil result[:fresh_observed_at]
  end

  test "recheck_product returns eligible at exactly the target price" do
    product = tracked_product("B0MCP007", target_cents: 123_456)

    result = call_tool("recheck_product", { product_id: product.id })

    assert_equal true, result[:check_succeeded]
    assert_equal true, result[:eligible]
    assert_equal "target_met", result[:reason]
    assert_equal 123_456, result[:fresh_price_cents]
    assert_equal "MXN", result[:fresh_currency]
    assert result[:fresh_observed_at].present?
    assert result[:checked_at].present?
    assert_nil result[:last_scrape_error]
  end

  test "recheck_product returns not eligible above the target" do
    product = tracked_product("B0MCP008", target_cents: 100_000)

    result = call_tool("recheck_product", { product_id: product.id })

    assert_equal true, result[:check_succeeded]
    assert_equal false, result[:eligible]
    assert_equal "above_target", result[:reason]
    assert_equal 123_456, result[:fresh_price_cents]
  end

  test "recheck_product returns not eligible with no target" do
    product = tracked_product("B0MCP009")

    result = call_tool("recheck_product", { product_id: product.id })

    assert_equal true, result[:check_succeeded]
    assert_equal false, result[:eligible]
    assert_equal "no_target", result[:reason]
    assert_nil result[:target_price_cents]
  end

  test "recheck_product reports check_failed and no fresh price when the scrape fails" do
    product = tracked_product("B0FAILMCP1", cents: 150_000, target_cents: 200_000)

    result = call_tool("recheck_product", { product_id: product.id })

    assert_equal false, result[:check_succeeded]
    assert_equal false, result[:eligible]
    assert_equal "check_failed", result[:reason]
    assert_nil result[:fresh_price_cents]
    assert_nil result[:fresh_currency]
    assert_nil result[:fresh_observed_at]
    assert_equal 150_000, product.reload.current_price_cents
    assert_match(/Scrape failed/, result[:last_scrape_error])
  end

  private

  def call_tool(name, arguments = {})
    Mcp::Tools.call(name: name, arguments: arguments)
  end

  def tracked_product(code, cents: nil, target_cents: nil, status: "active")
    product = Product.create!(
      title: code, source_url: "https://www.amazon.com.mx/dp/#{code}",
      status: status, target_price_cents: target_cents
    )
    if cents
      product.price_observations.create!(price_cents: cents, currency: "MXN", observed_at: Time.current.utc)
    end
    product
  end
end
```

**Red check:** after Do item 1 (the test file) and before Do item 2, run
`bin/rails test test/models/mcp/tools_test.rb`; the file fails to load its
calls with `NameError: uninitialized constant Mcp::Tools` (or
`NoMethodError` on the missing dispatch), and no test passes. If the file
passes before Do item 2, stop and report.

2. Create `app/models/mcp/tools.rb` with exactly this content:

```ruby
module Mcp
  module Tools
    # Contract: validates arguments against the named tool's inputSchema
    # and returns the tool's payload Hash. Raises Mcp::ToolError for an
    # unknown tool and for every argument problem (unknown key, missing
    # required key, wrong type, enum/minimum/maximum violation).
    def self.call(name:, arguments:)
      definition = Mcp::ToolDefinitions::DEFINITIONS.find { |d| d[:name] == name }
      raise Mcp::ToolError, "Unknown tool: #{name}" if definition.nil?

      arguments = arguments.transform_keys(&:to_sym)
      validate!(definition, arguments)
      dispatch(name, arguments)
    end

    # Contract: the product with this id, observations and alerts loaded;
    # raises Mcp::ToolError ("Product not found: <id>") when none exists.
    def self.find_product!(id)
      product = Product.includes(:price_observations, :alerts).find_by(id: id)
      raise Mcp::ToolError, "Product not found: #{id}" if product.nil?

      product
    end

    # Contract: raises Mcp::ToolError on the first argument problem found;
    # returns true when every argument matches the schema. Raises nothing
    # for a valid set.
    def self.validate!(definition, arguments)
      schema = definition[:inputSchema]
      properties = schema[:properties] || {}
      unknown = arguments.keys - properties.keys
      raise Mcp::ToolError, "Unknown argument: #{unknown.first}" if unknown.any?

      Array(schema[:required]).each do |key|
        unless arguments.key?(key)
          raise Mcp::ToolError, "Missing required argument: #{key}"
        end
      end

      arguments.each do |key, value|
        validate_value!(key, value, properties.fetch(key))
      end
      true
    end

    # Contract: raises Mcp::ToolError when value breaks its property
    # schema (type, enum, minimum, maximum); returns true otherwise.
    def self.validate_value!(key, value, schema)
      case schema[:type]
      when "string"
        raise Mcp::ToolError, "Invalid argument: #{key} must be a string" unless value.is_a?(String)
      when "integer"
        raise Mcp::ToolError, "Invalid argument: #{key} must be an integer" unless value.is_a?(Integer)
      when "boolean"
        unless [ true, false ].include?(value)
          raise Mcp::ToolError, "Invalid argument: #{key} must be a boolean"
        end
      end

      if schema.key?(:enum) && !schema[:enum].include?(value)
        raise Mcp::ToolError, "Invalid argument: #{key} must be one of #{schema[:enum].join(", ")}"
      end
      if schema.key?(:minimum) && value.is_a?(Numeric) && value < schema[:minimum]
        raise Mcp::ToolError, "Invalid argument: #{key} is too small"
      end
      if schema.key?(:maximum) && value.is_a?(Numeric) && value > schema[:maximum]
        raise Mcp::ToolError, "Invalid argument: #{key} is too large"
      end
      true
    end

    # Contract: runs the named tool with symbol-keyed keyword arguments and
    # returns its payload Hash. The name is validated by call, so the else
    # branch is unreachable and raises Mcp::ToolError to say so.
    def self.dispatch(name, arguments)
      args = arguments.transform_keys(&:to_sym)
      case name
      when "list_products" then Mcp::Tools::Products.list_products(**args)
      when "show_product" then Mcp::Tools::Products.show_product(**args)
      when "list_alerts" then Mcp::Tools::Alerts.list_alerts(**args)
      when "recheck_product" then Mcp::Tools::Rechecks.recheck_product(**args)
      else raise Mcp::ToolError, "Unknown tool: #{name}"
      end
    end
  end
end
```

**Validate:** `bin/rails test test/models/mcp/tools_test.rb`

**Expect:** exit 0; the summary line reads "0 failures, 0 errors" and all
19 tests pass.

**If it fails:** a `Mcp::ToolError` escaping a happy-path test means
validation stopped a valid call — compare the failing test's arguments with
the definition in Step 1. A wrong-order or count failure in the
recent-observations test means `chronological.last(20)` changed; restore
Step 2's `show_product` verbatim. A failure in a recheck test naming
`Nojx::Client` means the setup swap was edited; restore Do item 1's setup
and teardown verbatim.

### Step 4 — Controller and routes, with integration tests first

**Covers:** AC1, AC2, AC3, AC5, AC6, AC7, AC8 (HTTP layer)
**Files:**
- create `test/integration/mcp_test.rb`
- create `app/controllers/mcp_controller.rb`
- edit `config/routes.rb` — add the three `/mcp` routes after `resources :alerts`

**Do:**
1. Create `test/integration/mcp_test.rb` with exactly this content:

```ruby
require "test_helper"

class McpTest < ActionDispatch::IntegrationTest
  setup do
    @transport = FakeNojxTransport.new
    Nojx::Client.transport = @transport
  end

  teardown do
    Nojx::Client.transport = nil
  end

  test "server/discover answers the modern discovery result" do
    mcp_post({ jsonrpc: "2.0", id: 1, method: "server/discover" })

    assert_response :success
    body = JSON.parse(response.body)
    assert_equal 1, body["id"]
    result = body["result"]
    assert_equal [ "2026-07-28" ], result["supportedVersions"]
    assert_equal false, result["capabilities"]["tools"]["listChanged"]
    assert_equal 0, result["ttlMs"]
    assert_equal "private", result["cacheScope"]
    assert_equal "complete", result["resultType"]
    server_info = result["_meta"]["io.modelcontextprotocol/serverInfo"]
    assert_equal "dip", server_info["name"]
    assert_equal "1.0.0", server_info["version"]
    assert_match(/recheck_product/, result["instructions"])
  end

  test "initialize answers the handshake result without a session" do
    mcp_post({
      jsonrpc: "2.0", id: 1, method: "initialize",
      params: {
        protocolVersion: "2025-06-18", capabilities: {},
        clientInfo: { name: "test", version: "1.0" }
      }
    })

    assert_response :success
    result = JSON.parse(response.body)["result"]
    assert_equal "2025-06-18", result["protocolVersion"]
    assert_equal false, result["capabilities"]["tools"]["listChanged"]
    assert_equal "Dip", result["serverInfo"]["title"]
    assert_equal "1.0.0", result["serverInfo"]["version"]
    assert_nil response.headers["Mcp-Session-Id"]
  end

  test "notifications/initialized is accepted with no response body" do
    mcp_post({ jsonrpc: "2.0", method: "notifications/initialized" })

    assert_response :accepted
    assert response.body.blank?
  end

  test "tools/list advertises exactly the four tools in both lifecycles" do
    modern = tools_list_names({
      jsonrpc: "2.0", id: 2, method: "tools/list",
      params: { _meta: { "io.modelcontextprotocol/protocolVersion" => "2026-07-28" } }
    })
    handshake = tools_list_names({ jsonrpc: "2.0", id: 3, method: "tools/list", params: {} })

    assert_equal %w[list_products show_product list_alerts recheck_product], modern
    assert_equal modern, handshake
  end

  test "ping answers an empty result" do
    mcp_post({ jsonrpc: "2.0", id: 4, method: "ping" })

    assert_response :success
    assert_equal({}, JSON.parse(response.body)["result"])
  end

  test "POST /mcp needs no sign-in token or cookie" do
    mcp_post({ jsonrpc: "2.0", id: 5, method: "server/discover" })

    assert_response :success
    assert_equal "dip", JSON.parse(response.body)["result"]["_meta"]["io.modelcontextprotocol/serverInfo"]["name"]
  end

  test "tools/call list_products returns products through HTTP" do
    product = Product.create!(
      title: "B0MCPHTTP1", source_url: "https://www.amazon.com.mx/dp/B0MCPHTTP1",
      target_price_cents: 200_000
    )
    product.price_observations.create!(price_cents: 150_000, currency: "MXN", observed_at: Time.current.utc)

    result = tools_call("list_products", {})

    assert_equal false, result["isError"]
    found = result["structuredContent"]["products"].find { |p| p["id"] == product.id }
    assert_not_nil found
    assert_equal 150_000, found["current_price_cents"]
    assert_equal 200_000, found["target_price_cents"]
    assert_equal JSON.parse(result["content"].first["text"]), result["structuredContent"]
  end

  test "tools/call show_product with an unknown id is a tool error" do
    result = tools_call("show_product", { product_id: 999_999_999 })

    assert_response :success
    assert_equal true, result["isError"]
    assert_match(/Product not found: 999999999/, result["content"].first["text"])
  end

  test "tools/call with a missing required argument is a tool error" do
    result = tools_call("show_product", {})

    assert_equal true, result["isError"]
    assert_match(/Missing required argument: product_id/, result["content"].first["text"])
  end

  test "an unknown method is JSON-RPC error -32601" do
    mcp_post({ jsonrpc: "2.0", id: 6, method: "bogus/method" })

    assert_response :success
    assert_equal(-32601, JSON.parse(response.body)["error"]["code"])
  end

  test "a malformed JSON body is JSON-RPC error -32700 over HTTP 400" do
    post "/mcp", params: "{not json", headers: { "CONTENT_TYPE" => "application/json" }

    assert_response :bad_request
    body = JSON.parse(response.body)
    assert_equal(-32700, body["error"]["code"])
    assert_nil body["id"]
  end

  test "a body without a method is JSON-RPC error -32600 over HTTP 400" do
    mcp_post({ jsonrpc: "2.0", id: 7 })

    assert_response :bad_request
    body = JSON.parse(response.body)
    assert_equal(-32600, body["error"]["code"])
    assert_equal 7, body["id"]
  end

  test "a mismatched Mcp-Method header is JSON-RPC error -32602" do
    mcp_post({ jsonrpc: "2.0", id: 8, method: "server/discover" }, { "Mcp-Method" => "tools/list" })

    assert_response :success
    assert_equal(-32602, JSON.parse(response.body)["error"]["code"])
  end

  test "an unsupported modern protocol version is JSON-RPC error -32602" do
    mcp_post({
      jsonrpc: "2.0", id: 9, method: "tools/list",
      params: { _meta: { "io.modelcontextprotocol/protocolVersion" => "1900-01-01" } }
    })

    assert_response :success
    assert_equal(-32602, JSON.parse(response.body)["error"]["code"])
  end

  test "GET and DELETE /mcp are 405" do
    get "/mcp"

    assert_response :method_not_allowed
    assert_equal(-32600, JSON.parse(response.body)["error"]["code"])

    delete "/mcp"

    assert_response :method_not_allowed
    assert_equal(-32600, JSON.parse(response.body)["error"]["code"])
  end

  test "a tools/call notification is accepted but not executed" do
    product = Product.create!(title: "B0MCPHTTP2", source_url: "https://www.amazon.com.mx/dp/B0MCPHTTP2")

    assert_no_difference -> { product.price_observations.count } do
      mcp_post({
        jsonrpc: "2.0", method: "tools/call",
        params: { name: "recheck_product", arguments: { product_id: product.id } }
      })
    end

    assert_response :accepted
  end

  test "tools/call recheck_product returns the validation state through HTTP" do
    product = Product.create!(
      title: "B0MCPHTTP3", source_url: "https://www.amazon.com.mx/dp/B0MCPHTTP3",
      target_price_cents: 123_456
    )

    result = tools_call("recheck_product", { product_id: product.id })

    assert_response :success
    state = result["structuredContent"]
    assert_equal true, state["eligible"]
    assert_equal "target_met", state["reason"]
    assert_equal 123_456, state["fresh_price_cents"]
    assert_equal "MXN", state["fresh_currency"]
  end

  private

  def mcp_post(payload, headers = {})
    post "/mcp", params: payload.to_json, headers: { "CONTENT_TYPE" => "application/json" }.merge(headers)
  end

  def tools_list_names(payload)
    mcp_post(payload)
    JSON.parse(response.body)["result"]["tools"].map { |t| t["name"] }
  end

  def tools_call(name, arguments)
    mcp_post({
      jsonrpc: "2.0", id: 10, method: "tools/call",
      params: { name: name, arguments: arguments }
    })
    JSON.parse(response.body)["result"]
  end
end
```

**Red check:** after Do item 1 (the test file) and before Do items 2–3, run
`bin/rails test test/integration/mcp_test.rb`; the file fails with a routing
error (`ActionController::RoutingError` for `POST /mcp`) or assertion
failures, and no test passes. If the file passes before Do items 2–3, stop
and report.

2. Create `app/controllers/mcp_controller.rb` with exactly this content:

```ruby
class McpController < ActionController::API
  SUPPORTED_PROTOCOL_VERSIONS = %w[2025-11-25 2025-06-18 2025-03-26 2024-11-05].freeze
  MODERN_PROTOCOL_VERSION = "2026-07-28"
  DEFAULT_PROTOCOL_VERSION = "2025-11-25"

  # Contract: one JSON-RPC 2.0 object per POST, answered in both MCP
  # lifecycles with no session state: modern requests (server/discover, or
  # any request whose _meta envelope is present) and handshake requests
  # (initialize, then list/call) are all stateless single exchanges.
  # Notifications (no id) get 202 and are never dispatched. There is no
  # failure page: malformed input gets the JSON-RPC errors of the product
  # doc section 2.7.
  def create
    payload = parse_body
    return if payload.nil?

    method = payload[:method]
    unless method.is_a?(String) && method.present?
      render_rpc_error(id: payload[:id], code: -32600,
        message: "Invalid Request: method is required", status: :bad_request)
      return
    end

    mismatch = header_mismatch(payload, method)
    if mismatch
      render_rpc_error(id: payload[:id], code: -32602, message: mismatch)
      return
    end

    unsupported = unsupported_version(payload)
    if unsupported
      render_rpc_error(id: payload[:id], code: -32602, message: unsupported)
      return
    end

    unless payload.key?(:id)
      head :accepted
      return
    end

    dispatch(payload, method)
  end

  # Contract: GET and DELETE /mcp always answer HTTP 405; MCP over HTTP is
  # POST-only for this endpoint.
  def method_not_allowed
    render_rpc_error(id: nil, code: -32600, message: "Method not allowed: use POST /mcp", status: :method_not_allowed)
  end

  private

  # Contract: the parsed body Hash with symbol keys, or nil after rendering
  # -32700 (unparseable JSON, HTTP 400) or -32600 (a JSON value that is not
  # an object, HTTP 400). Reads the raw body only; never touches params, so
  # a malformed body cannot raise a framework parse error page.
  def parse_body
    parsed = JSON.parse(request.raw_post.to_s, symbolize_names: true)
    return parsed if parsed.is_a?(Hash)

    render_rpc_error(id: nil, code: -32600,
      message: "Invalid Request: expected a JSON-RPC object", status: :bad_request)
    nil
  rescue JSON::ParserError
    render_rpc_error(id: nil, code: -32700, message: "Parse error", status: :bad_request)
    nil
  end

  # Contract: a mismatch message when a present Mcp-Method header differs
  # from the method, or a present Mcp-Name header differs from a tools/call
  # name; nil otherwise (absent headers always pass).
  def header_mismatch(payload, method)
    declared_method = request.headers["Mcp-Method"]
    if declared_method.present? && declared_method != method
      return "Mcp-Method header does not match method"
    end
    return nil unless method == "tools/call"

    declared_name = request.headers["Mcp-Name"]
    tool_name = payload[:params][:name] if payload[:params].is_a?(Hash)
    if declared_name.present? && declared_name != tool_name
      return "Mcp-Name header does not match tool name"
    end

    nil
  end

  # Contract: an unsupported-version message when the request carries a
  # modern _meta protocolVersion other than 2026-07-28; nil when it carries
  # none or the supported one.
  def unsupported_version(payload)
    return nil unless payload[:params].is_a?(Hash)

    meta = payload[:params][:_meta]
    return nil unless meta.is_a?(Hash)

    version = meta[:"io.modelcontextprotocol/protocolVersion"]
    return nil if version.nil? || version == MODERN_PROTOCOL_VERSION

    "Unsupported protocol version: #{version}"
  end

  # Contract: renders the result for one known method, or JSON-RPC -32601
  # for any other method. Returns void.
  def dispatch(payload, method)
    id = payload[:id]
    case method
    when "server/discover" then render_rpc_result(id, discovery_result)
    when "initialize" then render_rpc_result(id, initialize_result(payload))
    when "ping" then render_rpc_result(id, {})
    when "tools/list" then render_rpc_result(id, tools_result)
    when "tools/call" then call_tool(id, payload)
    else render_rpc_error(id: id, code: -32601, message: "Method not found: #{method}")
    end
  end

  # Contract: the 2026-07-28 discovery result of product doc section 2.7.
  def discovery_result
    info = Mcp::ToolDefinitions::SERVER_INFO
    {
      supportedVersions: [ MODERN_PROTOCOL_VERSION ],
      capabilities: { tools: { listChanged: false } },
      instructions: Mcp::ToolDefinitions::INSTRUCTIONS,
      _meta: { "io.modelcontextprotocol/serverInfo" => { name: info[:name], version: info[:version] } },
      ttlMs: 0,
      cacheScope: "private",
      resultType: "complete"
    }
  end

  # Contract: the handshake result; echoes the client's protocolVersion
  # when supported, else 2025-11-25. Sets no session header.
  def initialize_result(payload)
    params = payload[:params].is_a?(Hash) ? payload[:params] : {}
    requested = params[:protocolVersion]
    version = SUPPORTED_PROTOCOL_VERSIONS.include?(requested) ? requested : DEFAULT_PROTOCOL_VERSION
    {
      protocolVersion: version,
      capabilities: { tools: { listChanged: false } },
      serverInfo: Mcp::ToolDefinitions::SERVER_INFO,
      instructions: Mcp::ToolDefinitions::INSTRUCTIONS
    }
  end

  # Contract: { tools: DEFINITIONS } with no cursor (the list is static).
  def tools_result
    { tools: Mcp::ToolDefinitions::DEFINITIONS }
  end

  # Contract: runs one tool and renders its result. A missing/non-string
  # name or a non-object arguments value is JSON-RPC -32602; a
  # Mcp::ToolError becomes an isError tool result; any other error inside
  # the tool becomes JSON-RPC -32603 with no exception detail leaked.
  def call_tool(id, payload)
    params = payload[:params]
    unless params.is_a?(Hash) && params[:name].is_a?(String)
      render_rpc_error(id: id, code: -32602, message: "Invalid Params: tools/call requires params.name")
      return
    end

    arguments = params[:arguments] || {}
    unless arguments.is_a?(Hash)
      render_rpc_error(id: id, code: -32602, message: "Invalid Params: arguments must be an object")
      return
    end

    result = Mcp::Tools.call(name: params[:name], arguments: arguments)
    render_rpc_result(id, tool_success_result(result))
  rescue Mcp::ToolError => error
    render_rpc_result(id, { content: [ { type: "text", text: error.message } ], isError: true })
  rescue StandardError
    render_rpc_error(id: id, code: -32603, message: "Internal error")
  end

  # Contract: a successful tools/call result carrying the payload twice —
  # as JSON text for older clients and as structuredContent for strict
  # ones. Raises nothing.
  def tool_success_result(payload)
    {
      content: [ { type: "text", text: JSON.generate(payload) } ],
      structuredContent: payload,
      isError: false
    }
  end

  # Contract: renders { jsonrpc: "2.0", id:, result: } as JSON, HTTP 200.
  def render_rpc_result(id, result)
    render json: { jsonrpc: "2.0", id: id, result: result }
  end

  # Contract: renders a JSON-RPC error object; HTTP 200 unless status is
  # given (:bad_request for -32700/-32600 parse problems,
  # :method_not_allowed for GET/DELETE /mcp).
  def render_rpc_error(id:, code:, message:, status: :ok)
    render json: { jsonrpc: "2.0", id: id, error: { code: code, message: message } }, status: status
  end
end
```

3. In `config/routes.rb`, insert immediately after the
   `resources :alerts, only: [ :index ]` line:

```ruby
  post "/mcp" => "mcp#create"
  get "/mcp" => "mcp#method_not_allowed"
  delete "/mcp" => "mcp#method_not_allowed"
```

**Validate:** `bin/rails test test/integration/mcp_test.rb`

**Expect:** exit 0; the summary line reads "0 failures, 0 errors" and all
17 tests pass.

**If it fails:** a routing error means the three routes are missing or the
`mcp#create` action name differs — check Do item 3. A `-32700` test failure
with a framework HTML 400 means something read `params` before `parse_body`;
`create` must reach `parse_body` first and nothing else may touch `params`.
A `403` or redirect on any POST means the wrong base class was used;
`McpController` inherits `ActionController::API` exactly as written. A
tools/list mismatch means `DEFINITIONS` order changed; restore Step 1.

### Step 5 — Update the docs

**Covers:** docs
**Files:**
- edit `.opencode/docs/architecture.md`
- edit `.opencode/docs/features/README.md`

**Do:**
1. In `.opencode/docs/architecture.md`, after the last revision line
   (the 2026-12-04 Inertia revision), add this line:

```
Revised 2026-12-15: MCP endpoint added by 008 (`McpController` +
`app/models/mcp/` registry) — hand-rolled Machina-pattern JSON-RPC at
`POST /mcp`, both lifecycles stateless, no gem and no auth.
```

2. In the §1 status table, after the "Product list sorting" row, add:

```
| MCP shopping agent access (list/show products, read alerts, recheck before buying) | built |
```

3. In §2, after the **Auth:** bullet (the paragraph ending "must not be
   exposed to the public internet as-is."), add this bullet:

```
- **MCP endpoint:** hand-rolled Machina-pattern JSON-RPC at `POST /mcp`
  (`McpController` + `app/models/mcp/` registry) — no gem, no auth, no
  session. Both the 2026-07-28 sessionless lifecycle (`server/discover`,
  `tools/list`, `tools/call`) and the 2025-11-25 handshake lifecycle
  (`initialize`) are served statelessly. Tools: `list_products`,
  `show_product`, `list_alerts`, `recheck_product` (a synchronous recheck
  through `Prices::Recheck`; `eligible` gates buying).
```

4. In §3 Core, after the `Wishlists::ImportJob` entry (the last Core entry
   before the "Target domain" heading), add these entries:

```
- `McpController` — the MCP HTTP boundary: one JSON-RPC 2.0 object per
  `POST /mcp` (plus `GET`/`DELETE /mcp` → 405), stateless, no session,
  token, or forgery check (API controller, deliberately not
  `ApplicationController`). Parses the raw body itself so malformed JSON
  answers `-32700`, never a framework error page.
  `app/controllers/mcp_controller.rb` (built by 008).
- `Mcp::Tools` — MCP dispatch: validates `tools/call` arguments against
  the named definition's JSON Schema (unknown key, missing required,
  wrong type, enum/minimum/maximum all raise `Mcp::ToolError`, rendered
  as `isError` results), then calls the tool module. Also owns
  `find_product!`. `app/models/mcp/tools.rb` (built by 008).
- `Mcp::ToolDefinitions` — the four tool definitions (name, title,
  description with units, `inputSchema`, annotations), the `dip`/`Dip`/
  `1.0.0` server identity, and the buy-only-when-eligible instructions.
  `app/models/mcp/tool_definitions.rb` (built by 008).
- `Mcp::ToolError` — caller-mistake errors rendered as tool errors
  (unknown tool/product, invalid arguments); never a 500.
  `app/models/mcp/tool_error.rb` (built by 008).
- `Mcp::ProductPayload` — the one place product fields are named for MCP
  payloads (integer cents plus currency, ISO-8601 UTC or null), shared by
  list, show, and recheck. `app/models/mcp/product_payload.rb` (built by 008).
- `Mcp::Tools::Products` — `list_products` (every product, id ascending,
  optional status filter) and `show_product` (product fields plus the
  last 20 observations). `app/models/mcp/tools/products.rb` (built by 008).
- `Mcp::Tools::Alerts` — `list_alerts` (newest first, optional
  unread-only, limit ≤ 50); reading never marks an alert read.
  `app/models/mcp/tools/alerts.rb` (built by 008).
- `Mcp::Tools::Rechecks` — `recheck_product`: synchronous
  `Prices::Recheck` validation state; paused products are not scraped;
  `eligible` only on a fresh price at or below the current target.
  `app/models/mcp/tools/rechecks.rb` (built by 008).
```

5. In §4's table, after the "HTTP boundary" row, add this row:

```
| MCP tools | `app/models/mcp/tools/<area>.rb` | Thin tool modules over models/services; definitions and dispatch in `app/models/mcp/tool_definitions.rb` and `app/models/mcp/tools.rb`. The only write is a recheck, and it writes only through `Prices::Recheck`. |
```

6. In §8's "Access control" bullet, append this sentence at the end of the
   bullet (after "…never a silent addition."):

```
The MCP endpoint (`POST /mcp`, 008) inherits exactly this trust: no token,
no session, reachable by anyone who can reach the app — and likewise never
to be exposed to the public internet as-is.
```

7. In `.opencode/docs/features/README.md`'s index table, after the `007`
   row, add this row with Status `building` (the status the product doc
   carries while `implement-feature` executes this build doc — the 007 D4
   lesson: never freeze the cell at `draft`):

```
| [`008-mcp-shopping-agent.md`](008-mcp-shopping-agent.md) | [`../builds/008-mcp-shopping-agent.md`](../builds/008-mcp-shopping-agent.md) | building | MCP at POST /mcp: list/show tracked products, read alerts, and recheck-before-buying validation for the operator's shopping agent |
```

**Validate:** `grep -n "MCP shopping agent access" .opencode/docs/architecture.md && grep -n "008-mcp-shopping-agent" .opencode/docs/features/README.md && grep -n "MCP endpoint" .opencode/docs/architecture.md && grep -n "inherits exactly this trust" .opencode/docs/architecture.md`

**Expect:** four lines print: the §1 status row reading `built`, the README
index row, the §2 MCP bullet, and the §8 trust sentence.

**If it fails:** stop and report. Do not invent different wording or a
different status cell.

## 5. Final validation

Run every check in order after the last step. All must pass. Paste the
summary line of each. Rows 6–8 need the app serving HTTP: start `bin/dev`
in a separate terminal before row 6 and stop it after row 8 (the nojx
service it starts is not called by these three requests).

| # | Command | Expect |
| --- | --- | --- |
| 1 | `bin/rubocop` | exit 0, no offenses |
| 2 | `bin/rails test test/models/mcp/tools_test.rb test/integration/mcp_test.rb` | exit 0, "0 failures, 0 errors" |
| 3 | `bin/rails test` | exit 0, "0 failures, 0 errors" |
| 4 | `grep -rn "mark_viewed" app/models/mcp/ app/controllers/mcp_controller.rb` | prints nothing — MCP reading never marks an alert read; the only write path is `Prices::Recheck.call` |
| 5 | `git diff --stat Gemfile Gemfile.lock db/migrate config/recurring.yml` | prints nothing — no gem, migration, or schedule change |
| 6 | `curl -s -X POST localhost:3000/mcp -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"server/discover"}'` | one JSON line containing `"supportedVersions":["2026-07-28"]` and `"name":"dip"` |
| 7 | `curl -s -X POST localhost:3000/mcp -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28"}}}'` | one JSON line containing `"recheck_product"` and `"list_products"` |
| 8 | `curl -s -X POST localhost:3000/mcp -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":3,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"curl","version":"1.0"}}}'` | one JSON line containing `"protocolVersion":"2025-11-25"` and `"title":"Dip"` |
| 9 | `bin/ci` | exit 0 |

Acceptance criteria. Each one must be proven by a check that passed. Same
mapping as the product doc §6, with the exact commands.

| AC | Proven by | Command | Expect |
| --- | --- | --- | --- |
| AC1 | `server/discover answers the modern discovery result`, `initialize answers the handshake result without a session`, `notifications/initialized is accepted with no response body`, `ping answers an empty result`, error/405 tests; curl rows 6–8 | `bin/rails test test/integration/mcp_test.rb` | pass |
| AC2 | `list_products returns own products with price and target fields`, `list_products with a status filter returns only that status`, `list_products returns an empty list when no products exist`, `tools/call list_products returns products through HTTP` | `bin/rails test test/models/mcp/tools_test.rb test/integration/mcp_test.rb` | pass |
| AC3 | `show_product returns recent observations oldest first capped at 20`, `show_product with an unknown id is a tool error`, `dispatch rejects a missing required argument`, `dispatch rejects an argument of the wrong type`, `tools/call show_product with an unknown id is a tool error`, `tools/call with a missing required argument is a tool error` | `bin/rails test test/models/mcp/tools_test.rb test/integration/mcp_test.rb` | pass |
| AC4 | `list_alerts with unread_only returns only unread alerts and marks nothing read`, `list_alerts returns an empty list when no alerts exist`, `dispatch rejects a limit above the maximum` | `bin/rails test test/models/mcp/tools_test.rb` | pass |
| AC5 | `recheck_product reports check_failed and no fresh price when the scrape fails`, `recheck_product on a paused product does not scrape`, `tools/call recheck_product returns the validation state through HTTP` | `bin/rails test test/models/mcp/tools_test.rb test/integration/mcp_test.rb` | pass |
| AC6 | `recheck_product returns eligible at exactly the target price`, `recheck_product returns not eligible above the target`, `recheck_product returns not eligible with no target`, paused test above | `bin/rails test test/models/mcp/tools_test.rb` | pass |
| AC7 | `POST /mcp needs no sign-in token or cookie`; every other POST in `test/integration/mcp_test.rb` sends no credentials; curl rows 6–8 send none | `bin/rails test test/integration/mcp_test.rb` | pass |
| AC8 | `tools/list advertises exactly the four tools in both lifecycles`, `dispatch rejects an unknown tool`, `a tools/call notification is accepted but not executed`, final-validation row 4 grep | `bin/rails test test/models/mcp/tools_test.rb test/integration/mcp_test.rb` | pass |
| AC9 | full suite plus pipeline, and curl smoke over real HTTP | `bin/ci` (after rows 6–8) | exit 0 |
