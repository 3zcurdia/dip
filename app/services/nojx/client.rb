require "json"
require "net/http"

module Nojx
  class Client
    DEFAULT_URL = "http://localhost:3001"
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 60

    # Raised by a transport when the service cannot answer: unreachable,
    # non-2xx status, or a body that is not a JSON object. Client.call turns
    # it into nil.
    class Error < StandardError; end

    class << self
      attr_writer :base_url, :transport

      # Contract: POSTs url plus the selector spec at spec_path to the nojx
      # service and returns the scraped JSON Hash. Returns nil when the
      # service cannot be reached, answers non-2xx, or answers non-JSON.
      # Raises Errno::ENOENT only when spec_path does not exist and
      # JSON::ParserError when it is not valid JSON (programmer errors). The
      # hash is returned exactly as scraped: whether a price is present is
      # each caller's own rule.
      def call(url:, spec_path:)
        raise Errno::ENOENT, spec_path unless File.exist?(spec_path)

        selectors = JSON.parse(File.read(spec_path))
        data = transport.post("#{base_url}/scrape", url: url.to_s, selectors: selectors)
        data.is_a?(Hash) ? data : nil
      rescue Error
        nil
      end

      # The injectable seam tests use: they point this at a fake transport.
      # Production keeps the HTTP transport and NOJX_URL.
      def base_url
        (@base_url || ENV.fetch("NOJX_URL", DEFAULT_URL)).chomp("/")
      end

      def transport
        @transport || HttpTransport.new
      end
    end

    # Thin HTTP boundary over the nojx service's POST /scrape.
    class HttpTransport
      def post(endpoint, url:, selectors:)
        response = request(endpoint, url, selectors)

        unless response.is_a?(Net::HTTPSuccess)
          raise Error, "nojx service answered #{response.code}"
        end

        data = begin
          JSON.parse(response.body)
        rescue JSON::ParserError
          raise Error, "nojx service answered non-JSON"
        end
        raise Error, "nojx service answered non-JSON" unless data.is_a?(Hash)

        data
      end

      private

      def request(endpoint, url, selectors)
        uri = URI.parse(endpoint)
        http_request = Net::HTTP::Post.new(uri.request_uri)
        http_request["Content-Type"] = "application/json"
        http_request.body = JSON.generate(url: url, selectors: selectors)

        Net::HTTP.start(
          uri.host,
          uri.port,
          use_ssl: uri.scheme == "https",
          open_timeout: OPEN_TIMEOUT,
          read_timeout: READ_TIMEOUT
        ) { |http| http.request(http_request) }
      rescue StandardError => e
        raise Error, e.message
      end
    end
  end
end
