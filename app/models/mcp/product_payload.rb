module Mcp
  # The one place product fields are named for MCP responses. Every value
  # is plain JSON data: integer cents plus a currency string, ISO-8601 UTC
  # strings or nil. Readers (list, show, recheck) share these fields.
  module ProductPayload
    # Contract: the shared product fields for each of products, in order.
    # Reads the prices and unread alert counts of all of them in one query
    # each, however many products there are. Raises nothing.
    def self.collection(products)
      ids = products.map(&:id)
      readings = PriceObservation.first_and_latest_by_product(ids)
      unread_counts = Alert.unread.where(product_id: ids).group(:product_id).count

      products.map do |product|
        first, latest = readings[product.id]
        fields(product, first: first, latest: latest, unread_count: unread_counts.fetch(product.id, 0))
      end
    end

    # Contract: the shared product fields for one product. Raises nothing.
    def self.product_fields(product)
      collection([ product ]).first
    end

    # Contract: the field Hash itself, built from readings and a count the
    # caller has already loaded; first and latest are nil for a product with
    # no reading. Runs no query. Raises nothing.
    def self.fields(product, first:, latest:, unread_count:)
      {
        id: product.id,
        title: product.title,
        store_url: product.store_url,
        image_url: product.image_url,
        status: product.status,
        current_price_cents: latest&.price_cents,
        current_currency: latest&.currency,
        target_price_cents: product.target_price_cents,
        target_currency: product.target_currency,
        price_change_cents: latest ? latest.price_cents - first.price_cents : 0,
        target_hit_current: product.target_hit_by?(latest&.price_cents),
        pending: product.last_checked_at.nil? && latest.nil?,
        unread_alerts_count: unread_count,
        last_checked_at: iso8601(product.last_checked_at),
        last_scrape_failed_at: iso8601(product.last_scrape_failed_at),
        last_scrape_error: product.last_scrape_error
      }
    end
    private_class_method :fields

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
