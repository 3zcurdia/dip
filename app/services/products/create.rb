class Products::Create
  SPEC_PATH = Rails.root.join("config/nojx/amazon_mx_product.json")

  def self.call(url:, target_text: nil)
    new(url, target_text).call
  end

  def initialize(url, target_text = nil)
    @url = url
    @target_text = target_text
  end

  # Contract: assigns url to Product for normalization and validation,
  # optionally assigns the typed target price, scrapes the product page once,
  # and creates the Product plus its first PriceObservation in one
  # transaction. On failure returns an unpersisted Product carrying errors on
  # :source_url (bad or duplicate URL), :target_text (a target that is not a
  # positive price) or :base (scrape failure) and saves nothing. Never raises
  # for user input; raises only on programmer error (missing spec file).
  def call
    product = Product.new

    if url.blank?
      product.errors.add(:source_url, "must be an amazon.com.mx product page URL")
      return product
    end

    product.source_url = url
    product.target_text = target_text if target_text.present?

    # Title comes from the scrape; the placeholder keeps its presence
    # validation from masking the URL checks in this pass, and it is never
    # saved: either the scrape replaces it or nothing is persisted.
    product.title = url
    product.valid?
    return product if product.errors.where(:source_url).any?
    return product if product.errors.where(:target_text).any?

    data = Nojx::Client.call(url: product.source_url, spec_path: SPEC_PATH)
    price_cents = data && Prices::ParsePrice.call(text: data["price"])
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

  attr_reader :url, :target_text
end
