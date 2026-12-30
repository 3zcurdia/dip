module Mcp
  module Tools
    module Rechecks
      # Contract: the validation-state Hash for one product: fresh price
      # fields appear only when this call's scrape succeeded; eligible is
      # true only when reason is "target_met". A paused product is not
      # scraped. The scrape can take a minute, so status and target are read
      # again after it: the answer reflects the product as it stands now, not
      # as it stood when the call began. Raises Mcp::ToolError when the id is
      # unknown, when the product is removed during the scrape, and when
      # Mcp::RecheckGate has no free slot.
      def self.recheck_product(product_id:)
        product = Mcp::Tools.find_product!(product_id)
        return validation(product: product, reason: "paused") if product.status == "paused"

        observation = Mcp::RecheckGate.with_slot { Prices::Recheck.call(product: product) }
        reload!(product)
        return validation(product: product, reason: "check_failed") if observation.nil?

        validation(product: product, reason: eligibility_reason(product, observation), observation: observation)
      end

      # Contract: product with its attributes read again from the database;
      # raises Mcp::ToolError when it no longer exists.
      def self.reload!(product)
        product.reload
      rescue ActiveRecord::RecordNotFound
        raise Mcp::ToolError, "Product not found: #{product.id}"
      end

      # Contract: the reason string for a successful scrape — "paused" when
      # the product is paused, "no_target" when it has no target, "target_met" when the fresh price
      # is at or below target, else "above_target". Raises nothing.
      def self.eligibility_reason(product, observation)
        return "paused" if product.status == "paused"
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
