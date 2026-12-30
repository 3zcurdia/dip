require "test_helper"

class McpTest < ActionDispatch::IntegrationTest
  setup do
    @transport = FakeNojxTransport.new
    Nojx::Client.transport = @transport
    Mcp::RecheckGate.reset!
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

  test "a request with an Origin header is refused with 403 and never dispatched" do
    product = Product.create!(title: "B0MCPHTTP4", source_url: "https://www.amazon.com.mx/dp/B0MCPHTTP4")
    recheck = {
      jsonrpc: "2.0", id: 11, method: "tools/call",
      params: { name: "recheck_product", arguments: { product_id: product.id } }
    }

    # The last one is what DNS rebinding looks like: Origin equals Host.
    [ "https://evil.example", "null", "http://www.example.com" ].each do |origin|
      mcp_post(recheck, { "Origin" => origin })

      assert_response :forbidden
      assert_equal(-32600, JSON.parse(response.body)["error"]["code"])
    end
    assert_empty @transport.requests
  end

  test "a body that is not declared as JSON is refused with 415 and never dispatched" do
    body = { jsonrpc: "2.0", id: 12, method: "tools/list" }.to_json

    [ "text/plain", "application/x-www-form-urlencoded", nil ].each do |type|
      post "/mcp", params: body, headers: { "CONTENT_TYPE" => type }

      assert_response :unsupported_media_type
      assert_equal(-32600, JSON.parse(response.body)["error"]["code"])
    end
  end

  test "a JSON content type with a charset is accepted" do
    mcp_post({ jsonrpc: "2.0", id: 13, method: "ping" }, { "CONTENT_TYPE" => "application/json; charset=utf-8" })

    assert_response :success
  end

  test "an unexpected tool failure is reported and logged, and leaks no detail" do
    product = Product.create!(title: "B0MCPHTTP5", source_url: "https://www.amazon.com.mx/dp/B0MCPHTTP5")
    @transport.during_next_post = -> { raise "secret detail" }
    log = StringIO.new
    logger = ActiveSupport::Logger.new(log)
    Rails.logger.broadcast_to(logger)

    report = assert_error_reported(RuntimeError) do
      mcp_post({
        jsonrpc: "2.0", id: 14, method: "tools/call",
        params: { name: "recheck_product", arguments: { product_id: product.id } }
      })
    end

    assert_response :success
    assert_equal(-32603, JSON.parse(response.body)["error"]["code"])
    assert_no_match(/secret detail/, response.body)
    assert_equal "secret detail", report.error.message
    assert_equal :error, report.severity
    assert_equal "recheck_product", report.context[:mcp_tool]
    assert_match(/recheck_product.*RuntimeError.*secret detail/, log.string)
  ensure
    Rails.logger.stop_broadcasting_to(logger)
  end

  test "a caller mistake is not reported as an error" do
    assert_no_error_reported { tools_call("show_product", { product_id: 999_999_999 }) }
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
