module Mcp
  # Raised for caller mistakes a tool can report as a tool error (isError):
  # unknown tool or product, invalid arguments. The controller rescues it
  # per call; it never escapes as a 500.
  class ToolError < StandardError
  end
end
