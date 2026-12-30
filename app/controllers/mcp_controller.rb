class McpController < ActionController::API
  SUPPORTED_PROTOCOL_VERSIONS = %w[2025-11-25 2025-06-18 2025-03-26 2024-11-05].freeze
  MODERN_PROTOCOL_VERSION = "2026-07-28"
  DEFAULT_PROTOCOL_VERSION = "2025-11-25"

  before_action :refuse_browsers, :require_json, only: :create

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

    dispatch_rpc(payload, method)
  end

  # Contract: GET and DELETE /mcp always answer HTTP 405; MCP over HTTP is
  # POST-only for this endpoint.
  def method_not_allowed
    render_rpc_error(id: nil, code: -32600, message: "Method not allowed: use POST /mcp", status: :method_not_allowed)
  end

  private

  # Contract: renders HTTP 403 when the request carries an Origin header.
  # Browsers always send one on a POST and MCP clients do not, so this keeps
  # web pages from driving the endpoint. An Origin equal to Host is refused
  # too: that is what a DNS rebinding attack sends.
  def refuse_browsers
    return if request.headers["Origin"].nil?

    render_rpc_error(id: nil, code: -32600, message: "Forbidden: browser requests are not allowed", status: :forbidden)
  end

  # Contract: renders HTTP 415 unless the body is declared as JSON, the type
  # a web page cannot send cross-origin without a CORS preflight.
  def require_json
    return if request.media_type == "application/json"

    render_rpc_error(id: nil, code: -32600,
      message: "Unsupported Media Type: use application/json", status: :unsupported_media_type)
  end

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
  def dispatch_rpc(payload, method)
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
  # the tool is logged and reported, and becomes JSON-RPC -32603 with no
  # exception detail leaked.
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
  rescue StandardError => error
    report_tool_failure(params[:name], error)
    render_rpc_error(id: id, code: -32603, message: "Internal error")
  end

  # Contract: writes the failure to the log and hands it to the error
  # reporter (Solid Errors in production). Returns void.
  def report_tool_failure(tool, error)
    Rails.logger.error("MCP tool #{tool} failed: #{error.class}: #{error.message}\n#{error.backtrace&.first(10)&.join("\n")}")
    Rails.error.report(error, handled: true, severity: :error, context: { mcp_tool: tool })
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
  # :method_not_allowed for GET/DELETE /mcp, :forbidden and
  # :unsupported_media_type for requests refused before parsing).
  def render_rpc_error(id:, code:, message:, status: :ok)
    render json: { jsonrpc: "2.0", id: id, error: { code: code, message: message } }, status: status
  end
end
