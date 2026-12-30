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
        description: "Scrape one product now and report whether its fresh price meets its target. " \
          "One recheck runs at a time: call it for one product, then the next, and retry after the stated seconds when it is busy.",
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
