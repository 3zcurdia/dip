class Products::Create
  SPEC_PATH = Rails.root.join("config/nojx/amazon_mx_product.json")

  def self.call(url:)
    new(url).call
  end

  def initialize(url)
    @url = url
  end

  # Contract: assigns url to Product for normalization and validation, scrapes
  # the product page once, and creates the Product plus its first
  # PriceObservation in one transaction. On failure returns an unpersisted
  # Product carrying errors on :source_url (bad or duplicate URL) or :base
  # (scrape failure) and saves nothing. Never raises for user input; raises
  # only on programmer error (missing spec file).
  def call
    product = Product.new

    if url.blank?
      product.errors.add(:source_url, "must be an amazon.com.mx product page URL")
      return product
    end

    product.source_url = url

    # Title comes from the scrape; the placeholder keeps its presence
    # validation from masking the URL checks in this pass, and it is never
    # saved: either the scrape replaces it or nothing is persisted.
    product.title = url
    product.valid?
    return product if product.errors.where(:source_url).any?

    data = Nojx::Client.call(url: product.source_url, spec_path: SPEC_PATH)
    price_cents = data && price_to_cents(data["price"])
    if data.nil? || data["title"].blank? || price_cents.nil? || price_cents <= 0
      product.errors.add(:base, "Scrape failed: the product page could not be read, nothing was saved.")
      return product
    end

    product.title = data["title"]
    product.image_url = data["image"]

    ActiveRecord::Base.transaction do
      product.save!
      product.price_observations.create!(price_cents: price_cents, currency: "MXN", observed_at: Time.current)
    end
    product
  rescue ActiveRecord::RecordNotUnique
    product.errors.add(:source_url, "has already been tracked")
    product
  end

  private

  attr_reader :url

  # Contract: "$1,234.56" and "MX$1,234.56" become 123456 cents; anything
  # that is not digits with an optional two-digit fraction returns nil and
  # the caller reports a scrape failure.
  def price_to_cents(text)
    digits = text.to_s.gsub(/[[:alpha:]\s$]/, "").delete(",")
    match = digits.match(/\A(\d+)(?:\.(\d{2}))?\z/)
    return nil unless match

    match[1].to_i * 100 + match[2].to_i
  end
end
