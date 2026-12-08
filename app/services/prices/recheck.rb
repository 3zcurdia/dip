class Prices::Recheck
  SPEC_PATH = Rails.root.join("config/nojx/amazon_mx_product.json")

  def self.call(product:)
    new(product).call
  end

  # Contract: replaces the product's card in the tracked-products list and
  # refreshes the product's show page for every subscribed browser. Returns
  # void.
  def self.broadcast_update(product)
    product.broadcast_replace_to("products")
    product.broadcast_refresh
  end

  def initialize(product)
    raise ArgumentError, "product is required" if product.nil?

    @product = product
  end

  # Contract: scrapes product.source_url once and, on success, refreshes the
  # product's title and image from the page (this is what replaces the
  # placeholder title a product is created with), records the check's price as
  # one PriceObservation (MXN, observed_at now in UTC — inserted when the
  # price differs from the latest reading, otherwise the same-price run's last
  # reading is moved forward to now), marks the check successful on the
  # product and — when the new price reaches the product's target and no
  # unread alert exists yet — raises one Alert carrying the triggering price
  # and a snapshot of the target, all in one transaction. On scrape or parse
  # failure — unreachable page, null price, captcha page, unparseable price
  # text — records the failure on the product and returns nil with nothing
  # else saved, so the last known price stays current. Every completed check
  # (success or recorded failure) then broadcasts the product's updated card
  # and show page over Turbo Streams.
  # Returns the observation carrying this check's price — new or refreshed —
  # or nil. Never raises for scrape failure; raises ArgumentError only when
  # product is nil and Errno::ENOENT only when the selector spec file is
  # missing (programmer errors). Each call records at most one reading and
  # raises at most one unread alert per product, so a retry is safe.
  def call
    data = Nojx::Client.call(url: product.source_url, spec_path: SPEC_PATH)
    if data.nil?
      product.record_failure!(message: "Scrape failed: the product page could not be read.")
      self.class.broadcast_update(product)
      return nil
    end

    price_cents = Prices::ParsePrice.call(text: data["price"])
    if price_cents.nil? || price_cents <= 0
      product.record_failure!(message: "Scrape failed: the price could not be read.")
      self.class.broadcast_update(product)
      return nil
    end

    observation = ActiveRecord::Base.transaction do
      recorded = PriceObservation.record_reading(
        product: product,
        price_cents: price_cents,
        currency: "MXN",
        observed_at: Time.current.utc
      )
      product.title = data["title"] if data["title"].present?
      product.image_url = data["image"] if data["image"].present?
      product.record_success!

      if product.target_hit_by?(recorded.price_cents) && !product.has_unread_alert?
        product.alerts.create!(
          price_cents: recorded.price_cents,
          currency: "MXN",
          target_cents: product.target_price_cents
        )
      end

      recorded
    end
    self.class.broadcast_update(product)
    observation
  end

  private

  attr_reader :product
end
