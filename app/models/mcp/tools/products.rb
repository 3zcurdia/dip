module Mcp
  module Tools
    module Products
      # Contract: { products: [...] } with every product, id ascending,
      # narrowed to one status when status is given ("active"/"paused" —
      # dispatch has already validated the value). Raises nothing.
      def self.list_products(status: nil)
        scope = Product.order(id: :asc)
        scope = scope.where(status: status) if status

        { products: Mcp::ProductPayload.collection(scope.to_a) }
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
