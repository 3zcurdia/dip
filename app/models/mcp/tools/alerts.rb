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
