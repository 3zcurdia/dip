require "test_helper"

class Mcp::ToolsTest < ActiveSupport::TestCase
  setup do
    @transport = FakeNojxTransport.new
    Nojx::Client.transport = @transport
    Mcp::RecheckGate.reset!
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

  test "recheck_product judges the target as it stands after the scrape" do
    product = tracked_product("B0MCP010", target_cents: 200_000)
    @transport.during_next_post = -> { Product.find(product.id).update!(target_price_cents: 100_000) }

    result = call_tool("recheck_product", { product_id: product.id })

    assert_equal true, result[:check_succeeded]
    assert_equal false, result[:eligible]
    assert_equal "above_target", result[:reason]
    assert_equal 100_000, result[:target_price_cents]
  end

  test "recheck_product is not eligible when the target is cleared during the scrape" do
    product = tracked_product("B0MCP011", target_cents: 200_000)
    @transport.during_next_post = -> { Product.find(product.id).update!(target_price_cents: nil) }

    result = call_tool("recheck_product", { product_id: product.id })

    assert_equal false, result[:eligible]
    assert_equal "no_target", result[:reason]
    assert_nil result[:target_price_cents]
  end

  test "recheck_product is not eligible when the product is paused during the scrape" do
    product = tracked_product("B0MCP012", target_cents: 200_000)
    @transport.during_next_post = -> { Product.find(product.id).pause! }

    result = call_tool("recheck_product", { product_id: product.id })

    assert_equal true, result[:check_succeeded]
    assert_equal false, result[:eligible]
    assert_equal "paused", result[:reason]
    assert_equal 123_456, result[:fresh_price_cents]
  end

  test "recheck_product is a tool error when the product is removed during a failed scrape" do
    product = tracked_product("B0FAILMCP2", target_cents: 200_000)
    @transport.during_next_post = -> { Product.find(product.id).destroy! }

    error = assert_raises(Mcp::ToolError) { call_tool("recheck_product", { product_id: product.id }) }

    assert_match(/Product not found: #{product.id}/, error.message)
  end

  test "recheck_product refuses a second recheck while one is running" do
    first = tracked_product("B0MCP013", target_cents: 200_000)
    second = tracked_product("B0MCP014", target_cents: 200_000)
    refusal = nil
    @transport.during_next_post = -> {
      refusal = assert_raises(Mcp::ToolError) { call_tool("recheck_product", { product_id: second.id }) }
    }

    result = call_tool("recheck_product", { product_id: first.id })

    assert_equal true, result[:eligible]
    assert_match(/busy/i, refusal.message)
    assert_equal 1, @transport.requests.size
    assert_nil second.reload.last_checked_at
  end

  test "recheck_product keeps the minimum interval between scrapes" do
    first = tracked_product("B0MCP015", target_cents: 200_000)
    second = tracked_product("B0MCP016", target_cents: 200_000)

    freeze_time do
      call_tool("recheck_product", { product_id: first.id })
      error = assert_raises(Mcp::ToolError) { call_tool("recheck_product", { product_id: second.id }) }
      assert_match(/busy.*retry in 5 seconds/i, error.message)
      assert_equal 1, @transport.requests.size

      travel 5.seconds
      assert_equal true, call_tool("recheck_product", { product_id: second.id })[:eligible]
    end
  end

  test "recheck_product frees the slot when the recheck raises" do
    product = tracked_product("B0MCP017", target_cents: 200_000)
    @transport.during_next_post = -> { raise "boom" }

    freeze_time do
      assert_raises(RuntimeError) { call_tool("recheck_product", { product_id: product.id }) }

      travel 5.seconds
      assert_equal true, call_tool("recheck_product", { product_id: product.id })[:eligible]
    end
  end

  test "recheck_product answers for a paused product without waiting for the slot" do
    active = tracked_product("B0MCP018", target_cents: 200_000)
    paused = tracked_product("B0MCP019", target_cents: 200_000, status: "paused")

    call_tool("recheck_product", { product_id: active.id })

    assert_equal "paused", call_tool("recheck_product", { product_id: paused.id })[:reason]
  end

  test "list_products runs the same number of queries for any number of products" do
    12.times do |i|
      product = tracked_product("B0MCPQ#{i}", cents: 150_000, target_cents: 200_000)
      product.price_observations.create!(price_cents: 140_000, currency: "MXN", observed_at: 1.hour.from_now)
      product.alerts.create!(price_cents: 140_000, currency: "MXN", target_cents: 200_000)
    end

    # Products, their first and latest readings, and their unread alert counts.
    assert_queries_count(3) { call_tool("list_products") }
  end

  test "list_products fields agree with the product's own readings" do
    product = tracked_product("B0MCP020", target_cents: 145_000)
    at = Time.utc(2026, 12, 1, 10)
    # Inserted out of order, with a tie on observed_at that the id breaks.
    product.price_observations.create!(price_cents: 130_000, currency: "MXN", observed_at: at + 2.hours)
    product.price_observations.create!(price_cents: 150_000, currency: "MXN", observed_at: at)
    product.price_observations.create!(price_cents: 999_000, currency: "MXN", observed_at: at + 1.hour)
    product.price_observations.create!(price_cents: 140_000, currency: "MXN", observed_at: at + 2.hours)
    2.times { product.alerts.create!(price_cents: 140_000, currency: "MXN", target_cents: 145_000) }
    product.alerts.create!(price_cents: 140_000, currency: "MXN", target_cents: 145_000, read_at: at)
    unchecked = tracked_product("B0MCP021")

    products = call_tool("list_products")[:products].index_by { |p| p[:id] }

    fields = products.fetch(product.id)
    assert_equal 140_000, fields[:current_price_cents]
    assert_equal(-10_000, fields[:price_change_cents])
    assert_equal true, fields[:target_hit_current]
    assert_equal false, fields[:pending]
    assert_equal 2, fields[:unread_alerts_count]

    empty = products.fetch(unchecked.id)
    assert_nil empty[:current_price_cents]
    assert_nil empty[:current_currency]
    assert_equal 0, empty[:price_change_cents]
    assert_equal true, empty[:pending]
    assert_equal 0, empty[:unread_alerts_count]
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
