class Prices::Recheck
  SPEC_PATH = Rails.root.join("config/nojx/amazon_mx_product.json")

  def self.call(product:)
    new(product).call
  end

  def initialize(product)
    raise ArgumentError, "product is required" if product.nil?

    @product = product
  end

  # Contract: scrapes product.source_url once and, on success, appends one
  # PriceObservation (MXN, observed_at now in UTC) and marks the check
  # successful on the product. On scrape or parse failure — unreachable page,
  # null price, captcha page, unparseable price text — records the failure on
  # the product and returns nil with nothing else saved, so the last known
  # price stays current. Returns the new PriceObservation or nil. Never raises
  # for scrape failure; raises ArgumentError only when product is nil and
  # Errno::ENOENT only when the selector spec file is missing (programmer
  # errors). Each call appends at most one observation, so a retry is safe.
  def call
    data = Nojx::Client.call(url: product.source_url, spec_path: SPEC_PATH)
    if data.nil?
      product.record_failure!(message: "Scrape failed: the product page could not be read.")
      return nil
    end

    price_cents = Prices::ParsePrice.call(text: data["price"])
    if price_cents.nil? || price_cents <= 0
      product.record_failure!(message: "Scrape failed: the price could not be read.")
      return nil
    end

    observation = product.price_observations.create!(
      price_cents: price_cents,
      currency: "MXN",
      observed_at: Time.current.utc
    )
    product.record_success!
    observation
  end

  private

  attr_reader :product
end
