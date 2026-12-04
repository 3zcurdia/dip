require "json"
require "open3"

module Nojx
  class Client
    DEFAULT_BIN = "node_modules/.bin/nojx"

    class << self
      attr_writer :default_bin

      # Contract: runs the nojx CLI against url using the selector spec at
      # spec_path and returns the parsed JSON Hash. Returns nil when the CLI
      # exits non-zero, stdout is not JSON, or the binary cannot be spawned.
      # Raises Errno::ENOENT only when spec_path does not exist (programmer
      # error). The hash is returned exactly as scraped: whether a price is
      # present is each caller's own rule.
      def call(url:, spec_path:, bin: default_bin)
        raise Errno::ENOENT, spec_path unless File.exist?(spec_path)

        stdout, _stderr, status = begin
          Open3.capture3(bin, url.to_s, "--scrape-file", spec_path.to_s)
        rescue SystemCallError
          return nil # the nojx binary is missing or not executable
        end
        return nil unless status.success?

        data = begin
          JSON.parse(stdout)
        rescue JSON::ParserError
          return nil # stdout was not JSON
        end
        return nil unless data.is_a?(Hash)

        data
      end

      # The injectable seam tests use: they point this at
      # test/support/bin/fake_nojx. Production keeps DEFAULT_BIN.
      def default_bin
        @default_bin || DEFAULT_BIN
      end
    end
  end
end
