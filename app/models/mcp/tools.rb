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

    # Contract: the product with this id; raises Mcp::ToolError
    # ("Product not found: <id>") when none exists.
    def self.find_product!(id)
      product = Product.find_by(id: id)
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
