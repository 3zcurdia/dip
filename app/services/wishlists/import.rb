class Wishlists::Import
  SPEC_PATH = Rails.root.join("config/nojx/amazon_mx_wishlist.json")
  ORIGIN = "https://www.amazon.com.mx"
  SLEEP_BETWEEN_PAGES = 5

  Failure = Class.new(StandardError)
  INVALID_URL_MESSAGE = "must be an amazon.com.mx wish list URL"

  # Contract: the canonical stored form of a public amazon.com.mx wish list
  # URL — https scheme, downcased host, query and fragment dropped, trailing
  # slash removed, a hostless path given the www.amazon.com.mx host — or nil
  # when raw is blank or is not an amazon.com.mx wish list URL (a product
  # page, a list on another amazon domain, malformed input). Never raises
  # for user input; nil means "not a list URL" and is all the caller needs.
  def self.normalize_list_url(raw)
    return nil if raw.blank?

    candidate = raw.strip
    candidate = "https://www.amazon.com.mx#{candidate}" if candidate.start_with?("/")
    uri = URI.parse(candidate)
    host = uri.host.to_s.downcase
    return nil unless host == "amazon.com.mx" || host.end_with?(".amazon.com.mx")

    path = uri.path.to_s.delete_suffix("/")
    return nil unless path.match?(%r{/hz/wishlist/ls/[^/]+})

    "https://#{host}#{path}"
  rescue URI::InvalidURIError
    nil
  end

  def self.call(url:)
    new(url).call
  end

  def initialize(url)
    raise ArgumentError, "url is required" if url.blank?

    @url = url
  end

  # Contract: walks every page of the list at url and creates each item as a
  # tracked product through Products::Create — which normalizes and
  # validates the item URL, saves the /dp/ segment as a placeholder title
  # and enqueues Products::FetchJob, so every imported product is read
  # independently, exactly like a hand-added one. The list page contributes
  # item URLs only; no price is taken from it. Items that are already
  # tracked, malformed or not product pages are skipped silently —
  # Products::Create returns an unpersisted product and enqueues nothing.
  # Returns nil. Raises Failure when a page cannot be read or the first
  # page carries no list name (blocked, private or bogus — nothing is
  # created for that page), and Errno::ENOENT propagates when the selector
  # spec file is missing (programmer error). Re-running is safe:
  # products.source_url is unique, so a second run creates nothing new.
  def call
    current_url = url
    first_page = true

    loop do
      data = Nojx::Client.call(url: current_url, spec_path: SPEC_PATH)
      raise Failure, "The wish list could not be read." if data.nil?

      if first_page && data["list_title"].blank?
        raise Failure, "The wish list could not be read. Only public amazon.com.mx wish lists can be imported."
      end

      items = Array(data["items"])
      items.each { |item| create_item(item) }

      next_url = data["next_page"].present? ? "#{ORIGIN}#{data['next_page']}" : nil
      break if items.empty? || next_url.nil? || next_url == current_url

      current_url = next_url
      first_page = false
      sleep SLEEP_BETWEEN_PAGES
    end

    nil
  end

  private

  attr_reader :url

  # One list row, one attempt through the add flow. A row that is not a Hash
  # or carries no href never reaches Products::Create; everything else —
  # normalization, validation, the duplicate race — is that service's own
  # rule, so the import and the add form share one creation path.
  def create_item(item)
    return unless item.is_a?(Hash) && item["url"].present?

    Products::Create.call(url: item["url"])
  end
end
